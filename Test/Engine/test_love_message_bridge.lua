import("core.base.process")
import("xmake_test", {rootdir = path.join(os.scriptdir(), "../support")})

local game = [=[
local updates = 0

local function send(topic, payload)
    assert(love.event.push("dora:send", topic, payload))
end

function love.load()
    assert(not pcall(love.event.push, "dora:send", "missing-payload"))
    assert(not pcall(love.event.push, "dora:send", "invalid-payload", 42))
    assert(not pcall(love.event.push, "dora:send", "extra-argument", "", "extra"))
    send("ready", "")
    for name in love.event.poll() do
        assert(name ~= "dora:send", "a host-bound message entered the LÖVE queue")
    end
    love.event.clear()
end

function love.doramessage(topic, payload)
    if topic == "boot" then
        assert(updates == 0, "initial Dora message arrived after love.update")
    end
    send(topic, payload)
    if topic == "restart" or topic == "destroy" then
        send("stale-outbound", "old runtime")
    end
end

function love.host_local(payload)
    send("local-event", payload)
end

function love.update()
    updates = updates + 1
    if updates == 1 then
        love.event.push("host_local", "still local")
    end
end
]=]

local host = [=[
local App, Content, Director = Dora.App, Dora.Content, Dora.Director
App.devMode = false

local resultPath = Content.assetPath .. "/result.txt"
local function finish(result)
    assert(Content:save(resultPath, result), "could not save test result")
    App:shutdown()
    return true
end

local binary = "before\0之后\255"
local expectedFirst = {
    {"ready", ""}, {"boot", "first"}, {"echo", binary}, {"echo", "next"},
    {"local-event", "still local"}, {"restart", "from host"},
    {"ready", ""}, {"boot", "after restart"}, {"local-event", "still local"},
}
local expectedSecond = {
    {"ready", ""}, {"boot", "second"}, {"echo", "other instance"},
    {"local-event", "still local"}, {"echo", "after peer restart"}, {"destroy", "from host"},
}
local first, second, firstCount, secondCount = nil, nil, 0, 0
local failure

local function checkMessage(expected, index, topic, payload, instance)
    local message = expected[index]
    assert(message and message[1] == topic and message[2] == payload,
        string.format("%s message %d was %q / %q", instance, index, topic, payload))
end

local ok, setupError = xpcall(function()
    first = assert(Dora.LoveNode("Fixture/main.lua"), "could not start first LÖVE instance")
    second = assert(Dora.LoveNode("Fixture/main.lua"), "could not start second LÖVE instance")
    Director.entry:addChild(first)
    Director.entry:addChild(second)

    first:slot("LoveMessage", function(topic, payload)
        firstCount = firstCount + 1
        local received, err = xpcall(function()
            checkMessage(expectedFirst, firstCount, topic, payload, "first")
            if topic == "restart" then
                first:emit("DoraMessage", "stale-inbound", "old runtime")
                assert(first:restart(), first.lastError)
                first:emit("DoraMessage", "boot", "after restart")
                second:emit("DoraMessage", "echo", "after peer restart")
            end
        end, debug.traceback)
        if not received then failure = failure or err end
    end)
    second:slot("LoveMessage", function(topic, payload)
        secondCount = secondCount + 1
        local received, err = pcall(checkMessage, expectedSecond, secondCount, topic, payload, "second")
        if not received then failure = failure or err end
        if received and topic == "destroy" then second:removeFromParent(true) end
    end)

    first:emit("DoraMessage", "missing-payload")
    first:emit("DoraMessage", "invalid-payload", 42)
    first:emit("DoraMessage", 42, "invalid-topic")
    first:emit("DoraMessage", "extra-argument", "", "extra")
    first:emit("DoraMessage", "boot", "first")
    first:emit("DoraMessage", "echo", binary)
    first:emit("DoraMessage", "echo", "next")
    second:emit("DoraMessage", "boot", "second")
    second:emit("DoraMessage", "echo", "other instance")
    assert(firstCount == 0 and secondCount == 0, "the bridge delivered synchronously")
end, debug.traceback)

local frames, completeFrames = 0, 0
local restartRequested, cleanupRequested = false, false
Director.systemScheduler:schedule(function()
    if not ok then return finish(setupError) end
    if failure then return finish(failure) end
    if first.lastError ~= "" then return finish(first.lastError) end
    if second.lastError ~= "" then return finish(second.lastError) end
    frames = frames + 1
    if frames > 300 then
        return finish(string.format("timed out after %d and %d messages", firstCount, secondCount))
    end
    if not restartRequested and firstCount == 5 and secondCount == 4 then
        restartRequested = true
        first:emit("DoraMessage", "restart", "from host")
    end
    if not cleanupRequested and firstCount == #expectedFirst and secondCount == #expectedSecond - 1 then
        cleanupRequested = true
        second:emit("DoraMessage", "destroy", "from host")
    end
    if firstCount == #expectedFirst and secondCount == #expectedSecond then
        if second.parent then return finish("host listener did not detach the second node") end
        completeFrames = completeFrames + 1
        if completeFrames == 3 then return finish("PASS") end
    end
    return false
end)
]=]

function main(executable)
    executable = path.absolute(assert(executable, "Usage: test_love_message_bridge -- /absolute/path/Dora"))
    local engine = assert(os.getenv("DORA_ENGINE_ROOT"), "Set DORA_ENGINE_ROOT")
    xmake_test.temporary(function(directory)
        local assets = path.join(directory, "assets")
        local profile = path.join(directory, "profile")
        os.mkdir(path.join(assets, "Script/Lib"))
        os.mkdir(path.join(assets, "Fixture"))
        os.mkdir(profile)
        os.cp(path.join(engine, "Assets/Script/Lib/lualib_bundle.lua"), path.join(assets, "Script/Lib/"))
        io.writefile(path.join(assets, "Script/init.lua"), host)
        io.writefile(path.join(assets, "Fixture/main.lua"), game)

        local log = path.join(directory, "engine.log")
        local child = process.openv(executable, {"--asset", assets}, {
            outpath = log, errpath = log,
            envs = {CFFIXED_USER_HOME = profile, XDG_DATA_HOME = profile}
        })
        xmake_test.finish(child, 45000)
        local result_path = path.join(assets, "result.txt")
        assert(os.isfile(result_path), io.readfile(log))
        local result = io.readfile(result_path)
        assert(result == "PASS", "%s\n%s", result, io.readfile(log))
        print("PASS: LÖVE message bridge startup, FIFO, binary strings, argument validation, instance isolation, ordinary events, restart and cleanup")
    end)
end
