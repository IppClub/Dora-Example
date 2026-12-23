import("core.base.json")
import("xmake_test", {rootdir = path.join(os.scriptdir(), "../support")})

local reports = {
    CacheDiagnostics = "cache-diagnostics-test/result.json",
    ["go-ui-feed"] = "go-ui-feed/results.json",
    ["go-ui-workspace"] = "go-ui-workspace/results.json",
    ["go-ui-gamepad"] = "go-ui-gamepad-results.json",
    ["go-ui-revision"] = "go-ui-revision/revision-results.txt",
    ["go-ui-motion"] = "go-ui-motion/motion-results.txt",
    ["go-ui-scroll"] = "go-ui-scroll/results.txt"
}

-- The importer resumes the project coroutine inside the ImGui frame.
-- Direct CLI run bypasses that path and can trip ImGui's frame assertion.
local function run_import(binary, args, project)
    xmake_test.temporary(function (dir)
        local request = path.join(dir, "request.json")
        local function emit(code)
            json.savefile(request, {mode = "lua", code = code})
            os.execv(binary, table.join(args, {"agent", "command", "-p", project, "--input", request}))
        end
        emit('require("Dora").emit("RepositoryImport")')
        assert(xmake_test.wait_until(function ()
            local info = json.decode(os.iorunv(binary, table.join(args, {"status", "--json"})))
            return info.result.running.entryName == "RepositoryImporter"
        end, 10000), "Importer did not start")
        emit(string.format('require("Dora").emit("RepositoryImportRun", %q, %q)', path.join(project, "init.lua"), project))
    end)
end

function main(binary, engine, project, name)
    local args = {"--asset", path.join(engine, "Assets"), "cli"}
    local status = json.decode(os.iorunv(binary, table.join(args, {"status", "--json"}))).result
    if name:startswith("go-ui-") then
        assert(not status.webIDEConnected, "Disconnect the Web IDE before testing native input")
    end
    local report = path.join(status.writablePath, reports[name] or (name .. "-result.txt"))
    local previous = os.isfile(report) and os.mtime(report)
    if previous and previous >= os.time() then os.sleep(1100) end
    if name == "import-run-imgui" then
        run_import(binary, args, project)
    else
        os.execv(binary, table.join(args, {"run", "-p", project}))
    end
    local result
    local finished = xmake_test.wait_until(function ()
        if not os.isfile(report) or os.mtime(report) == previous then return false end
        local data = io.readfile(report)
        if report:endswith(".json") then
            if not data:trim():endswith("}") then return false end
            result = json.decode(data)
            return result.status == "passed" or result.status == "failed"
        end
        if #data == 0 then return false end
        result = {status = data:match("^true") and "passed" or "failed", error = data}
        return true
    end, name == "go-ui-gamepad" and 180000 or 90000)
    assert(finished, "No fresh result from " .. name .. ". Check the engine log and " .. report)
    assert(result.status == "passed", result.error or report)
    print("PASS %s (%s)", name, report)
end
