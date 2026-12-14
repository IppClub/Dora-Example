local Dora = require("Dora")
local Content <const> = Dora.Content
local Director <const> = Dora.Director
local LoveNode <const> = Dora.LoveNode

local workflow = {}

function workflow.run(statusFile)
	local node = LoveNode("main.lua")
	if not node then
		assert(Content:save(statusFile, "failed to create graphics state LoveNode, see Dora log for the load error"))
		return
	end
	Director.entry:addChild(node)
	local frames = 0
	Director.systemScheduler:schedule(function()
		frames = frames + 1
		local status = node.lastError
		if status == "" and node.running and frames < 120 then
			return false
		end
		if status == "" then
			status = node.running and "graphics state LoveNode did not quit within 120 frames"
				or "state=pass transform=pass scissor=pass reset=pass capabilities=pass hints=pass clear=pass"
		end
		node:removeFromParent(true)
		package.loaded.host = nil
		assert(Content:save(statusFile, status))
		return true
	end)
end

return workflow
