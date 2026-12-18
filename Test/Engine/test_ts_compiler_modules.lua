import("core.base.json")
import("xmake_test", {rootdir = path.join(os.scriptdir(), "../support")})

local function add_root_bindings(names, entry)
    local depth = 0
    for line in entry:gmatch("[^\r\n]+") do
        local method = line:match("^%s*tolua_(%w+)%(")
        if method == "beginmodule" then
            depth = depth + 1
        elseif method == "endmodule" then
            depth = depth - 1
        elseif depth == 1 and method then
            -- tolua_cclass's first name is the C++ type. Its second name is
            -- the Lua export (e.g. NVGpaint is exported as VGPaint).
            local name
            if method == "cclass" then
                name = line:match('^%s*tolua_cclass%([%w_]+,%s*"[^"]+",%s*"([^"]+)"')
            elseif method == "module" or method == "function" or method == "constant" then
                name = line:match('^%s*tolua_%w+%([%w_]+,%s*"([^"]+)"')
            end
            if name then names[name] = true end
        end
        assert(depth >= 0, "Unbalanced tolua registration")
    end
    assert(depth == 0, "Unbalanced tolua registration")
end

local function assert_equal(actual, expected, label)
    assert(#actual == #expected, "%s count is %d, expected %d", label, #actual, #expected)
    for index, name in ipairs(expected) do
        assert(actual[index] == name, "%s entry %d is %s, expected %s", label, index, actual[index], name)
    end
end

local function sorted(names)
    local ordered = {}
    for name in pairs(names) do ordered[#ordered + 1] = name end
    table.sort(ordered)
    return ordered
end

local function generate_bindings(root)
    local xmake = os.getenv("DORA_XMAKE") or os.programfile()
    xmake_test.temporary(function (directory)
        local options = {
            curdir = root,
            envs = {XMAKE_CONFIGDIR = path.join(directory, "xmake-config")}
        }
        -- Use the current IDL even on a clean checkout. The host-only config
        -- builds the existing binding generator without configuring Dora.
        os.vrunv(xmake, {"f", "-c", "-y", "--dora_host_tools_only=y",
            "--builddir=" .. path.join(directory, "build")}, options)
        os.vrunv(xmake, {"build", "-y", "dora-lua-bindings"}, options)
    end)
end

function main()
    local root = assert(os.getenv("DORA_ENGINE_ROOT"), "Set DORA_ENGINE_ROOT")
    local function read(relative)
        return io.readfile(path.join(root, relative))
    end
    local manifest = path.join(root, "Tools/dora-dora/config/compiler-runtime-modules.json")
    assert(os.isfile(manifest), "Missing TypeScript compiler module inventory")
    local config = json.loadfile(manifest)
    local configured = {}
    local groups = {"common", "desktop", "android", "love"}
    if config.native then groups[#groups + 1] = "native" end
    for _, group in ipairs(groups) do
        local names = assert(config[group], "Missing group " .. group)
        assert(type(names) == "table" and #names > 0, "Empty group " .. group)
        for index, name in ipairs(names) do
            assert(type(name) == "string" and name ~= "", "Invalid module name in " .. group)
            assert(not configured[name], "Duplicate compiler module " .. name)
            assert(index == 1 or names[index - 1] < name, "Unsorted compiler module " .. name)
            configured[name] = group
        end
    end

    generate_bindings(root)
    local generated = read("Source/Lua/LuaBinding.cpp")
    local entry = assert(generated:find("TOLUA_API int tolua_LuaBinding_open (lua_State* tolua_S){", 1, true))
    local common = {}
    add_root_bindings(common, generated:sub(entry))
    assert(common.Sprite and common.VGPaint, "Missing generated root Lua registrations")

    local native = read("Source/Lua/LuaEngine.cpp")
    local manualStart = assert(native:find("// add manual binding", 1, true))
    local manualEnd = assert(native:find("// load binding codes", manualStart, true))
    local manual = native:sub(manualStart, manualEnd - 1)
    local desktopStart, desktopEnd, desktopEntry = manual:find(
        "#if BX_PLATFORM_WINDOWS %|%| BX_PLATFORM_OSX %|%| BX_PLATFORM_LINUX[\r\n]+(.-)#endif")
    assert(desktopEntry, "Missing desktop Lua registration block")
    local desktop = {}
    add_root_bindings(desktop, "tolua_beginmodule(L, nullptr)\n" .. desktopEntry .. "\ntolua_endmodule(L)")
    add_root_bindings(common, manual:sub(1, desktopStart - 1) .. manual:sub(desktopEnd + 1))
    assert_equal(config.desktop, sorted(desktop), "desktop compiler inventory")

    for _, file in ipairs({"Initialization.lua", "Class.lua"}) do
        for line in read("Source/Lua/Builtin/" .. file):gmatch("[^\r\n]+") do
            local name, value = line:match("^%s*Dora%.([%w_]+)%s*=%s*(.+)")
            if name then common[name] = value ~= "nil" or nil end
            local declared = line:match("^%s*function%s+Dora%.([%w_]+)%s*%(")
            if declared then common[declared] = true end
        end
    end

    local builtinStart = assert(native:find("static int dora_register_builtin_modules", 1, true))
    local builtinEnd = assert(native:find("bool dora_open_builtin_modules", builtinStart, true))
    local builtin = native:sub(builtinStart, builtinEnd - 1)
    local androidBlock = assert(builtin:match("#if BX_PLATFORM_ANDROID[\r\n]+(.-)#endif"))
    local android = {}
    for name in androidBlock:gmatch('lua_setfield%(%w+,%s*%-2,%s*"([^"]+)"%)') do android[name] = true end
    assert_equal(config.android, sorted(android), "Android compiler inventory")
    for name in builtin:gmatch('lua_setfield%(%w+,%s*%-2,%s*"([^"]+)"%)') do
        if not android[name] then common[name] = true end
    end
    local nativeOnly = {}
    -- Preserve the common classification of these three legacy entries.
    local legacyCommon = {["socket.core"] = true, ["dora.remix_voice"] = true, ["dora.game_package"] = true}
    for macro, name in read("Source/Lua/BuiltinModuleProviders.inc"):gmatch('(DORA_[%u_]*LUA_MODULE)%("([^"]+)"') do
        if config.native and macro == "DORA_NATIVE_LUA_MODULE" and not legacyCommon[name] then
            nativeOnly[name] = true
        else
            common[name] = true
        end
    end
    if config.native then assert_equal(config.native, sorted(nativeOnly), "native-only compiler inventory") end
    for name in read("Source/3rdParty/LuaSocket/LuaScripts.h"):gmatch('{"([^"]+)", "@dora%-builtin/luasocket/') do
        common[name] = true
    end
    local missing = {}
    for _, name in ipairs(sorted(common)) do
        if configured[name] ~= "common" then missing[#missing + 1] = name end
    end
    assert(#missing == 0, "Native Lua registrations missing from common compiler inventory: " .. table.concat(missing, ", "))

    local love = {}
    for name in read("Source/Love/PreloadModules.inc"):gmatch('DORA_LOVE_MODULE%("([^"]+)"') do love[#love + 1] = name end
    table.sort(love)
    assert_equal(config.love, love, "LÖVE compiler inventory")
    print("PASS: TypeScript compiler module inventory covers native Lua registrations, Lua aliases, platform modules and LÖVE")
end
