"""Replay iOS text input with Foundation strings and the vendored SDL callbacks.

Run from the engine checkout or set DORA_ENGINE_ROOT. Requires a macOS SDK,
but no simulator, installed SDL library, Lua runtime or physical keyboard.
"""
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def method(source, signature):
    start = source.index(signature)
    return source[start:source.index("\n}", start) + 2]


def main():
    if sys.platform != "darwin":
        print("SKIP iOS IME Unicode host test requires macOS Foundation")
        return
    root = Path(os.environ.get("DORA_ENGINE_ROOT", ".")).resolve()
    sdl = root / "Source/3rdParty/SDL3"
    controller = (sdl / "src/video/uikit/SDL_uikitviewcontroller.m").read_text()
    callbacks = [
        "- (bool)startTextInput", "- (bool)stopTextInput",
        "- (void)textFieldTextDidChange:", "- (void)resetTextState",
    ]
    boundary = "static NSUInteger UIKit_TextBoundary("
    if boundary in controller:  # Also run against the pre-patch SDL checkout.
        callbacks.insert(0, boundary)
    # The first switch is the native render loop. The second is for the Web.
    app = (root / "Source/Basic/Application.cpp").read_text()
    start = app.index("case SDL_EVENT_TEXT_EDITING:")
    end = app.index("break;", start) + len("break;")
    with tempfile.TemporaryDirectory(prefix="dora-ios-ime-unicode-") as tmp:
        folder = Path(tmp)
        (folder / "UIKitTextInput.inc").write_text(
            "\n".join(method(controller, name) for name in callbacks))
        (folder / "DoraTextEditing.inc").write_text(app[start:end])
        binary = folder / "test"
        subprocess.run([
            "xcrun", "--sdk", "macosx", "clang++", "-std=c++20", "-fobjc-arc",
            "-framework", "Foundation", "-I", str(sdl / "include"), "-I", tmp,
            str(Path(__file__).with_name("IOSIMEUnicode.mm")), "-o", str(binary),
        ], check=True)
        raise SystemExit(subprocess.run([binary], timeout=15).returncode)


if __name__ == "__main__":
    main()
