-- [ts]: LLMSetupTest.ts
local ____lualib = require("lualib_bundle") -- 1
local Error = ____lualib.Error -- 1
local RangeError = ____lualib.RangeError -- 1
local ReferenceError = ____lualib.ReferenceError -- 1
local SyntaxError = ____lualib.SyntaxError -- 1
local TypeError = ____lualib.TypeError -- 1
local URIError = ____lualib.URIError -- 1
local __TS__New = ____lualib.__TS__New -- 1
local __TS__ArraySome = ____lualib.__TS__ArraySome -- 1
local __TS__ArrayMap = ____lualib.__TS__ArrayMap -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local Content = ____Dora.Content -- 1
local DB = ____Dora.DB -- 1
local Path = ____Dora.Path -- 1
local sleep = ____Dora.sleep -- 1
local thread = ____Dora.thread -- 1
local ____ProviderPresets = require("Agent.Config.ProviderPresets") -- 2
local LLM_PROVIDER_PRESETS = ____ProviderPresets.LLM_PROVIDER_PRESETS -- 2
local ____LLMSetup = require("Dev.Mobile.LLMSetup") -- 3
local mobileLLMPresets = ____LLMSetup.mobileLLMPresets -- 3
local startMobileLLMManager = ____LLMSetup.startMobileLLMManager -- 3
local startMobileLLMSetup = ____LLMSetup.startMobileLLMSetup -- 3
local resultPath = Path(Content.writablePath, "dora-mobile-llm-setup.result") -- 5
local function find(node, tag) -- 7
	if node.tag == tag then -- 7
		return node -- 8
	end -- 8
	local result -- 9
	node:eachChild(function(child) -- 10
		result = find(child, tag) -- 10
		return result ~= nil -- 10
	end) -- 10
	return result -- 11
end -- 7
thread(function() -- 14
	local host -- 15
	local savedId = 0 -- 16
	local backupId = 0 -- 17
	local selectedId = 0 -- 18
	local selectedRows = DB:query("select value_num from Config where name = 'mobileRemixLLMConfigId' limit 1") -- 19
	local ____temp_0 -- 20
	if selectedRows and #selectedRows > 0 then -- 20
		____temp_0 = tonumber(selectedRows[1][1]) -- 20
	else -- 20
		____temp_0 = nil -- 20
	end -- 20
	local previousSelected = ____temp_0 -- 20
	local key = "dora-mobile-test-key" -- 21
	local function cleanup() -- 22
		if host ~= nil then -- 22
			host:removeFromParent(true) -- 23
		end -- 23
		if savedId > 0 then -- 23
			DB:exec("delete from LLMConfig where id = ?", {savedId}) -- 24
		end -- 24
		if backupId > 0 then -- 24
			DB:exec("delete from LLMConfig where id = ?", {backupId}) -- 25
		end -- 25
		if previousSelected ~= nil then -- 25
			DB:exec("insert or replace into Config(name, value_num, value_str, value_bool) values('mobileRemixLLMConfigId', ?, NULL, NULL)", {previousSelected}) -- 27
		else -- 27
			DB:exec("delete from Config where name = 'mobileRemixLLMConfigId'") -- 29
		end -- 29
	end -- 22
	local ok, err = xpcall( -- 32
		function() -- 32
			host = startMobileLLMSetup({onSaved = function(id) -- 33
				savedId = id -- 33
			end}) -- 33
			local function get(tag) -- 34
				local node = find(host, tag) -- 35
				if not node then -- 35
					error( -- 36
						__TS__New(Error, "missing " .. tag), -- 36
						0 -- 36
					) -- 36
				end -- 36
				return node -- 37
			end -- 34
			if __TS__ArraySome( -- 34
				mobileLLMPresets, -- 39
				function(____, preset) return preset.id == "custom" end -- 39
			) then -- 39
				error( -- 39
					__TS__New(Error, "custom provider remains in quick setup"), -- 39
					0 -- 39
				) -- 39
			end -- 39
			local expectedTemplates = { -- 40
				"deepseek", -- 40
				"atomrouter", -- 40
				"opencode-go", -- 40
				"moonshot", -- 40
				"qwen", -- 40
				"openrouter", -- 40
				"openai", -- 40
				"aihubmix", -- 40
				"siliconflow", -- 40
				"volcengine", -- 40
				"volcengine-coding-plan", -- 40
				"byteplus", -- 40
				"byteplus-coding-plan", -- 40
				"minimax", -- 40
				"minimax-cn", -- 40
				"mimo", -- 40
				"zai", -- 40
				"zai-coding-plan", -- 40
				"ollama", -- 40
				"vllm" -- 40
			} -- 40
			if table.concat( -- 40
				__TS__ArrayMap( -- 41
					mobileLLMPresets, -- 41
					function(____, item) return item.id end -- 41
				), -- 41
				"," -- 41
			) ~= table.concat(expectedTemplates, ",") then -- 41
				error( -- 41
					__TS__New(Error, "mobile templates do not match Web IDE"), -- 41
					0 -- 41
				) -- 41
			end -- 41
			if #mobileLLMPresets ~= #LLM_PROVIDER_PRESETS or __TS__ArraySome( -- 41
				mobileLLMPresets, -- 43
				function(____, item, index) -- 43
					local shared = LLM_PROVIDER_PRESETS[index + 1] -- 44
					return item.id ~= shared.id or item.url ~= shared.url or item.model ~= shared.model or item.contextWindow ~= shared.contextWindow or item.customOptions ~= shared.customOptions -- 45
				end -- 43
			) then -- 43
				error( -- 47
					__TS__New(Error, "mobile provider settings diverged from the Web IDE registry"), -- 47
					0 -- 47
				) -- 47
			end -- 47
			if find(host, "mobile-llm-advanced") or find(host, "mobile-llm-url") or find(host, "mobile-llm-model") or find(host, "mobile-llm-key-visibility") then -- 47
				error( -- 49
					__TS__New(Error, "advanced controls remain in quick setup"), -- 49
					0 -- 49
				) -- 49
			end -- 49
			get("mobile-llm-key-border") -- 51
			get("mobile-llm-paste") -- 52
			get("mobile-llm-key"):emit("TextInput", key) -- 53
			local keyLabel = get("remix-input-text") -- 54
			if keyLabel.text == key or (string.find(keyLabel.text, "•", nil, true) or 0) - 1 < 0 then -- 54
				error( -- 55
					__TS__New(Error, "API key was not masked by the shared input"), -- 55
					0 -- 55
				) -- 55
			end -- 55
			get("mobile-llm-save"):emit("Tapped") -- 56
			if savedId <= 0 then -- 56
				error( -- 57
					__TS__New(Error, "save callback did not return an id"), -- 57
					0 -- 57
				) -- 57
			end -- 57
			local rows = DB:query("select name, api_key from LLMConfig where id = ?", {savedId}) -- 58
			if not rows or #rows ~= 1 or (string.find( -- 58
				tostring(rows[1][1]), -- 59
				"DeepSeek", -- 59
				nil, -- 59
				true -- 59
			) or 0) - 1 ~= 0 or rows[1][2] ~= key then -- 59
				error( -- 59
					__TS__New(Error, "saved LLM configuration mismatch"), -- 59
					0 -- 59
				) -- 59
			end -- 59
			DB:exec("insert into LLMConfig(name, url, model, api_key, context_window, temperature, max_tokens, reasoning_effort, custom_options, supports_function_calling, active, created_at, updated_at)\n\t\t\tselect name || ' Test Backup', url, model, api_key, context_window, temperature, max_tokens, reasoning_effort, custom_options, supports_function_calling, active, created_at, updated_at from LLMConfig where id = ?", {savedId}) -- 60
			local backupRows = DB:query("select last_insert_rowid()") -- 62
			backupId = backupRows and #backupRows > 0 and (tonumber(backupRows[1][1]) or 0) or 0 -- 63
			if backupId <= 0 then -- 63
				error( -- 64
					__TS__New(Error, "could not create deletion fallback"), -- 64
					0 -- 64
				) -- 64
			end -- 64
			do -- 64
				local i = 0 -- 66
				while i < 20 and host.parent ~= nil do -- 66
					sleep(0.025) -- 66
					i = i + 1 -- 66
				end -- 66
			end -- 66
			if host.parent ~= nil then -- 66
				error( -- 67
					__TS__New(Error, "setup panel remained mounted after save"), -- 67
					0 -- 67
				) -- 67
			end -- 67
			host = startMobileLLMManager({ -- 68
				selectedId = savedId, -- 68
				onSelected = function(id) -- 68
					selectedId = id -- 68
				end -- 68
			}) -- 68
			get("mobile-llm-config-" .. tostring(savedId)) -- 69
			get("mobile-llm-detail-" .. tostring(savedId)):emit("Tapped") -- 70
			get("mobile-llm-detail-key-edit"):emit("Tapped") -- 71
			local updatedKey = "dora-mobile-updated-key" -- 72
			get("mobile-llm-detail-key-input"):emit("TextInput", updatedKey) -- 73
			local updatedKeyLabel = get("remix-input-text") -- 74
			if updatedKeyLabel.text == updatedKey or (string.find(updatedKeyLabel.text, "•", nil, true) or 0) - 1 < 0 then -- 74
				error( -- 75
					__TS__New(Error, "updated API key was not masked"), -- 75
					0 -- 75
				) -- 75
			end -- 75
			get("mobile-llm-detail-key-save"):emit("Tapped") -- 76
			local updatedRows = DB:query("select api_key from LLMConfig where id = ?", {savedId}) -- 77
			if not updatedRows or #updatedRows ~= 1 or updatedRows[1][1] ~= updatedKey then -- 77
				error( -- 78
					__TS__New(Error, "API key update failed"), -- 78
					0 -- 78
				) -- 78
			end -- 78
			get("mobile-llm-detail-delete"):emit("Tapped") -- 79
			get("mobile-llm-detail-delete-cancel"):emit("Tapped") -- 80
			get("mobile-llm-detail-delete"):emit("Tapped") -- 81
			get("mobile-llm-detail-delete-confirm"):emit("Tapped") -- 82
			local deletedRows = DB:query("select id from LLMConfig where id = ?", {savedId}) -- 83
			if deletedRows and #deletedRows > 0 then -- 83
				error( -- 84
					__TS__New(Error, "configuration deletion failed"), -- 84
					0 -- 84
				) -- 84
			end -- 84
			if selectedId <= 0 or selectedId == savedId or host.parent == nil then -- 84
				error( -- 85
					__TS__New(Error, "selection fallback after deletion failed"), -- 85
					0 -- 85
				) -- 85
			end -- 85
			savedId = 0 -- 86
		end, -- 32
		debug.traceback -- 87
	) -- 87
	cleanup() -- 88
	Content:save( -- 89
		resultPath, -- 89
		ok and "passed templates=20 sharedInput=1 pasteButton=1 masked=1 persisted=1 listed=1 keyUpdated=1 deleteConfirmed=1 fallback=1 cleanup=1\n" or "failed: " .. tostring(err) -- 89
	) -- 89
end) -- 14
return ____exports -- 14