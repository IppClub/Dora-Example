"""Exercise the built desktop engine through its real asset loader and event loop.

Use --input for a manual mouse click and a key, or --gamepad for a click
and a press of J on the virtual controller. Only touches temporary assets.
"""
from pathlib import Path
import argparse
import os
import shutil
import subprocess
import tempfile
import uuid
import time

SCRIPT = r"""
local D = Dora
local app, content = D.App, D.Content
local root = content.assetPath
local mode = content:load(root .. "/mode.txt")
local result = root .. "/result.txt"
local lines = {}
local function log(text)
    lines[#lines + 1] = text
    assert(content:save(result, table.concat(lines, "\n")))
end
local function finish(status)
    log(status)
    app.devMode = false
    app:shutdown()
    return true
end
local function size(s)
    return tostring(math.floor(s.width)) .. "x" .. tostring(math.floor(s.height))
end
log(app.platform .. " " .. app.version .. " " .. mode)
local file = root .. "/输入 SDL3.txt"
local data = "Dora" .. string.char(0) .. "三"
if not content:save(file, data) or content:load(file) ~= data or content:read(file, 1, 3) ~= "ora" then
    return finish("FAIL io")
end
log("PASS io")
local n = D.DrawNode()
D.Director.entry:addChild(n)
n:drawDot(D.Vec2(0,0), 96, D.Color(0xff42d6c3))
n.touchEnabled = true
n.keyboardEnabled = true
n.controllerEnabled = true
local tapped, key, pad, held, released, click = false, nil, nil, nil, false, false
n:slot("TapBegan", function() click = true; log("down") end)
n:slot("Tapped", function() tapped = click; log("tap") end)
n:slot("KeyDown", function(name) key = name; log("key down " .. name) end)
n:slot("KeyUp", function(name) released = key == name; log("key up " .. name) end)
n:slot("ButtonDown", function(id,name) pad = id; log("button down " .. id .. " " .. name) end)
n:slot("ButtonPressed", function(id) held = id end)
n:slot("ButtonUp", function(id,name)
    released = pad == id and held == id
    log("button up " .. id .. " " .. name .. " held " .. tostring(held))
end)
local targets = {D.Size(800,500), D.Size(960,540)}
local i, age, frames = 1, 0, 0
D.Director.systemScheduler:schedule(function()
    frames = frames + 1
    age = age + 1
    n.angle = frames % 360
    local target = targets[i]
    if target then
        if age == 5 then app.winSize = target end
        if age > 20 and size(app.winSize) == size(target) and app.bufferSize.width > 0 and app.visualSize.height > 0 then
            log("window " .. size(app.winSize) .. " pixels " .. size(app.bufferSize) .. " visual " .. size(app.visualSize))
            i, age = i+1, 0
        elseif age > 300 then return finish("FAIL resize " .. size(app.winSize)) end
    elseif age == 1 then
        log("ready " .. mode)
    elseif age > 60 and (mode == "auto" or (tapped and released)) then
        return finish("PASS")
    elseif app.runningTime > 120 then return finish("FAIL input timeout") end
    return false
end)
"""

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    options = parser.add_mutually_exclusive_group()
    options.add_argument("--input", action="store_true")
    options.add_argument("--gamepad", action="store_true")
    args = parser.parse_args()
    mode = "gamepad" if args.gamepad else "input" if args.input else "auto"
    exe = args.engine.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="dora-sdl-") as temp:
        root = Path(temp)
        (root / "Script").mkdir()
        (root / "Script/init.lua").write_text(SCRIPT, encoding="utf-8")
        (root / "mode.txt").write_text(mode, encoding="ascii")
        if os.name == "nt":
            for dll in exe.parent.glob("*.dll"):
                shutil.copy2(dll, root)
            exe = Path(shutil.copy2(exe, root))
            (root / "dora-game-id").write_text(uuid.uuid4().hex, encoding="ascii")
        env = dict(os.environ, DORA_VIRTUAL_CONTROLLER="1" if args.gamepad else "0")
        result = root / "result.txt"
        print(root, flush=True)
        with (root / "log.txt").open("w") as stream:
            try:
                proc = subprocess.run([str(exe), "--asset", str(root)], cwd=root, env=env,
                                      stdout=stream, stderr=subprocess.STDOUT, timeout=150 if mode != "auto" else 35)
            finally:
                report = result.read_text(encoding="utf-8") if result.exists() else ""
                print(report, flush=True)
                if not report.endswith("\nPASS"):
                    print((root / "log.txt").read_text(encoding="utf-8", errors="replace")[-2500:])
        if os.name == "nt":
            # Windows may retain the image mapping briefly after process exit.
            for attempt in range(20):
                try:
                    exe.unlink()
                    break
                except PermissionError:
                    time.sleep(0.1)
        assert proc.returncode == 0 and report.endswith("\nPASS"), (proc.returncode, report)

if __name__ == "__main__":
    main()
