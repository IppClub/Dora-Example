"""Compile Dora's IME hint and SDL3's UIKit avoidance calculation on the host.

Run from the engine checkout or set DORA_ENGINE_ROOT. No display or device
is needed. The render queue runs inline and the view uses an identity transform.
"""
import os
from pathlib import Path
import subprocess
import tempfile


def main():
    root = Path(os.environ.get("DORA_ENGINE_ROOT", ".")).resolve()
    sdl = root / "Source/3rdParty/SDL3"
    source = (root / "Source/Input/Keyboard.cpp").read_text()
    start = source.index("void Keyboard::updateIMEPosHint(")
    hint = source[start:source.index("\n}", start) + 2]
    controller = (sdl / "src/video/uikit/SDL_uikitviewcontroller.m").read_text()
    start = controller.index("    if (self.keyboardHeight", controller.index("- (void)updateKeyboard"))
    avoidance = controller[start:controller.index("\n    }", start) + 6]

    program = r"""
#include <SDL3/SDL_keyboard.h>
#include <cstdio>
#include <initializer_list>
#define s_cast static_cast
#define c_cast const_cast
struct Vec2 { float x, y; };
struct {
    SDL_Window* getSDLWindow() { return nullptr; }
    float density = 1.0f;
    float getDevicePixelRatio() const { return density; }
    template<class F> void invokeInRender(F run) { run(); }
} SharedApplication;
SDL_Rect area;
int calls;
bool SDLCALL SDL_SetTextInputArea(SDL_Window*, const SDL_Rect* rect, int cursor) {
    if (cursor != 0) return false;
    area = *rect;
    ++calls;
    return true;
}

int shift(int height, int margin) {
    struct View { struct { struct { int height; } size; } bounds; };
    struct { int keyboardHeight; SDL_Rect textInputRect; View view; } self{height, area, {{{800}}}};
    struct Window { int text_input_props; } data{margin}, *window = &data;
    auto SDL_GetTextInputKeyboardMargin = [](int value) { return value; };
    struct { int y; } offset{0};
@AVOIDANCE@
    return offset.y;
}
""".replace("@AVOIDANCE@", avoidance)
    for name, ios, android in [("ios", 1, 0), ("android", 0, 1), ("desktop", 0, 0)]:
        program += f"""
namespace {name} {{
#define BX_PLATFORM_IOS {ios}
#define BX_PLATFORM_ANDROID {android}
struct Keyboard {{ static void updateIMEPosHint(const Vec2&); }};
{hint}
#undef BX_PLATFORM_IOS
#undef BX_PLATFORM_ANDROID
}}
"""
    program += r"""
int main() {
    int failures = 0;
    for (int y : {100, 455, 720}) {
        Vec2 caret{24.75f, y + 0.5f};
        ios::Keyboard::updateIMEPosHint(caret);
        int dy = shift(300, 0);
        std::printf("iOS y=%d area=(%d,%d,%d,%d) shift=%d margin8=%d hidden=%d\n",
                    y, area.x, area.y, area.w, area.h, dy, shift(300, 8), shift(0, 0));
        if (area.x != 24 || area.y != y || area.w <= 0 || area.h != 45 ||
            dy != (y == 720 ? -265 : 0) || shift(0, 0) != 0 || (y == 455 && shift(300, 8) != -8))
            failures |= 1;
        for (float density : {1.0f, 2.0f, 2.625f}) {
            SharedApplication.density = density;
            android::Keyboard::updateIMEPosHint(caret);
            if (area.x != 24 || area.y != y + int(45 * density) || area.w || area.h) failures |= 2;
        }
        desktop::Keyboard::updateIMEPosHint(caret);
        if (area.x != 24 || area.y != y || area.w || area.h) failures |= 4;
    }
    if (calls != 15) return 8;
    if (failures) return failures;
    std::puts("PASS iOS high/edge/low caret, keyboard margin and hide, Android 45 dp at three densities, desktop unchanged");
}
"""
    with tempfile.TemporaryDirectory(prefix="dora-ios-ime-") as folder:
        binary = Path(folder) / "test"
        subprocess.run([os.environ.get("CXX", "c++"), "-std=c++17", "-I", str(sdl / "include"),
                        "-x", "c++", "-", "-o", str(binary)], input=program, text=True, check=True)
        raise SystemExit(subprocess.run([binary], timeout=10).returncode)


if __name__ == "__main__":
    main()
