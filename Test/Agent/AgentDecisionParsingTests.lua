-- [ts]: AgentDecisionParsingTests.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__ObjectKeys = ____lualib.__TS__ObjectKeys -- 1
local __TS__ArrayIsArray = ____lualib.__TS__ArrayIsArray -- 1
local __TS__ArrayMap = ____lualib.__TS__ArrayMap -- 1
local __TS__ArrayJoin = ____lualib.__TS__ArrayJoin -- 1
local ____exports = {} -- 1
local ____DecisionParsing = require("Agent.Runtime.DecisionParsing") -- 2
local classifyToolCallingTurnWithoutCalls = ____DecisionParsing.classifyToolCallingTurnWithoutCalls -- 3
local getDecisionPath = ____DecisionParsing.getDecisionPath -- 4
local parseDecisionObject = ____DecisionParsing.parseDecisionObject -- 5
local parseDecisionToolCall = ____DecisionParsing.parseDecisionToolCall -- 6
local parseToolCallArguments = ____DecisionParsing.parseToolCallArguments -- 7
local validateDecision = ____DecisionParsing.validateDecision -- 8
function ____exports.runAgentDecisionParsingTests() -- 18
	local passed = 0 -- 19
	local total = 0 -- 20
	local failures = {} -- 21
	local function check(condition, name) -- 22
		total = total + 1 -- 23
		if condition then -- 23
			passed = passed + 1 -- 24
		else -- 24
			failures[#failures + 1] = name -- 25
		end -- 25
	end -- 22
	local call = parseDecisionToolCall("edit_file", {path = "a.ts", old_str = "old", new_str = "new"}) -- 28
	check(call.success and call.tool == "edit_file" and call.params.path == "a.ts", "parse structured tool call") -- 29
	local emptyCall = parseDecisionToolCall("spawn_agent", nil) -- 30
	check( -- 31
		emptyCall.success and emptyCall.tool == "spawn_agent" and #__TS__ObjectKeys(emptyCall.params) == 0, -- 31
		"accept omitted arguments for listing" -- 31
	) -- 31
	local stringCall = parseDecisionToolCall("edit_file", "<tool_call><tool>edit_file</tool></tool_call>") -- 32
	check( -- 33
		not stringCall.success and (string.find(stringCall.message, "invalid edit_file arguments", nil, true) or 0) - 1 >= 0, -- 33
		"reject text in structured arguments" -- 33
	) -- 33
	local unknownCall = parseDecisionToolCall("unknown_tool", {}) -- 34
	check( -- 35
		not unknownCall.success and (string.find(unknownCall.message, "unknown tool", nil, true) or 0) - 1 >= 0, -- 35
		"reject unknown structured tool" -- 35
	) -- 35
	local decision = parseDecisionObject({tool = "read_file", reason = " inspect source ", params = {path = "a.ts"}}) -- 36
	check(decision.success and decision.reason == "inspect source" and decision.params.path == "a.ts", "retain normalized reason and parameters") -- 37
	local missingReason = parseDecisionObject({tool = "read_file", params = {}}) -- 38
	check( -- 39
		not missingReason.success and (string.find(missingReason.message, "requires top-level reason", nil, true) or 0) - 1 >= 0, -- 39
		"require reason for a decision" -- 39
	) -- 39
	local oldFinish = parseDecisionObject({tool = "finish", params = {message = "done"}}) -- 40
	check( -- 41
		not oldFinish.success and (string.find(oldFinish.message, "unknown tool", nil, true) or 0) - 1 >= 0, -- 41
		"reject retired finish tool" -- 41
	) -- 41
	local unknownDecision = parseDecisionObject({tool = "unknown", reason = "try", params = {}}) -- 42
	check( -- 43
		not unknownDecision.success and (string.find(unknownDecision.message, "unknown tool", nil, true) or 0) - 1 >= 0, -- 43
		"reject unknown decision tool" -- 43
	) -- 43
	local parsedArgs = parseToolCallArguments("grep_files", "{\"pattern\":\"needle\",\"caseSensitive\":true}") -- 45
	check(not (parsedArgs.success ~= nil) and parsedArgs.pattern == "needle" and parsedArgs.caseSensitive == true, "parse object tool-call arguments") -- 46
	local arrayArgs = parseToolCallArguments("grep_files", "[]") -- 52
	check(arrayArgs.success ~= nil and arrayArgs.success == false, "reject array tool-call arguments") -- 53
	local brokenArgs = parseToolCallArguments("grep_files", "{\"pattern\":") -- 54
	check(brokenArgs.success ~= nil and brokenArgs.success == false and brokenArgs.raw ~= nil, "retain invalid argument source") -- 55
	local validRead = validateDecision("read_file", {path = "a.ts", startLine = 2, endLine = 4}) -- 57
	check(validRead.success and validRead.params.path == "a.ts" and validRead.params.startLine == 2 and validRead.params.endLine == 4, "validate and normalize decision through registry") -- 58
	local batchRead = validateDecision("read_file", {reads = {{path = "a.ts"}, {path = "b.ts", startLine = -2}}}) -- 65
	check( -- 66
		batchRead.success and __TS__ArrayIsArray(batchRead.params.reads) and #batchRead.params.reads == 2, -- 67
		"accept and normalize batch read decision" -- 70
	) -- 70
	local mixedRead = validateDecision("read_file", {path = "a.ts", reads = {{path = "b.ts"}}}) -- 72
	check( -- 73
		mixedRead.success and __TS__ArrayJoin( -- 74
			__TS__ArrayMap( -- 75
				mixedRead.params.reads, -- 75
				function(____, item) return item.path end -- 75
			), -- 75
			"," -- 75
		) == "a.ts,b.ts", -- 75
		"accept and normalize mixed read decision forms" -- 76
	) -- 76
	check( -- 79
		getDecisionPath({path = " a.ts "}) == "a.ts", -- 79
		"read decision path" -- 79
	) -- 79
	check( -- 80
		getDecisionPath({target_file = " old.ts "}) == "old.ts", -- 80
		"delete decision path" -- 80
	) -- 80
	local lengthTurn = classifyToolCallingTurnWithoutCalls("main", "length", "partial output", "reasoning") -- 82
	check((lengthTurn and lengthTurn.success) == true and lengthTurn.kind == "continue" and lengthTurn.content == "partial output", "treat length as a successful loop continuation") -- 83
	local plainTextCompletion = classifyToolCallingTurnWithoutCalls("main", "stop", "  final answer  ", "reasoning") -- 87
	check((plainTextCompletion and plainTextCompletion.success) == true and plainTextCompletion.kind == "plain_text_completion" and plainTextCompletion.content == "final answer", "accept plain text completion") -- 88
	check( -- 92
		classifyToolCallingTurnWithoutCalls("main", "stop", "  ") == nil, -- 93
		"reject empty completion without a tool call" -- 94
	) -- 94
	local subPlainText = classifyToolCallingTurnWithoutCalls("sub", "stop", "done") -- 96
	check((subPlainText and subPlainText.success) == true and subPlainText.kind == "plain_text_completion" and subPlainText.content == "done", "accept sub-agent plain text completion for automatic handoff") -- 97
	return {success = #failures == 0, passed = passed, total = total, failures = failures} -- 102
end -- 18
function ____exports.printAgentDecisionParsingTestResult() -- 105
	local result = ____exports.runAgentDecisionParsingTests() -- 106
	print((((((("AGENT_DECISION_PARSING_TEST success=" .. tostring(result.success)) .. " passed=") .. tostring(result.passed)) .. " total=") .. tostring(result.total)) .. " failures=") .. table.concat(result.failures, "|")) -- 107
end -- 105
return ____exports -- 105