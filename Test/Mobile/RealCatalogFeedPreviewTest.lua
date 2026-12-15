-- [yue]: Test/Mobile/RealCatalogFeedPreviewTest.yue
local App = Dora.App -- 1
local Content = Dora.Content -- 2
local Size = Dora.Size -- 3
local sleep = Dora.sleep -- 4
local thread = Dora.thread -- 5
local catalog = require("Script.Tools.ResourceDownloader.Catalog") -- 6
local catalogSync = require("Script.Tools.ResourceDownloader.CatalogSync") -- 7
local feed = require("Dev.Mobile.Feed") -- 8
local resultPath = "/tmp/dora-mobile-real-catalog-feed.result" -- 10
local cached = catalogSync.loadCachedCatalog() -- 11
if not (cached.success and cached.snapshot) then -- 12
	Content:save(resultPath, "failed: " .. tostring(cached.message or 'Catalog cache unavailable')) -- 13
	return -- 14
end -- 12
local resources = catalog.getMobileFeedResources(cached.snapshot.catalog.resources) -- 15
if not (#resources > 0) then -- 16
	Content:save(resultPath, "failed: Catalog contains no mobile Feed resources") -- 17
	return -- 18
end -- 16
local resource = resources[1] -- 19
App.winSize = Size(390, 844) -- 21
return thread(function() -- 22
	sleep(0.4) -- 23
	local host = feed.startMobileFeed({ -- 25
		getDiscoverEntries = function() -- 25
			return { -- 26
				{ -- 27
					id = resource.id, -- 27
					title = resource.title["zh-Hans"], -- 28
					description = resource.description["zh-Hans"], -- 29
					kind = "discover", -- 30
					bannerFile = resource.bannerPath -- 31
				} -- 26
			} -- 25
		end, -- 25
		getLocalEntries = function() -- 34
			return { } -- 34
		end, -- 34
		onPlay = function() end, -- 35
		onRemix = function() end, -- 36
		prepare = function(entry, repairIncomplete, onProgress, onDone) -- 37
			return onDone(false, nil, "preview only") -- 37
		end -- 37
	}) -- 24
	sleep(0.8) -- 39
	local screenshot = App:saveScreenshot("/tmp/dora-mobile-real-catalog-feed") -- 40
	sleep(0.3) -- 41
	return Content:save(resultPath, "passed: source=" .. tostring(cached.snapshot.source) .. " resource=" .. tostring(resource.id) .. " banner=" .. tostring(resource.bannerPath) .. " screenshot=" .. tostring(screenshot) .. " hostScale=" .. tostring(host.scaleX) .. "," .. tostring(host.scaleY)) -- 42
end) -- 22
