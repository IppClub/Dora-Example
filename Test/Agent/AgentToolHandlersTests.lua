-- [ts]: AgentToolHandlersTests.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__AsyncAwaiter = ____lualib.__TS__AsyncAwaiter -- 1
local __TS__Await = ____lualib.__TS__Await -- 1
local __TS__ArrayIsArray = ____lualib.__TS__ArrayIsArray -- 1
local __TS__ObjectAssign = ____lualib.__TS__ObjectAssign -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 2
local Content = ____Dora.Content -- 2
local Path = ____Dora.Path -- 2
local ____HistoryProjection = require("Agent.Runtime.HistoryProjection") -- 3
local sanitizeReadResultForHistory = ____HistoryProjection.sanitizeReadResultForHistory -- 3
local ____Executor = require("Agent.Tool.Executor") -- 4
local executeRegisteredAgentTool = ____Executor.executeRegisteredAgentTool -- 4
local ____Registry = require("Agent.Tool.Registry") -- 5
local getToolDefinition = ____Registry.getToolDefinition -- 5
local Tools = require("Agent.Tools") -- 6
function ____exports.runAgentToolHandlersTests(workDir, runNestedCommandTests) -- 16
	if runNestedCommandTests == nil then -- 16
		runNestedCommandTests = false -- 16
	end -- 16
	return __TS__AsyncAwaiter(function(____awaiter_resolve) -- 16
		local passed = 0 -- 17
		local total = 0 -- 18
		local failures = {} -- 19
		local function check(condition, name) -- 20
			total = total + 1 -- 21
			if condition then -- 21
				passed = passed + 1 -- 22
			else -- 22
				failures[#failures + 1] = name -- 23
			end -- 23
		end -- 20
		local function isTrue(value) -- 25
			return value == true -- 26
		end -- 25
		local stopToken = {stopped = false} -- 29
		local context = { -- 30
			sessionId = 10, -- 31
			taskId = 1, -- 32
			step = 1, -- 33
			workingDir = workDir, -- 34
			role = "main", -- 35
			workMode = "code", -- 36
			useChineseResponse = false, -- 37
			disabledAgentTools = {}, -- 38
			cancellation = { -- 39
				stopToken = stopToken, -- 40
				isCancelled = function() return stopToken.stopped end, -- 41
				reason = function() return nil end -- 42
			}, -- 42
			emitProgress = function() -- 44
			end, -- 44
			services = {}, -- 45
			workflow = {} -- 46
		} -- 46
		local schemaContext = {searchDoraDocLimitMax = 20} -- 48
		local migrated = { -- 49
			"read_file", -- 50
			"grep_files", -- 50
			"search_dora_doc", -- 50
			"build", -- 50
			"analyze_image", -- 50
			"execute_command", -- 51
			"edit_file", -- 51
			"write_file", -- 51
			"ask_user", -- 51
			"spawn_agent" -- 51
		} -- 51
		for ____, name in ipairs(migrated) do -- 53
			local ____check_2 = check -- 54
			local ____opt_0 = getToolDefinition(name) -- 54
			____check_2((____opt_0 and ____opt_0.handler) ~= nil, name .. " has registered handler") -- 54
		end -- 54
		check(#migrated == 10, "all executable registry tools have handlers") -- 56
		local read = __TS__Await(executeRegisteredAgentTool({tool = "read_file", input = {path = "README.md", startLine = 1, endLine = 3}, context = context, schemaContext = schemaContext})) -- 58
		check( -- 64
			read.output.success == true and type(read.output.content) == "string", -- 64
			"read_file returns content" -- 64
		) -- 64
		context.workflow.resumeNarrowReadMode = true -- 66
		local narrowRead = __TS__Await(executeRegisteredAgentTool({tool = "read_file", input = {path = "Test/Agent/AgentToolHandlersTests.ts", startLine = 1, endLine = 300}, context = context, schemaContext = schemaContext})) -- 67
		check(narrowRead.output.success == true and narrowRead.output.clipped == true and narrowRead.output.endLine == 160, "read_file preserves post-compression clipping") -- 73
		context.workflow.resumeNarrowReadMode = false -- 74
		local batchRead = __TS__Await(executeRegisteredAgentTool({tool = "read_file", input = {reads = {{path = "README.md", startLine = 1, endLine = 2}, {path = "README.zh-CN.md", startLine = 1, endLine = 2}}}, context = context, schemaContext = schemaContext})) -- 75
		local batchReadResults = batchRead.output.results -- 84
		check( -- 85
			batchRead.output.success == true and batchRead.output.mode == "batch" and batchRead.output.readCount == 2 and (batchReadResults and #batchReadResults) == 2 and type(batchReadResults[1].content) == "string", -- 86
			"read_file batch returns independent ordered results" -- 91
		) -- 91
		local partialBatchRead = __TS__Await(executeRegisteredAgentTool({tool = "read_file", input = {reads = {{path = "README.md", startLine = 1, endLine = 1}, {path = ".agent/definitely-missing-read-batch.tmp", startLine = 1, endLine = 1}}}, context = context, schemaContext = schemaContext})) -- 93
		check(partialBatchRead.output.success == false and partialBatchRead.output.partial == true and partialBatchRead.output.succeededReadCount == 1, "read_file batch preserves successful reads after a failure") -- 102
		local sanitizedBatchRead = sanitizeReadResultForHistory( -- 108
			"read_file", -- 108
			{ -- 108
				success = true, -- 109
				mode = "batch", -- 110
				results = {{ -- 111
					success = true, -- 111
					path = "large.ts", -- 111
					startLine = 1, -- 111
					endLine = 1, -- 111
					totalLines = 1, -- 111
					content = string.rep("x", 20000) -- 111
				}} -- 111
			} -- 111
		) -- 111
		local sanitizedResults = sanitizedBatchRead.results -- 113
		check(sanitizedResults[1].historyContentTruncated == true, "read_file batch history truncates each successful result") -- 114
		local glob = __TS__Await(executeRegisteredAgentTool({tool = "grep_files", input = {path = "Test/Agent", globs = {"**/*.ts"}, maxEntries = 5}, context = context, schemaContext = schemaContext})) -- 116
		check( -- 122
			glob.output.success == true and __TS__ArrayIsArray(glob.output.files), -- 122
			"grep_files without a pattern returns a file list" -- 122
		) -- 122
		local grep = __TS__Await(executeRegisteredAgentTool({tool = "grep_files", input = {path = "README.md", pattern = "Dora SSR", limit = 5}, context = context, schemaContext = schemaContext})) -- 124
		check( -- 130
			grep.output.success == true and type(grep.output.totalResults) == "number", -- 130
			"grep_files returns search result" -- 130
		) -- 130
		local beforeSearches = context.workflow.apiSearchesSinceBuild or 0 -- 132
		local doc = __TS__Await(executeRegisteredAgentTool({tool = "search_dora_doc", input = {pattern = "Node", docType = "dora-api", programmingLanguage = "ts", limit = 1}, context = context, schemaContext = schemaContext})) -- 133
		check(doc.output.success == true, "search_dora_doc returns result") -- 139
		check(context.workflow.apiSearchesSinceBuild == beforeSearches + 1, "search_dora_doc updates workflow counter") -- 140
		context.workflow.unbuiltEdits = true -- 142
		context.workflow.editsSinceBuild = 2 -- 143
		context.workflow.editedPathsSinceBuild = {"Test/Agent/JsonSchemaTests.ts"} -- 144
		context.workflow.freshProjectBuildPending = true -- 145
		local build = __TS__Await(executeRegisteredAgentTool({tool = "build", input = {paths = {"Test/Agent/JsonSchemaTests.ts"}}, context = context, schemaContext = schemaContext})) -- 146
		check(build.output.success == true, "build returns success") -- 152
		check( -- 153
			not isTrue(context.workflow.unbuiltEdits) and context.workflow.editsSinceBuild == 0 and isTrue(context.workflow.hasBuilt) and isTrue(context.workflow.lastBuildSucceeded) and not isTrue(context.workflow.freshProjectBuildPending), -- 154
			"build updates workflow state" -- 159
		) -- 159
		local singlePathBuild = __TS__Await(executeRegisteredAgentTool({tool = "build", input = {path = "Test/Agent/AgentToolBatchTests.ts"}, context = context, schemaContext = schemaContext})) -- 161
		check(singlePathBuild.output.success == true and singlePathBuild.output.mode == "batch" and singlePathBuild.output.buildCount == 1, "build normalizes a historical single path into the batch executor") -- 167
		local batchBuild = __TS__Await(executeRegisteredAgentTool({tool = "build", input = {paths = {"Test/Agent/AgentToolBatchTests.ts", "Test/Agent/AgentToolRegistryTests.ts"}}, context = context, schemaContext = schemaContext})) -- 173
		check(batchBuild.output.success == true and batchBuild.output.mode == "batch" and batchBuild.output.buildCount == 2 and batchBuild.output.succeededBuildCount == 2, "build runs ordered targets and returns per-target results") -- 179
		local retiredFetch = __TS__Await(executeRegisteredAgentTool({tool = "fetch_url", input = {}, context = context, schemaContext = schemaContext})) -- 186
		check(retiredFetch.output.code == "UNKNOWN_TOOL", "executor rejects a retired tool") -- 192
		if runNestedCommandTests then -- 192
			context.workflow.failedTestNeedsBuild = true -- 195
			context.workflow.failedTestHasSourceEdit = true -- 196
			local commandPass = __TS__Await(executeRegisteredAgentTool({tool = "execute_command", input = {mode = "lua", code = "print('passed')", timeoutSeconds = 5}, context = context, schemaContext = schemaContext})) -- 197
			check(commandPass.output.success == true, "execute_command runs Lua") -- 203
			check( -- 204
				not isTrue(context.workflow.failedTestNeedsBuild) and not isTrue(context.workflow.failedTestHasSourceEdit), -- 204
				"Lua passed marker clears deterministic failure state" -- 204
			) -- 204
			local commandFail = __TS__Await(executeRegisteredAgentTool({tool = "execute_command", input = {mode = "lua", code = "print('failed: 1')", timeoutSeconds = 5}, context = context, schemaContext = schemaContext})) -- 206
			check(commandFail.output.success == false and commandFail.output.code == "TEST_FAILED", "execute_command surfaces a failed Lua test") -- 212
			check( -- 213
				isTrue(context.workflow.failedTestNeedsBuild) and not isTrue(context.workflow.failedTestHasSourceEdit), -- 213
				"Lua failed marker sets deterministic failure state" -- 213
			) -- 213
		end -- 213
		local createdTask = Tools.createTask("AgentToolHandlersTests R5", "code") -- 216
		check(createdTask.success == true, "create isolated checkpoint task") -- 217
		if createdTask.success then -- 217
			context.taskId = createdTask.taskId -- 219
			local runId = (tostring(createdTask.taskId) .. "-") .. tostring(os.time()) -- 220
			local testPath = (".agent/r5-runtime-" .. runId) .. ".tmp" -- 221
			local create = __TS__Await(executeRegisteredAgentTool({tool = "write_file", input = {path = testPath, new_str = "alpha\nbeta\n"}, context = context, schemaContext = schemaContext})) -- 222
			check( -- 228
				create.output.success == true and create.output.mode == "create" and type(create.output.checkpointId) == "number", -- 228
				"write_file creates checkpointed file" -- 228
			) -- 228
			local replace = __TS__Await(executeRegisteredAgentTool({tool = "edit_file", input = {path = testPath, old_str = "beta", new_str = "gamma"}, context = context, schemaContext = schemaContext})) -- 229
			local readEdited = Tools.readFileRaw(workDir, testPath) -- 235
			check( -- 236
				replace.output.success == true and replace.output.mode == "replace" and readEdited.success and (string.find(readEdited.content, "gamma", nil, true) or 0) - 1 >= 0, -- 236
				"edit_file replaces exact text" -- 236
			) -- 236
			local batchPathA = (".agent/r5-batch-a-" .. runId) .. ".tmp" -- 237
			local batchPathB = (".agent/r5-batch-b-" .. runId) .. ".tmp" -- 238
			local seededA = Content:save( -- 239
				Path(workDir, batchPathA), -- 239
				"seed A\none\n" -- 239
			) -- 239
			local seededB = Content:save( -- 240
				Path(workDir, batchPathB), -- 240
				"seed B\n" -- 240
			) -- 240
			check(seededA and seededB, "prepare files for batch anchor edits") -- 241
			local batch = __TS__Await(executeRegisteredAgentTool({tool = "edit_file", input = {edits = {{path = batchPathA, old_str = "seed A", new_str = "alpha"}, {path = batchPathB, old_str = "seed B", new_str = "beta"}, {path = batchPathA, old_str = "alpha", new_str = "ALPHA"}, {path = batchPathA, old_str = "one", new_str = "ONE"}}}, context = context, schemaContext = schemaContext})) -- 242
			local batchA = Tools.readFileRaw(workDir, batchPathA) -- 255
			local batchB = Tools.readFileRaw(workDir, batchPathB) -- 256
			check( -- 257
				batch.output.success == true and batch.output.mode == "batch" and batch.output.operationCount == 4 and batch.output.fileCount == 2 and type(batch.output.checkpointId) == "number" and batchA.success and batchA.content == "ALPHA\nONE\n" and batchB.success and batchB.content == "beta\n", -- 258
				"edit_file batch stages ordered same-file edits and commits multiple files once" -- 265
			) -- 265
			local commonPathBatch = __TS__Await(executeRegisteredAgentTool({tool = "edit_file", input = {path = batchPathA, edits = {{old_str = "ALPHA", new_str = "alpha"}, {old_str = "ONE", new_str = "one"}}}, context = context, schemaContext = schemaContext})) -- 267
			local commonPathA = Tools.readFileRaw(workDir, batchPathA) -- 279
			check(commonPathBatch.output.success == true and commonPathBatch.output.succeededOperationCount == 2 and commonPathA.success and commonPathA.content == "alpha\none\n", "edit_file batch accepts a top-level default path") -- 280
			local partialFailure = __TS__Await(executeRegisteredAgentTool({tool = "edit_file", input = {edits = {{path = batchPathA, old_str = "alpha", new_str = "CHANGED"}, {path = batchPathB, old_str = "missing", new_str = "never"}}}, context = context, schemaContext = schemaContext})) -- 286
			local partiallyChangedA = Tools.readFileRaw(workDir, batchPathA) -- 297
			local preservedB = Tools.readFileRaw(workDir, batchPathB) -- 298
			check(partialFailure.output.success == true and partialFailure.output.partial == true and partialFailure.output.succeededOperationCount == 1 and partialFailure.output.failedOperationCount == 1 and partiallyChangedA.success and partiallyChangedA.content == "CHANGED\none\n" and preservedB.success and preservedB.content == "beta\n", "edit_file batch retains successful replacements when another entry fails") -- 299
			local planBatchPath = (".agent/plan/r5-batch-" .. runId) .. ".tmp" -- 308
			local deniedPlanBatchPath = (".agent/r5-plan-denied-" .. runId) .. ".tmp" -- 309
			local seededPlan = __TS__Await(executeRegisteredAgentTool({ -- 310
				tool = "write_file", -- 311
				input = {path = planBatchPath, new_str = "plan draft"}, -- 312
				context = __TS__ObjectAssign({}, context, {workMode = "plan"}), -- 313
				schemaContext = schemaContext -- 314
			})) -- 314
			check(seededPlan.output.success == true, "prepare editable Plan document") -- 316
			local planBatch = __TS__Await(executeRegisteredAgentTool({ -- 317
				tool = "edit_file", -- 318
				input = {edits = {{path = planBatchPath, old_str = "draft", new_str = "ready"}, {path = deniedPlanBatchPath, old_str = "draft", new_str = "denied"}}}, -- 319
				context = __TS__ObjectAssign({}, context, {workMode = "plan"}), -- 325
				schemaContext = schemaContext -- 326
			})) -- 326
			local planFile = Tools.readFileRaw(workDir, planBatchPath) -- 328
			local planResults = planBatch.output.results -- 329
			check( -- 330
				planBatch.output.success == true and planBatch.output.partial == true and planFile.success and planFile.content == "plan ready" and (planResults and planResults[2].code) == "PLAN_PATH_DENIED" and not Tools.readFileRaw(workDir, deniedPlanBatchPath).success, -- 331
				"edit_file Plan batch commits allowed entries and skips denied paths" -- 336
			) -- 336
			for ____, batchPath in ipairs({batchPathA, batchPathB, planBatchPath}) do -- 338
				local cleanup = __TS__Await(executeRegisteredAgentTool({ -- 339
					tool = "edit_file", -- 340
					input = {path = batchPath, delete = true}, -- 341
					context = batchPath == planBatchPath and __TS__ObjectAssign({}, context, {workMode = "plan"}) or context, -- 342
					schemaContext = schemaContext -- 343
				})) -- 343
				check(cleanup.output.success == true, "clean batch test file " .. batchPath) -- 345
			end -- 345
			local remove = __TS__Await(executeRegisteredAgentTool({tool = "edit_file", input = {path = testPath, delete = true}, context = context, schemaContext = schemaContext})) -- 347
			check( -- 353
				remove.output.success == true and remove.output.mode == "delete" and type(remove.output.checkpointId) == "number", -- 353
				"edit_file deletion creates a checkpoint and removes the file" -- 353
			) -- 353
			check( -- 354
				not Tools.readFileRaw(workDir, testPath).success, -- 354
				"edit_file removed isolated test file" -- 354
			) -- 354
			check( -- 355
				isTrue(context.workflow.unbuiltEdits) and (context.workflow.editsSinceBuild or 0) == 12, -- 355
				"file side effects count only successful batch operations" -- 355
			) -- 355
			Tools.setTaskStatus(createdTask.taskId, "DONE") -- 356
		end -- 356
		local publishedStep = 0 -- 359
		context.services.publishQuestionnaire = function(____, request) -- 360
			return __TS__AsyncAwaiter(function(____awaiter_resolve) -- 360
				publishedStep = request.step -- 361
				return ____awaiter_resolve(nil, {success = true, questionnaireId = 77}) -- 361
			end) -- 361
		end -- 360
		local ask = __TS__Await(executeRegisteredAgentTool({ -- 364
			tool = "ask_user", -- 365
			input = {title = "Choose", questions = {{id = "mode", prompt = "Mode?", type = "single_choice", options = {{id = "a", label = "A"}, {id = "b", label = "B"}}}}}, -- 366
			context = __TS__ObjectAssign({}, context, {workMode = "plan"}), -- 370
			schemaContext = schemaContext -- 371
		})) -- 371
		local ____check_10 = check -- 373
		local ____temp_9 = ask.output.success == true -- 373
		if ____temp_9 then -- 373
			local ____opt_7 = ask.control -- 373
			____temp_9 = (____opt_7 and ____opt_7.waitForUser) == true -- 373
		end -- 373
		____check_10(____temp_9 and ask.control.questionnaireId == 77, "ask_user publishes structured wait control") -- 373
		check(publishedStep == context.step and context.workflow.waitingQuestionnaireId == 77, "ask_user updates waiting workflow state") -- 374
		context.services.listSubAgents = function(____, request) return __TS__AsyncAwaiter(function(____awaiter_resolve) -- 376
			return ____awaiter_resolve(nil, { -- 376
				success = true, -- 377
				rootSessionId = request.sessionId, -- 378
				maxConcurrent = 4, -- 379
				status = request.status or "active_or_recent", -- 380
				limit = request.limit or 5, -- 381
				offset = request.offset or 0, -- 382
				hasMore = false, -- 383
				sessions = {} -- 384
			}) -- 384
		end) end -- 384
		local listed = __TS__Await(executeRegisteredAgentTool({tool = "spawn_agent", input = {status = "running", limit = 3, offset = 0}, context = context, schemaContext = schemaContext})) -- 386
		check(listed.output.success == true and listed.output.status == "running" and listed.output.limit == 3, "spawn_agent listing uses the restricted service") -- 392
		local inheritedDisabled = {} -- 394
		context.disabledAgentTools = {"analyze_image"} -- 395
		context.services.spawnSubAgent = function(____, request) -- 396
			return __TS__AsyncAwaiter(function(____awaiter_resolve) -- 396
				inheritedDisabled = request.disabledAgentTools or ({}) -- 397
				return ____awaiter_resolve(nil, {success = true, sessionId = 11, taskId = 12, title = request.title}) -- 397
			end) -- 397
		end -- 396
		local spawn = __TS__Await(executeRegisteredAgentTool({tool = "spawn_agent", input = {title = "Worker", prompt = "Do bounded work", filesHint = {"a.ts"}}, context = context, schemaContext = schemaContext})) -- 400
		local ____check_14 = check -- 406
		local ____temp_13 = spawn.output.success == true -- 406
		if ____temp_13 then -- 406
			local ____opt_11 = spawn.control -- 406
			____temp_13 = (____opt_11 and ____opt_11.spawnedSubAgent) == true -- 406
		end -- 406
		____check_14(____temp_13 and context.workflow.hasSpawnedSubAgentThisTask == true, "spawn_agent dispatch returns asynchronous control") -- 406
		check( -- 407
			table.concat(inheritedDisabled, ",") == "analyze_image", -- 407
			"spawn_agent inherits disabled tools" -- 407
		) -- 407
		local repeatedListing = __TS__Await(executeRegisteredAgentTool({tool = "spawn_agent", input = {status = "running"}, context = context, schemaContext = schemaContext})) -- 408
		check( -- 414
			repeatedListing.output.success == false and type(repeatedListing.output.message) == "string" and (string.find(repeatedListing.output.message, "asynchronously", nil, true) or 0) - 1 >= 0, -- 414
			"spawn_agent rejects polling after dispatch" -- 414
		) -- 414
		return ____awaiter_resolve(nil, {success = #failures == 0, passed = passed, total = total, failures = failures}) -- 414
	end) -- 414
end -- 16
function ____exports.printAgentToolHandlersTestResult(workDir) -- 419
	if workDir == nil then -- 419
		workDir = Path(Content.writablePath, "Dora-Example") -- 419
	end -- 419
	local ____self_15 = ____exports.runAgentToolHandlersTests(workDir) -- 419
	____self_15["then"]( -- 419
		____self_15, -- 419
		function(____, result) return print((((((("AGENT_TOOL_HANDLERS_TEST success=" .. tostring(result.success)) .. " passed=") .. tostring(result.passed)) .. " total=") .. tostring(result.total)) .. " failures=") .. table.concat(result.failures, "|")) end, -- 421
		function(____, ____error) return print("AGENT_TOOL_HANDLERS_TEST rejected=" .. tostring(____error)) end -- 422
	) -- 422
end -- 419
return ____exports -- 419