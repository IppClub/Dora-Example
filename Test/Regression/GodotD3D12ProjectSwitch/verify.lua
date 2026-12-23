import("core.base.json")
import("xmake_test", {rootdir = path.join(os.scriptdir(), "../../support")})

-- Compare just the retained texture, respecting TGA row order and image ID.
local function pixels(file)
    local data = xmake_test.read_binary(file)
    local width = data:byte(13) + 256 * data:byte(14)
    local height = data:byte(15) + 256 * data:byte(16)
    local stride = data:byte(17) / 8
    assert(data:byte(3) == 2 and (stride == 3 or stride == 4), "Expected uncompressed TGA")
    local start = 18 + data:byte(1)
    assert(width >= 700 and height >= 140 and #data >= start + width * height * stride, file)
    local bottom_up = math.floor(data:byte(18) / 32) % 2 == 0
    local rows = {}
    for y = math.floor(height / 2) - 70, math.floor(height / 2) + 69 do
        local row = bottom_up and height - 1 - y or y
        local offset = start + (row * width + math.floor(width / 2) - 350) * stride
        table.insert(rows, data:sub(offset + 1, offset + 260 * stride))
    end
    return table.concat(rows)
end

function main(root, failure)
    local events = json.loadfile(path.join(root, "events.json"))
    local last = events[#events]
    assert(last and last.stage == "result" and last.detail.ok, json.encode(events))
    local stages = {}
    for _, event in ipairs(events) do
        local items = stages[event.stage] or {}
        table.insert(items, event.detail or {})
        stages[event.stage] = items
    end
    local switches = assert(stages.switch, "Missing switch events")
    assert(#switches == (failure and 2 or 5), json.encode(switches))
    for i, item in ipairs(switches) do
        assert(item.ok == not (failure and i == 2), json.encode(item))
    end
    local required = failure and {"cancelled-legacy-before-boot"}
        or {"cancelled-before-boot", "cancelled-after-unload", "closed"}
    for _, stage in ipairs(required) do
        local items = stages[stage]
        assert(items and #items == 1 and items[1].ok, "Expected one successful " .. stage)
    end
    local log = io.readfile(path.join(root, "engine.log"))
    assert(log:find("Initialized at feature level") and log:find("D3D12"), "Missing D3D12 adapter")
    local counts = {}
    for n in log:gmatch("GodotRuntime D3D12 shared resources: live=(%d+)") do
        table.insert(counts, tonumber(n))
        assert(failure or tonumber(n) <= 5, "Shared resources grew to " .. n)
    end
    if not failure then
        assert(stages.resized, "Resize was not verified")
        assert(counts[#counts] == 0, "Shared resources did not drain")
        local baseline = pixels(path.join(root, "retained-baseline.tga"))
        local unique = {}
        for i = 1, #baseline do unique[baseline:byte(i)] = true end
        assert(#table.keys(unique) > 8, "Retained texture is blank")
        for _, name in ipairs({"switch-2", "switch-3", "switch-4", "switch-5", "retained-after-close"}) do
            assert(pixels(path.join(root, name .. ".tga")) == baseline, "Retained texture changed at " .. name)
        end
    end
    return {passed = true, switches = switches, resource_counts = counts,
        expected_unload_failure = failure, retained_texture_pixels_equal = not failure}
end
