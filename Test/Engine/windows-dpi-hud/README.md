# Windows native DPI regression

Start the patched Dora engine with its normal loopback CLI service and stop any running project. At each Windows display scale (100% and 150%), run:

```sh
xmake test-suite --case=test_windows_dpi --repo=/path/to/Dora-Example -- /path/to/Dora.exe
```

The test compares the preview JSON to the PNG IHDR and checks the full path and line in a long-path Lua startup error. Use a window wider than 1280 buffer pixels to exercise downscaling.

Then run this directory with `Dora.exe cli run -p /path/to/windows-dpi-hud --entry init.lua`. If the embedded IDE is open, choose Return to Engine. The blue panel should sit at the top-left with its text centered. Click the center and confirm the label becomes “HUD hit passed” and Dora logs a local point in the rectangle. Record the logged window and buffer sizes with the Windows scale setting.
