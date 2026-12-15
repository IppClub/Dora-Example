-- [ts]: RemixUITest.ts
local ____lualib = require("lualib_bundle") -- 1
local Error = ____lualib.Error -- 1
local RangeError = ____lualib.RangeError -- 1
local ReferenceError = ____lualib.ReferenceError -- 1
local SyntaxError = ____lualib.SyntaxError -- 1
local TypeError = ____lualib.TypeError -- 1
local URIError = ____lualib.URIError -- 1
local __TS__New = ____lualib.__TS__New -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local App = ____Dora.App -- 1
local Content = ____Dora.Content -- 1
local Path = ____Dora.Path -- 1
local Size = ____Dora.Size -- 1
local sleep = ____Dora.sleep -- 1
local thread = ____Dora.thread -- 1
local ____Remix = require("Dev.Mobile.Remix") -- 5
local startMobileRemix = ____Remix.startMobileRemix -- 5
local resultPath = "/tmp/dora-mobile-remix-ui.result" -- 7
local function expect(condition, message) -- 9
	if not condition then -- 9
		error( -- 10
			__TS__New(Error, message), -- 10
			0 -- 10
		) -- 10
	end -- 10
end -- 9
local function findTagged(root, tag) -- 13
	if root.tag == tag then -- 13
		return root -- 14
	end -- 14
	local result -- 15
	root:eachChild(function(child) -- 16
		local found = findTagged(child, tag) -- 17
		if not found then -- 17
			return false -- 18
		end -- 18
		result = found -- 19
		return true -- 20
	end) -- 16
	return result -- 22
end -- 13
local llmConfig = { -- 25
	url = "https://example.invalid", -- 26
	model = "ui-test-model", -- 27
	apiKey = "test", -- 28
	contextWindow = 64000, -- 29
	temperature = 0.1, -- 30
	maxTokens = 1024 -- 31
} -- 31
local status = "WAITING_USER" -- 34
local questionnairePending = true -- 35
local respondedAnswers -- 36
local stopCount = 0 -- 37
local playCount = 0 -- 38
local projectChangedCount = 0 -- 39
local backCount = 0 -- 40
local projectFilesChanged = false -- 41
local function session() -- 43
	return { -- 43
		id = 91001, -- 44
		projectRoot = Content.assetPath, -- 45
		title = "Mobile Remix UI Test", -- 46
		kind = "main", -- 47
		rootSessionId = 91001, -- 48
		memoryScope = "main", -- 49
		workMode = "code", -- 50
		status = status, -- 51
		currentTaskId = 92001, -- 52
		currentTaskStatus = status, -- 53
		createdAt = 1, -- 54
		updatedAt = 1 -- 55
	} -- 55
end -- 43
local function detail() -- 58
	return { -- 58
		success = true, -- 59
		session = session(), -- 60
		relatedSessions = {}, -- 61
		messages = {}, -- 62
		steps = projectFilesChanged and ({{ -- 63
			id = 95001, -- 64
			sessionId = 91001, -- 65
			taskId = 92001, -- 66
			step = 1, -- 67
			tool = "edit_file", -- 68
			status = "DONE", -- 69
			reason = "updated game", -- 70
			reasoningContent = "", -- 71
			files = {{path = "init.ts", op = "write"}}, -- 72
			createdAt = 1, -- 73
			updatedAt = 2 -- 74
		}}) or ({}), -- 74
		checkpoints = {}, -- 76
		pendingQuestionnaire = questionnairePending and ({ -- 77
			id = 93001, -- 78
			sessionId = 91001, -- 79
			taskId = 92001, -- 80
			step = 1, -- 81
			status = "PENDING", -- 82
			schema = {title = "选择 Remix 方向", questions = {{ -- 83
				id = "style", -- 86
				prompt = "希望调整成哪种节奏？", -- 87
				type = "single_choice", -- 88
				required = true, -- 89
				allowOther = true, -- 90
				options = {{id = "relaxed", label = "轻松", recommended = true}, {id = "fast", label = "紧张", recommended = false}} -- 91
			}}}, -- 91
			createdAt = 1 -- 97
		}) or nil, -- 97
		hasActivePlan = false -- 99
	} -- 99
end -- 58
local services = { -- 102
	createSession = function() return { -- 103
		success = true, -- 103
		session = session() -- 103
	} end, -- 103
	getSession = function() return detail() end, -- 104
	setWorkMode = function() return {success = true} end, -- 105
	sendPrompt = function() return {success = true, sessionId = 91001, taskId = 92001} end, -- 106
	respondQuestionnaire = function(_sessionId, _questionnaireId, answers) -- 107
		respondedAnswers = answers -- 108
		questionnairePending = false -- 109
		status = "RUNNING" -- 110
		return {success = true, sessionId = 91001, taskId = 92001} -- 111
	end, -- 107
	stopSessionTask = function() -- 113
		stopCount = stopCount + 1 -- 114
		status = "STOPPED" -- 115
		return {success = true} -- 116
	end, -- 113
	getActiveLLMConfig = function() return {success = true, id = 94001, config = llmConfig} end, -- 118
	getLLMConfig = function() return {success = true, id = 94001, config = llmConfig} end, -- 119
	getLLMConfigSummaries = function() return {{id = 94001, name = "UI Test", model = "ui-test-model", active = true}} end -- 120
} -- 120
App.winSize = Size(390, 844) -- 123
thread(function() -- 124
	sleep(0.4) -- 125
	local preview = Path( -- 127
		Content.assetPath, -- 127
		"Script", -- 127
		"Dev", -- 127
		"Mobile", -- 127
		"Feed" -- 127
	) -- 127
	expect( -- 128
		Content:exist(preview .. ".lua"), -- 128
		"preview fixture is missing" -- 128
	) -- 128
	local host = startMobileRemix({ -- 129
		entry = {id = "remix-ui-test", title = "轨道花园", workDir = Content.assetPath, fileName = preview}, -- 130
		onBack = function() return nil end, -- 131
		onPlay = function(entry) -- 132
			expect(entry.fileName == preview, "wrong preview selected") -- 132
			playCount = playCount + 1 -- 132
		end, -- 132
		onProjectChanged = function() -- 133
			projectChangedCount = projectChangedCount + 1 -- 133
		end, -- 133
		services = services -- 134
	}) -- 134
	sleep(0.5) -- 136
	expect( -- 138
		findTagged(host, "remix-questionnaire") ~= nil, -- 138
		"questionnaire UI was not rendered" -- 138
	) -- 138
	expect( -- 139
		findTagged(host, "remix-stop") ~= nil and findTagged(host, "remix-send") == nil, -- 139
		"Questionnaire must retain only the shared Stop control" -- 139
	) -- 139
	expect( -- 140
		App:saveScreenshot("/tmp/dora-mobile-remix-questionnaire-ui") ~= "", -- 140
		"questionnaire screenshot failed" -- 140
	) -- 140
	sleep(0.25) -- 141
	local ____opt_0 = findTagged(host, "remix-question-submit") -- 141
	if ____opt_0 ~= nil then -- 141
		____opt_0:emit("Tapped") -- 143
	end -- 143
	expect(respondedAnswers == nil, "required questionnaire submitted without an answer") -- 144
	local option = findTagged(host, "remix-question-style-option-relaxed") -- 146
	expect(option ~= nil, "questionnaire choice was not rendered") -- 147
	if option ~= nil then -- 147
		option:emit("Tapped") -- 148
	end -- 148
	local ____opt_4 = findTagged(host, "remix-question-submit") -- 148
	if ____opt_4 ~= nil then -- 148
		____opt_4:emit("Tapped") -- 149
	end -- 149
	expect(respondedAnswers ~= nil, "questionnaire answer was not submitted") -- 150
	local ____expect_12 = expect -- 151
	local ____opt_8 = respondedAnswers and respondedAnswers[1] -- 151
	local ____opt_6 = ____opt_8 and ____opt_8.selectedOptionIds -- 151
	____expect_12((____opt_6 and ____opt_6[1]) == "relaxed", "questionnaire selected option mismatch") -- 151
	local stop = findTagged(host, "remix-stop") -- 153
	expect(stop ~= nil, "Stop action was not rendered after questionnaire resume") -- 154
	expect( -- 155
		findTagged(host, "remix-send") == nil and (stop and stop.width) == 32 and stop.height == 32 and stop.touchEnabled, -- 155
		"Stop must replace Send in its compact slot" -- 156
	) -- 156
	local stopPosition = stop.position -- 157
	if stop ~= nil then -- 157
		stop:emit("Tapped") -- 158
	end -- 158
	expect(stopCount == 1 and status == "STOPPED", "Stop action did not stop the Agent") -- 159
	projectFilesChanged = true -- 161
	status = "DONE" -- 162
	sleep(0.35) -- 163
	local play = findTagged(host, "remix-play") -- 164
	local send = findTagged(host, "remix-send") -- 165
	expect( -- 166
		send ~= nil and send.touchEnabled and send.width == 32 and send.height == 32 and send.x == stopPosition.x and send.y == stopPosition.y and not findTagged(host, "remix-stop"), -- 166
		"Send must reclaim the Stop slot after completion" -- 168
	) -- 168
	expect(play ~= nil and play.touchEnabled, "Play now action was not enabled for DONE state") -- 169
	expect( -- 170
		App:saveScreenshot("/tmp/dora-mobile-remix-done-ui") ~= "", -- 170
		"done screenshot failed" -- 170
	) -- 170
	sleep(0.25) -- 171
	if play ~= nil then -- 171
		play:emit("Tapped") -- 172
	end -- 172
	expect(playCount == 1, "Play now did not invoke the game callback") -- 173
	expect(projectChangedCount == 1, "Play now did not report changed project files exactly once") -- 174
	expect(not host.visible, "Remix host must hide before game launch") -- 175
	projectFilesChanged = false -- 177
	status = "STOPPED" -- 178
	local unchangedHost = startMobileRemix({ -- 179
		entry = {id = "remix-ui-unchanged", title = "未修改项目", workDir = Content.assetPath}, -- 180
		onBack = function() -- 181
			backCount = backCount + 1 -- 181
		end, -- 181
		onPlay = function() return nil end, -- 182
		onProjectChanged = function() -- 183
			projectChangedCount = projectChangedCount + 1 -- 183
		end, -- 183
		services = services -- 184
	}) -- 184
	sleep(0.2) -- 186
	local ____opt_19 = findTagged(unchangedHost, "remix-back") -- 186
	if ____opt_19 ~= nil then -- 186
		____opt_19:emit("Tapped") -- 187
	end -- 187
	expect(backCount == 1, "Back did not close the unchanged Remix session") -- 188
	expect(projectChangedCount == 1, "Unchanged Remix incorrectly reported project changes") -- 189
	Content:save(resultPath, "passed questionnaire=1 stop=1 play=1 unchangedBack=1\n") -- 191
	host:removeFromParent(true) -- 192
end) -- 124
return ____exports -- 124