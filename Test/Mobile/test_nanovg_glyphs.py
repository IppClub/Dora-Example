"""Run NanoVGGlyphTest.cpp without a visible window or Android device.

From the engine checkout (or set DORA_ENGINE_ROOT), run
  python3 /path/to/Test/Mobile/test_nanovg_glyphs.py --require-gles
Requires C++17 and either Android SDK emulator ANGLE + NDK headers on macOS,
or EGL + GLES development libraries on Linux. Without --require-gles, missing
dependencies or a missing ES3 pbuffer config are reported as SKIP. Compiler,
shader and pixel comparison failures always fail the test.
"""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--require-gles", action="store_true")
    args = parser.parse_args()

    def unavailable(reason):
        if args.require_gles:
            raise SystemExit(reason)
        print("SKIP", reason)

    engine = Path(os.environ.get("DORA_ENGINE_ROOT", ".")).resolve()
    font = engine / "Assets/Font/sarasa-mono-sc-regular.ttf"
    if not font.is_file():
        raise SystemExit("Set DORA_ENGINE_ROOT to the Dora engine checkout")
    compiler = os.environ.get("CXX", "c++")
    if not shutil.which(compiler):
        return unavailable("C++ compiler unavailable")
    source = Path(__file__).resolve().with_name("NanoVGGlyphTest.cpp")
    cmd = [compiler, "-std=c++17", "-O2", "-I", str(engine / "Source"),
           "-I", str(engine / "Source/3rdParty"), str(source)]
    cwd = None
    if sys.platform == "darwin":
        sdk = Path(os.environ.get("ANDROID_SDK_ROOT") or os.environ.get("ANDROID_HOME")
                   or (Path.home() / "Library/Android/sdk"))
        cwd = sdk / "emulator/lib64/gles_angle"
        if not all((cwd / name).is_file() for name in ("libEGL.dylib", "libGLESv2.dylib")):
            return unavailable("Android SDK emulator ANGLE libraries unavailable")
        ndks = [Path(os.environ["ANDROID_NDK_HOME"])] if "ANDROID_NDK_HOME" in os.environ else sorted(
            (sdk / "ndk").glob("*"), reverse=True)
        include = next((path for ndk in ndks
                        for path in ndk.glob("toolchains/llvm/prebuilt/darwin-*/sysroot/usr/include")
                        if (path / "GLES3/gl3.h").is_file() and (path / "EGL/egl.h").is_file()), None)
        if not include:
            return unavailable("Android NDK headers unavailable")
        # Keep native host C and C++ headers ahead of Android's system headers.
        cmd += ["-idirafter", str(include), "-L", str(cwd)]
    elif sys.platform == "linux":
        if not all(Path(name).is_file() for name in ("/usr/include/EGL/egl.h", "/usr/include/GLES3/gl3.h")):
            return unavailable("EGL/GLES3 headers unavailable")
    else:
        return unavailable("GLES host runner supports macOS and Linux")
    with tempfile.TemporaryDirectory(prefix="dora-nvg-glyphs-") as tmp:
        exe = Path(tmp) / "glyphs"
        subprocess.run(cmd + ["-lGLESv2", "-lEGL", "-o", str(exe)], check=True)
        env = os.environ.copy()
        if sys.platform == "linux":
            env.setdefault("EGL_PLATFORM", "surfaceless")
        # SDK ANGLE uses ./libEGL.dylib and ./libGLESv2.dylib install names.
        result = subprocess.run([str(exe), str(font)], env=env, cwd=cwd, timeout=30)
        if result.returncode == 77:
            return unavailable("No offscreen GLES display or configuration")
        if result.returncode:
            raise SystemExit(result.returncode)
    print("PASS NanoVG R8 glyph coverage in OpenGL ES")


if __name__ == "__main__":
    main()
