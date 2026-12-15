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
local resultPath = Path(Content.writablePath, "dora-feed-create-project.result") -- 8
Content:save(resultPath, "running\n") -- 9
local function expect(condition, message) -- 11
	if condition then -- 11
		return -- 12
	end -- 12
	Content:save(resultPath, ("failed " .. message) .. "\n") -- 13
	error( -- 14
		__TS__New(Error, message), -- 14
		0 -- 14
	) -- 14
end -- 11
local function find(root, tag) -- 17
	if root.tag == tag then -- 17
		return root -- 18
	end -- 18
	local result -- 19
	root:eachChild(function(child) -- 20
		result = find(child, tag) -- 20
		return result ~= nil -- 20
	end) -- 20
	return result -- 21
end -- 17
thread(function() -- 24
	local ____local = {} -- 25
	local attempts = 0 -- 26
	local remixCount = 0 -- 27
	local remix -- 28
	local submit -- 29
	local sessions = 0 -- 30
	local sent = 0 -- 31
	local changed = 0 -- 32
	local root = "/workspace/New Game" -- 33
	local session = { -- 34
		id = 93101, -- 35
		projectRoot = root, -- 35
		title = "New Game", -- 35
		kind = "main", -- 35
		rootSessionId = 93101, -- 35
		memoryScope = "main", -- 36
		workMode = "code", -- 36
		status = "IDLE", -- 36
		createdAt = 1, -- 36
		updatedAt = 1 -- 36
	} -- 36
	local config = { -- 38
		url = "https://example.invalid", -- 38
		model = "test", -- 38
		apiKey = "test", -- 38
		contextWindow = 64000, -- 38
		temperature = 0.1, -- 38
		maxTokens = 1024 -- 38
	} -- 38
	local services = { -- 40
		createSession = function(path, title) -- 41
			expect(path == root and title == session.title, "Remix started a session for the wrong project") -- 42
			sessions = sessions + 1 -- 43
			return {success = true, session = session} -- 44
		end, -- 41
		getSession = function() return { -- 46
			success = true, -- 46
			session = session, -- 46
			messages = {}, -- 46
			steps = {}, -- 46
			checkpoints = {}, -- 46
			relatedSessions = {}, -- 46
			hasActivePlan = false -- 46
		} end, -- 46
		setWorkMode = function() return {success = true} end, -- 47
		sendPrompt = function(id, text) -- 48
			expect(id == session.id and text == "Start game", "first request lost its session or draft") -- 49
			sent = sent + 1 -- 50
			return {success = true, sessionId = id, taskId = 93102} -- 51
		end, -- 48
		respondQuestionnaire = function() -- 53
			error( -- 53
				__TS__New(Error, "Unexpected questionnaire"), -- 53
				0 -- 53
			) -- 53
		end, -- 53
		stopSessionTask = function() return nil end, -- 54
		getActiveLLMConfig = function() return {success = true, id = 93103, config = config} end, -- 55
		getLLMConfig = function() return {success = true, id = 93103, config = config} end, -- 56
		getLLMConfigSummaries = function() return {{id = 93103, name = "Test", model = "test", active = true}} end -- 57
	} -- 57
	local host -- 59
	host = startMobileFeed({ -- 60
		getDiscoverEntries = function() return {{id = "catalog", title = "Catalog", description = "", kind = "discover"}} end, -- 61
		getLocalEntries = function() return ____local end, -- 62
		onPlay = function() return nil end, -- 63
		onRemix = function(entry, createProject) -- 64
			remixCount = remixCount + 1 -- 65
			expect(entry.title == "New Game" and entry.id == "new-project" and not entry.workDir and not not createProject, "invalid pending project") -- 66
			if remixCount == 1 then -- 66
				if submit ~= nil then -- 66
					submit:emit("Tapped") -- 68
				end -- 68
			end -- 68
			host:emit("SuspendLocalUI") -- 69
			host.visible = false -- 70
			remix = startMobileRemix({ -- 71
				entry = entry, -- 72
				createProject = createProject, -- 72
				services = services, -- 72
				onPlay = function() -- 73
					error( -- 73
						__TS__New(Error, "Unexpected Play"), -- 73
						0 -- 73
					) -- 73
				end, -- 73
				onProjectChanged = function(project) -- 74
					expect(project.workDir == root and project.id == "new-game", "wrong created project") -- 75
					changed = changed + 1 -- 76
				end, -- 74
				onBack = function() -- 78
					host:emit("RestoreFeedEntry", entry) -- 79
					host.visible = true -- 80
					host:emit("ResumeLocalUI") -- 81
				end -- 78
			}) -- 78
		end, -- 64
		prepare = function() return nil end, -- 85
		createProject = function(name, language) -- 86
			expect(name == "New Game" and language == "typescript", "creation lost its name or language") -- 87
			attempts = attempts + 1 -- 88
			if attempts == 1 then -- 88
				return {success = false, error = "target-existed"} -- 89
			end -- 89
			local entry = { -- 90
				id = "new-game", -- 90
				title = name, -- 90
				description = "Local", -- 90
				kind = "local", -- 90
				fileName = root .. "/init", -- 90
				workDir = root -- 90
			} -- 90
			____local[#____local + 1] = entry -- 91
			return {success = true, entry = entry} -- 92
		end -- 86
	}) -- 86
	expect( -- 97
		find(host, "mobile-feed-card-catalog") ~= nil, -- 97
		"Discover fixture missing" -- 97
	) -- 97
	find(host, "mobile-feed-create"):emit("Tapped") -- 98
	expect( -- 99
		find(host, "mobile-project-create-sheet") ~= nil, -- 99
		"create sheet did not open" -- 99
	) -- 99
	find(host, "mobile-project-create-cancel"):emit("Tapped") -- 100
	expect( -- 101
		not find(host, "mobile-project-create-sheet") and not not find(host, "mobile-feed-card-catalog"), -- 101
		"cancel changed the Discover selection" -- 101
	) -- 101
	expect(attempts == 0 and remixCount == 0, "cancel created a draft") -- 102
	find(host, "mobile-feed-scene-toggle"):emit("Tapped") -- 103
	local scene = find(host, "mobile-feed-scene") -- 105
	expect( -- 106
		not find(scene, "mobile-feed-card-catalog"), -- 106
		"Discover card remained in the active Local scene" -- 106
	) -- 106
	local ____expect_4 = expect -- 107
	local ____opt_2 = find(scene, "mobile-feed-create") -- 107
	____expect_4((____opt_2 and ____opt_2.touchEnabled) == true, "Local header has no enabled create button") -- 107
	local create = find(scene, "mobile-empty-new") -- 108
	expect( -- 109
		(create and create.touchEnabled) == true and not not find(scene, "mobile-empty-import"), -- 109
		"empty Local actions missing" -- 109
	) -- 109
	create:emit("Tapped") -- 110
	expect( -- 111
		not find(host, "mobile-feed-card-catalog"), -- 111
		"stale Discover card survived the creation sheet rebuild" -- 111
	) -- 111
	find(host, "mobile-project-create-input"):emit("TextInput", "New Game") -- 112
	submit = find(host, "mobile-project-create-submit") -- 113
	submit:emit("Tapped") -- 114
	expect( -- 115
		remixCount == 1 and not not remix and not find(host, "mobile-project-create-sheet"), -- 115
		"duplicate submission or draft handoff failed" -- 115
	) -- 115
	expect(attempts == 0 and sessions == 0 and #____local == 0, "project created before first request") -- 116
	local editor = remix -- 117
	find(editor, "remix-input"):emit("TextInput", "Start game") -- 118
	find(editor, "remix-send"):emit("Tapped") -- 119
	expect(attempts == 1 and sessions == 0 and sent == 0 and changed == 0, "failed creation leaked a session or request") -- 120
	expect( -- 121
		editor.visible and not not find(editor, "remix-error"), -- 121
		"recoverable creation failure not shown in Remix" -- 121
	) -- 121
	expect( -- 122
		find(editor, "remix-input-text").text == "Start game", -- 122
		"creation failure discarded the draft" -- 122
	) -- 122
	find(editor, "remix-send"):emit("Tapped") -- 124
	expect(attempts == 2 and remixCount == 1 and sent == 1 and sessions == 1 and changed == 1 and #____local == 1, "retry should create one project and send the original request once") -- 125
	expect( -- 127
		not find(editor, "remix-error"), -- 127
		"retry retained the creation error" -- 127
	) -- 127
	find(editor, "remix-back"):emit("Tapped") -- 128
	expect(host.visible and not editor.parent, "Back did not return from Remix") -- 129
	expect( -- 130
		find(host, "mobile-feed-card-new-game") ~= nil, -- 130
		"return from Remix lost the new project card" -- 130
	) -- 130
	expect( -- 131
		find(host, "mobile-feed-index") ~= nil, -- 131
		"refined Feed card has no compact index badge" -- 131
	) -- 131
	local ____opt_7 = find(host, "mobile-feed-create") -- 131
	if ____opt_7 ~= nil then -- 131
		____opt_7:emit("Tapped") -- 133
	end -- 133
	expect( -- 134
		find(host, "mobile-project-create-sheet") ~= nil, -- 134
		"create sheet did not reopen over an existing project" -- 134
	) -- 134
	sleep(0.35) -- 135
	expect( -- 136
		App:saveScreenshot("/tmp/dora-mobile-feed-create-sheet") ~= "", -- 136
		"create sheet screenshot failed" -- 136
	) -- 136
	sleep(0.3) -- 137
	local muted = {} -- 140
	local muteOtherBackHandlers -- 141
	muteOtherBackHandlers = function(node) -- 141
		if node ~= host then -- 141
			__TS__ArrayForEach( -- 142
				node:gslot("AppEvent") or ({}), -- 142
				function(____, slot) -- 142
					if slot.enabled then -- 142
						slot.enabled = false -- 143
						muted[#muted + 1] = slot -- 143
					end -- 143
				end -- 142
			) -- 142
		end -- 142
		node:eachChild(function(child) -- 145
			muteOtherBackHandlers(child) -- 145
			return false -- 145
		end) -- 145
	end -- 141
	muteOtherBackHandlers(Director.systemUI) -- 147
	muteOtherBackHandlers(Director.entry) -- 148
	emit("AppEvent", "BackButton") -- 149
	__TS__ArrayForEach( -- 150
		muted, -- 150
		function(____, slot) -- 150
			slot.enabled = true -- 150
		end -- 150
	) -- 150
	expect( -- 151
		find(host, "mobile-project-create-sheet") == nil, -- 151
		"Back did not close create sheet" -- 151
	) -- 151
	host:removeFromParent(true) -- 153
	sleep(0.05) -- 154
	Content:save(resultPath, "passed empty=1 cancel=1 reentry=1 recovery=1 success=1 restore=1 back=1\n") -- 155
end) -- 24
return ____exports -- 24