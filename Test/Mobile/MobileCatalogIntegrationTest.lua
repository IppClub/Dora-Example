-- [yue]: Test/Mobile/MobileCatalogIntegrationTest.yue
local Content = Dora.Content -- 1
local catalogSync = require("Script.Tools.ResourceDownloader.CatalogSync") -- 2
local mobileCatalog = require("Dev.Mobile.MobileCatalog") -- 3
local resultPath = "/tmp/dora-mobile-catalog-integration.result" -- 5
local progressEvents = 0 -- 6
local lastProgress = "" -- 7
local forceSync -- 8
forceSync = function(options) -- 8
	options.force = true -- 9
	return catalogSync.syncCatalog(options) -- 10
end -- 8
return mobileCatalog.syncMobileCatalog((function(message) -- 12
	progressEvents = progressEvents + 1 -- 13
	lastProgress = message -- 14
end), (function(success, message) -- 15
	if not success then -- 16
		Content:save(resultPath, "failed: " .. tostring(message or 'unknown Catalog sync error')) -- 17
		return -- 18
	end -- 16
	local cached = catalogSync.loadCachedCatalog() -- 19
	if not (cached.success and cached.snapshot and #cached.snapshot.catalog.resources > 0) then -- 20
		Content:save(resultPath, "failed: synchronized Catalog cache is empty") -- 21
		return -- 22
	end -- 20
	if not (progressEvents > 0) then -- 23
		Content:save(resultPath, "failed: forced Catalog sync emitted no progress") -- 24
		return -- 25
	end -- 23
	return Content:save(resultPath, "passed: source=" .. tostring(cached.snapshot.source) .. " resources=" .. tostring(#cached.snapshot.catalog.resources) .. " progressEvents=" .. tostring(progressEvents) .. " last=" .. tostring(lastProgress)) -- 26
end), forceSync) -- 12
