import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';

// Execute the generated WebServer implementation with a simulated AppWS
// transport. Reply filtering, validation, timeouts and saves stay production code.
export function createTestWebServer(root, response, save) {
 const source=readFileSync(join(root,'Assets/Script/Dev/WebServer.lua'),'utf8');
 function block(start,end) {
  const from=source.indexOf(start), to=source.indexOf(end,from);
  assert.ok(from>=0 && to>from,'WebServer boundary missing: '+start);
  return source.slice(from,to);
 }
 const compiler=block('local webIDECompilerReady = false','local compilerReadyTimeout')
  +block('local transpileTSFile --','local buildTypeScriptFiles');
 const harness=String.raw`
local file,content,root,connected,success,luaCode,message,kind,canSave,cancelled = table.unpack(arg)
local sent,received,savedPath,savedCode=0,nil,nil,nil
local HttpServer={wsConnectionCount=tonumber(connected)}
function HttpServer:post(path,callback) self.getJob=callback end
local Director={systemUI={}}
local App={runningTime=0}
local Content={assetPath='assets'}
function Content:save(path,code)
 assert(not savedPath,'duplicate file save')
 savedPath,savedCode=path,code
 return canSave=='true'
end
local Path={}
function Path:replaceExt(path,extension) return (path:gsub('%.tsx?$','.'..extension)) end
local function compilerDefaultLib() return 'Dora.d.ts' end
local function projectCompilerScriptRoot(r) return r end
local function collectTSVirtualFiles(r) return {{file=file,content=content}} end
local function supportsCompilerWebView() return false end
local function identity(value) return value end
local json={encode=identity,decode=identity}
local function Node()
 return {
  addTo=function() end,
  gslot=function(self,slot,cb) assert(slot=='AppWS');received=cb end,
  removeFromParent=function() received=nil end,
 }
end
local function wait(done)
 for _=0,100 do
  if done() then return end
  App.runningTime=App.runningTime+1
 end
 error('timeout was not enforced')
end
local function emit(slot,action,payload)
 assert(slot=='AppWS' and action=='Send')
 local function reply(data) received({type='Receive',msg=data}) end
 sent=sent+1
 if payload.name=='TranspileTSProbe' then
  reply({name=payload.name,id=payload.id,success=true,httpSnapshot=true})
  return
 end
 assert(payload.name=='TranspileTS' and payload.file==file and payload.snapshotViaHttp==true)
 local job=HttpServer.getJob({body={id=payload.id}})
 assert(job.file==file and job.content==content and job.projectRoot==root)
 reply({name=payload.name,id='unrelated',success=true,luaCode='bad'})
 reply({name='unrelated',id=payload.id,success=true,luaCode='bad'})
 assert(not savedPath,'foreign WebSocket reply was accepted')
 if kind=='timeout' then return end
 reply({name='TranspileTSStarted',id=payload.id})
 if kind=='started-timeout' then return end
 reply({name=payload.name,id=payload.id,success=success=='true',
  luaCode=luaCode~='(absent)' and luaCode or nil, message=message~='' and message or nil,
  failureKind=kind~='' and kind or nil})
end
${compiler}
local result=transpileTSFile(file,content,root,nil,function() return cancelled=='true' end)
assert(result.file==file and sent==(connected=='0' and 0 or 2))
assert(not received or connected=='0','listener not released')
if kind=='timeout' then assert(App.runningTime==90) end
if kind=='started-timeout' then assert(App.runningTime==30) end
print(result.success,result.message or '',result.failureKind or '',result.interrupted or false,savedPath or '',savedCode or '')
`;
 return {transpileTSFile(file,content,projectRoot,files,isCancelled) {
  assert.equal(files,undefined);
  const {connected,reply,saved}=response();
  const args=[file,content,projectRoot,connected,reply.success,reply.luaCode??'(absent)',reply.message??'',
   reply.failureKind??'',saved,isCancelled?.()??false].map(String);
  const run=spawnSync(process.env.DORA_LUA||'lua',['-',...args],{input:harness,encoding:'utf8'});
  assert.equal(run.status,0,run.error?.message||run.stderr);
  const [ok,message,failureKind,interrupted,path,code]=run.stdout.replace(/\r?\n$/,'').split('\t');
  if(path) save(path,code);
  return {file,success:ok==='true',...(message&&{message}),...(failureKind&&{failureKind}),
    ...(interrupted==='true'&&{interrupted:true})};
 }};
}
