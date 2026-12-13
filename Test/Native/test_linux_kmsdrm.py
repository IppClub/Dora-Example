"""Exercise Dora's Linux window setup using the name registered by SDL3.

Run in the engine checkout with --sdl-library pointing to a native SDL3
archive. No DRM device is needed. The test observes requested GL attributes,
not the framebuffer returned by a physical display.
"""
import argparse
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sdl-library", required=True, type=Path)
    args = parser.parse_args()
    root = Path(os.environ.get("DORA_ENGINE_ROOT", ".")).resolve()
    sdl = root / "Source/3rdParty/SDL3"
    video = (sdl / "src/video/kmsdrm/SDL_kmsdrmvideo.c").read_text()
    driver = re.search(r'VideoBootStrap KMSDRM_bootstrap\s*=\s*\{\s*"([a-zA-Z0-9_-]+)"', video)
    assert driver, "SDL3 KMSDRM driver not found"
    application = (root / "Source/Basic/Application.cpp").read_text()
    start = application.index("const char* videoDriver = SDL_GetCurrentVideoDriver();")
    end = application.index("#endif // BX_PLATFORM_LINUX", start)
    assert end < application.index("_sdlWindow = SDL_CreateWindow(", start)
    source = r"""
#include <SDL3/SDL.h>
#include <cassert>
#include <cstring>
#include <map>

void check(const char* driver, bool expected) {
    SDL_WindowFlags windowFlags = SDL_WINDOW_HIDDEN | SDL_WINDOW_RESIZABLE;
    bool _fullScreen = false;
    std::map<SDL_GLAttr,int> attributes;
    auto SDL_GetCurrentVideoDriver = [&]() { return driver; };
    auto SDL_GL_SetAttribute = [&](SDL_GLAttr key, int value) {
        attributes[key] = value;
        return true;
    };
    @SETUP@
    const SDL_WindowFlags required = SDL_WINDOW_OPENGL | SDL_WINDOW_FULLSCREEN | SDL_WINDOW_BORDERLESS;
    assert(_fullScreen == expected);
    assert((windowFlags & required) == (expected ? required : 0));
    if (expected) {
        assert(attributes.at(SDL_GL_CONTEXT_PROFILE_MASK) == SDL_GL_CONTEXT_PROFILE_ES);
        assert(attributes.at(SDL_GL_CONTEXT_MAJOR_VERSION) == 2);
        assert(attributes.at(SDL_GL_STENCIL_SIZE) >= 8);
        assert(attributes.at(SDL_GL_DEPTH_SIZE) >= 24);
        assert(attributes.at(SDL_GL_DOUBLEBUFFER) == 1);
    } else {
        assert(attributes.empty());
    }
}

int main() {
    check("@DRIVER@", true);
    check("KMSDRM", true);
    check("wayland", false);
    check("x11", false);
    check("kmsdrm-other", false);
    check(nullptr, false);
}
""".replace("@SETUP@", application[start:end]).replace("@DRIVER@", driver.group(1))
    with tempfile.TemporaryDirectory(prefix="dora-kmsdrm-") as tmp:
        path = Path(tmp) / "window.cpp"
        path.write_text(source)
        exe = path.with_suffix("")
        cmd = [os.environ.get("CXX", "c++"), "-std=c++17", "-I", str(sdl / "include"),
               str(path), str(args.sdl_library.resolve(strict=True)), "-o", str(exe)]
        if sys.platform == "darwin":
            config = (sdl / "xmake.lua").read_text().split("add_frameworks(", 1)[1].split(")", 1)[0]
            for framework in re.findall(r'"(\w+)"', config):
                cmd += ["-framework", framework]
        else:
            cmd += ["-ldl", "-lm", "-pthread", "-lrt"]
        subprocess.run(cmd, check=True)
        subprocess.run([exe], check=True, cwd=tmp)
    print(f"PASS SDL driver {driver.group(1)}, legacy name, non-KMS drivers and GL setup")

if __name__ == "__main__":
    main()
