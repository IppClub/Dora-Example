local D = require("Dora")
local node = assert(D.GodotNode("/game/godot", "", 640, 360, 3))
node:addTo(D.Director.ui)
local rejectLeft = true
node:slot("TapFilter", function(touch)
    if touch.fromMouse and touch.mouseButton == 1 and rejectLeft then
        rejectLeft = false
        touch.enabled = false
        print("FILTER_REJECT_LEFT")
    else
        print(string.format("FILTER_ACCEPT %d %d", touch.mouseButton, touch.clickCount))
    end
end)
node:slot("TapBegan", function(touch)
    print("FILTER_TAP_BEGAN " .. touch.mouseButton)
end)
local tick = 0
node:schedule(function()
    assert(node.lastError == "", node.lastError)
    if not node.running then return false end
    tick = tick + 1
    if tick == 30 then
        node:convertToWindowSpace(D.Vec2(240, 260), function(pos)
            print(string.format("POINTER_TARGET %.1f %.1f", pos.x, pos.y))
        end)
    end
    return false
end)
