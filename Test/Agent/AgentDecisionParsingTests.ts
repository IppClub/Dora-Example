// @preview-file off clear
import {
	classifyToolCallingTurnWithoutCalls,
	getDecisionPath,
	parseDecisionObject,
	parseDecisionToolCall,
	parseToolCallArguments,
	validateDecision,
} from 'Agent/Runtime/DecisionParsing';

export interface AgentDecisionParsingTestResult {
	success: boolean;
	passed: number;
	total: number;
	failures: string[];
}

export function runAgentDecisionParsingTests(): AgentDecisionParsingTestResult {
	let passed = 0;
	let total = 0;
	const failures: string[] = [];
	function check(condition: boolean, name: string): void {
		total++;
		if (condition) passed++;
		else failures.push(name);
	}

	const call = parseDecisionToolCall("edit_file", { path: "a.ts", old_str: "old", new_str: "new" });
	check(call.success && call.tool === "edit_file" && call.params.path === "a.ts", "parse structured tool call");
	const emptyCall = parseDecisionToolCall("spawn_agent", undefined);
	check(emptyCall.success && emptyCall.tool === "spawn_agent" && Object.keys(emptyCall.params).length === 0, "accept omitted arguments for listing");
	const stringCall = parseDecisionToolCall("edit_file", "<tool_call><tool>edit_file</tool></tool_call>");
	check(!stringCall.success && stringCall.message.indexOf("invalid edit_file arguments") >= 0, "reject text in structured arguments");
	const unknownCall = parseDecisionToolCall("unknown_tool", {});
	check(!unknownCall.success && unknownCall.message.indexOf("unknown tool") >= 0, "reject unknown structured tool");
	const decision = parseDecisionObject({ tool: "read_file", reason: " inspect source ", params: { path: "a.ts" } });
	check(decision.success && decision.reason === "inspect source" && decision.params.path === "a.ts", "retain normalized reason and parameters");
	const missingReason = parseDecisionObject({ tool: "read_file", params: {} });
	check(!missingReason.success && missingReason.message.indexOf("requires top-level reason") >= 0, "require reason for a decision");
	const oldFinish = parseDecisionObject({ tool: "finish", params: { message: "done" } });
	check(!oldFinish.success && oldFinish.message.indexOf("unknown tool") >= 0, "reject retired finish tool");
	const unknownDecision = parseDecisionObject({ tool: "unknown", reason: "try", params: {} });
	check(!unknownDecision.success && unknownDecision.message.indexOf("unknown tool") >= 0, "reject unknown decision tool");

	const parsedArgs = parseToolCallArguments("grep_files", "{\"pattern\":\"needle\",\"caseSensitive\":true}");
	check(
		!("success" in parsedArgs)
		&& parsedArgs.pattern === "needle"
		&& parsedArgs.caseSensitive === true,
		"parse object tool-call arguments"
	);
	const arrayArgs = parseToolCallArguments("grep_files", "[]");
	check("success" in arrayArgs && arrayArgs.success === false, "reject array tool-call arguments");
	const brokenArgs = parseToolCallArguments("grep_files", "{\"pattern\":");
	check("success" in brokenArgs && brokenArgs.success === false && brokenArgs.raw !== undefined, "retain invalid argument source");

	const validRead = validateDecision("read_file", { path: "a.ts", startLine: 2, endLine: 4 });
	check(
		validRead.success
		&& validRead.params.path === "a.ts"
		&& validRead.params.startLine === 2
		&& validRead.params.endLine === 4,
		"validate and normalize decision through registry"
	);
	const batchRead = validateDecision("read_file", { reads: [{ path: "a.ts" }, { path: "b.ts", startLine: -2 }] });
	check(
		batchRead.success
		&& Array.isArray(batchRead.params.reads)
		&& (batchRead.params.reads as Record<string, unknown>[]).length === 2,
		"accept and normalize batch read decision"
	);
	const mixedRead = validateDecision("read_file", { path: "a.ts", reads: [{ path: "b.ts" }] });
	check(
		mixedRead.success
		&& (mixedRead.params.reads as Record<string, unknown>[]).map(item => item.path).join(",") === "a.ts,b.ts",
		"accept and normalize mixed read decision forms"
	);

	check(getDecisionPath({ path: " a.ts " }) === "a.ts", "read decision path");
	check(getDecisionPath({ target_file: " old.ts " }) === "old.ts", "delete decision path");

	const lengthTurn = classifyToolCallingTurnWithoutCalls("main", "length", "partial output", "reasoning");
	check(
		lengthTurn?.success === true && lengthTurn.kind === "continue" && lengthTurn.content === "partial output",
		"treat length as a successful loop continuation"
	);
	const plainTextCompletion = classifyToolCallingTurnWithoutCalls("main", "stop", "  final answer  ", "reasoning");
	check(
		plainTextCompletion?.success === true && plainTextCompletion.kind === "plain_text_completion" && plainTextCompletion.content === "final answer",
		"accept plain text completion"
	);
	check(
		classifyToolCallingTurnWithoutCalls("main", "stop", "  ") === undefined,
		"reject empty completion without a tool call"
	);
	const subPlainText = classifyToolCallingTurnWithoutCalls("sub", "stop", "done");
	check(
		subPlainText?.success === true && subPlainText.kind === "plain_text_completion" && subPlainText.content === "done",
		"accept sub-agent plain text completion for automatic handoff"
	);

	return { success: failures.length === 0, passed, total, failures };
}

export function printAgentDecisionParsingTestResult(): void {
	const result = runAgentDecisionParsingTests();
	print(`AGENT_DECISION_PARSING_TEST success=${result.success} passed=${result.passed} total=${result.total} failures=${result.failures.join("|")}`);
}
