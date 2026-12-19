-- Exercise the production native-IDE transition coroutine with controlled frames.
local root = assert(os.getenv('DORA_ENGINE_ROOT') or arg[1], 'Set DORA_ENGINE_ROOT')
local function fixture(options)
	options = options or {}
	local app = {frame = 0, runningTime = 0}
	local node = {running = false, lastError = '', parent = {}, unloaded = false}
	local status = {running = true, runId = 1}
	local children = options.empty and {} or {node}
	local tree = {traverseAll = function(_, callback)
		assert(not callback({}), "must continue past the scene root")
		for _, child in ipairs(children) do if callback(child) then return true end end
		return true
	end}
	local empty = {traverseAll = function() return true end}
	local dora = {App = app, Director = {entry = tree, ui = empty, ui3D = empty, postNode = empty},
		sleep = function()
			app.frame = app.frame + 1
			app.runningTime = app.runningTime + (options.step or 0.01)
			if options.tick then options.tick(app, node, status, children) end
		end}
	dora.tolua = {cast = function(value, name) assert(name == 'GodotNode'); return value.lastError and value or nil end}
	local env = setmetatable({require = function(name) assert(name == 'Dora'); return dora end}, {__index = _G})
	local module = assert(loadfile(root .. '/Assets/Script/Dev/RunTransition.lua', 't', env))()
	local ok, err, monitor = module.waitForFrameAsync({getCurrentEntryStatus = function() return status end}, 1, options.expected, options.checkPreview)
	return ok, err, app.frame, {monitor=monitor, node=node, status=status, app=app}
end
local ok, err, frame = fixture({tick = function(app, node) node.running = app.frame >= 5 end})
assert(ok and not err and frame == 7, 'must wait for Godot readiness and two submitted frames')
ok, err, frame = fixture({empty = true})
assert(ok and frame == 3, 'ordinary native runs wait for fresh Dora frames')
ok, err = fixture({empty = true, expected = true})
assert(not ok and err:find('did not create', 1, true))
ok, err = fixture({tick = function(_, node, _, children)
	node.lastError = 'runtime boot failed'; node.parent = nil; children[1] = nil
end})
assert(not ok and err == 'runtime boot failed', 'retain diagnostics even if the game update removes the node')
ok, err = fixture({tick = function(_, node) node.parent = nil end})
assert(not ok and err:find('removed', 1, true))
ok, err = fixture({tick = function(_, node) node.unloaded = true end})
assert(not ok and err:find('removed', 1, true))
for _, action in ipairs({'stop', 'supersede'}) do
	ok, err = fixture({tick = function(_, _, status)
		if action == 'stop' then status.running = false else status.runId = 2 end
	end})
	assert(not ok and err:find('superseded', 1, true))
end
ok, err = fixture({step = 15})
assert(not ok and err:find('timed out', 1, true))
ok, err, frame = fixture({tick = function(app, node) node.running = app.frame ~= 2 end})
assert(ok and frame == 5, 'readiness lost during drain must restart the frame wait')
local observed
ok, err, frame, observed = fixture({tick=function(_,node) node.running=true end})
assert(ok and observed.monitor())
observed.app.runningTime=120
assert(observed.monitor(), 'the first-frame timeout must not expire a ready run monitor')
observed.node.lastError='res://main.gd:8: invalid call'
local healthy, runtimeError=observed.monitor()
assert(not healthy and runtimeError=='res://main.gd:8: invalid call')
observed.node.lastError=''; observed.node.parent=nil
assert(not observed.monitor(), 'node removal during preview must fail')
local checks=0
ok, err = fixture({tick=function(_,node) node.running=true end,checkPreview=function() checks=checks+1 end})
assert(ok and checks>0, 'preview cancellation and startup budgets must run while waiting')
print('PASS: native run transition waits for asynchronous Godot readiness and submitted frames; failures, removal, timeout, cancellation and superseded runs never switch views')

-- Exercise the generated /run handler together with any helpers Yue emits
-- immediately before it. Explicit Godot runs also wait for the first frame.
local file = assert(io.open(root .. '/Assets/Script/Dev/WebServer.lua'))
local source = file:read('a');file:close()
local statusStart = assert(source:find('HttpServer:post("/run/status",', 1, true))
local first = assert(source:find('\nend%)', statusStart)) + 5
local handlerStart = assert(source:find('HttpServer:postSchedule("/run",', first, true))
local last = assert(source:find('\nend%)', handlerStart)) + 4
local handler, calls, currentId, failScript, supersede, failTransition, launched, expectsGodot
local entry = {
 allClear = function() end,
 getCurrentEntryStatus = function() return {running=true,runId=currentId} end,
 enterEntryAsync = function(value)
  launched=value
  currentId=currentId+1
  if supersede then currentId=currentId+1 end
  return not failScript, failScript and 'script error' or nil
 end,
}
local path = setmetatable({getPath=function(_,p) return p:match('^(.*)/') end,
 getName=function(_,p) return p:match('([^/]+)$') end,
 getFilename=function(_,p) return p:match('([^/]+)$') end,
 getExt=function(_,p) return p:match('%.([^./]+)$') or '' end,
 replaceExt=function(_,p) return p:gsub('%.[^./]+$','') end},
 {__call=function(_,...)return table.concat({...},'/')end})
local doraProject = {file='/game/init.lua',root='/game',kind='dora'}
local cartProject = {file='/game/game.tic',root='/game',kind='tic80'}
local godotProject = {file='/godot/project.godot',root='/godot',kind='godot'}
local projects = {
 ['/game']=doraProject, [doraProject.file]=doraProject,
 [cartProject.file]=cartProject, ['/godot']=godotProject, [godotProject.file]=godotProject,
}
local env=setmetatable({HttpServer={postSchedule=function(_,route,fn)assert(route=='/run');handler=fn end},
 Content={
  isAbsolutePath=function(_,p) return p:sub(1,1)=='/' end,
  exist=function(_,p) return projects[p]~=nil or p=='/source-only' end,
  isdir=function(_,p) return p=='/game' or p=='/godot' or p=='/source-only' end,
 },
 Director={findProjectEntry=function(_,p) return projects[p] end},
 Path=path,getProjectDirFromFile=function(p)
  local project=projects[p]
  return project and project.root
 end,
 require=function(name)
  if name=='Script.Dev.Entry' then return entry end
  assert(name=='Script.Dev.RunTransition')
  return {waitForFrameAsync=function(_,id,expected)
   calls=calls+1;assert(id==1 and (expected==true)==(expectsGodot==true))
   return not failTransition,failTransition and 'Godot boot error' or nil
  end}
 end},{__index=_G})
assert(load(source:sub(first,last),'production /run handler','t',env))()
for _,asProj in ipairs({true,false}) do
 for _,waitForFrame in ipairs({true,false}) do
  calls,currentId=0,0
  local result=handler({body={file='/game/init.lua',asProj=asProj,waitForFrame=waitForFrame}})
  assert(result.success and calls==(waitForFrame and 1 or 0))
 end
 calls,currentId,failTransition=0,0,true
 local result=handler({body={file='/game/init.lua',asProj=asProj,waitForFrame=true}})
 assert(not result.success and result.err=='Godot boot error');failTransition=false
 calls,currentId,failScript=0,0,true
 result=handler({body={file='/game/init.lua',asProj=asProj,waitForFrame=true}})
 assert(not result.success and result.err=='script error' and calls==0);failScript=false
 calls,currentId,supersede=0,0,true
 handler({body={file='/game/init.lua',asProj=asProj,waitForFrame=true}})
 assert(calls==1);supersede=false
end
calls,currentId=0,0
local result=handler({body={file='/game',waitForFrame=true}})
assert(result.success and calls==1)
assert(launched.fileName==doraProject.file and launched.workDir=='/game' and launched.runKind=='project')
result=handler({body={file='/source-only',asProj=true,waitForFrame=true}})
assert(not result.success and result.code=='NO_PROJECT_ENTRY' and calls==1)
for _, body in ipairs({
 {file=cartProject.file,asProj=false,projectRoot='/game'},
 {file=cartProject.file,projectRoot='/game'},
}) do
 calls,currentId=0,0
 result=handler({body=body})
 assert(result.success and calls==0 and launched.fileName==cartProject.file and launched.projectKind=='tic80')
end
calls,currentId,expectsGodot=0,0,true
result=handler({body={file=godotProject.file,asProj=false}})
assert(result.success and calls==1 and launched.fileName==godotProject.file and launched.projectKind=='godot')
print('PASS: production /run preserves explicit carts, waits for Godot and honors optional frame waits and startup errors')
