-- Native header spacing and transient back-feedback regression; no real Agent calls.
local D = require("Dora")
local Remix = require("Dev.Mobile.Remix")
local function find(node, tag)
	if node.tag == tag then return node end
	local found
	node:eachChild(function(child) found = find(child, tag); return found ~= nil end)
	return found
end
D.thread(function()
	local result = "/tmp/dora-remix-header-feedback.result"
	D.Content:save(result, "running")
	local hidden, host = {}, nil
	local oldSize = D.App.winSize
	D.Director.systemUI:eachChild(function(node)
		if node.visible then hidden[#hidden + 1] = node; node.visible = false end
		return false
	end)
	local session = {id = 91998, status = "RUNNING", workMode = "plan", currentTaskId = 92998, currentTaskStatus = "RUNNING"}
	local detail = {success = true, session = session, messages = {}, steps = {}, hasActivePlan = false}
	local services = {
		createSession = function() return {success = true, session = session} end,
		getSession = function() return detail end,
		getLLMConfigSummaries = function() return {{id = 1, name = "ZAI Coding"}} end,
		getActiveLLMConfig = function() return {success = false, message = "unused"} end,
		getLLMConfig = function() return {success = false, message = "unused"} end,
		setWorkMode = function() return {success = true} end,
		sendPrompt = function() error("Unexpected Agent request") end,
		respondQuestionnaire = function() error("Unexpected Agent request") end,
		stopSessionTask = function() error("Unexpected Agent request") end,
	}
	local ok, err = xpcall(function()
		D.App.winSize = D.Size(430, 700)
		D.sleep(0.15)
		host = Remix.startMobileRemix({entry = {id = "header-test", title = "Long project title", workDir = D.Content.writablePath},
			onBack = function() error("Running session must not exit") end, onPlay = function() end, services = services})
		local function checkSpacing()
			local model = assert(find(host, "remix-model-config"))
			local back = assert(find(host, "remix-back"))
			local title = assert(find(host, "remix-title")).parent
			local edit = assert(find(host, "remix-title-edit"))
			local play = assert(find(host, "remix-play"))
			local safe = D.App.safeArea
			assert(back.x==safe.left+12 and play.x+play.width==safe.right-22, "Header escaped safe margins")
			assert(back.y==title.y and play.y==title.y+8, "Misaligned header")
			assert(title.x-back.x-back.width==8 and play.x-title.x-title.width==40, "Header gaps changed")
			assert(edit.x>=title.x and play.x-edit.x-edit.width>=6, "Title edit overlaps Play")
			-- The model selector moved into the composer between modes and actions.
			local plan = assert(find(host, "remix-mode-plan"))
			local action = find(host, "remix-voice") or assert(find(host, "remix-stop"))
			assert(model.x-plan.x-plan.width==8 and action.x-model.x-model.width>=8, "Model selector overlaps controls")
			assert(model.y+model.height/2==plan.y+plan.height/2 and model.y+model.height/2==action.y+action.height/2, "Uneven toolbar")
			assert(model.y+model.height<title.y, "Selector overlaps header")
		end
		checkSpacing()
		find(host, "remix-back"):emit("Tapped")
		assert(find(host, "remix-error"), "Missing busy notice")
		D.sleep(2)
		find(host, "remix-back"):emit("Tapped")
		D.sleep(1.5)
		assert(find(host, "remix-error"), "Repeated tap did not restart notice timeout")
		D.sleep(1.8)
		assert(not find(host, "remix-error"), "Busy notice did not expire")
		assert(host.parent and session.status == "RUNNING", "Notice expiry changed session")
		D.App.winSize = D.Size(960, 480)
		D.sleep(0.2)
		checkSpacing()
	end, debug.traceback)
	if host then host:removeFromParent(true) end
	D.App.winSize = oldSize
	for _, node in ipairs(hidden) do if node.parent then node.visible = true end end
	D.Content:save(result, ok and "passed: portrait/landscape spacing, notice expiry, repeated-tap timer, running session preserved" or "failed: " .. tostring(err))
end)
