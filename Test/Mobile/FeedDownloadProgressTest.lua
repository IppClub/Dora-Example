-- Mock Git progress: no repository downloads or Agent sessions.
local D = require("Dora")
local theme = require("Dev.Mobile.Theme").goTheme
-- SceneSurface uses a mesh without Node.size. Capture its dimensions while
-- still constructing the production track and fill, as in FeedLandscapeTest.
local visual = require("Dev.Mobile.Visual")
local bars = {}
local observed = setmetatable({SceneSurface=function(p)
	if p.height==5 and p.radius==2.5 then bars[#bars+1]=p end
	return visual.SceneSurface(p)
end}, {__index=visual})
local env = setmetatable({require=function(name)
	if name=="Dev.Mobile.Visual" then return observed end
	return require(name)
end}, {__index=_G})
local file = D.Path(D.Content.assetPath, "Script", "Dev", "Mobile", "Feed.lua")
local F = assert(load(D.Content:load(file), "@"..file, "t", env))()
local function find(node, tag)
	if node.tag == tag then return node end
	local result
	node:eachChild(function(child) result = find(child, tag); return result ~= nil end)
	return result
end
D.thread(function()
	local previousSize, hidden, host = D.App.winSize, {}, nil
	local ok, err = xpcall(function()
		assert(D.HttpServer.wsConnectionCount == 0, "Disconnect Web IDE before native UI tests")
		D.Director.systemUI:eachChild(function(node)
			if node.visible then hidden[#hidden+1] = node; node.visible = false end
			return false
		end)
		for _, size in ipairs({D.Size(390,820), D.Size(640,480), D.Size(960,400)}) do
			D.App.winSize = size; D.sleep(0.15)
			local progress, done, repair
			local entry = {id="git-progress-fixture", title="Download preview", description="Mock repository", kind="discover", installed=false}
			host = F.startMobileFeed({initialEntry=entry,
				getLocalEntries=function() return {} end, getDiscoverEntries=function() return {entry} end,
				onPlay=function() error("Unexpected Play") end, onRemix=function() error("Unexpected Remix") end,
				prepare=function(_, retry, onProgress, onDone) progress=onProgress; done=onDone; repair=retry end,
			})
			local function get(tag) return assert(find(host, tag), tag) end
			local function check(percent, status, truncated)
				local overlay = get("mobile-feed-download")
				assert(overlay.touchEnabled and overlay.swallowTouches and overlay.order > get("mobile-feed-header").order)
				assert(not get("mobile-feed-play").touchEnabled and not get("mobile-feed-remix").touchEnabled, "Download must block actions")
				local label, cancel = get("mobile-feed-download-percent"), get("mobile-feed-download-cancel")
				local gap = label.y-label.anchor.y*label.height-cancel.y-(1-cancel.anchor.y)*cancel.height
				if truncated then
					print(string.format("Download %dx%d %d%% label %.2fx%.2f cancel gap %.2f", size.width, size.height, percent, label.width, label.height, gap))
				end
				assert(gap>0, "Status overlaps cancel")
				local expected = tostring(percent).."% · "..status
				assert(label.text:sub(1,#expected)==expected, "Wrong progress or message: "..label.text)
				assert(not label.text:find("[\r\n\t]") and utf8.len(label.text), "Invalid multiline or broken UTF-8 status")
				if truncated then
					assert(label.text:match("…$"), "Missing truncation indicator")
				else
					assert(label.text==expected, "Stale progress: "..label.text)
				end
				assert(label.width>0 and label.width<=D.App.safeArea.width-64+0.01, "Status outside its available width")
				local track = get("mobile-feed-download-track")
				local n = percent==0 and 1 or 2
				assert(track.children.count==n and #bars==n, "Unexpected progress layers")
				local back, fill = bars[1], bars[2]
				assert(back.fillColor==theme.border and back.width>0)
				assert(label.y+(1-label.anchor.y)*label.height<back.y, "Status overlaps track")
				if fill then
					assert(fill.fillColor==theme.brand and fill.x==back.x and fill.y==back.y)
					assert(math.abs(fill.width/back.width-percent/100)<0.001, "Incorrect progress fill")
				end
				bars = {}
			end
			local initial = D.App.locale:match("^zh") and "准备安装…" or "Preparing install…"
			bars = {}
			get("mobile-feed-remix"):emit("Tapped")
			assert(repair==false)
			check(0, initial)
			progress(0.5, "Receiving objects: 50%\n" .. string.rep("long Git status ", 12))
			check(50, "Receiving objects: 50% ", true)
			D.App:saveScreenshot("/tmp/dora-download-progress-" .. size.width); D.sleep(0.15)
			progress(0.75, string.rep("同步🙂\r\n\t", 50), 2048)
			check(75, "2.0 KiB · 同步🙂 ", true)
			progress(2, "Complete", 1024)
			check(100, "2.0 KiB · Complete")
			progress(-1, "Retry")
			check(0, "2.0 KiB · Retry")
			done(false,nil,"Test failure",true)
			assert(not find(host,"mobile-feed-download"))
			local retry = get("mobile-feed-remix")
			assert(retry.touchEnabled)
			bars = {}
			retry:emit("Tapped")
			assert(repair==true, "Retry lost repair request")
			check(0, initial)
			host:removeFromParent(true); host=nil
		end
	end, debug.traceback)
	if host then host:removeFromParent(true) end
	D.App.winSize = previousSize
	for _, node in ipairs(hidden) do node.visible=true end
	D.Content:save("/tmp/dora-download-progress.result", ok and "passed: portrait/640x480/landscape; progress/clamp/retry/message clipping" or tostring(err))
end)
