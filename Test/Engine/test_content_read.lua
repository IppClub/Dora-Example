import("core.base.json")
import("core.base.process")
import("xmake_test", {rootdir = path.join(os.scriptdir(), "../support")})

local source = [=[
local Content, App = Dora.Content, Dora.App
local checks = 0
local function equal(actual, expected, label)
    assert(actual == expected, label .. ": unexpected bytes")
    checks = checks + 1
end
local function pattern(offset, length)
    local bytes = {}
    for i = offset, offset + length - 1 do bytes[#bytes + 1] = string.char(i % 256) end
    return table.concat(bytes)
end
local ok, err = pcall(function()
    Content:addSearchPath(Content.assetPath .. "/../fixtures.zip")
    for _, name in ipairs({"data.bin", "Stored/MixedCase.bin", "Deflated/MixedCase.bin", "assets/data.bin"}) do
        equal(Content:read(name, 0, 256), pattern(0, 256), name .. " binary header")
        equal(Content:read(name, 65530, 4096), pattern(65530, 4096), name .. " across blocks")
        equal(Content:read(name, 262140, 100), pattern(262140, 4), name .. " short EOF")
        equal(Content:read(name, 262144, 10), "", name .. " at EOF")
        equal(Content:read(name, 262145, 10), "", name .. " beyond EOF")
        equal(Content:read(name, 0, 0), "", name .. " zero length")
        equal(Content:read(name, -1, 10), "", name .. " negative offset")
        equal(Content:read(name, 0, -1), "", name .. " negative length")
        equal(Content:read(name, 262140, math.maxinteger), pattern(262140, 4), name .. " large length")
        equal(Content:read(name, math.maxinteger, 1), "", name .. " large offset")
    end
    equal(Content:read("empty.bin", 0, 10), "", "empty file")
    equal(Content:read("empty-in-zip.bin", 0, 10), "", "empty ZIP entry")
    equal(Content:read("missing.bin", 0, 10), "", "missing file")
    equal(Content:read("Stored/missing.bin", 0, 10), "", "missing ZIP entry")
    equal(Content:read("", 0, 10), "", "empty filename")
    equal(Content:read("large.bin", 8589934592, 4), "TAIL", "offset above 4 GiB")
    equal(Content:read("large.bin", 0, 16), string.rep("\0", 16), "sparse header")
    equal(Content:read("large-compressed.bin", 64 * 1024 * 1024 - 4, 100), "TAIL", "large compressed tail")
    for i = 1, 500 do
        equal(Content:read("Deflated/MixedCase.bin", 0, 8), pattern(0, 8), "repeated prefix")
    end
    -- getAttr stops its ZIP reader early; repeated calls must release it too.
    for i = 1, 100 do
        local size, binary = Content:getAttr("Deflated/MixedCase.bin")
        assert(size == 262144 and binary)
    end
end)
Content:save(Content.assetPath .. "/result.json", ok and ('{"passed":true,"checks":' .. checks .. '}')
    or ('{"passed":false,"error":' .. string.format("%q", tostring(err)) .. '}'))
App.devMode = false
Dora.Director.systemScheduler:schedule(function() App:shutdown(); return true end)
]=]

function main(executable)
    executable = path.absolute(assert(executable, "Usage: test_content_read -- /absolute/path/Dora"))
    xmake_test.temporary(function (directory)
        local root = path.join(directory, "assets")
        local fixtures = path.join(directory, "zip")
        os.mkdir(path.join(root, "Script"))
        for _, folder in ipairs({"Stored", "Deflated", "assets"}) do
            os.mkdir(path.join(fixtures, folder))
        end
        io.writefile(path.join(root, "Script/init.lua"), source)
        local pattern = {}
        for byte = 0, 255 do pattern[#pattern + 1] = string.char(byte) end
        local data = string.rep(table.concat(pattern), 1024)
        xmake_test.write_binary(path.join(root, "data.bin"), data)
        io.writefile(path.join(root, "empty.bin"), "")
        xmake_test.sparse_file(path.join(root, "large.bin"), "", 8 * 1024 ^ 3 + 4, "TAIL")
        for _, name in ipairs({"Stored/MixedCase.bin", "Deflated/MixedCase.bin", "assets/data.bin"}) do
            xmake_test.write_binary(path.join(fixtures, name), data)
        end
        io.writefile(path.join(fixtures, "empty-in-zip.bin"), "")
        xmake_test.sparse_file(path.join(fixtures, "large-compressed.bin"), "", 64 * 1024 ^ 2, "TAIL")
        local zip = path.join(directory, "fixtures.zip")
        xmake_test.zip(zip, {"Stored/MixedCase.bin", "empty-in-zip.bin"}, 0, fixtures)
        xmake_test.zip(zip, {"Deflated/MixedCase.bin", "assets/data.bin", "large-compressed.bin"}, 9, fixtures)

        local log = path.join(directory, "engine.log")
        local profile = path.join(directory, "profile")
        os.mkdir(profile)
        local child = process.openv(executable, {"--asset", root}, {
            outpath = log, errpath = log,
            envs = {CFFIXED_USER_HOME = profile, XDG_DATA_HOME = profile}
        })
        xmake_test.finish(child, 60000)
        local result_path = path.join(root, "result.json")
        assert(os.isfile(result_path), io.readfile(log))
        local result = json.loadfile(result_path)
        assert(result.passed, result.error)
        print("PASS: %d native range reads; ordinary files, stored/deflated ZIP, binary bytes, EOF, 64-bit offsets and repeated early stops", result.checks)
    end)
end
