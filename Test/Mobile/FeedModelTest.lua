-- [ts]: FeedModelTest.ts
local ____lualib = require("lualib_bundle") -- 1
local Error = ____lualib.Error -- 1
local RangeError = ____lualib.RangeError -- 1
local ReferenceError = ____lualib.ReferenceError -- 1
local SyntaxError = ____lualib.SyntaxError -- 1
local TypeError = ____lualib.TypeError -- 1
local URIError = ____lualib.URIError -- 1
local __TS__New = ____lualib.__TS__New -- 1
local __TS__ArrayMap = ____lualib.__TS__ArrayMap -- 1
local __TS__ObjectAssign = ____lualib.__TS__ObjectAssign -- 1
local ____exports = {} -- 1
local ____Dora = require("Dora") -- 1
local Content = ____Dora.Content -- 1
local ____FeedModel = require("Dev.Mobile.FeedModel") -- 2
local getReusableCardIndices = ____FeedModel.getReusableCardIndices -- 3
local getCoverScales = ____FeedModel.getCoverScales -- 4
local getFeedProjectGroup = ____FeedModel.getFeedProjectGroup -- 5
local groupFeedProjects = ____FeedModel.groupFeedProjects -- 6
local normalizeFeedIndex = ____FeedModel.normalizeFeedIndex -- 7
local resolveDiscoverRefreshTab = ____FeedModel.resolveDiscoverRefreshTab -- 8
local resolveFeedGesture = ____FeedModel.resolveFeedGesture -- 9
local resolveFeedLocation = ____FeedModel.resolveFeedLocation -- 10
local stableCoverColor = ____FeedModel.stableCoverColor -- 11
local resultPath = "/tmp/dora-mobile-feed-model.result" -- 14
local function expect(condition, message) -- 16
	if not condition then -- 16
		error( -- 17
			__TS__New(Error, message), -- 17
			0 -- 17
		) -- 17
	end -- 17
end -- 16
do -- 16
	local function ____catch(____error) -- 16
		Content:save( -- 73
			resultPath, -- 73
			"failed: " .. tostring(____error) -- 73
		) -- 73
	end -- 73
	local ____try, ____hasReturned = pcall(function() -- 73
		expect( -- 21
			normalizeFeedIndex(-4, 5) == 0, -- 21
			"negative index should clamp to zero" -- 21
		) -- 21
		expect( -- 22
			normalizeFeedIndex(8, 5) == 4, -- 22
			"large index should clamp to the last card" -- 22
		) -- 22
		expect( -- 23
			normalizeFeedIndex(2.8, 5) == 2, -- 23
			"fractional index should be floored" -- 23
		) -- 23
		expect( -- 24
			table.concat( -- 24
				getReusableCardIndices(0, 8), -- 24
				"," -- 24
			) == "0,1", -- 24
			"first card pool mismatch" -- 24
		) -- 24
		expect( -- 25
			table.concat( -- 25
				getReusableCardIndices(4, 8), -- 25
				"," -- 25
			) == "3,4,5", -- 25
			"middle card pool mismatch" -- 25
		) -- 25
		expect( -- 26
			table.concat( -- 26
				getReusableCardIndices(7, 8), -- 26
				"," -- 26
			) == "6,7", -- 26
			"last card pool mismatch" -- 26
		) -- 26
		expect( -- 27
			table.concat( -- 27
				getReusableCardIndices(50, 100), -- 27
				"," -- 27
			) == "49,50,51", -- 27
			"long-list pool must stay capped at three cards" -- 27
		) -- 27
		do -- 27
			local i = 0 -- 28
			while i < 10000 do -- 28
				local pool = getReusableCardIndices(i % 1000, 1000) -- 29
				expect(#pool <= 3, "rapid long-list paging exceeded the three-card window") -- 30
				i = i + 1 -- 28
			end -- 28
		end -- 28
		expect( -- 32
			resolveFeedGesture(220, 10, 400, 800) == "remix", -- 32
			"right swipe should open Remix" -- 32
		) -- 32
		expect( -- 33
			resolveFeedGesture(-220, 10, 400, 800) == "play", -- 33
			"left swipe should start Play" -- 33
		) -- 33
		expect( -- 34
			resolveFeedGesture(4, 160, 400, 800) == "next", -- 34
			"vertical swipe should advance" -- 34
		) -- 34
		expect( -- 35
			resolveFeedGesture( -- 35
				220, -- 35
				10, -- 35
				400, -- 35
				800, -- 35
				true -- 35
			) == "none", -- 35
			"captured control should suppress gestures" -- 35
		) -- 35
		expect( -- 36
			stableCoverColor("same-id") == stableCoverColor("same-id"), -- 36
			"cover color should be stable" -- 36
		) -- 36
		expect( -- 37
			resolveDiscoverRefreshTab("local", false, 0, 1) == "discover", -- 37
			"first Catalog result should open Discover" -- 37
		) -- 37
		expect( -- 38
			resolveDiscoverRefreshTab("local", true, 0, 1) == "local", -- 38
			"user-selected Local tab must be preserved" -- 38
		) -- 38
		expect( -- 39
			resolveDiscoverRefreshTab("discover", true, 1, 2) == "discover", -- 39
			"Discover refresh must preserve active tab" -- 39
		) -- 39
		expect( -- 40
			resolveDiscoverRefreshTab("local", false, 0, 0) == "local", -- 40
			"empty Catalog refresh must not switch tabs" -- 40
		) -- 40
		expect( -- 41
			resolveDiscoverRefreshTab( -- 41
				"local", -- 41
				false, -- 41
				0, -- 41
				2, -- 41
				3 -- 41
			) == "local", -- 41
			"Catalog sync stole Local with existing projects" -- 41
		) -- 41
		local locals = __TS__ArrayMap( -- 42
			{"A", "B", "C"}, -- 42
			function(____, id) return { -- 42
				id = id, -- 42
				title = id, -- 42
				description = "", -- 42
				kind = "local", -- 42
				fileName = id .. "/init", -- 42
				workDir = id -- 42
			} end -- 42
		) -- 42
		local discover = {__TS__ObjectAssign({}, locals[2], {id = "catalog-B", kind = "discover"})} -- 43
		expect( -- 44
			resolveFeedLocation(locals, discover).tab == "local", -- 44
			"Local must be the default" -- 44
		) -- 44
		expect( -- 45
			resolveFeedLocation({}, discover).tab == "discover", -- 45
			"Empty Local must show Discover" -- 45
		) -- 45
		expect( -- 46
			resolveFeedLocation({locals[3], locals[1], locals[2]}, discover, locals[2]).index == 2, -- 46
			"Return must follow reordered project" -- 46
		) -- 46
		expect( -- 47
			resolveFeedLocation(locals, discover, discover[1]).tab == "discover", -- 47
			"Return should retain origin tab" -- 47
		) -- 47
		expect( -- 48
			resolveFeedLocation(locals, {}, discover[1]).index == 1, -- 48
			"Installed Catalog project should match local path" -- 48
		) -- 48
		expect( -- 49
			resolveFeedLocation( -- 49
				{__TS__ObjectAssign({}, locals[2], {id = "renamed"})}, -- 49
				{}, -- 49
				locals[2] -- 49
			).index == 0, -- 49
			"Rename must retain project identity" -- 49
		) -- 49
		expect( -- 50
			getFeedProjectGroup("  alpha") == "A", -- 50
			"Latin initials should normalize to uppercase" -- 50
		) -- 50
		expect( -- 51
			getFeedProjectGroup("中文作品") == "Z", -- 51
			"Chinese titles should use the pinyin initial" -- 51
		) -- 51
		expect( -- 52
			getFeedProjectGroup("2026 demo") == "#", -- 52
			"numeric initials should be grouped under Other" -- 52
		) -- 52
		local grouped = groupFeedProjects({ -- 53
			__TS__ObjectAssign({}, locals[1], {id = "zh", title = "中文作品"}), -- 54
			__TS__ObjectAssign({}, locals[1], {id = "beta", title = "beta"}), -- 55
			__TS__ObjectAssign({}, locals[1], {id = "four", title = "04 demo"}), -- 56
			__TS__ObjectAssign({}, locals[1], {id = "zoo", title = "Zoo"}), -- 57
			__TS__ObjectAssign({}, locals[1], {id = "alpha", title = "Alpha"}), -- 58
			__TS__ObjectAssign({}, locals[1], {id = "zebra", title = "Zebra"}), -- 59
			__TS__ObjectAssign({}, locals[1], {id = "number", title = "01 demo"}) -- 60
		}) -- 60
		expect( -- 62
			table.concat( -- 62
				__TS__ArrayMap( -- 62
					grouped, -- 62
					function(____, group) return group.key end -- 62
				), -- 62
				"," -- 62
			) == "A,B,Z,#", -- 62
			"project groups must be A-Z with Other last" -- 62
		) -- 62
		expect( -- 63
			table.concat( -- 63
				__TS__ArrayMap( -- 63
					grouped[3].entries, -- 63
					function(____, entry) return entry.id end -- 63
				), -- 63
				"," -- 63
			) == "zebra,zh,zoo", -- 63
			"pinyin and Latin titles should sort together" -- 63
		) -- 63
		expect( -- 64
			table.concat( -- 64
				__TS__ArrayMap( -- 64
					grouped[4].entries, -- 64
					function(____, entry) return entry.title end -- 64
				), -- 64
				"," -- 64
			) == "01 demo,04 demo", -- 64
			"Other group sorting mismatch" -- 64
		) -- 64
		local landscapeScales = getCoverScales(1920, 1080, 390, 390) -- 65
		expect( -- 66
			math.abs(landscapeScales.contain - 390 / 1920) < 0.0001, -- 66
			"landscape cover contain scale mismatch" -- 66
		) -- 66
		expect( -- 67
			math.abs(landscapeScales.cover - 390 / 1080) < 0.0001, -- 67
			"landscape cover fill scale mismatch" -- 67
		) -- 67
		local portraitScales = getCoverScales(600, 900, 400, 240) -- 68
		expect( -- 69
			math.abs(portraitScales.contain - 240 / 900) < 0.0001, -- 69
			"portrait cover contain scale mismatch" -- 69
		) -- 69
		expect( -- 70
			math.abs(portraitScales.cover - 400 / 600) < 0.0001, -- 70
			"portrait cover fill scale mismatch" -- 70
		) -- 70
		Content:save(resultPath, "passed") -- 71
	end) -- 71
	if not ____try then -- 71
		____catch(____hasReturned) -- 71
	end -- 71
end -- 71
return ____exports -- 71