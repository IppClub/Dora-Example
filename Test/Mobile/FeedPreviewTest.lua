-- [ts]: FeedPreviewTest.ts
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
local Size = ____Dora.Size -- 1
local Vec2 = ____Dora.Vec2 -- 1
local sleep = ____Dora.sleep -- 1
local thread = ____Dora.thread -- 1
local tolua = ____Dora.tolua -- 1
local ____Feed = require("Dev.Mobile.Feed") -- 2
local startMobileFeed = ____Feed.startMobileFeed -- 2
local resultPath = "/tmp/dora-mobile-feed-preview.result" -- 4
local function find(root, tag) -- 6
	if root.tag == tag then -- 6
		return root -- 7
	end -- 7
	local result -- 8
	root:eachChild(function(child) -- 9
		result = find(child, tag) -- 9
		return result ~= nil -- 9
	end) -- 9
	return result -- 10
end -- 6
local function findPrefix(root, prefix) -- 13
	if string.sub(root.tag, 1, #prefix) == prefix then -- 13
		return root -- 14
	end -- 14
	local result -- 15
	root:eachChild(function(child) -- 16
		result = findPrefix(child, prefix) -- 16
		return result ~= nil -- 16
	end) -- 16
	return result -- 17
end -- 13
local function expect(condition, message) -- 20
	if not condition then -- 20
		error( -- 21
			__TS__New(Error, message), -- 21
			0 -- 21
		) -- 21
	end -- 21
end -- 20
App.winSize = Size(390, 844) -- 24
thread(function() -- 25
	sleep(0.4) -- 26
	local host = startMobileFeed({ -- 27
		getDiscoverEntries = function() return {{id = "orbital-garden", title = "轨道花园", description = "守护漂浮花园，在星轨之间培育新的生态。", kind = "discover"}, {id = "neon-runner", title = "霓虹跑者", description = "一段可以立即试玩和 Remix 的节奏动作原型。", kind = "discover"}} end, -- 28
		getLocalEntries = function() return {{ -- 42
			id = "local-sample", -- 44
			title = "我的 Dora 游戏", -- 45
			description = "保存在当前设备上的可运行作品。", -- 46
			kind = "local", -- 47
			fileName = "Game/init" -- 48
		}} end, -- 48
		onPlay = function() return nil end, -- 51
		onRemix = function() return nil end, -- 52
		onSwitchMode = function() return nil end, -- 53
		createProject = function() return {success = false, error = "preview only"} end, -- 54
		prepare = function(_entry, _repairIncomplete, _onProgress, onDone) return onDone(false, nil, "preview only") end -- 55
	}) -- 55
	sleep(0.8) -- 57
	local screenshot = App:saveScreenshot("/tmp/dora-mobile-feed-preview") -- 58
	sleep(0.3) -- 59
	local scene = find(host, "mobile-feed-scene") -- 60
	local header = find(host, "mobile-feed-header") -- 61
	local card = findPrefix(host, "mobile-feed-card-") -- 62
	local indexBadge = find(card, "mobile-feed-index") -- 63
	local clip = tolua.cast(card.parent, "ClipNode") -- 64
	expect(clip ~= nil and clip.stencil ~= nil and not clip.inverted, "dragging cards must use a non-inverted stencil") -- 65
	expect(header.parent == clip.parent and header.order > clip.order, "card layer can cover the fixed header") -- 66
	local function sceneY(node) -- 67
		return scene:convertToNodeSpace(node:convertToWorldSpace(Vec2.zero)).y -- 67
	end -- 67
	local headerY = sceneY(header) -- 68
	local clipY = sceneY(clip) -- 69
	local badgeY = sceneY(indexBadge) -- 70
	local cardY = card.position.y -- 71
	scene:emit("TapBegan") -- 72
	scene:emit( -- 73
		"TapMoved", -- 73
		{delta = Vec2(0, 720)} -- 73
	) -- 73
	expect( -- 74
		math.abs(card.position.y - cardY - 720) < 0.01, -- 74
		"vertical drag preview lost card displacement" -- 74
	) -- 74
	sleep(0.2) -- 76
	expect( -- 77
		math.abs(sceneY(header) - headerY) < 0.01 and math.abs(sceneY(clip) - clipY) < 0.01, -- 77
		"header or clipping region moved with the card" -- 77
	) -- 77
	expect( -- 78
		indexBadge.opacity == 1 and math.abs(sceneY(indexBadge) - badgeY - 720) < 0.01, -- 78
		"index must follow the card within the clipped layer" -- 78
	) -- 78
	local dragScreenshot = App:saveScreenshot("/tmp/dora-mobile-feed-drag-layer") -- 79
	sleep(0.3) -- 80
	Content:save( -- 81
		resultPath, -- 81
		(((((((((((((((((((((((((((((screenshot .. "\n") .. dragScreenshot) .. "\nvisual=") .. tostring(App.visualSize.width)) .. "x") .. tostring(App.visualSize.height)) .. " buffer=") .. tostring(App.bufferSize.width)) .. "x") .. tostring(App.bufferSize.height)) .. " dpr=") .. tostring(App.devicePixelRatio)) .. " hostScale=") .. tostring(host.scaleX)) .. ",") .. tostring(host.scaleY)) .. " safe=") .. tostring(App.safeArea.x)) .. ",") .. tostring(App.safeArea.y)) .. ",") .. tostring(App.safeArea.width)) .. ",") .. tostring(App.safeArea.height)) .. "\nheaderOrder=") .. tostring(header.order)) .. " cardOrder=") .. tostring(card.order)) .. " cardY=") .. tostring(card.position.y) -- 81
	) -- 81
end) -- 25
return ____exports -- 25