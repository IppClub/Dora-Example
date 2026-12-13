-- [ts]: FeedCreateProjectTest.ts
local ____lualib = require("lualib_bundle") -- 1
local Error = ____lualib.Error -- 1
local RangeError = ____lualib.RangeError -- 1
local ReferenceError = ____lualib.ReferenceError -- 1
local SyntaxError = ____lualib.SyntaxError -- 1
local TypeError = ____lualib.TypeError -- 1
local URIError = ____lualib.URIError -- 1
local __TS__New = ____lualib.__TS__New -- 1
local __TS__ArrayForEach = ____lualib.__TS__ArrayForEach -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local App = ____Dora.App -- 1
local Content = ____Dora.Content -- 1
local Director = ____Dora.Director -- 1
local emit = ____Dora.emit -- 1
local Path = ____Dora.Path -- 1
local sleep = ____Dora.sleep -- 1
local thread = ____Dora.thread -- 1
local ____Feed = require("Dev.Mobile.Feed") -- 2
local startMobileFeed = ____Feed.startMobileFeed -- 2
local ____Remix = require("Dev.Mobile.Remix") -- 3
local startMobileRemix = ____Remix.startMobileRemix -- 3
local resultPath = Path(Content.writablePath, "dora-feed-create-project.result") -- 7
Content:save(resultPath, "running\n") -- 8
local function expect(condition, message) -- 10
	if condition then -- 10
		return -- 11
	end -- 11
	Content:save(resultPath, ("failed " .. message) .. "\n") -- 12
	error( -- 13
		__TS__New(Error, message), -- 13
		0 -- 13
	) -- 13
end -- 10
local function find(root, tag) -- 16
	if root.tag == tag then -- 16
		return root -- 17
	end -- 17
	local result -- 18
	root:eachChild(function(child) -- 19
		result = find(child, tag) -- 19
		return result ~= nil -- 19
	end) -- 19
	return result -- 20
end -- 16
thread(function() -- 23
	local ____local = {} -- 24
	local attempts = 0 -- 25
	local remixCount = 0 -- 26
	local remix -- 27
	local submit -- 28
	local sessions = 0 -- 29
	local sent = 0 -- 30
	local changed = 0 -- 31
	local root = "/workspace/New Game" -- 32
	local session = { -- 33
		id = 93101, -- 34
		projectRoot = root, -- 34
		title = "New Game", -- 34
		kind = "main", -- 34
		rootSessionId = 93101, -- 34
		memoryScope = "main", -- 35
		workMode = "code", -- 35
		status = "IDLE", -- 35
		createdAt = 1, -- 35
		updatedAt = 1 -- 35
	} -- 35
	local config = { -- 37
		url = "https://example.invalid", -- 37
		model = "test", -- 37
		apiKey = "test", -- 37
		contextWindow = 64000, -- 37
		temperature = 0.1, -- 37
		maxTokens = 1024, -- 37
		supportsFunctionCalling = true -- 37
	} -- 37
	local services = { -- 39
		createSession = function(path, title) -- 40
			expect(path == root and title == session.title, "Remix started a session for the wrong project") -- 41
			sessions = sessions + 1 -- 42
			return {success = true, session = session} -- 43
		end, -- 40
		getSession = function() return { -- 45
			success = true, -- 45
			session = session, -- 45
			messages = {}, -- 45
			steps = {}, -- 45
			checkpoints = {}, -- 45
			relatedSessions = {}, -- 45
			hasActivePlan = false -- 45
		} end, -- 45
		setWorkMode = function() return {success = true} end, -- 46
		sendPrompt = function(id, text) -- 47
			expect(id == session.id and text == "Start game", "first request lost its session or draft") -- 48
			sent = sent + 1 -- 49
			return {success = true, sessionId = id, taskId = 93102} -- 50
		end, -- 47
		respondQuestionnaire = function() -- 52
			error( -- 52
				__TS__New(Error, "Unexpected questionnaire"), -- 52
				0 -- 52
			) -- 52
		end, -- 52
		stopSessionTask = function() return nil end, -- 53
		getActiveLLMConfig = function() return {success = true, id = 93103, config = config} end, -- 54
		getLLMConfig = function() return {success = true, id = 93103, config = config} end, -- 55
		getLLMConfigSummaries = function() return {{id = 93103, name = "Test", model = "test", active = true}} end -- 56
	} -- 56
	local host -- 58
	host = startMobileFeed({ -- 59
		getDiscoverEntries = function() return {{id = "catalog", title = "Catalog", description = "", kind = "discover"}} end, -- 60
		getLocalEntries = function() return ____local end, -- 61
		onPlay = function() return nil end, -- 62
		onRemix = function(entry, createProject) -- 63
			remixCount = remixCount + 1 -- 64
			expect(entry.title == "New Game" and entry.id == "new-project" and not entry.workDir and not not createProject, "invalid pending project") -- 65
			if remixCount == 1 then -- 65
				if submit ~= nil then -- 65
					submit:emit("Tapped") -- 67
				end -- 67
			end -- 67
			host:emit("SuspendLocalUI") -- 68
			host.visible = false -- 69
			remix = startMobileRemix({ -- 70
				entry = entry, -- 71
				createProject = createProject, -- 71
				services = services, -- 71
				onPlay = function() -- 72
					error( -- 72
						__TS__New(Error, "Unexpected Play"), -- 72
						0 -- 72
					) -- 72
				end, -- 72
				onProjectChanged = function(project) -- 73
					expect(project.workDir == root and project.id == "new-game", "wrong created project") -- 74
					changed = changed + 1 -- 75
				end, -- 73
				onBack = function() -- 77
					host:emit("RestoreFeedEntry", entry) -- 78
					host.visible = true -- 79
					host:emit("ResumeLocalUI") -- 80
				end -- 77
			}) -- 77
		end, -- 63
		prepare = function() return nil end, -- 84
		createProject = function(name, language) -- 85
			expect(name == "New Game" and language == "typescript", "creation lost its name or language") -- 86
			attempts = attempts + 1 -- 87
			if attempts == 1 then -- 87
				return {success = false, error = "target-existed"} -- 88
			end -- 88
			local entry = { -- 89
				id = "new-game", -- 89
				title = name, -- 89
				description = "Local", -- 89
				kind = "local", -- 89
				fileName = root .. "/init", -- 89
				workDir = root -- 89
			} -- 89
			____local[#____local + 1] = entry -- 90
			return {success = true, entry = entry} -- 91
		end -- 85
	}) -- 85
	expect( -- 96
		find(host, "mobile-feed-card-catalog") ~= nil, -- 96
		"Discover fixture missing" -- 96
	) -- 96
	find(host, "mobile-feed-create"):emit("Tapped") -- 97
	expect( -- 98
		find(host, "mobile-project-create-sheet") ~= nil, -- 98
		"create sheet did not open" -- 98
	) -- 98
	find(host, "mobile-project-create-cancel"):emit("Tapped") -- 99
	expect( -- 100
		not find(host, "mobile-project-create-sheet") and not not find(host, "mobile-feed-card-catalog"), -- 100
		"cancel changed the Discover selection" -- 100
	) -- 100
	expect(attempts == 0 and remixCount == 0, "cancel created a draft") -- 101
	find(host, "mobile-feed-scene-toggle"):emit("Tapped") -- 102
	sleep(0.25) -- 103
	expect( -- 104
		not find(host, "mobile-feed-card-catalog") and not not find(host, "mobile-feed-create"), -- 104
		"empty Local feed has no create button" -- 104
	) -- 104
	find(host, "mobile-feed-create"):emit("Tapped") -- 106
	find(host, "mobile-project-create-input"):emit("TextInput", "New Game") -- 107
	submit = find(host, "mobile-project-create-submit") -- 108
	submit:emit("Tapped") -- 109
	expect( -- 110
		remixCount == 1 and not not remix and not find(host, "mobile-project-create-sheet"), -- 110
		"duplicate submission or draft handoff failed" -- 110
	) -- 110
	expect(attempts == 0 and sessions == 0 and #____local == 0, "project created before first request") -- 111
	local editor = remix -- 112
	find(editor, "remix-input"):emit("TextInput", "Start game") -- 113
	find(editor, "remix-send"):emit("Tapped") -- 114
	expect(attempts == 1 and sessions == 0 and sent == 0 and changed == 0, "failed creation leaked a session or request") -- 115
	expect( -- 116
		editor.visible and not not find(editor, "remix-error"), -- 116
		"recoverable creation failure not shown in Remix" -- 116
	) -- 116
	expect( -- 117
		find(editor, "remix-input-text").text == "Start game", -- 117
		"creation failure discarded the draft" -- 117
	) -- 117
	find(editor, "remix-send"):emit("Tapped") -- 119
	expect(attempts == 2 and remixCount == 1 and sent == 1 and sessions == 1 and changed == 1 and #____local == 1, "retry should create one project and send the original request once") -- 120
	expect( -- 122
		not find(editor, "remix-error"), -- 122
		"retry retained the creation error" -- 122
	) -- 122
	find(editor, "remix-back"):emit("Tapped") -- 123
	expect(host.visible and not editor.parent, "Back did not return from Remix") -- 124
	expect( -- 125
		find(host, "mobile-feed-card-new-game") ~= nil, -- 125
		"return from Remix lost the new project card" -- 125
	) -- 125
	expect( -- 126
		find(host, "mobile-feed-index") ~= nil, -- 126
		"refined Feed card has no compact index badge" -- 126
	) -- 126
	local ____opt_2 = find(host, "mobile-feed-create") -- 126
	if ____opt_2 ~= nil then -- 126
		____opt_2:emit("Tapped") -- 128
	end -- 128
	expect( -- 129
		find(host, "mobile-project-create-sheet") ~= nil, -- 129
		"create sheet did not reopen over an existing project" -- 129
	) -- 129
	sleep(0.35) -- 130
	expect( -- 131
		App:saveScreenshot("/tmp/dora-mobile-feed-create-sheet") ~= "", -- 131
		"create sheet screenshot failed" -- 131
	) -- 131
	sleep(0.3) -- 132
	local muted = {} -- 135
	local muteOtherBackHandlers -- 136
	muteOtherBackHandlers = function(node) -- 136
		if node ~= host then -- 136
			__TS__ArrayForEach( -- 137
				node:gslot("AppEvent") or ({}), -- 137
				function(____, slot) -- 137
					if slot.enabled then -- 137
						slot.enabled = false -- 138
						muted[#muted + 1] = slot -- 138
					end -- 138
				end -- 137
			) -- 137
		end -- 137
		node:eachChild(function(child) -- 140
			muteOtherBackHandlers(child) -- 140
			return false -- 140
		end) -- 140
	end -- 136
	muteOtherBackHandlers(Director.systemUI) -- 142
	muteOtherBackHandlers(Director.entry) -- 143
	emit("AppEvent", "BackButton") -- 144
	__TS__ArrayForEach( -- 145
		muted, -- 145
		function(____, slot) -- 145
			slot.enabled = true -- 145
		end -- 145
	) -- 145
	expect( -- 146
		find(host, "mobile-project-create-sheet") == nil, -- 146
		"Back did not close create sheet" -- 146
	) -- 146
	host:removeFromParent(true) -- 148
	sleep(0.05) -- 149
	Content:save(resultPath, "passed empty=1 cancel=1 reentry=1 recovery=1 success=1 restore=1 back=1\n") -- 150
end) -- 23
return ____exports -- 23