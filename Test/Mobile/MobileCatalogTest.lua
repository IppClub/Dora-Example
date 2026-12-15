-- [yue]: Test/Mobile/MobileCatalogTest.yue
local Content = Dora.Content -- 1
local resultPath = "/tmp/dora-mobile-catalog-sync.result" -- 2
local expect -- 3
expect = function(condition, message) -- 3
	if not condition then -- 3
		return error(message) -- 3
	end -- 3
end -- 3
local run -- 5
run = function() -- 5
	Content:save(resultPath, "stage: success") -- 6
	local progressMessage = "" -- 7
	local successDone = false -- 8
	local successOperation -- 9
	successOperation = function(options) -- 9
		options:onStatus({ -- 10
			progress = 0.5, -- 10
			message = "Validating Catalog" -- 10
		}) -- 10
		return { -- 11
			addCallbacks = function(self, onSuccess, onFailure) -- 11
				return onSuccess(nil, { -- 11
					success = true -- 11
				}) -- 11
			end -- 11
		} -- 11
	end -- 9
	local mobileCatalog = require("Dev.Mobile.MobileCatalog") -- 12
	mobileCatalog.syncMobileCatalog((function(message) -- 13
		progressMessage = message -- 13
	end), (function(success, message) -- 13
		expect(success and message == nil, "successful Catalog sync result mismatch") -- 14
		successDone = true -- 15
	end), successOperation) -- 13
	expect(successDone, "successful Catalog sync callback did not complete") -- 17
	expect(progressMessage == "Validating Catalog", "Catalog progress forwarding mismatch") -- 18
	Content:save(resultPath, "stage: failure") -- 20
	local failureDone = false -- 21
	local failureOperation -- 22
	failureOperation = function(options) -- 22
		return { -- 23
			addCallbacks = function(self, onSuccess, onFailure) -- 23
				return onSuccess(nil, { -- 23
					success = false, -- 23
					message = "offline" -- 23
				}) -- 23
			end -- 23
		} -- 23
	end -- 22
	mobileCatalog.syncMobileCatalog((function() end), (function(success, message) -- 24
		expect(not success and message == "offline", "failed Catalog sync result mismatch") -- 25
		failureDone = true -- 26
	end), failureOperation) -- 24
	expect(failureDone, "failed Catalog sync callback did not complete") -- 28
	Content:save(resultPath, "stage: rejection") -- 30
	local rejectedDone = false -- 31
	local rejectedOperation -- 32
	rejectedOperation = function(options) -- 32
		return { -- 33
			addCallbacks = function(self, onSuccess, onFailure) -- 33
				return onFailure(nil, "network exception") -- 33
			end -- 33
		} -- 33
	end -- 32
	mobileCatalog.syncMobileCatalog((function() end), (function(success, message) -- 34
		expect(not success and (message:match("network exception") ~= nil), "rejected Catalog sync result mismatch") -- 35
		rejectedDone = true -- 36
	end), rejectedOperation) -- 34
	return expect(rejectedDone, "rejected Catalog sync callback did not complete") -- 38
end -- 5
local success, err = pcall(run) -- 40
return Content:save(resultPath, (function() -- 41
	if success then -- 41
		return "passed" -- 41
	else -- 41
		return "failed: " .. tostring(err) -- 41
	end -- 41
end)()) -- 41
