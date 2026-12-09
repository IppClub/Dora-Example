import("core.base.json")
import("xmake_test", {rootdir = path.join(os.scriptdir(), "../support")})

local function compile_test(executable, env)
    local engine = assert(os.getenv("DORA_ENGINE_ROOT"))
    local agent = path.join(engine, "Assets/Script/Lib/Agent")
    local directory = path.join(agent, "MetadataTests" .. path.filename(os.tmpfile()))
    local source = path.join(directory, "AgentBinaryMetadataTests.ts")
    local compiled
    try {
        function ()
            os.mkdir(directory)
            os.cp(path.join(os.scriptdir(), "AgentBinaryMetadataTests.ts"), source)
            os.vrunv(executable, {"cli", "build", "--lang", "ts", "-f", source, "-p", agent, "--timeout", "180"}, {envs = env})
            compiled = xmake_test.read_binary(path.join(directory, "AgentBinaryMetadataTests.lua"))
        end,
        finally {function (ok, failure)
            os.tryrm(directory)
            assert(ok, failure)
        end}
    }
    return compiled
end

local function ffmpeg(args)
    os.vrunv("ffmpeg", table.join({"-nostdin", "-v", "error"}, args))
end

local function make_fixtures(root)
    local cases = {}
    local function case(name, expected, absent)
        cases[#cases + 1] = {path = name, expected = expected, absent = absent}
    end
    local function file(name)
        return path.join(root, name)
    end
    local function write(name, value)
        xmake_test.write_binary(file(name), value)
    end
    local function read(name)
        return xmake_test.read_binary(file(name))
    end

    local ppm = file("solid.ppm")
    xmake_test.write_binary(ppm, "P6\n17 11\n255\n" .. string.rep(string.char(20, 80, 160), 17 * 11))
    for _, format in ipairs({{"png", "png"}, {"jpg", "jpeg"}, {"gif", "gif"}, {"bmp", "bmp"}}) do
        local name = "image." .. format[1]
        ffmpeg({"-i", ppm, "-frames:v", "1", file(name)})
        case(name, {kind = "image", format = format[2], width = 17, height = 11})
    end
    local fixtures = path.join(os.scriptdir(), "Fixtures")
    os.cp(path.join(fixtures, "lossy-metadata.webp"), file("image.webp"))
    case("image.webp", {kind = "image", format = "webp", width = 17, height = 11})
    os.cp(path.join(fixtures, "lossless-metadata.webp"), file("lossless.webp"))
    case("lossless.webp", {format = "webp", width = 17, height = 11})
    os.cp(path.join(fixtures, "progressive-metadata.jpg"), file("progressive.jpg"))
    case("progressive.jpg", {format = "jpeg", width = 17, height = 11})
    os.rm(ppm)

    local pcm = string.rep("\0", 44100 * 4)
    local wav_payload = "WAVEfmt " .. string.pack("<I4I2I2I4I4I2I2", 16, 1, 2, 44100, 44100 * 4, 4, 16)
        .. "data" .. string.pack("<I4", #pcm) .. pcm
    local wav = "RIFF" .. string.pack("<I4", #wav_payload) .. wav_payload
    write("tone.wav", wav)
    case("tone.wav", {kind = "audio", format = "wav", codec = "pcm", channels = 2,
        sampleRate = 44100, bitsPerSample = 16, durationSeconds = 1})

    local durations = {}
    for _, encoding in ipairs({{"flac", "flac"}, {"ogg", "vorbis"}, {"opus", "libopus"}}) do
        local extension, codec = encoding[1], encoding[2]
        local name = "tone." .. extension
        ffmpeg({"-i", file("tone.wav"), "-c:a", codec, "-strict", "-2", file(name)})
        local rate = 44100
        if extension == "opus" then
            -- ffprobe's container duration includes Opus pre-skip.
            local decoded = file("decoded.pcm")
            rate = 48000
            ffmpeg({"-i", file(name), "-f", "s16le", "-ac", "2", "-ar", tostring(rate), decoded})
            durations[extension] = os.filesize(decoded) / (2 * 2 * rate)
            os.rm(decoded)
        else
            local probe = os.iorunv("ffprobe", {"-v", "error", "-show_entries", "format=duration", "-of", "json", file(name)})
            durations[extension] = assert(tonumber(json.decode(probe).format.duration))
        end
        case(name, {kind = "audio", format = extension == "opus" and "ogg" or extension,
            codec = extension == "opus" and "opus" or codec,
            channels = 2, sampleRate = rate, durationSeconds = durations[extension]})
    end
    local junk = "JUNK" .. string.pack("<I4", 5) .. "a\0b\0c\0"
    write("junk.wav", "RIFF" .. string.pack("<I4", #wav - 8 + #junk) .. wav:sub(9, 12) .. junk .. wav:sub(13))
    case("junk.wav", {format = "wav", durationSeconds = 1})

    local gltf = '{"asset":{"version":"2.0"},"meshes":[{"primitives":[]},{"primitives":[]}],'
        .. '"materials":[{}],"animations":[],"extras":{"secret":"DO_NOT_RETURN_BINARY_PAYLOAD"}}'
    gltf = gltf .. string.rep(" ", -#gltf % 4)
    write("model.glb", "glTF" .. string.pack("<I4I4I4I4", 2, 20 + #gltf, #gltf, 0x4E4F534A) .. gltf)
    case("model.glb", {kind = "model", format = "glb", version = 2, meshCount = 2, materialCount = 1, animationCount = 0})

    local png = read("image.png")
    write("wrong-extension.bin", png)
    case("wrong-extension.bin", {format = "png", width = 17, height = 11})
    write("unknown.bin", string.rep("\0DO_NOT_RETURN_BINARY_PAYLOAD\255", 100))
    case("unknown.bin")
    write("truncated.png", png:sub(1, 20))
    case("truncated.png")
    write("broken.wav", wav:sub(1, 40) .. string.pack("<I4", 0x7FFFFFFF) .. wav:sub(45))
    case("broken.wav")
    local jpeg = read("image.jpg")
    write("late-header.jpg", jpeg:sub(1, 2) .. "\255\225\255\255" .. string.rep("\0", 65533) .. jpeg:sub(3))
    case("late-header.jpg")

    xmake_test.sparse_file(file("large.png"), png, 8 * 1024 ^ 3, "\0")
    case("large.png", {format = "png", width = 17, height = 11})
    local ogg = read("tone.ogg")
    xmake_test.sparse_file(file("large.ogg"), ogg, 17 * 1024 ^ 2, "\0")
    case("large.ogg", {format = "ogg", codec = "vorbis", sampleRate = 44100}, {"durationSeconds"})
    local last_page
    for offset in ogg:gmatch("()OggS") do last_page = offset end
    local serial = string.unpack("<I4", ogg, last_page + 14)
    write("other-stream.ogg", ogg:sub(1, last_page + 13) .. string.pack("<I4", (serial + 1) % 2 ^ 32)
        .. ogg:sub(last_page + 18))
    case("other-stream.ogg", {format = "ogg", codec = "vorbis", sampleRate = 44100}, {"durationSeconds"})

    xmake_test.zip(file("packed.zip"), {"image.png", "tone.ogg", "tone.wav"}, 9, root)
    case("packed.zip/image.png", {format = "png", width = 17, height = 11})
    case("packed.zip/tone.ogg", {format = "ogg", codec = "vorbis", durationSeconds = durations.ogg})
    case("packed.zip/tone.wav", {format = "wav", durationSeconds = 1})
    io.writefile(file("plain.txt"), "first line\nsecond line\nthird line\n")
    xmake_test.write_binary(path.join(path.directory(root), "outside.png"), png)
    json.savefile(file("cases.json"), cases)
end

function main(executable)
    executable = path.absolute(assert(executable, "Usage: test_agent_binary_metadata -- /absolute/path/Dora"))
    local env = xmake_test.without_proxy()
    local compiled = compile_test(executable, env)
    xmake_test.temporary(function (directory)
        local root = path.join(directory, "project")
        os.mkdir(root)
        xmake_test.write_binary(path.join(root, "AgentBinaryMetadataTests.lua"), compiled)
        make_fixtures(root)
        local request = path.join(root, "request.json")
        json.savefile(request, {mode = "lua", timeoutSeconds = 60, code = [=[
local result, failure
requireProjectModule("AgentBinaryMetadataTests").runTests(projectDir):addCallbacks(function(_, value) result = value end, function(_, err) failure = tostring(err) end)
wait(function() return result ~= nil or failure ~= nil end)
assert(not failure, failure)
assert(result:match("^passed"), result)
print(result)
]=]})
        local output = os.iorunv(executable, {"cli", "agent", "command", "-p", root, "--input", request}, {envs = env})
        local result = json.decode(output)
        assert(result.success and result.output:match("^passed"), output)
        print(result.output)
    end)
end
