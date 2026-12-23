-- Check the host ABI against C# and Rust without requiring hardware.
local types = {
    int32_t = {"int", "i32"}, int64_t = {"long", "i64"},
    float = {"float", "f32"}, double = {"double", "f64"}, void = {"void", "()"}
}
local aliases = {int32_t = "int", int64_t = "long"}
local function signature(params, language)
    local args = {}
    for arg in params:gmatch("[^,]+") do
        local t = assert(arg:match(language == 2 and ":%s*([%w_]+)" or "^%s*([%w_]+)"), arg)
        table.insert(args, language == 1 and (aliases[t] or t) or t)
    end
    return args
end

local function check(root, header, csname, rsname, names)
    local host = io.readfile(path.join(root, "Source/Wasm", header .. ".hpp"))
    local cs = io.readfile(path.join(root, "Tools/dora-cs/DoraCS/Dora", csname .. ".cs"))
    local rust = io.readfile(path.join(root, "Tools/dora-rust/dora/src/dora", rsname .. ".rs"))
    local exports = {}
    for result, name, params in host:gmatch("DORA_EXPORT ([%w_]+) ([%w_]+)%(([^)]*)%)") do
        exports[name] = {result = assert(types[result], result), args = signature(params, 0)}
    end
    if not names then
        names = table.keys(exports)
        assert(#names > 0, "No device exports")
        for name in cs:gmatch("extern [%w_]+ ([%w_]+)%(") do assert(exports[name], name) end
        rust = assert(rust:match('extern "C" {([^}]*)}'))
        for name in rust:gmatch("fn ([%w_]+)%(") do assert(exports[name], name) end
    end
    for _, name in ipairs(names) do
        local api = assert(exports[name], name)
        assert(host:find('mod.link_optional("*", "' .. name .. '", ' .. name .. ');', 1, true), name)
        local result, args = cs:match("extern ([%w_]+) " .. name .. "%(([^)]*)%)")
        local params, suffix = rust:match("fn " .. name .. "%(([^)]*)%)([^;]*);")
        assert((aliases[result] or result) == api.result[1], "C# return: " .. name)
        assert(params and (suffix == "" and "()" or suffix:match("^%s*%->%s*([%w_]+)$")) == api.result[2], "Rust return: " .. name)
        for lang, actual in ipairs({signature(args, 1), signature(params, 2)}) do
            assert(#actual == #api.args, "Arity: " .. name)
            for i, t in ipairs(api.args) do
                assert(actual[i] == types[t][lang], name .. " argument " .. i)
            end
        end
    end
    return #names
end

function main()
    local root = os.getenv("DORA_ENGINE_ROOT") or os.curdir()
    local count = check(root, "DeviceIO", "DeviceIO", "device_io")
        + check(root, "Dora/ApplicationWasm", "App", "app", {"application_get_system_theme", "application_get_device_form_factor"})
        + check(root, "Dora/KeyboardWasm", "Keyboard", "keyboard", {"keyboard_is_connected"})
        + check(root, "Dora/MouseWasm", "Mouse", "mouse", {"mouse_is_connected"})
        + check(root, "Dora/ControllerWasm", "Controller", "controller", {
            "controller_get_ids", "controller_get_name", "controller_get_button_label",
            "controller_get_connection_state", "controller_get_battery_percent", "controller_vibrate"})
    print("%d device and input imports match in wasm3, Rust and C#", count)
end
