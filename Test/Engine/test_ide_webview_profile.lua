-- Exercise the production asset handlers with a Windows application profile.
local root = assert(os.getenv("DORA_ENGINE_ROOT"), "Set DORA_ENGINE_ROOT")
local file = assert(io.open(arg[1] or root .. "/Assets/Script/Dev/WebServer.lua"))
local source = file:read("*a")
file:close()

local function section(first, nextSection)
	local start = assert(source:find(first, 1, true))
	local finish = assert(source:find(nextSection, start + #first, true))
	return source:sub(start, finish - 1)
end

local function normalize(path)
	local parts = {}
	for part in path:gmatch("[^/\\]+") do
		if part == ".." then
			table.remove(parts)
		elseif part ~= "." then
			parts[#parts + 1] = part
		end
	end
	return table.concat(parts, "/")
end

local Path = setmetatable({
	getRelative = function(_, path, base)
		path, base = path:gsub("\\", "/"), base:gsub("\\", "/")
		if path == base then return "." end
		local prefix = base .. "/"
		if path:sub(1, #prefix) == prefix then return path:sub(#prefix + 1) end
		return "../outside"
	end,
	getPath = function(_, path) return path:match("^(.*)/") end,
	getFilename = function(_, path) return path:match("([^/]+)$") end,
	getName = function(_, path) return (path:gsub("%.[^./]+$", "")) end,
	getExt = function(_, path) return path:match("%.([^./]+)$") or "" end,
}, {__call = function(_, ...) return normalize(table.concat({...}, "/")) end})

local app = "C:/Dora"
local profile = app .. "/.ide-webview2"
local legacy = app .. "/ide-webview2"
local project = app .. "/project"
local sameName = project .. "/.ide-webview2"
local keptFile = app .. "/keep.txt"
local dirs = {
	["c:"] = {"Dora"},
	[app:lower()] = {".ide-webview2", "ide-webview2", "project"},
	[profile:lower()] = {},
	[legacy:lower()] = {},
	[project:lower()] = {".ide-webview2"},
	[sameName:lower()] = {},
}
local Content = {
	appPath = app, writablePath = app, assetPath = "C:/assets",
	isAbsolutePath = function(_, path) return path:match("^%a:[/\\]") ~= nil end,
	getFullPath = function(_, path) return Path(app, path) end,
	getDirs = function(_, path) return dirs[normalize(path):lower()] or {} end,
	getFiles = function(_, path)
		if path == app then return {"keep.txt"} end
		if path == "C:/assets/Script/Lib" then return {"helper.lua"} end
		return {}
	end,
	isdir = function(_, path) return dirs[normalize(path):lower()] ~= nil end,
	exist = function(self, path) return self:isdir(path) or normalize(path):lower() == keptFile:lower() end,
	glob = function() return {".ide-webview2/profile.txt", "ide-webview2/old.txt", "project/.ide-webview2/user.txt", "keep.txt"} end,
}
local handlers, deleted = {}, {}
local function register(_, route, handler) handlers[route] = handler end
local env = setmetatable({
	App = {platform = "Windows", locale = "en"},
	Content = Content,
	Path = Path,
	HttpServer = {post = register, postSchedule = register},
	require = function(name)
		assert(name == "Script.Dev.Entry")
		return {getEngineDev = function() return false end}
	end,
	deleteAsset = function(path) deleted[#deleted + 1] = path; return true end,
}, {__index = _G})
local handlersSource = table.concat({
	section("local relativeToRoot", "local getProjectSourceRoot"),
	section('HttpServer:post("/delete"', "local projectFallbackPaths"),
	section("local extentionLevels", 'HttpServer:post("/entry/list",'),
}, "\n")
assert(load(handlersSource, "production Web IDE asset handlers", "t", env))()

local function call(route, body) return handlers[route]({body = body}) end
local assets = call("/assets", {})
assert(#assets.children == 4 and assets.children[2].key == legacy and assets.children[3].key == project)
local rootListing = call("/assets/children", {path = app})
assert(rootListing.success and #rootListing.children == 3)
for _, node in ipairs(rootListing.children) do assert(node.key ~= profile) end
local projectListing = call("/assets/children", {path = project})
assert(projectListing.success and projectListing.children[1].key == sameName)
assert(not call("/assets/children", {path = profile}).success)
assert(not call("/assets/files", {path = profile}).success)
local files = call("/assets/files", {path = app}).files
assert(#files == 3 and files[1] == legacy .. "/old.txt" and files[2] == sameName .. "/user.txt" and files[3] == keptFile)

for _, protected in ipairs({profile, app .. "/project/../.IDE-WEBVIEW2"}) do
	local result = call("/assets/batch", {operation = "delete", sources = {keptFile, protected}})
	assert(not result.success and result.message:find("WebView2", 1, true) and #deleted == 0)
end
Content.writablePath = "C:"
local parentResult = call("/assets/batch", {operation = "delete", sources = {app, profile}})
assert(not parentResult.success and parentResult.message:find("WebView2", 1, true) and #deleted == 0)
Content.writablePath = app
assert(not call("/delete", {path = ".ide-webview2"}).success and #deleted == 0)
assert(call("/assets/batch", {operation = "delete", sources = {sameName}}).success and deleted[1] == sameName)
assert(call("/assets/batch", {operation = "delete", sources = {legacy}}).success and deleted[2] == legacy)
Content.writablePath = profile
assert(#call("/assets", {}).children == 1)
Content.writablePath = app
env.App.platform = "macOS"
assert(#call("/assets/children", {path = app}).children == 4)
print("PASS: WebView2 profile hidden from asset listings and rejected before batch deletion")
