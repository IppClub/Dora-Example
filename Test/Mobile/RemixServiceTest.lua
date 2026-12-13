-- [ts]: RemixServiceTest.ts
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
local Director = ____Dora.Director -- 1
local Path = ____Dora.Path -- 1
local sleep = ____Dora.sleep -- 1
local thread = ____Dora.thread -- 1
local ____Session = require("Agent.Session") -- 2
local createSession = ____Session.createSession -- 2
local deleteSessionsByProjectRoot = ____Session.deleteSessionsByProjectRoot -- 2
local getSession = ____Session.getSession -- 2
local setWorkMode = ____Session.setWorkMode -- 2
local ____LLMSetup = require("Dev.Mobile.LLMSetup") -- 3
local hasMobileLLMConfig = ____LLMSetup.hasMobileLLMConfig -- 3
local isMobileLLMOpen = ____LLMSetup.isMobileLLMOpen -- 3
local ____Remix = require("Dev.Mobile.Remix") -- 4
local startMobileRemix = ____Remix.startMobileRemix -- 4
local projectRoot = Path( -- 7
	Content.writablePath, -- 7
	"mobile-remix-service-test-" .. tostring(App.runningTime) -- 7
) -- 7
local resultPath = Path(Content.writablePath, "dora-mobile-remix-service.result") -- 8
local function expect(condition, message) -- 9
	if not condition then -- 9
		error( -- 10
			__TS__New(Error, message), -- 10
			0 -- 10
		) -- 10
	end -- 10
end -- 9
local function findTagged(root, tag) -- 12
	if root.tag == tag then -- 12
		return root -- 13
	end -- 13
	local found -- 14
	root:eachChild(function(child) -- 15
		found = findTagged(child, tag) -- 15
		return found ~= nil -- 15
	end) -- 15
	return found -- 16
end -- 12
thread(function() -- 18
	if not Content:mkdir(projectRoot) then -- 18
		error( -- 19
			__TS__New(Error, "Cannot create test project"), -- 19
			0 -- 19
		) -- 19
	end -- 19
	local created = createSession(projectRoot, "Manual mode service test") -- 20
	if not created.success then -- 20
		error( -- 21
			__TS__New(Error, created.message), -- 21
			0 -- 21
		) -- 21
	end -- 21
	local sessionId = created.session.id -- 22
	expect(created.session.workMode == "code", "New session must use the Web IDE default code mode") -- 23
	expect( -- 26
		not isMobileLLMOpen(), -- 26
		"An unrelated configuration panel is already open" -- 26
	) -- 26
	local firstRun = not hasMobileLLMConfig() -- 27
	local host = startMobileRemix({ -- 28
		entry = {id = "remix-service-test", title = "Service regression", workDir = projectRoot}, -- 29
		onBack = function() return nil end, -- 30
		onPlay = function() return nil end -- 31
	}) -- 31
	sleep(0.5) -- 33
	if firstRun then -- 33
		local setup = findTagged(Director.systemUI, "mobile-llm-setup") -- 35
		if not setup then -- 35
			error( -- 36
				__TS__New(Error, "First-run configuration was not displayed"), -- 36
				0 -- 36
			) -- 36
		end -- 36
		local cancel = findTagged(setup, "mobile-llm-cancel") -- 37
		if not cancel then -- 37
			error( -- 38
				__TS__New(Error, "First-run configuration is missing Cancel"), -- 38
				0 -- 38
			) -- 38
		end -- 38
		cancel:emit("Tapped") -- 39
		do -- 39
			local i = 0 -- 40
			while i < 20 and isMobileLLMOpen() do -- 40
				sleep(0.025) -- 40
				i = i + 1 -- 40
			end -- 40
		end -- 40
		expect( -- 41
			not isMobileLLMOpen() and not setup.parent, -- 41
			"Configuration panel still intercepts mode switches" -- 41
		) -- 41
	end -- 41
	if not findTagged(host, "remix-scene") then -- 41
		error( -- 43
			__TS__New(Error, "Real service Remix scene did not render"), -- 43
			0 -- 43
		) -- 43
	end -- 43
	local input = findTagged(host, "remix-input") -- 44
	if not input then -- 44
		error( -- 45
			__TS__New(Error, "Missing Remix prompt input"), -- 45
			0 -- 45
		) -- 45
	end -- 45
	do -- 45
		findTagged(host, "remix-mode-plan"):emit("Tapped") -- 47
		local shared = getSession(sessionId) -- 48
		expect(shared.success and shared.session.workMode == "plan", "Mobile mode did not reach the shared Web IDE session") -- 49
		expect( -- 50
			setWorkMode(sessionId, "code").success, -- 50
			"Shared service could not select code" -- 50
		) -- 50
		sleep(0.35) -- 51
		expect( -- 52
			findTagged(host, "remix-input") == input, -- 52
			"External mode change replaced input" -- 52
		) -- 52
		findTagged(host, "remix-mode-plan"):emit("Tapped") -- 53
		shared = getSession(sessionId) -- 54
		expect(shared.success and shared.session.workMode == "plan" and #shared.messages == 0, "Mode change sent a prompt or diverged from shared session") -- 55
		for ____, text in ipairs({ -- 56
			"a", -- 56
			"b", -- 56
			"c", -- 56
			"中文", -- 56
			"🙂" -- 56
		}) do -- 56
			input:emit("TextInput", text) -- 56
		end -- 56
		if findTagged(host, "remix-input") ~= input then -- 56
			error( -- 57
				__TS__New(Error, "Typing replaced the IME node"), -- 57
				0 -- 57
			) -- 57
		end -- 57
		local label = findTagged(host, "remix-input-text") -- 58
		expect(label.text == "abc中文🙂", "Continuous text input lost characters") -- 59
		input:emit("KeyDown", "BackSpace") -- 60
		expect(label.text == "abc中文", "Backspace broke UTF-8 text") -- 61
		input:emit("TextEditing", "ni") -- 62
		expect(label.text == "abc中文ni", "Composition preview missing") -- 63
		input:emit("TextEditing", "nihao") -- 64
		expect(label.text == "abc中文nihao", "Composition preview duplicated") -- 65
		input:emit("TextInput", "你好") -- 66
		expect(label.text == "abc中文你好", "Composition commit duplicated preview") -- 67
		input:emit("TextEditing", "cancel") -- 68
		input:emit("TextEditing", "") -- 69
		expect(label.text == "abc中文你好", "Composition cancellation lost committed text") -- 70
		input:emit("TextEditing", "pending") -- 71
		host:emit("SuspendLocalUI") -- 72
		host.visible = false -- 73
		input:emit("TextInput", "blocked") -- 74
		host.visible = true -- 75
		host:emit("ResumeLocalUI") -- 76
		local resumedLabel = findTagged(host, "remix-input-text") -- 77
		expect(resumedLabel.text == "abc中文你好", "UI takeover lost draft or retained unfinished composition") -- 78
	end -- 78
	host:removeFromParent(true) -- 80
	local reopened = startMobileRemix({ -- 81
		entry = {id = "remix-service-test", title = "Service regression", workDir = projectRoot}, -- 81
		onBack = function() return nil end, -- 81
		onPlay = function() return nil end -- 81
	}) -- 81
	local saved = getSession(sessionId) -- 82
	expect(saved.success and saved.session.workMode == "plan", "Reopening changed saved mode") -- 83
	reopened:removeFromParent(true) -- 84
	deleteSessionsByProjectRoot(projectRoot) -- 85
	Content:remove(projectRoot) -- 86
	Content:save( -- 87
		resultPath, -- 87
		("passed realServices=1 scene=1 polling=1 input=1 firstRun=" .. tostring(firstRun and 1 or 0)) .. " suspendResumeDraft=1 sharedManualMode=1 savedMode=1 noPrompts=1\n" -- 87
	) -- 87
end) -- 18
return ____exports -- 18