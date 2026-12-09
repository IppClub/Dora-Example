import("core.base.base64")
import("core.base.json")
import("xmake_test", {rootdir = path.join(os.scriptdir(), "../support")})

local benchmark_cases = {"maps-1", "maps-5", "maps-3", "maps-7", "maps-31"}

local function ffmpeg(args)
    os.vrunv("ffmpeg", table.join({"-nostdin", "-v", "error", "-y"}, args))
end

local function image(root, name, width, height, depth, pixel)
    local rows = {}
    for y = 0, height - 1 do
        local row = {}
        for x = 0, width - 1 do
            row[#row + 1] = string.char(pixel(x, y))
        end
        rows[#rows + 1] = table.concat(row)
    end
    local pam = path.join(root, name .. ".pam")
    xmake_test.write_binary(pam, string.format("P7\nWIDTH %d\nHEIGHT %d\nDEPTH %d\nMAXVAL 255\nTUPLTYPE %s\nENDHDR\n",
        width, height, depth, depth == 4 and "RGB_ALPHA" or "RGB") .. table.concat(rows))
    ffmpeg({"-i", pam, "-frames:v", "1", path.join(root, name .. ".png")})
    os.rm(pam)
end

local function make_textures(root)
    image(root, "checker", 64, 64, 4, function (x, y)
        local color = (x // 8 + y // 8) % 2 == 0 and 40 or 230
        local alpha = x < 16 and 0 or x < 32 and 128 or 255
        return color, x * 4, y * 4, alpha
    end)
    image(root, "normal", 64, 64, 3, function (x, y) return 100 + x, 100 + y, 240 end)
    for _, texture in ipairs({{"white", 255, 255, 255}, {"mr", 255, 150, 180},
        {"ao", 160, 255, 255}, {"emissive", 220, 80, 30}}) do
        image(root, texture[1], 1, 1, 3, function () return table.unpack(texture, 2) end)
    end
    image(root, "mr-pattern", 64, 64, 3, function (x, y) return 255, 64 + 3 * y, 32 + 3 * x end)
    image(root, "ao-pattern", 64, 64, 3, function (x, y) return 64 + 3 * x, 255, 255 end)
    image(root, "emissive-pattern", 64, 64, 3, function (x, y)
        return 48 + 3 * x, 20 + 2 * y, 20 + (x + y) // 2
    end)
end

local function buffer(data)
    return {byteLength = #data, uri = "data:application/octet-stream;base64," .. base64.encode(data)}
end

local function make_model()
    local data, views, accessors = "", {}, {}
    local function accessor(values, format, kind, count, limits)
        local packed = string.pack("<" .. string.rep(format, #values), table.unpack(values))
        views[#views + 1] = {buffer = 0, byteOffset = #data, byteLength = #packed}
        data = data .. packed
        local info = {bufferView = #views - 1, componentType = format == "I2" and 5123 or 5126,
            type = kind, count = count}
        if limits then info.min, info.max = limits[1], limits[2] end
        accessors[#accessors + 1] = info
        return #accessors - 1
    end
    local positions = accessor({-.5, 0, -.5, .5, 0, -.5, .5, 0, .5, -.5, 0, .5},
        "f", "VEC3", 4, {{-.5, 0, -.5}, {.5, 0, .5}})
    local normals = accessor({0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0}, "f", "VEC3", 4)
    local uv0 = accessor({0, 0, 1, 0, 1, 1, 0, 1}, "f", "VEC2", 4)
    local uv1 = accessor({1, 0, 1, 1, 0, 1, 0, 0}, "f", "VEC2", 4)
    local indices = accessor({0, 2, 1, 0, 3, 2}, "I2", "SCALAR", 6)
    local images, textures = {}, {}
    for _, name in ipairs({"checker", "normal", "white", "mr", "ao", "emissive",
        "mr-pattern", "ao-pattern", "emissive-pattern"}) do
        textures[#textures + 1] = {source = #images, sampler = 0}
        images[#images + 1] = {uri = name .. ".png"}
    end
    return {
        asset = {version = "2.0"}, scene = 0, scenes = {{nodes = {0}}}, nodes = {{mesh = 0}},
        meshes = {{primitives = {{attributes = {POSITION = positions, NORMAL = normals, TEXCOORD_0 = uv0, TEXCOORD_1 = uv1},
            indices = indices, material = 0}}}},
        materials = {{doubleSided = true, pbrMetallicRoughness = {
            baseColorFactor = {.7, .8, .9, .8}, baseColorTexture = {index = 0}, metallicFactor = 0, roughnessFactor = .7}}},
        buffers = {buffer(data)}, bufferViews = views, accessors = accessors, images = images, textures = textures,
        samplers = {{magFilter = 9728, minFilter = 9728, wrapS = 10497, wrapT = 10497}}
    }, data
end

local function configure_material(doc, data, name)
    local mat = doc.materials[1]
    local pbr = mat.pbrMetallicRoughness
    if name == "mask" then
        mat.alphaMode, mat.alphaCutoff = "MASK", .45
    elseif name == "blend" then
        mat.alphaMode = "BLEND"
    elseif name == "uv1-transform" then
        doc.extensionsUsed = {"KHR_texture_transform"}
        pbr.baseColorTexture.extensions = {KHR_texture_transform = {
            offset = {.2, .1}, scale = {1.5, .7}, rotation = .4, texCoord = 1}}
    elseif name == "metallic" then
        pbr.metallicFactor, pbr.roughnessFactor = .8, .2
    elseif name == "normal" then
        mat.normalTexture = {index = 1, scale = .8}
    elseif name == "clearcoat" then
        doc.extensionsUsed = {"KHR_materials_clearcoat"}
        mat.extensions = {KHR_materials_clearcoat = {clearcoatFactor = .8, clearcoatRoughnessFactor = .2}}
    elseif name == "emissive" then
        mat.emissiveFactor = {.2, .1, .05}
    end

    local mask = tonumber(name:match("^maps%-(%d+)$"))
    if mask then
        pbr.baseColorTexture = mask & 1 ~= 0 and {index = 0} or nil
        if mask & 2 ~= 0 then pbr.metallicRoughnessTexture = {index = 3} end
        if mask & 4 ~= 0 then mat.normalTexture = {index = 1, scale = .8} end
        if mask & 8 ~= 0 then
            mat.emissiveTexture = {index = 5}
            mat.emissiveFactor = {.2, .1, .05}
        end
        if mask & 16 ~= 0 then mat.occlusionTexture = {index = 4, strength = .7} end
        pbr.metallicFactor = .6
    end

    local extension = ({
        transmission = {transmissionFactor = .4},
        sheen = {sheenColorFactor = {.2, .1, .1}, sheenRoughnessFactor = .3},
        anisotropy = {anisotropyStrength = .5}
    })[name]
    if extension then
        local key = "KHR_materials_" .. name
        doc.extensionsUsed = {key}
        mat.extensions = {[key] = extension}
    end
    if name == "core-uv" or name == "mirrored-tangent" then
        pbr.metallicRoughnessTexture = {index = 3}
        mat.normalTexture = {index = 1, scale = .7}
        mat.occlusionTexture = {index = 4, strength = .6}
        mat.emissiveTexture = {index = 5}
        mat.emissiveFactor = {.2, .1, .05}
        if name == "core-uv" then
            doc.extensionsUsed = {"KHR_texture_transform"}
            pbr.metallicRoughnessTexture.index, mat.occlusionTexture.index, mat.emissiveTexture.index = 6, 7, 8
            doc.samplers[1].magFilter, doc.samplers[1].minFilter = 9729, 9729
            for index, info in ipairs({pbr.baseColorTexture, pbr.metallicRoughnessTexture,
                mat.normalTexture, mat.occlusionTexture, mat.emissiveTexture}) do
                local i = index - 1
                info.extensions = {KHR_texture_transform = {offset = {.1 + .03 * i, .2 - .02 * i},
                    scale = {1.5 - .1 * i, .7 + .1 * i}, rotation = .4 - .2 * i, texCoord = i % 2}}
            end
        else
            local buf = data .. string.rep("\0", -#data % 4)
            doc.bufferViews[#doc.bufferViews + 1] = {buffer = 0, byteOffset = #buf, byteLength = 64}
            doc.accessors[#doc.accessors + 1] = {
                bufferView = #doc.bufferViews - 1, componentType = 5126, type = "VEC4", count = 4}
            doc.meshes[1].primitives[1].attributes.TANGENT = #doc.accessors - 1
            doc.buffers[1] = buffer(buf .. string.rep(string.pack("<ffff", 1, 0, 0, -1), 4))
        end
    end
end

local function make_fixtures(root)
    make_textures(root)
    local cases = {"opaque", "mask", "blend", "uv1-transform", "metallic", "point-light", "shadow", "normal",
        "clearcoat", "emissive", "transmission", "sheen", "anisotropy", "core-uv", "mirrored-tangent", "runtime-normal"}
    for mask = 1, 31 do cases[#cases + 1] = "maps-" .. mask end
    for _, name in ipairs(cases) do
        local doc, data = make_model()
        configure_material(doc, data, name)
        json.savefile(path.join(root, name .. ".gltf"), doc)
        -- A white specular map is visually neutral and selects the full shader.
        doc.extensionsUsed = doc.extensionsUsed or {}
        table.insert(doc.extensionsUsed, "KHR_materials_specular")
        local mat = doc.materials[1]
        mat.extensions = mat.extensions or {}
        mat.extensions.KHR_materials_specular = {specularTexture = {index = 2}}
        json.savefile(path.join(root, name .. "-full.gltf"), doc)
    end
    return cases
end

local function compare(root, name, temp)
    local function pixels(mode)
        local image_path = path.join(root, name .. "-" .. mode .. ".png")
        local width, height = string.unpack(">I4I4", xmake_test.read_binary(image_path), 17)
        local raw = path.join(temp, mode .. ".rgb")
        ffmpeg({"-i", image_path, "-frames:v", "1", "-f", "rawvideo", "-pix_fmt", "rgb24", raw})
        local rgb = xmake_test.read_binary(raw)
        assert(#rgb == width * height * 3, name .. ": unexpected decoded size")
        return rgb, width, height
    end
    local basic, width, height = pixels("basic")
    local full, full_width, full_height = pixels("full")
    assert(width == full_width and height == full_height, name .. ": mismatched capture dimensions")
    local count, maximum, total = width * height, 0, 0
    local sums, squares = {0, 0, 0}, {0, 0, 0}
    local rows = {}
    for y = 0, height - 1 do
        local row = {}
        for x = 0, width - 1 do
            local i = (y * width + x) * 3 + 1
            local r, g, b = basic:byte(i, i + 2)
            local fr, fg, fb = full:byte(i, i + 2)
            sums[1], sums[2], sums[3] = sums[1] + r, sums[2] + g, sums[3] + b
            squares[1], squares[2], squares[3] = squares[1] + r * r, squares[2] + g * g, squares[3] + b * b
            local dr, dg, db = math.abs(r - fr), math.abs(g - fg), math.abs(b - fb)
            maximum = math.max(maximum, dr, dg, db)
            total = total + dr + dg + db
            row[#row + 1] = string.char(dr, dg, db)
        end
        rows[#rows + 1] = table.concat(row)
    end
    local variance = 0
    for channel = 1, 3 do
        variance = math.max(variance, squares[channel] / count - (sums[channel] / count) ^ 2)
    end
    assert(variance > 1, name .. ": empty capture")
    local raw_diff = path.join(temp, "diff.rgb")
    xmake_test.write_binary(raw_diff, table.concat(rows))
    ffmpeg({"-f", "rawvideo", "-pix_fmt", "rgb24", "-s", width .. "x" .. height, "-i", raw_diff,
        "-frames:v", "1", path.join(root, name .. "-diff.png")})
    local mean = total / #basic
    assert(maximum <= 2 and mean < .01, string.format("%s: max channel error %d, mean %.6f", name, maximum, mean))
    return {max_channel_error = maximum, mean_channel_error = mean}
end

local function summarize_benchmark(root, cases)
    local samples = {}
    for _, line in ipairs(io.readfile(path.join(root, "profiler.jsonl")):split("\n")) do
        local row = json.decode(line)
        local key = row.case .. ":" .. row.mode
        samples[key] = samples[key] or {}
        table.insert(samples[key], row.sample.info)
    end
    local results = {}
    for _, name in ipairs(cases) do
        local result = {}
        for _, mode in ipairs({"basic", "full"}) do
            local values = samples[name .. ":" .. mode] or {}
            assert(#values >= 6, name .. ": not enough steady-state " .. mode .. " samples")
            local average = {samples = #values}
            for _, key in ipairs({"avgGPU", "avgCPU", "currentFPS", "drawCall", "tri"}) do
                local sum = 0
                for _, value in ipairs(values) do sum = sum + value[key] end
                average[key] = sum / #values
            end
            result[mode] = average
        end
        local basic, full = result.basic, result.full
        assert(basic.drawCall == full.drawCall and basic.tri == full.tri, name .. ": draw workload changed")
        result.gpu_reduction_percent = 100 * (1 - basic.avgGPU / full.avgGPU)
        result.fps_gain_percent = 100 * (basic.currentFPS / full.currentFPS - 1)
        results[name] = result
    end
    json.savefile(path.join(root, "performance.json"), results)
    print(json.encode(results))
end

function main(...)
    local args = {...}
    local dora, benchmark
    local root = "build/base-color-pbr-regression"
    local requested = {}
    local options = {
        ["--dora"] = function (value) dora = value end,
        ["--output"] = function (value) root = value end,
        ["--case"] = function (value) table.insert(requested, value) end
    }
    local i = 1
    while i <= #args do
        local flag = args[i]
        if flag == "--benchmark" then
            benchmark = true
        else
            local set = assert(options[flag], "Unknown option: " .. flag)
            i = i + 1
            set(assert(args[i], "Missing argument for " .. flag))
        end
        i = i + 1
    end
    assert(dora, "Usage: test_base_color_pbr -- --dora PATH [--output DIR] [--case NAME] [--benchmark]")
    root = path.absolute(root)
    os.mkdir(root)
    local cases = make_fixtures(root)
    if benchmark then cases = benchmark_cases end
    if #requested > 0 then
        for _, name in ipairs(requested) do
            assert(table.contains(cases, name), "Unknown material case: " .. name)
        end
        cases = requested
    end
    os.cp(path.join(os.scriptdir(), "BaseColorPbr.ts"), path.join(root, "init.ts"))
    io.writefile(path.join(root, "BaseColorPbrConfig.ts"),
        "export const resultRoot = " .. json.encode((root:gsub("\\", "/"))) .. ";\n"
        .. "export const caseNames: string[] = " .. json.encode(cases) .. ";\n"
        .. "export const benchmark: boolean = " .. tostring(benchmark or false) .. ";\n")

    local marker = path.join(root, "result.txt")
    os.tryrm(marker)
    local engine = assert(os.getenv("DORA_ENGINE_ROOT"))
    os.vrunv(path.absolute(dora), {"--asset", path.join(engine, "Assets"), "cli", "buildrun", "-p", root},
        {envs = xmake_test.without_proxy()})
    assert(xmake_test.wait_until(function () return os.isfile(marker) end, 300000), "Runtime timed out")
    local result = io.readfile(marker)
    assert(result == "passed", result)
    local results = {}
    xmake_test.temporary(function (temp)
        for _, name in ipairs(cases) do results[name] = compare(root, name, temp) end
    end)
    json.savefile(path.join(root, "comparison.json"), results)
    print(json.encode(results))
    print("Passed: %d material cases match the full shader.", #cases)
    if benchmark then summarize_benchmark(root, cases) end
end
