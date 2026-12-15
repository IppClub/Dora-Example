-- [tl]: Examples/TealLabel.tl

local Label <const> = require("Label")
local Director <const> = require("Director")

local label = Label("web-fixture", 32, true)
if label == nil then
	return error("Teal Label example failed to create")
end
label.text = "Teal Web"
label.y = 300
Director.ui:addChild(label)

print("Dora Web example Teal Label verified")