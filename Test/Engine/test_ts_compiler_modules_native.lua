import("core.base.json")
import("core.base.process")
import("xmake_test", {rootdir = path.join(os.scriptdir(), "../support")})

local host = [=[
local App, Content, Director = Dora.App, Dora.Content, Dora.Director
App.devMode = false

-- Script/init.lua starts directly after engine initialization, before any Dev
-- server or user libraries have been loaded.
local modules = {}
for _, source in ipairs({package.loaded, package.preload, Dora}) do
    for name, value in pairs(source) do
        if type(name) == "string" and value then modules[name] = true end
    end
end
local dora = {}
for name in pairs(modules) do dora[#dora + 1] = name end
table.sort(dora)

local node, loveModules, failure
if Dora.LoveNode then
    local ok, err = xpcall(function()
        node = assert(Dora.LoveNode("Fixture/main.lua"), "could not start LÖVE fixture")
        node:slot("LoveMessage", function(topic, payload)
            if topic == "compiler-modules" then
                loveModules = {}
                for name in payload:gmatch("[^\n]+") do loveModules[#loveModules + 1] = name end
            end
        end)
        Director.entry:addChild(node)
    end, debug.traceback)
    if not ok then failure = err end
end

local deadline = App.runningTime + 10
Director.systemScheduler:schedule(function()
    if node and node.lastError ~= "" then failure = node.lastError end
    if node and not loveModules and not failure then
        if App.runningTime < deadline then return false end
        failure = "timed out waiting for LÖVE module inventory"
    end
    assert(Content:save(Content.assetPath .. "/modules.json",
        Dora.json.encode({dora = dora, love = loveModules, error = failure})))
    App:shutdown()
    return true
end)
]=]

local love = [=[
local modules = {}
for name in pairs(package.preload) do
    if name == "love" or name:match("^love%.") then modules[#modules + 1] = name end
end
table.sort(modules)

function love.load()
    assert(love.event.push("dora:send", "compiler-modules", table.concat(modules, "\n")))
end
]=]

local function assert_same(expected, actual, kind)
    table.sort(expected)
    local expectedSet, actualSet = {}, {}
    for _, name in ipairs(expected) do expectedSet[name] = true end
    for _, name in ipairs(actual) do actualSet[name] = true end
    local missing, stale = {}, {}
    for _, name in ipairs(actual) do
        if not expectedSet[name] then missing[#missing + 1] = name end
    end
    for _, name in ipairs(expected) do
        if not actualSet[name] then stale[#stale + 1] = name end
    end
    assert(#missing == 0 and #stale == 0, "%s compiler inventory differs from the native runtime\nMissing: %s\nStale: %s",
        kind, table.concat(missing, ", "), table.concat(stale, ", "))
end

function main(executable, mode)
    executable = path.absolute(assert(executable, "Usage: test_ts_compiler_modules_native -- /absolute/path/Dora [--dump]"))
    assert(not mode or mode == "--dump", "The only supported option is --dump")
    local engine = os.getenv("DORA_ENGINE_ROOT") or os.projectdir()
    xmake_test.temporary(function(directory)
        local assets = path.join(directory, "assets")
        local profile = path.join(directory, "profile")
        local log = path.join(directory, "engine.log")
        os.mkdir(path.join(assets, "Script/Lib"))
        os.mkdir(path.join(assets, "Fixture"))
        os.mkdir(profile)
        os.cp(path.join(engine, "Assets/Script/Lib/lualib_bundle.lua"), path.join(assets, "Script/Lib/"))
        io.writefile(path.join(assets, "Script/init.lua"), host)
        io.writefile(path.join(assets, "Fixture/main.lua"), love)
        local envs = {CFFIXED_USER_HOME = profile, XDG_DATA_HOME = profile}
        if os.is_host("windows") then
            envs.APPDATA = profile
            envs.LOCALAPPDATA = profile
        end
        local child = process.openv(executable, {"--asset", assets}, {
            outpath = log, errpath = log, envs = envs
        })
        xmake_test.finish(child, 45000)
        local result_path = path.join(assets, "modules.json")
        assert(os.isfile(result_path), io.readfile(log))
        local result = json.loadfile(result_path)
        assert(not result.error, "%s\n%s", result.error, io.readfile(log))
        if mode == "--dump" then
            print(io.readfile(result_path))
            return
        end
        local expected = json.loadfile(path.join(engine, "Tools/dora-dora/config/compiler-runtime-modules.json"))
        assert(#result.dora > 0, "Dora runtime returned no modules")
        assert(result.love and #result.love > 0, "LÖVE runtime returned no modules")
        assert_same(table.join(expected.common, expected.native or {}, expected.desktop), result.dora, "Dora")
        assert_same(expected.love, result.love, "LÖVE")
        print("PASS: compiler inventory matches %d Dora modules and %d LÖVE runtime modules", #result.dora, #result.love)
    end)
end
