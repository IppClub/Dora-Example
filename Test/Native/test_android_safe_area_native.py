"""Run the Android inset JNI methods and Dora's size dispatch on a host JVM.

Run from the engine checkout or set DORA_ENGINE_ROOT. Requires a JDK and a
C++17 compiler. Window dimensions, event sinks and rendering are test doubles.
"""
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


JAVA = r"""
@PACKAGE@
import java.util.concurrent.Phaser;

public class MainActivity {
    @DENSITY_DECL@
    @INSETS_DECL@
    static native void check();
    static native void readBatch();
    static native void finish();

    public static void main(String[] args) throws InterruptedException {
        System.load(args[0]);
        nativeSetScreenDensity(2.5f);
        nativeSetSafeAreaInsets(11, 23, 37, 19);
        check();

        // Keep both sides active in successive batches, even on a busy host.
        Phaser clock = new Phaser(2);
        Thread ui = new Thread(() -> {
            for (int batch = 0; batch < 64; ++batch) {
                clock.arriveAndAwaitAdvance();
                for (int i = 0; i < 1024; ++i) {
                    nativeSetSafeAreaInsets(2, 4, 6, 8);
                    nativeSetSafeAreaInsets(40, 30, 20, 10);
                }
            }
        });
        ui.start();
        for (int batch = 0; batch < 64; ++batch) {
            clock.arriveAndAwaitAdvance();
            readBatch();
        }
        ui.join();
        finish();
    }
}
"""

CPP = r"""
#include "org_ippclub_dorassr_MainActivity.h"
#include <SDL3/SDL_events.h>
#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <mutex>
#include <string>
#include <thread>

#define BX_PLATFORM_ANDROID 1
#define s_cast static_cast
using namespace std::string_literals;
constexpr const char* operator""_slice(const char* s, size_t) { return s; }
@GLOBALS_AND_SETTER@
@DENSITY_SETTER@
} // extern "C"

struct Rect {
    float x, y, width, height;
    bool matches(Rect r) const {
        return std::abs(x-r.x) < 0.001f && std::abs(y-r.y) < 0.001f &&
               std::abs(width-r.width) < 0.001f && std::abs(height-r.height) < 0.001f;
    }
};
struct Application {
    int _visualWidth = 900, _visualHeight = 400;
    bool _logicRunning = true;
    void quitHandler() {}
    void eventHandler(const SDL_Event&) {}
    Rect getSafeArea();
} application;
@GETTER@

static std::thread::id logic;
static int sizes, resets;
static Rect notified;
static std::string lifecycle;
static void require(bool ok, const char* message) {
    if (!ok) {
        std::fprintf(stderr, "FAIL %s\n", message);
        std::exit(1);
    }
}
struct Event {
    static void send(const std::string& name, const std::string& value) {
        require(std::this_thread::get_id() == logic, "event outside logic thread");
        if (name == "AppEvent") lifecycle = value;
        else {
            require(name == "AppChange" && value == "Size", "unexpected event");
            ++sizes;
            notified = application.getSafeArea();
        }
    }
};
struct { void reset() { ++resets; } } SharedView;
struct { void clearStates() {} } SharedKeyboard;
struct {
    bool _paused = false;
    void handleSDLEvent(const SDL_Event& event) {
        switch (event.type) {
@DIRECTOR_CASES@
            default: break;
        }
    }
} SharedDirector;

// Process one SDL event, if present, then the production end-of-poll check.
static void frame(Uint32 type = 0) {
    Application* app = &application;
    if (type) {
        SDL_Event sdlEvent{};
        sdlEvent.type = type;
@SDL_DISPATCH@
    }
@FLUSH@
}
static void expect(const char* name, Rect area, int changes, int viewResets = 0, Uint32 type = 0) {
    frame(type);
    frame();
    auto r = application.getSafeArea();
    bool ok = r.matches(area) && sizes == changes && resets == viewResets &&
              (!changes || notified.matches(area));
    std::printf("%s %s rect=(%g,%g,%g,%g) Size=%d resets=%d\n",
                ok ? "PASS" : "FAIL", name, r.x, r.y, r.width, r.height, sizes, resets);
    require(ok, name);
    sizes = resets = 0;
}

static constexpr Rect A{2,8,892,388}, B{40,10,840,360};
JNIEXPORT void JNICALL Java_org_ippclub_dorassr_MainActivity_check(JNIEnv* env, jclass cls) {
    logic = std::this_thread::get_id();
    auto set = [&](int l, int t, int r, int b) {
        Java_org_ippclub_dorassr_MainActivity_nativeSetSafeAreaInsets(env, cls, l,t,r,b);
    };
    auto density = [&](float d) {
        Java_org_ippclub_dorassr_MainActivity_nativeSetScreenDensity(env, cls, d);
    };
    Rect start{4.4f,7.6f,880.8f,383.2f};
    expect("startup via JVM, fractional dp", start, 1);
    set(11,23,37,19);
    expect("identical insets", start, 0);
    density(2);
    set(100,0,0,30);
    expect("left cutout", {50,15,850,385}, 1);
    set(0,0,100,30);
    expect("same-size right cutout", {0,15,850,385}, 1);
    set(15,20,25,30);
    set(20,28,48,80);
    expect("latest of multiple updates", {10,40,866,346}, 1);
    density(0.75f);
    set(15,30,45,9);
    expect("low density", {20,12,820,348}, 1);
    density(0);
    set(1,2,3,4);
    expect("density fallback", {1,4,896,394}, 1);
    density(1);
    set(-40,-60,-30,-80);
    expect("negative edges", {0,0,900,400}, 1);
    set(800,350,200,80);
    expect("nonnegative area", {800,80,0,0}, 1);

    set(2,4,6,8);
    expect("resize coalesces", A, 1, 1, SDL_EVENT_WINDOW_RESIZED);
    set(40,30,20,10);
    expect("pixel resize coalesces", B, 1, 1, SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED);
    frame(SDL_EVENT_WILL_ENTER_BACKGROUND);
    frame(SDL_EVENT_DID_ENTER_BACKGROUND);
    require(SharedDirector._paused && lifecycle == "DidEnterBackground", "pause");
    set(2,4,6,8);
    expect("paused logic without rendering", A, 1);
    frame(SDL_EVENT_WILL_ENTER_FOREGROUND);
    set(40,30,20,10);
    expect("foreground coalesces", B, 1, 1, SDL_EVENT_DID_ENTER_FOREGROUND);
    require(!SharedDirector._paused && lifecycle == "DidEnterForeground", "resume");
    set(2,4,6,8);
    expect("late inset after resume", A, 1);
}
JNIEXPORT void JNICALL Java_org_ippclub_dorassr_MainActivity_readBatch(JNIEnv*, jclass) {
    for (int i = 0; i < 2048; ++i) {
        frame();
        auto r = application.getSafeArea();
        require(r.matches(A) || r.matches(B), "torn read");
        require(notified.matches(A) || notified.matches(B), "torn callback");
    }
}
JNIEXPORT void JNICALL Java_org_ippclub_dorassr_MainActivity_finish(JNIEnv* env, jclass cls) {
    frame();
    require(sizes > 0 && notified.matches(B) && application.getSafeArea().matches(B), "final snapshot");
    std::printf("PASS 131072 JNI writes and 131072 reads, %d coalesced notifications\n", sizes);
    sizes = 0;
    Java_org_ippclub_dorassr_MainActivity_nativeSetSafeAreaInsets(env, cls, 0,0,0,0);
    expect("quit suppresses pending notification", {0,0,900,400}, 0, 0, SDL_EVENT_QUIT);
}
"""


def main():
    root = Path(os.environ.get("DORA_ENGINE_ROOT", ".")).resolve()
    activity = (root / "Projects/Android/Dora/app/src/main/java/org/ippclub/dorassr/MainActivity.java").read_text()
    app = (root / "Source/Basic/Application.cpp").read_text()
    director = (root / "Source/Basic/Director.cpp").read_text()
    java = JAVA.replace("@PACKAGE@", re.search(r"^package .*?;", activity, re.M).group())
    for key, name in [("INSETS", "nativeSetSafeAreaInsets"), ("DENSITY", "nativeSetScreenDensity")]:
        decl = re.search(r"private static native void " + name + r"\([^;]*\);", activity)
        java = java.replace("@" + key + "_DECL@", decl.group())

    def function(signature, offset=0):
        start = app.index(signature, offset)
        return app[start:app.index("\n}", start) + 2]

    jni = "JNIEXPORT void JNICALL Java_org_ippclub_dorassr_MainActivity_"
    fields = app.index("static float g_androidScreenDensity;")
    setter = jni + "nativeSetSafeAreaInsets("
    cpp = CPP.replace("@GLOBALS_AND_SETTER@", app[fields:app.index(setter)] + function(setter))
    cpp = cpp.replace("@DENSITY_SETTER@", function(jni + "nativeSetScreenDensity("))
    android = app.index("#if BX_PLATFORM_ANDROID\nRect Application::getSafeArea()")
    cpp = cpp.replace("@GETTER@", function("Rect Application::getSafeArea()", android))
    logic = app.index("int Application::mainLogic(Application* app)")
    dispatch = app.index("switch (sdlEvent.type)", logic)
    end = app.index("app->eventHandler(sdlEvent);", dispatch) + len("app->eventHandler(sdlEvent);")
    flush = app.index("#if BX_PLATFORM_ANDROID", end)
    cpp = cpp.replace("@SDL_DISPATCH@", app[dispatch:end])
    cpp = cpp.replace("@FLUSH@", app[flush:app.index("std::string projectId;", flush)])
    cases = director.index("case SDL_EVENT_WILL_ENTER_BACKGROUND:", director.index("void Director::handleSDLEvent("))
    cpp = cpp.replace("@DIRECTOR_CASES@", director[cases:director.index("case SDL_EVENT_MOUSE_BUTTON_DOWN:", cases)])

    if "JAVA_HOME" in os.environ:
        jdk = Path(os.environ["JAVA_HOME"])
    elif sys.platform == "darwin":
        jdk = Path(subprocess.check_output(["/usr/libexec/java_home"], text=True).strip())
    else:
        compiler = shutil.which("javac")
        if not compiler:
            raise SystemExit("Set JAVA_HOME to a JDK or add javac to PATH")
        jdk = Path(compiler).resolve().parents[1]
    headers = jdk / "include"
    platform = {"win32": "win32", "darwin": "darwin"}.get(sys.platform, "linux")
    with tempfile.TemporaryDirectory(prefix="dora-android-native-") as tmp:
        folder = Path(tmp)
        (folder / "MainActivity.java").write_text(java)
        (folder / "safe.cpp").write_text(cpp)
        library = folder / ("safe" + {"darwin": ".dylib", "win32": ".dll"}.get(sys.platform, ".so"))
        subprocess.run([str(jdk / "bin/javac"), "-h", ".", "-d", ".", "MainActivity.java"], cwd=tmp, check=True)
        subprocess.run([os.environ.get("CXX", "c++"), "-std=c++17", "-O2", "-pthread", "-fPIC",
                        "-dynamiclib" if sys.platform == "darwin" else "-shared",
                        "-I", str(headers), "-I", str(headers / platform),
                        "-I", str(root / "Source/3rdParty/SDL3/include"),
                        "safe.cpp", "-o", str(library)], cwd=tmp, check=True)
        subprocess.run([str(jdk / "bin/java"), "-Xcheck:jni", "-cp", ".", "org.ippclub.dorassr.MainActivity",
                        str(library)], cwd=tmp, check=True, timeout=20)


if __name__ == "__main__":
    main()
