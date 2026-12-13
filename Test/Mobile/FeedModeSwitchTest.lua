-- [ts]: FeedModeSwitchTest.ts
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
local sleep = ____Dora.sleep -- 1
local thread = ____Dora.thread -- 1
local ____Feed = require("Dev.Mobile.Feed") -- 2
local startMobileFeed = ____Feed.startMobileFeed -- 2
local resultPath = Path(Content.writablePath, "dora-feed-mode-switch.result") -- 4
Content:save(resultPath, "running\n") -- 5
local function expect(condition, message) -- 6
	if condition then -- 6
		return -- 7
	end -- 7
	Content:save(resultPath, ("failed " .. message) .. "\n") -- 8
	error( -- 9
		__TS__New(Error, message), -- 9
		0 -- 9
	) -- 9
end -- 6
local function find(root, tag) -- 11
	if root.tag == tag then -- 11
		return root -- 12
	end -- 12
	local result -- 13
	root:eachChild(function(child) -- 14
		result = find(child, tag) -- 14
		return result ~= nil -- 14
	end) -- 14
	return result -- 15
end -- 11
thread(function() -- 17
	local switched = 0 -- 18
	local played = 0 -- 19
	local progress -- 20
	local done -- 21
	local synced -- 22
	local canceled -- 23
	local host = startMobileFeed({ -- 24
		getDiscoverEntries = function() return {{ -- 25
			id = "test", -- 25
			title = "Mode test", -- 25
			description = "Test", -- 25
			kind = "discover", -- 25
			installed = false -- 25
		}} end, -- 25
		getLocalEntries = function() return {} end, -- 26
		onPlay = function() -- 27
			played = played + 1 -- 27
		end, -- 27
		onRemix = function() -- 28
			played = played + 1 -- 28
		end, -- 28
		onSwitchMode = function() -- 29
			switched = switched + 1 -- 29
		end, -- 29
		prepare = function(_entry, _repair, onProgress, onDone, isCanceled) -- 30
			progress = onProgress -- 30
			done = onDone -- 30
			canceled = isCanceled -- 30
		end, -- 30
		syncDiscover = function(_progress, onDone) -- 31
			synced = onDone -- 31
		end -- 31
	}) -- 31
	expect(synced ~= nil, "catalog sync was not started") -- 33
	expect( -- 34
		find(host, "mobile-ui-mode-switch") == nil, -- 34
		"mode button escaped the settings menu" -- 34
	) -- 34
	find(host, "mobile-feed-play"):emit("Tapped") -- 35
	if done == nil then -- 35
		sleep(0.9) -- 37
	end -- 37
	expect( -- 38
		progress ~= nil and done ~= nil and (canceled and canceled()) == false, -- 38
		"install was not started" -- 38
	) -- 38
	local ____expect_4 = expect -- 39
	local ____opt_2 = find(host, "mobile-feed-settings") -- 39
	____expect_4((____opt_2 and ____opt_2.touchEnabled) == false, "settings still enabled during installation") -- 39
	host:emit("SwitchUIMode") -- 40
	expect(switched == 0, "switch allowed during installation") -- 41
	host:removeFromParent(true) -- 42
	expect( -- 43
		(canceled and canceled()) == true, -- 43
		"detached Feed did not cancel installation" -- 43
	) -- 43
	local ____opt_7 = host.children -- 43
	local childCount = ____opt_7 and ____opt_7.count or 0 -- 44
	if progress ~= nil then -- 44
		progress(0.5, "late progress") -- 45
	end -- 45
	if done ~= nil then -- 45
		done(true, {fileName = "test/init", workDir = "test"}) -- 46
	end -- 46
	if synced ~= nil then -- 46
		synced(true) -- 47
	end -- 47
	host:emit("SwitchUIMode") -- 48
	sleep(0.05) -- 49
	expect(played == 0 and switched == 0, "late callback activated a disposed Feed") -- 50
	local ____expect_17 = expect -- 51
	local ____opt_15 = host.children -- 51
	____expect_17((____opt_15 and ____opt_15.count or 0) == childCount, "late callback rebuilt a disposed Feed") -- 51
	local idle = startMobileFeed({ -- 52
		getDiscoverEntries = function() return {} end, -- 53
		getLocalEntries = function() return {{ -- 54
			id = "local", -- 54
			title = "Local", -- 54
			description = "Test", -- 54
			kind = "local", -- 54
			fileName = "test/init" -- 54
		}} end, -- 54
		onPlay = function() -- 55
			played = played + 1 -- 55
		end, -- 55
		onRemix = function() -- 56
			played = played + 1 -- 56
		end, -- 56
		onSwitchMode = function() -- 57
			switched = switched + 1 -- 57
		end, -- 57
		prepare = function() return nil end -- 58
	}) -- 58
	local settings = find(idle, "mobile-feed-settings") -- 60
	expect(settings.touchEnabled, "settings disabled while idle") -- 61
	settings:emit("Tapped") -- 62
	local menu = find(idle, "mobile-feed-settings-menu") -- 63
	expect(menu ~= nil, "settings menu did not open") -- 64
	local mode = find(menu, "mobile-ui-mode-switch") -- 65
	expect(mode ~= nil and mode.touchEnabled, "mode button missing or disabled") -- 66
	mode:emit("Tapped") -- 67
	expect(switched == 1, "settings menu failed to switch mode") -- 68
	idle:emit("SwitchUIMode") -- 69
	find(idle, "mobile-feed-play"):emit("Tapped") -- 70
	find(idle, "mobile-feed-remix"):emit("Tapped") -- 71
	expect(switched == 1 and played == 0, "same-frame double click reopened a leaving Feed") -- 72
	idle:removeFromParent(true) -- 73
	Content:save(resultPath, "passed installGuard=1 lateCallbacks=1 disposedHost=1 reentryGuard=1\n") -- 74
end) -- 17
return ____exports -- 17