import("core.base.json")
import("core.base.process")
import("verify", {rootdir = os.scriptdir()})
import("xmake_test", {rootdir = path.join(os.scriptdir(), "../../support")})

function main(...)
    local args, opt = {...}, {}
    local i = 1
    while i <= #args do
        local key = args[i]
        if key == "--expect-unload-failure" or key == "--hide-project-extension" then
            opt[key] = true
        elseif key == "--binary" or key == "--runtime-library" or key == "--output" or key == "--timeout" then
            i = i + 1
            opt[key] = assert(args[i], "Missing value for " .. key)
        else
            raise("Unknown option: " .. key)
        end
        i = i + 1
    end
    local timeout = assert(tonumber(opt["--timeout"] or 120))
    local failure, hide = opt["--expect-unload-failure"] or false, opt["--hide-project-extension"] or false
    assert(not hide or failure, "--hide-project-extension requires --expect-unload-failure")
    local root = path.absolute(assert(opt["--output"], "Missing --output"))
    local binary = path.absolute(assert(opt["--binary"], "Missing --binary"))
    local library = path.absolute(assert(opt["--runtime-library"], "Missing --runtime-library"))
    local engine = os.getenv("DORA_ENGINE_ROOT") or os.curdir()
    assert(os.is_host("windows"), "Windows D3D12 required")
    assert(timeout > 0 and not os.exists(root), "Use a positive timeout and a fresh output directory")
    os.mkdir(root)
    local executable, dll = path.join(root, "Dora.exe"), path.join(root, "dora_godot.dll")
    os.cp(binary, executable)
    os.cp(library, dll)
    if hide then
        local data = xmake_test.read_binary(dll)
        local name = "dora_godot_get_project_api\0"
        local first, last = data:find(name, 1, true)
        assert(first and not data:find(name, last + 1, true), "Expected one lifecycle export name")
        xmake_test.write_binary(dll, data:sub(1, first - 1) .. "dora_godot_get_project_apx\0" .. data:sub(last + 1))
    end
    if failure then io.writefile(path.join(root, "expect-unload-failure"), "") end
    local wa = path.join(path.directory(binary), "wa.dll")
    if os.isfile(wa) then os.cp(wa, root) end
    io.writefile(path.join(root, "dora-game-id"), (hash.uuid():gsub("%-", "")))
    os.mkdir(path.join(root, "Script/Lib"))
    os.cp(path.join(os.scriptdir(), "init.lua"), path.join(root, "Script/init.lua"))
    os.cp(path.join(engine, "Assets/Script/Lib/GodotPlayer.lua"), path.join(root, "Script/Lib/GodotPlayer.lua"))
    os.cp(path.join(engine, "Assets/gamecontrollerdb.txt"), root)
    for _, name in ipairs({"A", "B"}) do
        local project = path.join(root, name)
        os.cp(path.join(engine, "Tools/Godot/examples/2d"), project)
        os.mkdir(path.join(project, ".godot"))
        io.writefile(path.join(project, ".godot/global_script_class_cache.cfg"), "list=[]\n")
        local script = path.join(project, "main.gd")
        io.writefile(script, (io.readfile(script):gsub("Godot 2D inside Dora", "Switch test: " .. name)))
    end
    local env = {}
    for key, value in pairs(os.getenvs()) do
        if key:upper() ~= "DORA_GODOT_LIBRARY" and key:upper() ~= "DORA_GODOT_D3D12_WARP" then
            table.insert(env, key .. "=" .. value)
        end
    end
    local child = process.openv(executable, {}, {curdir = root, envs = env,
        outpath = path.join(root, "stdout.log"), errpath = path.join(root, "stderr.log")})
    xmake_test.finish(child, timeout * 1000)
    local result = verify(root, failure)
    result.binary_sha256 = hash.sha256(binary)
    result.runtime_sha256 = hash.sha256(library)
    result.hidden_project_extension = hide
    json.savefile(path.join(root, "verification.json"), result)
    print(json.encode(result))
end
