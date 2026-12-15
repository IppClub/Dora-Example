-- [ts]: AgentToolRegistryTests.ts
local ____lualib = require("lualib_bundle") -- 1
local __TS__ArrayIndexOf = ____lualib.__TS__ArrayIndexOf -- 1
local __TS__ArrayFilter = ____lualib.__TS__ArrayFilter -- 1
local __TS__ArrayFind = ____lualib.__TS__ArrayFind -- 1
local __TS__ArrayMap = ____lualib.__TS__ArrayMap -- 1
local __TS__ArrayJoin = ____lualib.__TS__ArrayJoin -- 1
local __TS__ArrayEvery = ____lualib.__TS__ArrayEvery -- 1
local __TS__ArrayIsArray = ____lualib.__TS__ArrayIsArray -- 1
local ____exports = {} -- 1
local Registry = require("Agent.Tool.Registry") -- 2
local ____JsonSchema = require("Agent.Tool.JsonSchema") -- 3
local compileJsonSchema = ____JsonSchema.compileJsonSchema -- 3
function ____exports.runAgentToolRegistryTests() -- 14
	local passed = 0 -- 15
	local total = 0 -- 16
	local failures = {} -- 17
	local function check(condition, name) -- 18
		total = total + 1 -- 19
		if condition then -- 19
			passed = passed + 1 -- 20
		else -- 20
			failures[#failures + 1] = name -- 21
		end -- 21
	end -- 18
	local expectedNames = { -- 24
		"context_handoff", -- 25
		"read_file", -- 25
		"edit_file", -- 25
		"write_file", -- 25
		"grep_files", -- 25
		"search_dora_doc", -- 25
		"build", -- 26
		"analyze_image", -- 26
		"execute_command", -- 26
		"spawn_agent", -- 26
		"ask_user" -- 26
	} -- 26
	check(#Registry.AGENT_TOOL_DEFINITIONS == #expectedNames, "registry contains 11 tools") -- 28
	for ____, name in ipairs(expectedNames) do -- 29
		check( -- 30
			Registry.isKnownToolName(name), -- 30
			"known tool " .. name -- 30
		) -- 30
		local ____check_2 = check -- 31
		local ____opt_0 = Registry.getToolDefinition(name) -- 31
		____check_2((____opt_0 and ____opt_0.name) == name, "definition lookup " .. name) -- 31
	end -- 31
	local seen = {} -- 34
	local schemasValid = true -- 35
	for ____, definition in ipairs(Registry.AGENT_TOOL_DEFINITIONS) do -- 36
		if __TS__ArrayIndexOf(seen, definition.name) >= 0 then -- 36
			schemasValid = false -- 37
		end -- 37
		seen[#seen + 1] = definition.name -- 38
		if not compileJsonSchema(definition:inputSchema({searchDoraDocLimitMax = 20})).success then -- 38
			schemasValid = false -- 39
		end -- 39
		if not compileJsonSchema(definition.outputSchema).success then -- 39
			schemasValid = false -- 40
		end -- 40
	end -- 40
	check(schemasValid, "definitions are unique with valid input and output schemas") -- 42
	local function names(role, workMode) -- 44
		return table.concat( -- 45
			Registry.getAllowedToolsForRole(role, {workMode = workMode}), -- 45
			"," -- 45
		) -- 45
	end -- 44
	check( -- 47
		names("main", "code") == "context_handoff,read_file,edit_file,write_file,grep_files,search_dora_doc,build,analyze_image,execute_command,spawn_agent", -- 47
		"main code matrix" -- 47
	) -- 47
	check( -- 48
		names("main", "plan") == "context_handoff,read_file,edit_file,write_file,grep_files,search_dora_doc,analyze_image,ask_user", -- 48
		"main plan matrix" -- 48
	) -- 48
	check( -- 49
		names("sub", "code") == "read_file,edit_file,write_file,grep_files,search_dora_doc,build,analyze_image,execute_command", -- 49
		"sub code matrix" -- 49
	) -- 49
	check( -- 50
		names("sub", "plan") == "read_file,edit_file,write_file,grep_files,search_dora_doc,analyze_image", -- 50
		"sub plan matrix" -- 50
	) -- 50
	check( -- 51
		__TS__ArrayIndexOf( -- 51
			Registry.getAllowedToolsForRole("main", {workMode = "code", disabledAgentTools = {"build"}}), -- 51
			"build" -- 51
		) < 0, -- 51
		"disabled tool removed" -- 51
	) -- 51
	local handled = __TS__ArrayFilter( -- 52
		expectedNames, -- 52
		function(____, name) -- 52
			local ____opt_3 = Registry.getToolDefinition(name) -- 52
			return (____opt_3 and ____opt_3.handler) ~= nil -- 52
		end -- 52
	) -- 52
	check( -- 53
		table.concat(handled, ",") == table.concat( -- 53
			__TS__ArrayFilter( -- 53
				expectedNames, -- 53
				function(____, name) return name ~= "context_handoff" end -- 53
			), -- 53
			"," -- 53
		), -- 53
		"every executable registry tool has a handler" -- 53
	) -- 53
	local ____opt_5 = Registry.getToolDefinition("grep_files") -- 53
	local grepValidator = ____opt_5 and ____opt_5.validateInput -- 54
	local normalizedListing = grepValidator and grepValidator({path = "Assets/Script/Lib/Agent", globs = {"**/*.ts"}, maxEntries = 5}) -- 55
	check((normalizedListing and normalizedListing.success) == true and normalizedListing.value.path == "Assets/Script/Lib/Agent" and normalizedListing.value.maxEntries == 5 and normalizedListing.value.pattern == nil, "grep_files validator accepts file enumeration") -- 56
	local parallel = __TS__ArrayFilter( -- 58
		expectedNames, -- 58
		function(____, name) return Registry.canRunToolInParallel(name) end -- 58
	) -- 58
	check( -- 59
		table.concat(parallel, ",") == "read_file,grep_files,search_dora_doc", -- 59
		"parallel-safe matrix" -- 59
	) -- 59
	check( -- 60
		#__TS__ArrayFilter( -- 60
			expectedNames, -- 60
			function(____, name) return Registry.canPreExecuteTool(name) end -- 60
		) == 0, -- 60
		"pre-executable baseline" -- 60
	) -- 60
	local mainSchemas = Registry.buildDecisionToolSchema("main", 20, {workMode = "code"}) -- 62
	check(#mainSchemas == 10, "main code function schema count") -- 63
	local readSchema = __TS__ArrayFind( -- 64
		mainSchemas, -- 64
		function(____, item) return item["function"].name == "read_file" end -- 64
	) -- 64
	local readParams = readSchema and readSchema["function"].parameters -- 65
	check( -- 66
		(readParams and readParams.anyOf) == nil and table.concat(readParams and readParams.required, ",") == "reads", -- 66
		"read_file model schema requires reads without anyOf" -- 66
	) -- 66
	local compiledReadSchema = compileJsonSchema(readParams) -- 67
	check( -- 68
		compiledReadSchema.success and not compiledReadSchema.validator:validate({path = "a.ts"}).valid and compiledReadSchema.validator:validate({reads = {{path = "a.ts"}, {path = "b.ts", startLine = -2}}}).valid and not compiledReadSchema.validator:validate({path = "a.ts", reads = {{path = "b.ts"}}}).valid and not compiledReadSchema.validator:validate({}).valid and not compiledReadSchema.validator:validate({reads = {}}).valid, -- 69
		"read_file model schema accepts reads only and rejects empty input" -- 75
	) -- 75
	local ____opt_17 = Registry.getToolDefinition("read_file") -- 75
	local readValidator = ____opt_17 and ____opt_17.validateInput -- 77
	local singleRead = readValidator and readValidator({path = "a.ts", startLine = 1, endLine = 2}) -- 78
	local arrayRead = readValidator and readValidator({reads = {{path = "a.ts"}}}) -- 79
	local mixedRead = readValidator and readValidator({path = "a.ts", startLine = 2, reads = {{path = "b.ts", startLine = 3}}}) -- 80
	check((singleRead and singleRead.success) == true and singleRead.value.path == "a.ts", "read_file validator accepts and normalizes the single form") -- 81
	check((arrayRead and arrayRead.success) == true and arrayRead.value.reads[1].path == "a.ts", "read_file validator accepts and normalizes the batch form") -- 82
	check( -- 83
		(mixedRead and mixedRead.success) == true and __TS__ArrayJoin( -- 84
			__TS__ArrayMap( -- 85
				mixedRead.value.reads, -- 85
				function(____, item) return item.path end -- 85
			), -- 85
			"," -- 85
		) == "a.ts,b.ts" and mixedRead.value.path == nil, -- 85
		"read_file validator prepends the top-level range to batch reads" -- 87
	) -- 87
	check( -- 89
		(readValidator and readValidator({reads = {}}).success) == false and (readValidator and readValidator({path = ""}).success) == false, -- 90
		"read_file validator requires at least one non-empty form" -- 92
	) -- 92
	local ____opt_35 = __TS__ArrayFind( -- 92
		mainSchemas, -- 94
		function(____, item) return item["function"].name == "build" end -- 94
	) -- 94
	local buildSchema = ____opt_35 and ____opt_35["function"].parameters -- 94
	local ____opt_37 = Registry.getToolDefinition("build") -- 94
	local buildValidator = ____opt_37 and ____opt_37.validateInput -- 95
	check( -- 96
		(buildSchema and buildSchema.anyOf) == nil and table.concat(buildSchema and buildSchema.required, ",") == "paths", -- 96
		"build model schema requires paths without anyOf" -- 96
	) -- 96
	local compiledBuildSchema = compileJsonSchema(buildSchema) -- 97
	check( -- 98
		compiledBuildSchema.success and compiledBuildSchema.validator:validate({paths = {"a.ts", "b.ts"}}).valid and not compiledBuildSchema.validator:validate({path = "a.ts"}).valid and not compiledBuildSchema.validator:validate({path = "a.ts", paths = {"b.ts"}}).valid and not compiledBuildSchema.validator:validate({}).valid and not compiledBuildSchema.validator:validate({paths = {}}).valid, -- 99
		"build model schema accepts paths only and rejects empty input" -- 105
	) -- 105
	local arrayBuild = buildValidator and buildValidator({paths = {"a.ts", "b.ts"}}) -- 107
	local singleBuild = buildValidator and buildValidator({path = "a.ts"}) -- 108
	local mixedBuild = buildValidator and buildValidator({path = "a.ts", paths = {"b.ts", "c.ts"}}) -- 109
	check((arrayBuild and arrayBuild.success) == true and #arrayBuild.value.paths == 2, "build validator accepts ordered targets") -- 110
	check((singleBuild and singleBuild.success) == true and singleBuild.value.paths[1] == "a.ts" and singleBuild.value.path == nil, "build validator normalizes single path to paths") -- 111
	check( -- 117
		(mixedBuild and mixedBuild.success) == true and table.concat(mixedBuild.value.paths, ",") == "a.ts,b.ts,c.ts" and mixedBuild.value.path == nil, -- 118
		"build validator prepends the top-level path to paths" -- 121
	) -- 121
	check( -- 123
		(buildValidator and buildValidator({paths = {}}).success) == false, -- 124
		"build validator rejects empty forms" -- 125
	) -- 125
	local ____opt_57 = __TS__ArrayFind( -- 125
		mainSchemas, -- 127
		function(____, item) return item["function"].name == "edit_file" end -- 127
	) -- 127
	local editSchema = ____opt_57 and ____opt_57["function"].parameters -- 127
	local editProperties = editSchema and editSchema.properties -- 128
	local editBatchSchema = editProperties and editProperties.edits -- 129
	check((editBatchSchema and editBatchSchema.minItems) == 1 and editBatchSchema.maxItems == nil, "edit_file batch is non-empty without an artificial upper bound") -- 130
	local ____opt_65 = Registry.getToolDefinition("edit_file") -- 130
	local editValidator = ____opt_65 and ____opt_65.validateInput -- 131
	local legacyEdit = editValidator and editValidator({path = "a.ts", old_str = "a", new_str = "b"}) -- 132
	local batchEdit = editValidator and editValidator({edits = {{path = "a.ts", old_str = "a", new_str = "b"}, {path = "b.ts", old_str = "y", new_str = "x"}}}) -- 133
	local commonPathBatchEdit = editValidator and editValidator({path = "a.ts", edits = {{old_str = "a", new_str = "b"}, {old_str = "b", new_str = "c"}}}) -- 134
	local mixedEdit = editValidator and editValidator({path = "a.ts", old_str = "a", new_str = "b", edits = {{path = "b.ts", old_str = "b", new_str = "c"}}}) -- 135
	local emptyBatchEdit = editValidator and editValidator({edits = {}}) -- 136
	local commonPathEdits = (commonPathBatchEdit and commonPathBatchEdit.success) == true and commonPathBatchEdit.value.edits or ({}) -- 137
	check((legacyEdit and legacyEdit.success) == true and (batchEdit and batchEdit.success) == true, "edit_file validator preserves legacy form and accepts batch form") -- 138
	check(#commonPathEdits == 2 and commonPathEdits[1].path == "a.ts" and commonPathEdits[2].path == "a.ts", "edit_file batch applies top-level default path") -- 139
	check((mixedEdit and mixedEdit.success) == false and (emptyBatchEdit and emptyBatchEdit.success) == false, "edit_file validator rejects mixed and empty forms") -- 140
	local deleteEdit = editValidator and editValidator({path = "old.ts", delete = true}) -- 142
	check((deleteEdit and deleteEdit.success) == true and deleteEdit.value.path == "old.ts" and deleteEdit.value.delete == true, "edit_file validator accepts explicit deletion") -- 143
	check( -- 144
		(editValidator and editValidator({path = "a.ts", delete = true, new_str = "b"}).success) == false, -- 144
		"edit_file validator rejects mixed deletion and edit" -- 144
	) -- 144
	check( -- 145
		(editValidator and editValidator({path = "a.ts", old_str = "", new_str = "b"}).success) == false, -- 145
		"edit_file requires a non-empty anchor" -- 145
	) -- 145
	local ____opt_95 = Registry.getToolDefinition("write_file") -- 145
	local writeValidator = ____opt_95 and ____opt_95.validateInput -- 146
	local emptyWrite = writeValidator and writeValidator({path = "empty.ts", new_str = ""}) -- 147
	check((emptyWrite and emptyWrite.success) == true and emptyWrite.value.new_str == "", "write_file accepts complete file contents including empty files") -- 148
	local subSchemas = Registry.buildDecisionToolSchema("sub", 20, {workMode = "code"}) -- 150
	check( -- 151
		__TS__ArrayEvery( -- 151
			mainSchemas, -- 151
			function(____, item) return item["function"].name ~= "finish" end -- 151
		) and __TS__ArrayEvery( -- 151
			subSchemas, -- 151
			function(____, item) return item["function"].name ~= "finish" end -- 151
		), -- 151
		"tool schemas omit the retired finish tool" -- 151
	) -- 151
	local ____opt_101 = __TS__ArrayFind( -- 151
		mainSchemas, -- 152
		function(____, item) return item["function"].name == "context_handoff" end -- 152
	) -- 152
	local mainHandoff = ____opt_101 and ____opt_101["function"].parameters -- 152
	check( -- 153
		__TS__ArrayEvery( -- 153
			subSchemas, -- 153
			function(____, item) return item["function"].name ~= "context_handoff" end -- 153
		), -- 153
		"context checkpoint is main-agent only" -- 153
	) -- 153
	check( -- 154
		__TS__ArrayIsArray(mainHandoff and mainHandoff.required) and table.concat(mainHandoff and mainHandoff.required, ",") == "goal_constraints,progress_evidence,open_work_next_action", -- 154
		"context handoff requires a complete checkpoint" -- 154
	) -- 154
	return {success = #failures == 0, passed = passed, total = total, failures = failures} -- 156
end -- 14
return ____exports -- 14