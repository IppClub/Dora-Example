"""Check the iOS candidate anchor against the actual SDL input-area callbacks.

Run on macOS from the engine checkout or set DORA_ENGINE_ROOT. QuartzCore
provides real layer geometry. This does not display a UIKit candidate panel.
"""
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def method(source, signature):
    start = source.index(signature)
    return source[start:source.index("\n}", start) + 2]


PROGRAM = r"""
#import <QuartzCore/QuartzCore.h>
#include <SDL3/SDL_rect.h>
#include <cstdio>

struct SDL_VideoDevice;
struct SDL_Window {
    int w = 390, h = 844, text_input_cursor = 0;
    SDL_Rect text_input_rect{};
};
@interface SDL_uikitviewcontroller : NSObject {
@public
    CALayer* textField;
    SDL_Window* window;
    int updates;
}
@property(nonatomic, assign) SDL_Rect textInputRect;
@property(nonatomic, assign) BOOL textFieldFocused;
@end
@implementation SDL_uikitviewcontroller
@synthesize textInputRect;
@SETTER@
- (void)updateKeyboard { ++updates; }
@end
static SDL_uikitviewcontroller* controller;
static SDL_uikitviewcontroller* GetWindowViewController(SDL_Window* window) {
    return window == controller->window ? controller : nil;
}
@UPDATE@

int main() {
    @autoreleasepool {
        SDL_Window data;
        controller = [SDL_uikitviewcontroller new];
        controller->window = &data;
        CALayer* screen = [CALayer layer];
        CALayer* root = [CALayer layer];
        root.frame = CGRectMake(0, 0, data.w, data.h);
        [screen addSublayer:root];
        CALayer* field = controller->textField = [CALayer layer];
        field.hidden = YES;
        [root addSublayer:field];
        int failures = 0;
        auto send = [&](SDL_Rect rect, int cursor = 0) {
            data.text_input_rect = rect;
            data.text_input_cursor = cursor;
            if (!UIKit_UpdateTextInputArea(nullptr, &data)) ++failures;
        };
        auto check = [&](const char* label, CGRect expected) {
            CGRect actual = [field convertRect:field.bounds toLayer:screen];
            bool ok = field.hidden && CGRectEqualToRect(actual, expected);
            std::printf("%s %s window=(%.0f,%.0f,%.0f,%.0f)\n", ok ? "PASS" : "FAIL", label,
                        actual.origin.x, actual.origin.y, actual.size.width, actual.size.height);
            if (!ok) ++failures;
        };

        send({102, 482, 1, 45});
        check("anchor set before first responder", CGRectMake(102, 460, 2, 22));
        if (controller->updates != 0) ++failures;
        controller.textFieldFocused = YES;
        send({102, 482, 1, 45}, 12);
        check("cursor relative to text area", CGRectMake(114, 460, 2, 22));
        if (controller->updates != 1 || controller.textInputRect.h != 45) ++failures;

        // Only the root moves when SDL avoids or dismisses the soft keyboard.
        root.frame = CGRectMake(0, -300, data.w, data.h);
        for (int i = 0; i < 6; ++i) send({130, 758, 1, 45});
        check("repeated hints inherit one translation", CGRectMake(130, 436, 2, 22));
        root.frame = CGRectMake(0, 0, data.w, data.h);
        check("dismiss without another hint", CGRectMake(130, 736, 2, 22));
        send({405, 20, 1, 45});
        check("top right clamp", CGRectMake(388, 0, 2, 22));
        data.w = 844;
        data.h = 390;
        root.frame = CGRectMake(0, 0, data.w, data.h);
        send({-18, 500, 1, 12});
        check("landscape bottom left and short line", CGRectMake(0, 378, 2, 12));
        send({});
        check("cleared input area", CGRectZero);
        return failures ? 1 : 0;
    }
}
"""


def main():
    if sys.platform != "darwin":
        print("SKIP iOS IME anchor test requires macOS QuartzCore")
        return
    root = Path(os.environ.get("DORA_ENGINE_ROOT", ".")).resolve()
    sdl = root / "Source/3rdParty/SDL3"
    source = (sdl / "src/video/uikit/SDL_uikitviewcontroller.m").read_text()
    # Before the patch Objective-C synthesized the default property setter.
    signature = "- (void)setTextInputRect:"
    setter = method(source, signature) if signature in source else ""
    update = method(source, "bool UIKit_UpdateTextInputArea(")
    program = PROGRAM.replace("@SETTER@", setter).replace("@UPDATE@", update)
    with tempfile.TemporaryDirectory(prefix="dora-ios-ime-anchor-") as tmp:
        binary = Path(tmp) / "test"
        subprocess.run([
            "xcrun", "--sdk", "macosx", "clang++", "-std=c++20", "-fobjc-arc",
            "-I", str(sdl / "include"), "-framework", "Foundation", "-framework",
            "QuartzCore", "-framework", "CoreGraphics", "-x", "objective-c++",
            "-", "-o", str(binary),
        ], input=program, text=True, check=True)
        raise SystemExit(subprocess.run([binary], timeout=15).returncode)


if __name__ == "__main__":
    main()
