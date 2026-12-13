"""Exercise Dora's iOS IME ownership and Metal geometry on a macOS host.

Compile the production methods against SDL3 headers. Model UIKit's text input
activation and screen scale, but use real CALayer and CAMetalLayer coordinates.
Run from an engine checkout or set DORA_ENGINE_ROOT. No display is required.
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
#include <SDL3/SDL_keyboard.h>
#include <SDL3/SDL_hints.h>
#include <cstdio>
#include <functional>
#include <string>
#include <vector>

#define BX_PLATFORM_IOS 1
#define s_cast static_cast
static int failures;
static void check(bool ok, const char* name) {
    std::printf("%s %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok) ++failures;
}

// SDL3 UIKit calls becomeFirstResponder *inside* StartTextInput, even with
// SDL_HINT_ENABLE_SCREEN_KEYBOARD=0. Count calls to detect unwanted refocusing.
static bool hardware, active;
static int starts, stops;
static std::string hint = "auto";
bool SDLCALL SDL_HasKeyboard() { return hardware; }
bool SDLCALL SDL_TextInputActive(SDL_Window*) { return active; }
bool SDLCALL SDL_StartTextInput(SDL_Window*) { ++starts; active = true; return true; }
bool SDLCALL SDL_StopTextInput(SDL_Window*) { ++stops; active = false; return true; }
const char* SDLCALL SDL_GetHint(const char*) { return hint.empty() ? nullptr : hint.c_str(); }
bool SDLCALL SDL_SetHint(const char*, const char* value) { hint = value; return true; }
bool SDLCALL SDL_ResetHint(const char*) { hint.clear(); return true; }

struct {
    std::vector<std::function<void()>> queue;
    SDL_Window* getSDLWindow() { return nullptr; }
    void invokeInRender(std::function<void()> cb) { queue.push_back(cb); }
    void drain() { for (auto& cb : queue) cb(); queue.clear(); }
} SharedApplication;
const char* operator""_slice(const char* name, size_t) { return name; }
struct Event { const char* name; };
using KeyboardHandler = std::function<void(Event*)>;
struct Keyboard {
    KeyboardHandler _imeHandler;
    void attachIME(const KeyboardHandler&, bool);
    void detachIME();
};
@ATTACH@
@DETACH@

static void testFocus() {
    Keyboard keyboard;
    std::string events;
    auto listener = [&](char owner) {
        return [&, owner](Event* event) { events += owner; events += event->name; };
    };
    keyboard.attachIME(listener('A'), false); // Default LÖVE input
    SharedApplication.drain();
    check(!active && starts == 0 && hint == "auto", "passive focus never opens the software keyboard");
    int previousStarts = starts;
    keyboard.attachIME(listener('B'), true);
    SharedApplication.drain();
    check(active && starts == previousStarts + 1, "switching from passive input starts the editor");
    previousStarts = starts;
    const int previousStops = stops;
    keyboard.attachIME(listener('C'), true);
    SharedApplication.drain();
    check(active && starts == previousStarts && stops == previousStops, "switching editors avoids restarting input");
    keyboard.attachIME(listener('A'), false);
    SharedApplication.drain();
    check(!active && stops == previousStops + 1, "switching back to passive input dismisses the keyboard");
    keyboard.detachIME();
    SharedApplication.drain();
    previousStarts = starts;
    hardware = true;
    keyboard.attachIME(listener('D'), false);
    SharedApplication.drain();
    check(active && starts == previousStarts + 1, "hardware keyboard enables passive text input");
    keyboard.detachIME();
    SharedApplication.drain();
    check(!active && !keyboard._imeHandler, "detach releases the final owner");
    check(events == "AAttachIMEADetachIMEBAttachIMEBDetachIMECAttachIMECDetachIME"
                    "AAttachIMEADetachIMEDAttachIMEDDetachIME", "each owner receives attach then detach");
    hardware = false;
    keyboard.attachIME(listener('B'), true);
    keyboard.attachIME(listener('A'), false);
    SharedApplication.drain();
    check(!active, "two focus transfers in one frame honor the final owner");
    keyboard.detachIME();
    SharedApplication.drain();
}

// Capture setup before the first updateWindowSize can overwrite the frame.
@interface RootLayer : CALayer
@property(nonatomic, assign) CGRect initialMetalFrame;
@end
@implementation RootLayer
- (void)addSublayer:(CALayer*)layer {
    if ([layer isKindOfClass:CAMetalLayer.class]) self.initialMetalFrame = layer.frame;
    [super addSublayer:layer];
}
@end
@interface UIWindow : NSObject
@property(nonatomic, strong) CALayer* layer;
@end
@implementation UIWindow
- (instancetype)rootViewController { return self; }
- (instancetype)view { return self; }
@end
@interface UIScreen : NSObject
@end
@implementation UIScreen
+ (instancetype)mainScreen { return [self new]; }
- (CGFloat)scale { return 3; }
@end
static UIWindow* host;
SDL_PropertiesID SDLCALL SDL_GetWindowProperties(SDL_Window*) { return 1; }
void* SDLCALL SDL_GetPointerProperty(SDL_PropertiesID, const char*, void*) { return (__bridge void*)host; }
const SDL_DisplayMode* SDLCALL SDL_GetWindowFullscreenMode(SDL_Window*) { return nullptr; }
const SDL_DisplayMode* SDLCALL SDL_GetCurrentDisplayMode(SDL_DisplayID) { return nullptr; }
SDL_DisplayID SDLCALL SDL_GetDisplayForWindow(SDL_Window*) { return 1; }
struct Application {
    SDL_Window* _sdlWindow = nullptr;
    struct { void *nwh, *ndt, *context, *backBuffer, *backBufferDS; } _platformData{};
    int _winWidth, _winHeight, _bufferWidth, _bufferHeight, _visualWidth, _visualHeight, _maxFPS;
    void setupSdlWindow();
    void updateWindowSize();
};
@RESIZE@
@SETUP@

static void testGeometry() {
    host = [UIWindow new];
    CALayer* window = [CALayer layer];
    RootLayer* root = [RootLayer layer];
    host.layer = root;
    [window addSublayer:root];
    root.frame = CGRectMake(0, -125, 390, 844);
    CALayer* field = [CALayer layer];
    const CGRect fieldFrame = CGRectMake(3, 4, 5, 6);
    field.frame = fieldFrame;
    [root addSublayer:field];
    Application app;
    app.setupSdlWindow();
    CAMetalLayer* metal = (__bridge CAMetalLayer*)app._platformData.nwh;
    check(metal.superlayer == root && CGRectEqualToRect(root.initialMetalFrame, root.bounds) &&
          CGRectEqualToRect(metal.frame, root.bounds),
          "Metal starts in root-local coordinates even if the keyboard is visible");
    root.frame = CGRectMake(0, -80, 844, 390);
    app.updateWindowSize();
    app.updateWindowSize();
    CGRect visible = [metal convertRect:metal.bounds toLayer:window];
    std::printf("resized root.y=%.0f metal.local.y=%.0f metal.window.y=%.0f\n",
                root.frame.origin.y, metal.frame.origin.y, visible.origin.y);
    check(CGRectEqualToRect(visible, root.frame), "resize applies the keyboard offset exactly once");
    check(CGRectEqualToRect(field.frame, fieldFrame), "UIKit sibling layer keeps its own geometry");
    check(app._winWidth == 844 && app._winHeight == 390 && app._visualWidth == 844 &&
          app._visualHeight == 390 && app._bufferWidth == 2532 && app._bufferHeight == 1170 &&
          metal.contentsScale == 3, "window points and Retina pixels stay distinct");
    root.frame = CGRectMake(0, 0, 844, 390); // Hide only moves the view, with no resize event.
    check(CGRectEqualToRect([metal convertRect:metal.bounds toLayer:window], root.frame),
          "keyboard dismissal leaves no residual offset");
}

int main() {
    @autoreleasepool {
        testFocus();
        testGeometry();
    }
    return failures ? 1 : 0;
}
"""


def main():
    if sys.platform != "darwin":
        print("SKIP iOS IME focus and layer test requires macOS QuartzCore")
        return
    source = Path(os.environ.get("DORA_ENGINE_ROOT", ".")).resolve() / "Source"
    keyboard = (source / "Input/Keyboard.cpp").read_text()
    app = (source / "Basic/Application.mm").read_text()
    program = (PROGRAM.replace("@ATTACH@", method(keyboard, "void Keyboard::attachIME("))
               .replace("@DETACH@", method(keyboard, "void Keyboard::detachIME("))
               .replace("@RESIZE@", method(app, "void Application::updateWindowSize()"))
               .replace("@SETUP@", method(app, "void Application::setupSdlWindow()")))
    with tempfile.TemporaryDirectory(prefix="dora-ios-ime-focus-") as tmp:
        binary = Path(tmp) / "test"
        subprocess.run([
            "xcrun", "--sdk", "macosx", "clang++", "-std=c++20", "-fobjc-arc",
            "-I", str(source / "3rdParty/SDL3/include"), "-framework", "Foundation",
            "-framework", "QuartzCore", "-framework", "CoreGraphics",
            "-x", "objective-c++", "-", "-o", str(binary),
        ], input=program, text=True, check=True)
        raise SystemExit(subprocess.run([binary], timeout=15).returncode)


if __name__ == "__main__":
    main()
