-- [ts]: LayoutPreviewTest.ts
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local App = ____Dora.App -- 1
local Content = ____Dora.Content -- 1
local Director = ____Dora.Director -- 1
local Size = ____Dora.Size -- 1
local sleep = ____Dora.sleep -- 1
local thread = ____Dora.thread -- 1
local ____Feed = require("Dev.Mobile.Feed") -- 2
local startMobileFeed = ____Feed.startMobileFeed -- 2
local entries = {{id = "wide-orbit", title = "轨道花园", description = "横屏与平板布局验证作品。", kind = "discover"}, {id = "wide-runner", title = "霓虹跑者", description = "验证三卡窗口和宽屏信息区。", kind = "discover"}, {id = "wide-puzzle", title = "像素谜城", description = "验证下一张预加载边界。", kind = "discover"}} -- 4
local englishEntries = {{id = "wide-orbit", title = "Orbital Garden", description = "A mobile layout preview with a deliberately longer English description.", kind = "discover"}, {id = "wide-runner", title = "Neon Runner", description = "Checks the wide information panel and reusable card window.", kind = "discover"}, {id = "wide-puzzle", title = "Pixel Maze", description = "Checks the preload boundary for the next card.", kind = "discover"}} -- 10
thread(function() -- 16
	local previousFeed -- 17
	local originalLocale = App.locale -- 18
	local previewEntries = entries -- 19
	Director.systemUI:eachChild(function(child) -- 20
		if child.tag == "mobile-feed" and child.visible then -- 20
			previousFeed = child -- 21
			child.visible = false -- 21
		end -- 21
		return false -- 22
	end) -- 20
	App.winSize = Size(844, 390) -- 24
	sleep(0.5) -- 25
	local host = startMobileFeed({ -- 26
		getDiscoverEntries = function() return previewEntries end, -- 27
		getLocalEntries = function() return {} end, -- 28
		onPlay = function() return nil end, -- 29
		onRemix = function() return nil end, -- 30
		prepare = function(_entry, _repairIncomplete, _onProgress, onDone) return onDone(false, nil, "preview only") end -- 31
	}) -- 31
	sleep(0.8) -- 33
	local landscape = App:saveScreenshot("/tmp/dora-mobile-feed-landscape") -- 34
	App.winSize = Size(640, 480) -- 35
	sleep(0.8) -- 36
	local compactLandscape = App:saveScreenshot("/tmp/dora-mobile-feed-640x480") -- 37
	App.winSize = Size(1024, 768) -- 38
	sleep(0.8) -- 39
	local tablet = App:saveScreenshot("/tmp/dora-mobile-feed-tablet") -- 40
	App.winSize = Size(390, 640) -- 41
	sleep(0.8) -- 42
	local shortPortrait = App:saveScreenshot("/tmp/dora-mobile-feed-short") -- 43
	previewEntries = englishEntries -- 44
	App.locale = "en" -- 45
	App.winSize = Size(640, 480) -- 46
	sleep(1.5) -- 47
	local english = App:saveScreenshot("/tmp/dora-mobile-feed-640x480-en") -- 48
	sleep(0.3) -- 49
	Content:save( -- 50
		"/tmp/dora-mobile-layout-preview.result", -- 50
		(((((((((((("passed\nlandscape=" .. landscape) .. "\ncompactLandscape=") .. compactLandscape) .. "\ntablet=") .. tablet) .. "\nshort=") .. shortPortrait) .. "\nenglish=") .. english) .. "\nhostScale=") .. tostring(host.scaleX)) .. ",") .. tostring(host.scaleY) -- 50
	) -- 50
	host:removeFromParent(true) -- 51
	App.locale = originalLocale -- 52
	if previousFeed and previousFeed.parent then -- 52
		previousFeed.visible = true -- 53
	end -- 53
end) -- 16
return ____exports -- 16