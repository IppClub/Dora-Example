// @preview-file off clear
import * as Registry from 'Agent/Tool/Registry';
import { compileJsonSchema } from 'Agent/Tool/JsonSchema';
import type { JsonSchema } from 'Agent/Tool/JsonSchema';
import type { AgentRole, AgentToolName, AgentWorkMode } from 'Agent/Tool/Types';

export interface AgentToolRegistryTestResult {
	success: boolean;
	passed: number;
	total: number;
	failures: string[];
}

export function runAgentToolRegistryTests(): AgentToolRegistryTestResult {
	let passed = 0;
	let total = 0;
	const failures: string[] = [];
	function check(condition: boolean, name: string): void {
		total++;
		if (condition) passed++;
		else failures.push(name);
	}

	const expectedNames: AgentToolName[] = [
		"context_handoff", "read_file", "edit_file", "write_file", "grep_files", "search_dora_doc",
		"build", "analyze_image", "execute_command", "spawn_agent", "ask_user",
	];
	check(Registry.AGENT_TOOL_DEFINITIONS.length === expectedNames.length, "registry contains 11 tools");
	for (const name of expectedNames) {
		check(Registry.isKnownToolName(name), `known tool ${name}`);
		check(Registry.getToolDefinition(name)?.name === name, `definition lookup ${name}`);
	}

	const seen: string[] = [];
	let schemasValid = true;
	for (const definition of Registry.AGENT_TOOL_DEFINITIONS) {
		if (seen.indexOf(definition.name) >= 0) schemasValid = false;
		seen.push(definition.name);
		if (!compileJsonSchema(definition.inputSchema({ searchDoraDocLimitMax: 20 })).success) schemasValid = false;
		if (!compileJsonSchema(definition.outputSchema).success) schemasValid = false;
	}
	check(schemasValid, "definitions are unique with valid input and output schemas");

	function names(role: AgentRole, workMode: AgentWorkMode): string {
		return Registry.getAllowedToolsForRole(role, { workMode }).join(",");
	}
	check(names("main", "code") === "context_handoff,read_file,edit_file,write_file,grep_files,search_dora_doc,build,analyze_image,execute_command,spawn_agent", "main code matrix");
	check(names("main", "plan") === "context_handoff,read_file,edit_file,write_file,grep_files,search_dora_doc,analyze_image,ask_user", "main plan matrix");
	check(names("sub", "code") === "read_file,edit_file,write_file,grep_files,search_dora_doc,build,analyze_image,execute_command", "sub code matrix");
	check(names("sub", "plan") === "read_file,edit_file,write_file,grep_files,search_dora_doc,analyze_image", "sub plan matrix");
	check(Registry.getAllowedToolsForRole("main", { workMode: "code", disabledAgentTools: ["build"] }).indexOf("build") < 0, "disabled tool removed");
	const handled = expectedNames.filter(name => Registry.getToolDefinition(name)?.handler !== undefined);
	check(handled.join(",") === expectedNames.filter(name => name !== "context_handoff").join(","), "every executable registry tool has a handler");
	const grepValidator = Registry.getToolDefinition("grep_files")?.validateInput;
	const normalizedListing = grepValidator?.({ path: "Assets/Script/Lib/Agent", globs: ["**/*.ts"], maxEntries: 5 });
	check(normalizedListing?.success === true && normalizedListing.value.path === "Assets/Script/Lib/Agent" && normalizedListing.value.maxEntries === 5 && normalizedListing.value.pattern === undefined, "grep_files validator accepts file enumeration");

	const parallel = expectedNames.filter(name => Registry.canRunToolInParallel(name));
	check(parallel.join(",") === "read_file,grep_files,search_dora_doc", "parallel-safe matrix");
	check(expectedNames.filter(name => Registry.canPreExecuteTool(name)).length === 0, "pre-executable baseline");

	const mainSchemas = Registry.buildDecisionToolSchema("main", 20, { workMode: "code" });
	check(mainSchemas.length === 10, "main code function schema count");
	const readSchema = mainSchemas.find(item => item.function.name === "read_file");
	const readParams = readSchema?.function.parameters as Record<string, unknown> | undefined;
	check(readParams?.anyOf === undefined && (readParams?.required as string[]).join(",") === "reads", "read_file model schema requires reads without anyOf");
	const compiledReadSchema = compileJsonSchema(readParams as JsonSchema);
	check(
		compiledReadSchema.success
		&& !compiledReadSchema.validator.validate({ path: "a.ts" }).valid
		&& compiledReadSchema.validator.validate({ reads: [{ path: "a.ts" }, { path: "b.ts", startLine: -2 }] }).valid
		&& !compiledReadSchema.validator.validate({ path: "a.ts", reads: [{ path: "b.ts" }] }).valid
		&& !compiledReadSchema.validator.validate({}).valid
		&& !compiledReadSchema.validator.validate({ reads: [] }).valid,
		"read_file model schema accepts reads only and rejects empty input"
	);
	const readValidator = Registry.getToolDefinition("read_file")?.validateInput;
	const singleRead = readValidator?.({ path: "a.ts", startLine: 1, endLine: 2 });
	const arrayRead = readValidator?.({ reads: [{ path: "a.ts" }] });
	const mixedRead = readValidator?.({ path: "a.ts", startLine: 2, reads: [{ path: "b.ts", startLine: 3 }] });
	check(singleRead?.success === true && singleRead.value.path === "a.ts", "read_file validator accepts and normalizes the single form");
	check(arrayRead?.success === true && (arrayRead.value.reads as Record<string, unknown>[])[0].path === "a.ts", "read_file validator accepts and normalizes the batch form");
	check(
		mixedRead?.success === true
		&& (mixedRead.value.reads as Record<string, unknown>[]).map(item => item.path).join(",") === "a.ts,b.ts"
		&& mixedRead.value.path === undefined,
		"read_file validator prepends the top-level range to batch reads"
	);
	check(
		readValidator?.({ reads: [] }).success === false
		&& readValidator?.({ path: "" }).success === false,
		"read_file validator requires at least one non-empty form"
	);
	const buildSchema = mainSchemas.find(item => item.function.name === "build")?.function.parameters as Record<string, unknown> | undefined;
	const buildValidator = Registry.getToolDefinition("build")?.validateInput;
	check(buildSchema?.anyOf === undefined && (buildSchema?.required as string[]).join(",") === "paths", "build model schema requires paths without anyOf");
	const compiledBuildSchema = compileJsonSchema(buildSchema as JsonSchema);
	check(
		compiledBuildSchema.success
		&& compiledBuildSchema.validator.validate({ paths: ["a.ts", "b.ts"] }).valid
		&& !compiledBuildSchema.validator.validate({ path: "a.ts" }).valid
		&& !compiledBuildSchema.validator.validate({ path: "a.ts", paths: ["b.ts"] }).valid
		&& !compiledBuildSchema.validator.validate({}).valid
		&& !compiledBuildSchema.validator.validate({ paths: [] }).valid,
		"build model schema accepts paths only and rejects empty input"
	);
	const arrayBuild = buildValidator?.({ paths: ["a.ts", "b.ts"] });
	const singleBuild = buildValidator?.({ path: "a.ts" });
	const mixedBuild = buildValidator?.({ path: "a.ts", paths: ["b.ts", "c.ts"] });
	check(arrayBuild?.success === true && (arrayBuild.value.paths as string[]).length === 2, "build validator accepts ordered targets");
	check(
		singleBuild?.success === true
		&& (singleBuild.value.paths as string[])[0] === "a.ts"
		&& singleBuild.value.path === undefined,
		"build validator normalizes single path to paths"
	);
	check(
		mixedBuild?.success === true
		&& (mixedBuild.value.paths as string[]).join(",") === "a.ts,b.ts,c.ts"
		&& mixedBuild.value.path === undefined,
		"build validator prepends the top-level path to paths"
	);
	check(
		buildValidator?.({ paths: [] }).success === false,
		"build validator rejects empty forms"
	);
	const editSchema = mainSchemas.find(item => item.function.name === "edit_file")?.function.parameters as Record<string, unknown> | undefined;
	const editProperties = editSchema?.properties as Record<string, unknown> | undefined;
	const editBatchSchema = editProperties?.edits as Record<string, unknown> | undefined;
	check(editBatchSchema?.minItems === 1 && editBatchSchema.maxItems === undefined, "edit_file batch is non-empty without an artificial upper bound");
	const editValidator = Registry.getToolDefinition("edit_file")?.validateInput;
	const legacyEdit = editValidator?.({ path: "a.ts", old_str: "a", new_str: "b" });
	const batchEdit = editValidator?.({ edits: [{ path: "a.ts", old_str: "a", new_str: "b" }, { path: "b.ts", old_str: "y", new_str: "x" }] });
	const commonPathBatchEdit = editValidator?.({ path: "a.ts", edits: [{ old_str: "a", new_str: "b" }, { old_str: "b", new_str: "c" }] });
	const mixedEdit = editValidator?.({ path: "a.ts", old_str: "a", new_str: "b", edits: [{ path: "b.ts", old_str: "b", new_str: "c" }] });
	const emptyBatchEdit = editValidator?.({ edits: [] });
	const commonPathEdits = commonPathBatchEdit?.success === true ? commonPathBatchEdit.value.edits as Record<string, unknown>[] : [];
	check(legacyEdit?.success === true && batchEdit?.success === true, "edit_file validator preserves legacy form and accepts batch form");
	check(commonPathEdits.length === 2 && commonPathEdits[0].path === "a.ts" && commonPathEdits[1].path === "a.ts", "edit_file batch applies top-level default path");
	check(mixedEdit?.success === false && emptyBatchEdit?.success === false, "edit_file validator rejects mixed and empty forms");

	const deleteEdit = editValidator?.({ path: "old.ts", delete: true });
	check(deleteEdit?.success === true && deleteEdit.value.path === "old.ts" && deleteEdit.value.delete === true, "edit_file validator accepts explicit deletion");
	check(editValidator?.({ path: "a.ts", delete: true, new_str: "b" }).success === false, "edit_file validator rejects mixed deletion and edit");
	check(editValidator?.({ path: "a.ts", old_str: "", new_str: "b" }).success === false, "edit_file requires a non-empty anchor");
	const writeValidator = Registry.getToolDefinition("write_file")?.validateInput;
	const emptyWrite = writeValidator?.({ path: "empty.ts", new_str: "" });
	check(emptyWrite?.success === true && emptyWrite.value.new_str === "", "write_file accepts complete file contents including empty files");

	const subSchemas = Registry.buildDecisionToolSchema("sub", 20, { workMode: "code" });
	check(mainSchemas.every(item => item.function.name !== "finish") && subSchemas.every(item => item.function.name !== "finish"), "tool schemas omit the retired finish tool");
	const mainHandoff = mainSchemas.find(item => item.function.name === "context_handoff")?.function.parameters as Record<string, unknown> | undefined;
	check(subSchemas.every(item => item.function.name !== "context_handoff"), "context checkpoint is main-agent only");
	check(Array.isArray(mainHandoff?.required) && (mainHandoff?.required as string[]).join(",") === "goal_constraints,progress_evidence,open_work_next_action", "context handoff requires a complete checkpoint");

	return { success: failures.length === 0, passed, total, failures };
}
