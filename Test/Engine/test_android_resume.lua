import("lib.detect.find_tool")
import("xmake_test", {rootdir = path.join(os.scriptdir(), "../support")})

-- Device acceptance only. A fresh process or a frozen task snapshot must fail.
function main(count, package_id)
    local cycles = tonumber(count or "5")
    assert(cycles and cycles >= 1 and cycles % 1 == 0, "Expected a positive cycle count")
    local app = package_id or "org.ippclub.dorassr.sdl3qa"
    assert(app:match("^[%w_]+%.[%w_%.]+$"), "Invalid application ID")
    local adb = assert(find_tool("adb"), "Android platform-tools required").program
    local function shell(...)
        return os.iorunv(adb, {"shell", ...}):trim()
    end
    local function layer()
        for name in shell("dumpsys", "SurfaceFlinger", "--list"):gmatch("SurfaceView%[[%w%._%$/]+%]%(BLAST%)#%d+") do
            if name:find("SurfaceView[" .. app .. "/", 1, true) == 1 then return name end
        end
    end
    local function last_present(name)
        local last = 0
        -- Column two is actual display time. INT64_MAX means still pending.
        local rows = shell("dumpsys", "SurfaceFlinger", "--latency", "'" .. name .. "'")
        for stamp in rows:gmatch("\n%d+%s+(%d+)%s+%d+") do
            if stamp ~= "9223372036854775807" then last = math.max(last, tonumber(stamp)) end
        end
        return last
    end
    local function check_rendering(name)
        local first = last_present(name)
        assert(xmake_test.wait_until(function()
            local next_stamp = last_present(name)
            if first == 0 then first = next_stamp end
            return next_stamp > first
        end, 4000), "No new presentation timestamps on " .. name)
    end
    local pid = shell("pidof", app)
    assert(pid:match("^%d+$"), "Open the QA app first")
    local current = assert(layer(), "No foreground Dora BLAST layer")
    check_rendering(current)
    for i = 1, cycles do
        shell("input", "keyevent", "KEYCODE_HOME")
        assert(xmake_test.wait_until(function() return not layer() end, 5000), "Surface still present after Home")
        os.sleep(500)
        local result = shell("am", "start", "-W", "-a", "android.intent.action.MAIN",
            "-c", "android.intent.category.LAUNCHER", "-n", app .. "/org.ippclub.dorassr.MainActivity")
        assert(result:find("Status: ok", 1, true), result)
        assert(shell("pidof", app) == pid, "Process restarted during resume")
        local previous = current
        assert(xmake_test.wait_until(function()
            current = layer()
            return current and current ~= previous
        end, 5000), "No replacement SurfaceView")
        check_rendering(current)
        assert(shell("pidof", app) == pid, "Process exited after resume")
        print("PASS %d/%d pid=%s layer=%s -> %s presenting", i, cycles, pid,
            previous:match("#%d+$"), current:match("#%d+$"))
    end
end
