-- Host entry point for fixtures that require Dora, TypeScript or a native compiler.
import("core.base.json")
import("runtime", {rootdir = os.scriptdir()})
import("xmake_test", {rootdir = path.join(os.scriptdir(), "../support")})

local function native_test(engine, project, restart, arch, mode)
    assert(os.is_host("windows"), "Requires Windows")
    xmake_test.temporary(function (tmp)
        -- Keep build output and project caches out of the shared test checkout.
        local dir = path.join(tmp, "Dora's native 测试")
        os.cp(project, dir)
        local opt = {envs = {DORA_ENGINE_ROOT = engine}, curdir = dir}
        os.execv(os.programfile(), {"f", "-p", "windows", "-a", arch, "-m", mode, "-y"}, opt)
        os.execv(os.programfile(), {"build"}, opt)
        local target = restart and "windows-update-restart" or "GLTextureRegression"
        local output = path.join(dir, "build/windows", arch, mode)
        os.execv(path.join(output, target .. ".exe"), {}, {curdir = dir, timeout = 60000})
        if restart then
            local marker = path.join(output, "restart-result.json")
            assert(xmake_test.wait_until(function ()
                return os.isfile(marker) and io.readfile(marker):endswith("}")
            end, 15000), "Replacement did not report its startup")
            local result = json.loadfile(marker)
            assert(result.primary and result.workingDirectoryMatches, json.encode(result))
        end
    end)
end

function main(name, binary, ...)
    local engine = os.getenv("DORA_ENGINE_ROOT") or os.curdir()
    local here = os.scriptdir()
    local project = path.join(here, name)
    assert(path.filename(name) == name and (os.isdir(project) or name == "windows-restart" or name == "device-capture"), "Unknown fixture: " .. name)
    if name == "AgentStability" then
        os.execv("node", {path.join(project, "policy-tests.cjs"), path.join(engine, "Tools/dora-dora/node_modules/typescript")},
            {envs = {DORA_ENGINE_ROOT = engine}})
    elseif name == "SelfUpdater" then
        for _, script in ipairs({"state.lua", "entry.lua"}) do
            os.execv(binary or os.getenv("DORA_LUA") or "lua", {path.join(project, script), engine})
        end
    elseif name == "OpenGLTextureUpdates" or name == "windows-restart" then
        local restart = name == "windows-restart"
        native_test(engine, restart and path.join(here, "SelfUpdater") or project,
            restart, binary or "x64", (...) or "release")
    elseif name == "device-capture" then
        os.execv(assert(binary, "Pass the Dora executable"), table.join({...}, {"cli"}), {
            timeout = 60000, envs = {DORA_CLI_SCRIPT = path.join(here, "device-io/capture.lua"), SDL_AUDIODRIVER = "dummy"}})
    else
        assert(os.isfile(path.join(project, "init.lua")), "Missing project: " .. name)
        runtime(binary or "Dora", engine, project, name)
    end
end
