-- Run in a Dora test process with the example root and Assets/Script on the
-- module path. Invoke require("Test.Mobile.FeedLandscapeTest")() in a Dora thread.
-- Feed gets an isolated App geometry provider. Its imports, node transforms,
-- clipping hierarchy and AppChange subscription use the real engine.
local D = require("Dora")

local function find(node, tag)
	if node.tag == tag then return node end
	local found
	node:eachChild(function(child)
		found = find(child, tag)
		return found ~= nil
	end)
	return found
end

local function near(actual, expected, label)
	assert(math.abs(actual - expected) < 0.02,
		string.format("%s expected %.3f, got %.3f", label, expected, actual))
end

return function(source)
	local app = setmetatable({reducedMotion = true}, {__index = function(_, key) return D.App[key] end})
	local dora = setmetatable({App = app}, {__index = D})
	-- These draw meshes have no Node.size. Record their actual geometry
	-- arguments and still construct both production meshes.
	local visual = require("Dev.Mobile.Visual")
	local strip, clip
	local observed = setmetatable({
		SceneSurface = function(p)
			if p.width == app.visualSize.width and p.radius == 0 then strip = p end
			return visual.SceneSurface(p)
		end,
		RoundedStencil = function(p)
			if p.width == app.visualSize.width and p.height < app.visualSize.height then clip = p end
			return visual.RoundedStencil(p)
		end,
	}, {__index = visual})
	local env = setmetatable({require = function(name)
		if name == "Dora" then return dora end
		if name == "Dev.Mobile.Visual" then return observed end
		return require(name)
	end}, {__index = _G})
	local file = D.Path(D.Content.assetPath, "Script", "Dev", "Mobile", "Feed.lua")
	local feed = assert(load(source or D.Content:load(file), "@" .. file, "t", env))()
	local entry = {id = "geometry", kind = "local", title = "Orbit", fileName = "Game/init"}
	local host
	local report = {}
	local problems = {}
	local function check(name, w, h, left, top, right, bottom, dpr, portrait)
		strip, clip = nil, nil
		app.visualSize = D.Size(w, h)
		app.safeArea = D.Rect(left, bottom, w - left - right, h - top - bottom)
		app.devicePixelRatio = dpr
		if host then
			D.emit("AppChange", "Size")
		else
			host = feed.startMobileFeed({
				initialEntry = entry,
				getLocalEntries = function() return {entry} end,
				getDiscoverEntries = function() return {} end,
				takeReceivedFile = function() return "" end,
				onPlay = function() end, onRemix = function() end, prepare = function() end,
			})
		end
		D.sleep(0.04)
		local function get(tag) return assert(find(host, tag), "missing " .. tag) end
		local scene = get("mobile-feed-scene")
		near(scene.width, w, "scene width")
		near(scene.height, h, "scene height")
		near(host.scaleX, dpr, "host X scale")
		near(host.scaleY, dpr, "host Y scale")
		local function bounds(node)
			local lo = scene:convertToNodeSpace(node:convertToWorldSpace(D.Vec2.zero))
			local hi = scene:convertToNodeSpace(node:convertToWorldSpace(D.Vec2(node.width, node.height)))
			return {l=lo.x, b=lo.y, r=hi.x, t=hi.y, w=hi.x-lo.x, h=hi.y-lo.y, x=(lo.x+hi.x)/2, y=(lo.y+hi.y)/2}
		end
		local header = get("mobile-feed-header")
		assert(strip and clip, "missing header or card clipping mesh")
		near(strip.y + strip.height, h, "full bleed header")
		near(strip.y, h - top - 76, "header safe edge")
		near(clip.height, strip.y, "clip to header")
		near(header.children.first.y, strip.y, "header mesh origin")
		assert(header.order > get("mobile-feed-card-geometry").order, "header behind card")
		local function safe(tag)
			local box = bounds(get(tag))
			assert(box.w > 0 and box.h > 0 and box.l >= left - 0.02 and box.r <= w - right + 0.02
				and box.b >= bottom - 0.02 and box.t <= h - top + 0.02, name .. " unsafe " .. tag)
			return box
		end
		local toggle, settings = safe("mobile-feed-scene-toggle"), safe("mobile-feed-settings")
		near(toggle.y, h - top - 38, "toggle center")
		near(settings.y, toggle.y, "header alignment")
		local cart = safe("mobile-feed-cartridge")
		local art = bounds(assert(find(get("mobile-feed-cartridge"), "go-cartridge")))
		local badge, title = safe("mobile-feed-index"), safe("mobile-feed-current-title")
		report[#report + 1] = string.format("%s card=(%.2f,%.2f %.2fx%.2f) header=%.2f index=%.2f titleTop=%.2f margins=(%.2f,%.2f)",
			name, cart.l, cart.b, cart.w, cart.h, strip.y, badge.b, title.t, strip.y - cart.t, badge.b - bottom)
		print(report[#report])
		near(art.w, cart.w, "cartridge artwork width")
		near(art.h, cart.h, "cartridge artwork height")
		near(art.x, cart.x, "cartridge artwork X")
		near(art.y, cart.y, "cartridge artwork Y")
		near(cart.w, cart.h * 236 / 308, "cartridge aspect")
		near(badge.x, cart.x, "index alignment")
		assert(math.max(cart.t, badge.t, title.t) < strip.y, name .. " header overlap")
		assert(badge.t <= cart.b, name .. " index overlaps cartridge")
		if portrait then
			near(cart.x, w / 2, "portrait center")
			near(cart.y, portrait[1], "portrait Y")
			near(cart.h, portrait[2], "portrait height")
			near(badge.b, portrait[3], "portrait index")
			assert(title.t < badge.b, name .. " title overlaps index")
		else
			near(cart.x, left + (w - left - right) * 0.24, "left column")
			assert(math.max(cart.r, badge.r) < title.l, name .. " title overlaps cartridge or index")
			near(cart.b - badge.t, 2, "index gap")
			local topGap, bottomGap = strip.y - cart.t, badge.b - bottom
			if math.abs(topGap - bottomGap) >= 0.02 then
				problems[#problems + 1] = string.format("%s unequal margins %.2f, %.2f", name, topGap, bottomGap)
			end
			if cart.h < (strip.y - bottom - 26) * 0.8 then
				problems[#problems + 1] = name .. " undersized cartridge"
			end
		end
		return cart, badge
	end
	local ok, err = xpcall(function()
		-- Recorded portrait positions from the original Feed, in logical points.
		check("portrait", 390,844, 0,47,0,34, 3, {482.835,393.624,238.67})
		check("short portrait", 375,667, 0,20,0,0, 2, {385.615,308.493,194.23})
		local left = check("left cutout", 844,390, 46,0,0,20, 3)
		local right = check("right cutout", 844,390, 0,0,46,20, 3)
		near(left.x - right.x, 46, "same-size 180 degree rotation")
		near(left.h, right.h, "same-size card height")
		check("visible bars", 800,360, 0,24,0,16, 2.5)
		check("compact", 720,320, 0,0,0,0, 2)
		check("wide", 1080,540, 36,0,8,18, 1)
		-- OPPO 1604x720, density 2. The cutout crosses sides without a resize.
		-- Keep the half-point origin so no pixel vanishes to integer rounding.
		local oppo90, badge90 = check("OPPO 90", 802,360, 41.5,0,0,32, 2)
		local oppo270, badge270 = check("OPPO 270", 802,360, 0,0,41.5,32, 2)
		near((oppo90.x - oppo270.x) * 2, 83, "OPPO cartridge shift in pixels")
		near((badge90.x - badge270.x) * 2, 83, "OPPO index shift in pixels")
		check("return to portrait", 390,844, 0,47,0,34, 3, {482.835,393.624,238.67})
		assert(#problems == 0, table.concat(problems, " | "))
		for _, card in ipairs({oppo90, oppo270}) do
			near(card.h * 2, 404, "OPPO cartridge pixel height")
			near(card.w * 2, 404 * 236 / 308, "OPPO cartridge pixel width")
		end
		for _, badge in ipairs({badge90, badge270}) do
			near(badge.b * 2 - 64, 24, "OPPO index to Home gesture clearance in pixels")
			near(badge.h * 2, 48, "OPPO index pixel height")
		end
	end, debug.traceback)
	if host then host:removeFromParent(true) end
	if not ok then error(table.concat(report, "\n") .. "\n" .. err, 0) end
	return table.concat(report, "\n")
end
