"""Run MainActivity's actual inset and Surface layout callbacks on a host JDK.

Run from an engine checkout or set DORA_ENGINE_ROOT. The fixture models Android
window geometry in pixels and records the four arguments handed off to JNI.
"""
import os
from pathlib import Path
import subprocess
import tempfile


PROGRAM = r"""
import java.util.Arrays;

public class SafeArea {
    static class Build {
        static class VERSION { static int SDK_INT; }
        static class VERSION_CODES { static final int P = 28, Q = 29, R = 30; }
    }
    static class Insets {
        final int left, top, right, bottom;
        Insets(int l, int t, int r, int b) { left = l; top = t; right = r; bottom = b; }
        Insets union(Insets other) {
            return new Insets(Math.max(left, other.left), Math.max(top, other.top),
                              Math.max(right, other.right), Math.max(bottom, other.bottom));
        }
    }
    static final Insets NONE = new Insets(0, 0, 0, 0);
    static class DisplayCutout {
        final Insets safe;
        DisplayCutout(Insets safe) { this.safe = safe; }
        int getSafeInsetLeft() { return safe.left; }
        int getSafeInsetTop() { return safe.top; }
        int getSafeInsetRight() { return safe.right; }
        int getSafeInsetBottom() { return safe.bottom; }
    }
    static class WindowInsets {
        static class Type {
            static int systemBars() { return 1; }
            static int displayCutout() { return 2; }
            static int mandatorySystemGestures() { return 4; }
            static int ime() { return 8; }
        }
        Insets bars = NONE, cutout = NONE, gestures = NONE, ime = NONE;
        int stableBottom;
        Insets getInsets(int mask) {
            if (Build.VERSION.SDK_INT < 30) throw new AssertionError("getInsets requires API 30");
            Insets result = NONE;
            if ((mask & Type.systemBars()) != 0) result = result.union(bars);
            if ((mask & Type.displayCutout()) != 0) result = result.union(cutout);
            if ((mask & Type.mandatorySystemGestures()) != 0) result = result.union(gestures);
            if ((mask & Type.ime()) != 0) result = result.union(ime);
            return result;
        }
        DisplayCutout getDisplayCutout() { return cutout == NONE ? null : new DisplayCutout(cutout); }
        int getSystemWindowInsetLeft() { return bars.left; }
        int getSystemWindowInsetTop() { return bars.top; }
        int getSystemWindowInsetRight() { return bars.right; }
        int getSystemWindowInsetBottom() { return Math.max(bars.bottom, ime.bottom); }
        int getStableInsetBottom() { return stableBottom; }
        Insets getMandatorySystemGestureInsets() {
            if (Build.VERSION.SDK_INT < 29) throw new AssertionError("gestures require API 29");
            return gestures;
        }
    }
    interface Apply { WindowInsets apply(View view, WindowInsets insets); }
    interface Layout { void changed(View v, int l, int t, int r, int b, int ol, int ot, int or, int ob); }
    static class View {
        Apply apply;
        Layout layout;
        WindowInsets root;
        int x, y, w, h;
        int getWidth() { return w; }
        int getHeight() { return h; }
        void getLocationInWindow(int[] point) { point[0] = x; point[1] = y; }
        WindowInsets getRootWindowInsets() { return root; }
        void setOnApplyWindowInsetsListener(Apply callback) { apply = callback; }
        void addOnLayoutChangeListener(Layout callback) { layout = callback; }
        void requestApplyInsets() {}
        void bounds(int x, int y, int w, int h) {
            int ox = this.x, oy = this.y, ow = this.w, oh = this.h;
            this.x = x; this.y = y; this.w = w; this.h = h;
            if (layout != null) layout.changed(this, x, y, x+w, y+h, ox, oy, ox+ow, oy+oh);
        }
    }

    final View decor = new View();
    View mSurface = new View();
    static int[] actual;
    static int failures;
    static void nativeSetSafeAreaInsets(int l, int t, int r, int b) { actual = new int[]{l,t,r,b}; }
    private void install(View decorView) {
@LISTENERS@
    }
@UPDATE@

    void expect(String name, int... expected) {
        boolean ok = expected.length == 0 ? actual == null : Arrays.equals(expected, actual);
        System.out.printf("%s API %d %s %s%n", ok ? "PASS" : "FAIL", Build.VERSION.SDK_INT,
                          name, Arrays.toString(actual));
        if (!ok) {
            System.out.println("  expected " + Arrays.toString(expected));
            failures++;
        }
        actual = null;
    }
    void apply(String name, WindowInsets insets, int... expected) {
        decor.root = insets;
        if (decor.apply.apply(decor, insets) != insets) throw new AssertionError("consumed insets");
        expect(name, expected);
    }
    void run() {
        Build.VERSION.SDK_INT = 30;
        install(decor);
        WindowInsets in = new WindowInsets();
        in.gestures = new Insets(9, 84, 11, 30);
        in.cutout = new Insets(0, 96, 0, 0);
        decor.bounds(0, 0, 1080, 2400);
        apply("unmeasured Surface", in);
        mSurface.bounds(0, 0, 1080, 2400);
        expect("portrait cutout after first layout", 0,96,0,30);

        decor.bounds(0, 0, 2400, 1080);
        in.cutout = new Insets(100, 0, 0, 0);
        apply("rotating before Surface resize", in, 100,0,0,30);
        mSurface.bounds(40, 0, 2360, 1060);
        expect("landscape left after Surface resize", 60,0,0,10);
        mSurface.bounds(0, 0, 2400, 1080);
        expect("edge to edge left", 100,0,0,30);
        in.cutout = new Insets(0, 0, 100, 0);
        apply("reverse landscape without resize", in, 0,0,100,30);

        Build.VERSION.SDK_INT = 36;
        in.cutout = NONE;
        apply("hidden bars with pull-down and Home gestures", in, 0,0,0,30);
        in.ime = new Insets(0, 0, 0, 620);
        apply("IME excluded", in, 0,0,0,30);
        in.bars = new Insets(0, 64, 72, 48);
        apply("visible status and navigation bars", in, 0,64,72,48);
        in.cutout = new Insets(20, 75, 0, 12);
        apply("real top cutout and overlapping bars", in, 20,75,72,48);
        mSurface.bounds(10, 35, 2350, 1025);
        expect("partial margins on four edges", 10,40,32,28);
        mSurface.bounds(35, 75, 2280, 950);
        expect("already inset Surface", 0,0,0,0);
        mSurface.bounds(-10, -8, 2420, 1100);
        expect("oversized Surface during layout", 20,75,72,48);
        decor.root = null;
        mSurface.bounds(0, 0, 2400, 1080);
        expect("layout before root insets");

        Build.VERSION.SDK_INT = 28;
        in = new WindowInsets();
        in.bars = new Insets(0, 44, 80, 0);
        in.cutout = new Insets(91, 70, 0, 0);
        apply("legacy cutout and visible bars", in, 91,70,80,0);
        in.ime = new Insets(0, 0, 0, 585);
        apply("legacy IME with side navigation bar", in, 91,70,80,0);
        Build.VERSION.SDK_INT = 29;
        in.cutout = NONE;
        in.bars = new Insets(0, 32, 0, 55);
        in.stableBottom = 55;
        apply("legacy IME capped at stable navigation bar", in, 0,32,0,55);
        in.ime = in.bars = NONE;
        apply("hidden legacy bars do not reserve stable height", in, 0,0,0,0);
        in.gestures = new Insets(8, 96, 8, 30);
        apply("legacy Home gesture only", in, 0,0,0,30);
        mSurface = null;
        apply("detached Surface", in);
        if (failures != 0) throw new AssertionError(failures + " failed safe-area cases");
    }
    public static void main(String[] args) { new SafeArea().run(); }
}
"""


def main():
    root = Path(os.environ.get("DORA_ENGINE_ROOT", ".")).resolve()
    activity = root / "Projects/Android/Dora/app/src/main/java/org/ippclub/dorassr/MainActivity.java"
    source = activity.read_text()
    setup = source.index("decorView.setOnApplyWindowInsetsListener(")
    request = "decorView.requestApplyInsets();"
    end = source.index(request, setup) + len(request)
    start = source.index("private void updateSafeArea(", end)
    update = source[start:source.index("\n\t}", start) + 3]
    program = PROGRAM.replace("@LISTENERS@", source[setup:end]).replace("@UPDATE@", update)
    with tempfile.TemporaryDirectory(prefix="dora-android-insets-") as tmp:
        path = Path(tmp) / "SafeArea.java"
        path.write_text(program)
        subprocess.run([os.environ.get("JAVAC", "javac"), str(path)], check=True, cwd=tmp)
        subprocess.run([os.environ.get("JAVA", "java"), "-cp", tmp, "SafeArea"], check=True, timeout=10)


if __name__ == "__main__":
    main()
