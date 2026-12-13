-- [ts]: RemixQuestionnaireTest.ts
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
local Content = ____Dora.Content -- 1
local Path = ____Dora.Path -- 1
local Vec2 = ____Dora.Vec2 -- 1
local sleep = ____Dora.sleep -- 1
local thread = ____Dora.thread -- 1
local ____Remix = require("Dev.Mobile.Remix") -- 2
local startMobileRemix = ____Remix.startMobileRemix -- 2
local ____RemixModel = require("Dev.Mobile.RemixModel") -- 3
local buildQuestionnaireAnswers = ____RemixModel.buildQuestionnaireAnswers -- 3
local function find(root, tag) -- 8
	if root.tag == tag then -- 8
		return root -- 9
	end -- 9
	local result -- 10
	root:eachChild(function(child) -- 11
		result = find(child, tag) -- 11
		return result ~= nil -- 11
	end) -- 11
	return result -- 12
end -- 8
thread(function() -- 15
	local marker = Path(Content.appPath, "mobile-remix-questionnaire-test.result") -- 16
	local host -- 17
	Content:save(marker, "running") -- 18
	do -- 18
		local function ____catch(e) -- 18
			Content:save( -- 90
				marker, -- 90
				"failed: " .. tostring(e) -- 90
			) -- 90
		end -- 90
		local ____try, ____hasReturned = pcall(function() -- 90
			local session = { -- 20
				id = 1, -- 21
				status = "WAITING_USER", -- 21
				workMode = "plan", -- 21
				kind = "main", -- 21
				rootSessionId = 1, -- 21
				memoryScope = "main", -- 22
				title = "Layout test", -- 22
				projectRoot = Content.writablePath, -- 22
				currentTaskId = 2, -- 23
				currentTaskStatus = "WAITING_USER", -- 23
				createdAt = 1, -- 23
				updatedAt = 1 -- 23
			} -- 23
			local submitted -- 25
			local questions = {{ -- 26
				id = "layout", -- 27
				prompt = "First line of the question\nSecond line of the question\nThird line of the question", -- 28
				type = "single_choice", -- 29
				required = false, -- 30
				allowOther = false, -- 31
				options = {{id = "first", label = "First option"}} -- 32
			}} -- 32
			local detail = { -- 34
				success = true, -- 35
				session = session, -- 36
				messages = {}, -- 37
				relatedSessions = {}, -- 38
				checkpoints = {}, -- 39
				steps = {}, -- 40
				hasActivePlan = false, -- 41
				pendingQuestionnaire = { -- 42
					id = 3, -- 43
					sessionId = 1, -- 43
					taskId = 2, -- 43
					step = 1, -- 43
					status = "PENDING", -- 43
					createdAt = 1, -- 43
					schema = {title = "Layout test", questions = questions} -- 44
				} -- 44
			} -- 44
			local services = { -- 50
				createSession = function() return {success = true, session = session} end, -- 51
				getSession = function() return detail end, -- 52
				setWorkMode = function() return {success = true} end, -- 53
				sendPrompt = function() -- 54
					error( -- 54
						__TS__New(Error, "Skip sent a prompt"), -- 54
						0 -- 54
					) -- 54
				end, -- 54
				respondQuestionnaire = function(id, questionId, answers) -- 55
					assert(id == session.id and questionId == 3 and not submitted, "wrong or repeated questionnaire response") -- 56
					submitted = answers -- 57
					return {success = true, sessionId = id, taskId = 2} -- 58
				end, -- 55
				stopSessionTask = function() return nil end, -- 60
				getActiveLLMConfig = function() return {success = false, message = "not needed"} end, -- 61
				getLLMConfig = function() return {success = false, message = "not needed"} end, -- 62
				getLLMConfigSummaries = function() return {{id = 1, name = "Test", model = "test", active = true}} end -- 63
			} -- 63
			host = startMobileRemix({ -- 65
				entry = {id = "layout", title = "Layout test", workDir = Content.writablePath}, -- 66
				onBack = function() -- 67
				end, -- 67
				onPlay = function() -- 68
				end, -- 68
				services = services -- 69
			}) -- 69
			sleep() -- 71
			local scroll = find(host, "remix-question-scroll") -- 72
			if not scroll then -- 72
				error( -- 73
					__TS__New(Error, "questionnaire scroll area was not rendered"), -- 73
					0 -- 73
				) -- 73
			end -- 73
			local prompt = find(scroll, "remix-question-prompt") -- 74
			local option = find(scroll, "remix-question-layout-option-first") -- 75
			if not prompt or not option then -- 75
				error( -- 76
					__TS__New(Error, "questionnaire nodes were not rendered"), -- 76
					0 -- 76
				) -- 76
			end -- 76
			assert(prompt.text == questions[1].prompt and prompt.height > 32, "multi-line prompt was truncated") -- 77
			local promptBottom = scroll:convertToNodeSpace(prompt:convertToWorldSpace(Vec2.zero)).y -- 79
			local optionTop = scroll:convertToNodeSpace(option:convertToWorldSpace(Vec2(0, option.height))).y -- 80
			local gap = promptBottom - optionTop -- 81
			assert( -- 82
				math.abs(gap - 16) < 0.5, -- 82
				"multi-line prompt gap should be 16: " .. tostring(gap) -- 82
			) -- 82
			local skip = find(host, "remix-question-skip") -- 83
			if not skip or not skip.touchEnabled then -- 83
				error( -- 84
					__TS__New(Error, "optional question did not render an enabled skip action"), -- 84
					0 -- 84
				) -- 84
			end -- 84
			skip:emit("Tapped") -- 85
			assert((submitted and #submitted) == 1 and submitted[1].questionId == "layout" and submitted[1].status == "skipped", "skip did not submit the optional answer") -- 86
			local answers = buildQuestionnaireAnswers(questions, {}, {}) -- 87
			assert(answers[1].questionId == "layout" and answers[1].status == "skipped", "empty optional answer was not serialized as skipped") -- 88
			Content:save( -- 89
				marker, -- 89
				("passed: multi-line prompt gap " .. tostring(gap)) .. "; optional question skipped" -- 89
			) -- 89
		end) -- 89
		if not ____try then -- 89
			____catch(____hasReturned) -- 89
		end -- 89
		do -- 89
			if host ~= nil then -- 89
				host:removeFromParent(true) -- 91
			end -- 91
		end -- 91
	end -- 91
end) -- 15
return ____exports -- 15