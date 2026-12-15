-- [ts]: RemixModelTest.ts
local ____lualib = require("lualib_bundle") -- 1
local Error = ____lualib.Error -- 1
local RangeError = ____lualib.RangeError -- 1
local ReferenceError = ____lualib.ReferenceError -- 1
local SyntaxError = ____lualib.SyntaxError -- 1
local TypeError = ____lualib.TypeError -- 1
local URIError = ____lualib.URIError -- 1
local __TS__New = ____lualib.__TS__New -- 1
local __TS__ObjectAssign = ____lualib.__TS__ObjectAssign -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local Content = ____Dora.Content -- 1
local ____RemixModel = require("Dev.Mobile.RemixModel") -- 2
local buildQuestionnaireAnswers = ____RemixModel.buildQuestionnaireAnswers -- 3
local canLeaveRemix = ____RemixModel.canLeaveRemix -- 4
local canPlayRemix = ____RemixModel.canPlayRemix -- 5
local compactAgentActivity = ____RemixModel.compactAgentActivity -- 6
local isQuestionAnswered = ____RemixModel.isQuestionAnswered -- 7
local resolveRemixPhase = ____RemixModel.resolveRemixPhase -- 8
local resolveRemixThinkingStatus = ____RemixModel.resolveRemixThinkingStatus -- 9
local resolveRemixWorkMode = ____RemixModel.resolveRemixWorkMode -- 10
local resultPath = "/tmp/dora-mobile-remix-model.result" -- 14
local function expect(condition, message) -- 15
	if not condition then -- 15
		error( -- 15
			__TS__New(Error, message), -- 15
			0 -- 15
		) -- 15
	end -- 15
end -- 15
do -- 15
	local function ____catch(____error) -- 15
		Content:save( -- 78
			resultPath, -- 78
			"failed: " .. tostring(____error) -- 78
		) -- 78
	end -- 78
	local ____try, ____hasReturned = pcall(function() -- 78
		expect( -- 18
			resolveRemixWorkMode() == "code", -- 18
			"Missing session must default to code" -- 18
		) -- 18
		expect( -- 19
			resolveRemixWorkMode({kind = "main"}) == "code", -- 19
			"Missing preference must default to code" -- 19
		) -- 19
		expect( -- 20
			resolveRemixWorkMode({kind = "main", workMode = "invalid"}) == "code", -- 20
			"Invalid preference must default to code" -- 20
		) -- 20
		expect( -- 21
			resolveRemixWorkMode({kind = "main", workMode = "plan"}) == "plan", -- 21
			"Saved plan mode must be restored" -- 21
		) -- 21
		expect( -- 22
			resolveRemixWorkMode({kind = "main", workMode = "code"}) == "code", -- 22
			"Saved code mode must be restored" -- 22
		) -- 22
		expect( -- 23
			resolveRemixWorkMode({kind = "sub", workMode = "plan"}) == "code", -- 23
			"Sub sessions must match Web IDE code mode" -- 23
		) -- 23
		expect( -- 24
			resolveRemixPhase({status = "RUNNING", workMode = "plan", hasActivePlan = false}) == "planning", -- 24
			"plan phase mismatch" -- 24
		) -- 24
		expect( -- 25
			resolveRemixPhase({status = "DONE", workMode = "plan", hasActivePlan = true}) == "plan-ready", -- 25
			"plan-ready phase mismatch" -- 25
		) -- 25
		expect( -- 26
			resolveRemixPhase({status = "DONE", workMode = "plan", hasActivePlan = false}) == "plan-ready", -- 26
			"plan completion must not require a plan file" -- 26
		) -- 26
		expect( -- 27
			resolveRemixPhase({status = "IDLE", workMode = "plan", hasActivePlan = true}) == "idle", -- 27
			"old plan files must not gate a new request" -- 27
		) -- 27
		expect( -- 28
			resolveRemixPhase({status = "RUNNING", workMode = "code", hasActivePlan = true}) == "working", -- 28
			"code phase mismatch" -- 28
		) -- 28
		expect( -- 29
			resolveRemixPhase({status = "WAITING_USER", workMode = "plan", hasActivePlan = false}) == "waiting", -- 29
			"waiting phase mismatch" -- 29
		) -- 29
		expect( -- 30
			resolveRemixPhase({status = "FAILED", workMode = "code", hasActivePlan = true}) == "failed", -- 30
			"failed phase mismatch" -- 30
		) -- 30
		expect( -- 31
			resolveRemixPhase({status = "STOPPED", workMode = "code", hasActivePlan = true}) == "stopped", -- 31
			"stopped phase mismatch" -- 31
		) -- 31
		expect( -- 32
			resolveRemixPhase({status = "DONE", workMode = "code", hasActivePlan = false}) == "done", -- 32
			"done phase mismatch" -- 32
		) -- 32
		expect( -- 33
			resolveRemixPhase({status = "IDLE", workMode = "plan", hasActivePlan = false}) == "idle", -- 33
			"idle phase mismatch" -- 33
		) -- 33
		expect( -- 34
			not canLeaveRemix("RUNNING") and not canLeaveRemix("WAITING_USER"), -- 34
			"active session must block leaving" -- 34
		) -- 34
		expect( -- 35
			canLeaveRemix("STOPPED") and canLeaveRemix("FAILED") and canLeaveRemix("DONE"), -- 35
			"terminal session must allow leaving" -- 35
		) -- 35
		expect( -- 36
			canPlayRemix("DONE") and not canPlayRemix("RUNNING") and not canPlayRemix("STOPPED"), -- 36
			"play gate mismatch" -- 36
		) -- 36
		local textQuestion = { -- 38
			id = "name", -- 38
			prompt = "Name", -- 38
			type = "text", -- 38
			required = true, -- 38
			allowOther = false -- 38
		} -- 38
		local choiceQuestion = { -- 39
			id = "style", -- 40
			prompt = "Style", -- 41
			type = "single_choice", -- 42
			required = true, -- 43
			allowOther = true, -- 44
			options = {{id = "fast", label = "Fast"}, {id = "calm", label = "Calm"}} -- 45
		} -- 45
		local optionalQuestion = { -- 47
			id = "notes", -- 47
			prompt = "Notes", -- 47
			type = "text", -- 47
			required = false, -- 47
			allowOther = false -- 47
		} -- 47
		expect( -- 48
			not isQuestionAnswered(textQuestion, {}, "   "), -- 48
			"blank required text must be rejected" -- 48
		) -- 48
		expect( -- 49
			isQuestionAnswered(textQuestion, {}, " Dora "), -- 49
			"required text must be accepted" -- 49
		) -- 49
		expect( -- 50
			not isQuestionAnswered(choiceQuestion, {}, ""), -- 50
			"empty required choice must be rejected" -- 50
		) -- 50
		expect( -- 51
			isQuestionAnswered(choiceQuestion, {"fast"}, ""), -- 51
			"required choice must be accepted" -- 51
		) -- 51
		local answers = buildQuestionnaireAnswers({textQuestion, choiceQuestion, optionalQuestion}, {style = {"fast"}}, {name = " Dora ", notes = "   "}) -- 52
		expect(#answers == 3, "questionnaire answer count mismatch") -- 57
		expect(answers[1].status == "answered" and answers[1].text == "Dora", "text answer normalization mismatch") -- 58
		local ____temp_2 = answers[2].status == "answered" -- 59
		if ____temp_2 then -- 59
			local ____opt_0 = answers[2].selectedOptionIds -- 59
			____temp_2 = (____opt_0 and ____opt_0[1]) == "fast" -- 59
		end -- 59
		expect(____temp_2, "choice answer mismatch") -- 59
		expect(answers[3].status == "skipped", "optional blank answer must be skipped") -- 60
		expect( -- 62
			string.sub( -- 62
				compactAgentActivity("edit_file", "update player speed", false), -- 62
				1, -- 62
				12 -- 62
			) == "Editing game", -- 62
			"activity summary mismatch" -- 62
		) -- 62
		expect( -- 63
			compactAgentActivity("search_files", "", true) == "正在查找资料", -- 63
			"search activity label mismatch" -- 63
		) -- 63
		expect( -- 64
			compactAgentActivity("build", "", false) == "Validating game", -- 64
			"build activity label mismatch" -- 64
		) -- 64
		expect( -- 65
			compactAgentActivity("unknown", "", false) == "Working", -- 65
			"fallback activity label mismatch" -- 65
		) -- 65
		expect( -- 66
			compactAgentActivity("build", "", false, false) == "Validate game", -- 66
			"completed English activity label mismatch" -- 66
		) -- 66
		expect( -- 67
			compactAgentActivity("search_files", "", true, false) == "查找资料", -- 67
			"completed Chinese activity label mismatch" -- 67
		) -- 67
		expect( -- 68
			#compactAgentActivity( -- 68
				"read_file", -- 68
				string.rep( -- 68
					"x", -- 68
					math.floor(100) -- 68
				), -- 68
				false -- 68
			) == #"Reading project · " + 72, -- 68
			"activity reason must be truncated" -- 68
		) -- 68
		local thinkingStep = { -- 69
			id = 1, -- 69
			taskId = 7, -- 69
			step = 3, -- 69
			tool = "message", -- 69
			status = "RUNNING", -- 69
			reason = "", -- 70
			reasoningContent = "先分析布局\r\n再核对状态栏\n" -- 70
		} -- 70
		expect( -- 71
			resolveRemixThinkingStatus({thinkingStep}, 7) == "再核对状态栏", -- 71
			"thinking status must use the last non-empty line" -- 71
		) -- 71
		expect( -- 72
			resolveRemixThinkingStatus( -- 72
				{__TS__ObjectAssign({}, thinkingStep, {reason = "开始输出正文"})}, -- 72
				7 -- 72
			) == nil, -- 72
			"content output must restore the regular status" -- 72
		) -- 72
		expect( -- 73
			resolveRemixThinkingStatus( -- 73
				{__TS__ObjectAssign({}, thinkingStep, {status = "DONE"})}, -- 73
				7 -- 73
			) == nil, -- 73
			"completed step must restore the regular status" -- 73
		) -- 73
		expect( -- 74
			resolveRemixThinkingStatus( -- 74
				{ -- 74
					thinkingStep, -- 74
					__TS__ObjectAssign({}, thinkingStep, {id = 2, step = 4, reasoningContent = ""}) -- 74
				}, -- 74
				7 -- 74
			) == nil, -- 74
			"next loop must replace stale reasoning" -- 74
		) -- 74
		expect( -- 75
			resolveRemixThinkingStatus({thinkingStep}, 8) == nil, -- 75
			"other task reasoning must be ignored" -- 75
		) -- 75
		Content:save(resultPath, "passed") -- 76
	end) -- 76
	if not ____try then -- 76
		____catch(____hasReturned) -- 76
	end -- 76
end -- 76
return ____exports -- 76