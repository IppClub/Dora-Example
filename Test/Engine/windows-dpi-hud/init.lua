local D = require("Dora")
local root = D.Node()
root.anchor = D.Vec2(0, 0)
root:addTo(D.Director.ui)

local panel = D.DrawNode()
panel:drawRect(D.Rect(0, 0, 300, 92), D.Color(0xff285275))
panel:addTo(root)

local button = D.Node()
button.anchor = D.Vec2(0, 0)
button.size = D.Size(300, 92)
button.touchEnabled = true
button.swallowTouches = true
button:addTo(panel)

local label = D.Label("sarasa-mono-sc-regular", 22)
label.anchor = D.Vec2(0.5, 0.5)
label.position = D.Vec2(150, 46)
label.text = "Click to check HUD"
label:addTo(button)

local function layout()
	local visual, buffer = D.App.visualSize, D.App.bufferSize
	root.position = D.Vec2(-buffer.width / 2, -buffer.height / 2)
	panel.position = D.Vec2(24, buffer.height - 24 - 92)
	print(("DPI HUD visual=%dx%d buffer=%dx%d"):format(visual.width, visual.height, buffer.width, buffer.height))
end

button:slot("Tapped", function(touch)
	local point = touch.location
	assert(point.x >= 0 and point.x <= 300 and point.y >= 0 and point.y <= 92)
	label.text = "HUD hit passed"
	print(("DPI HUD hit local=%.1f,%.1f view=%.1f,%.1f"):format(
		point.x, point.y, touch.viewLocation.x, touch.viewLocation.y))
end)

root:onAppChange(function(setting)
	if setting == "Size" then layout() end
end)
layout()
