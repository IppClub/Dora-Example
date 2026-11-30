import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {readFile} from 'node:fs/promises';
import {resolve, basename} from 'node:path';
import {createRequire} from 'node:module';

const require = createRequire(import.meta.url);
const {chromium} = require(process.env.STUDIO_PLAYWRIGHT_MODULE || 'playwright');
const {build} = require(resolve('node_modules/esbuild'));
const gallery = resolve(process.env.STUDIO_STATIC_GALLERY || '../Docs/static/play');
const catalog = JSON.parse(await readFile(resolve(gallery, 'catalog.json')));
const engineBuild = basename(catalog.player);
const {engineVersion} = JSON.parse(await readFile(resolve(gallery, catalog.games[0].manifest)));
const bundle = await build({stdin:{contents:`
  import {createRef} from 'react';
  import {createRoot} from 'react-dom/client';
  import {RuntimePreview} from './RuntimePreview';
  import {StudioI18nProvider} from './i18n';
  import {serializeArtifactContent} from '@dora-studio/contracts';
  window.preview=createRef();
  createRoot(document.querySelector('main')).render(<StudioI18nProvider><RuntimePreview ref={preview} artifact={null}/></StudioI18nProvider>);
  window.artifact=async (files,entry='init.lua')=>{
    const content={compilerVersion:'test',entry,files,sourceMaps:{}};
    const digest=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(serializeArtifactContent(content)));
    return {...content,buildId:crypto.randomUUID(),projectId:'static-tool-test',revision:1,
      sha256:Array.from(new Uint8Array(digest),byte=>byte.toString(16).padStart(2,'0')).join('')};
  };`,loader:'tsx',resolveDir:resolve('apps/web/src')},bundle:true,write:false,jsx:'automatic',
  format:'esm',platform:'browser',define:{'import.meta.env.BASE_URL':'"/studio/"','import.meta.env.VITE_STUDIO_STATIC':'"true"',
    'import.meta.env.VITE_DORA_ENGINE_BUILD':JSON.stringify(engineBuild),'import.meta.env.VITE_STUDIO_PLAYER_VERSION':JSON.stringify(engineVersion),
    'import.meta.env.VITE_DORA_RUNTIME_URL':'""'}});
const template = await readFile('apps/web/src/static-player.html','utf8');
const bridge = await build({entryPoints:['apps/web/src/runtime-entry.ts'],bundle:true,write:false,format:'iife',
  define:{__STUDIO_ENGINE_BUILD__:JSON.stringify(engineBuild),__STUDIO_ENGINE_VERSION__:JSON.stringify(engineVersion)}});
const shell = template.replace('<!-- STATIC_RUNTIME_BRIDGE -->', () => '<script>'+bridge.outputFiles[0].text+'</script>');
const server = createServer(async (req,res) => {
  const path = new URL(req.url,'http://localhost').pathname;
  if (path === '/app.js') {res.setHeader('Content-Type','text/javascript');res.end(bundle.outputFiles[0].text);return;}
  if (path === '/studio/static-player.html') {res.setHeader('Content-Type','text/html');res.end(shell);return;}
  if (path === '/') {res.setHeader('Content-Type','text/html');res.end('<style>iframe{width:640px;height:400px}</style><main></main><script src="/app.js" type="module"></script>');return;}
  const name = basename(path);
  if (path === '/play/'+catalog.player+name && /^dora-player-runtime\.(?:js|wasm|data)$/.test(name)) {
    try {res.end(await readFile(resolve(gallery,catalog.player,name)));return;} catch {}
  }
  res.statusCode=404;res.end();
});
await new Promise(done=>server.listen(0,'127.0.0.1',done));
let browser;
try {
  browser = await chromium.launch({executablePath:process.env.STUDIO_CHROME_PATH,
    args:['--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const page=await browser.newPage();
  const problems=[];
  page.on('pageerror',error=>problems.push(error.message));
  await page.goto('http://127.0.0.1:'+server.address().port);
  await page.waitForFunction(()=>window.preview?.current?.ready());
  assert.equal(await page.evaluate(()=>window.crossOriginIsolated),false);
  const frame = await page.evaluate(async () => {
    const game=await artifact([{path:'init.lua',kind:'text',text:`local D=require("Dora")
local node=D.DrawNode()
node:drawPolygon({D.Vec2(-90,-90),D.Vec2(90,-90),D.Vec2(90,90),D.Vec2(-90,90)},D.Color(0xff4cc38a))
D.Director.entry:addChild(node)`}]);
    const [capture]=await preview.current.previewAgent(game,[0.25],AbortSignal.timeout(30000));
    const bitmap=await createImageBitmap(new Blob([capture.png],{type:'image/png'}));
    const canvas=document.createElement('canvas');canvas.width=bitmap.width;canvas.height=bitmap.height;
    const context=canvas.getContext('2d');context.drawImage(bitmap,0,0);bitmap.close();
    const pixels=context.getImageData(0,0,canvas.width,canvas.height).data;
    let green=0;for(let i=0;i<pixels.length;i+=4)if(pixels[i+1]>140&&pixels[i+1]>pixels[i]*1.6)green++;
    return {width:capture.width,height:capture.height,green};
  });
  assert(frame.width>0 && frame.height>0 && frame.green>100, JSON.stringify(frame));
  const changes=await page.evaluate(async () => {
    const commandId='write-and-remove';
    const game=await artifact([{path:'.agent/commands/test.lua',kind:'text',text:`local D=require("Dora")
D.Content:save("/game/keep.txt","changed")
D.Content:save("/game/new.txt","new")
D.Content:remove("/game/gone.txt")
D.Content:save("/game/.agent/private.txt","private")
D.Content:save("/tmp/studio-agent-command-write-and-remove.json",'{"success":true,"output":"written"}')`},
      {path:'keep.txt',kind:'text',text:'old'},{path:'gone.txt',kind:'text',text:'remove'},
      {path:'untouched.txt',kind:'text',text:'same'}],'.agent/commands/test.lua');
    const result=await preview.current.executeAgentLua(game,commandId,AbortSignal.timeout(30000));
    return {output:result.output,files:result.files.map(file=>[file.path,new TextDecoder().decode(file.bytes)]),deleted:result.deletedPaths};
  });
  assert.deepEqual(changes,{output:'written',files:[['keep.txt','changed'],['new.txt','new']],deleted:['gone.txt']});
  const cancelled=await page.evaluate(async () => {
    const game=await artifact([{path:'init.lua',kind:'text',text:'print("CANCEL_READY")'}]);
    const controller=new AbortController();
    const result=preview.current.executeAgentLua(game,'unfinished',controller.signal);
    const deadline=performance.now()+30000;
    while(!document.querySelector('.runtime-logs')?.textContent.includes('CANCEL_READY')) {
      if (performance.now()>deadline) {controller.abort();await result.catch(()=>{});throw new Error('Player did not reach the cancellation fixture');}
      await new Promise(done=>setTimeout(done,20));
    }
    controller.abort();
    try{await result;return false;}catch{return !document.querySelector('.runtime-frame');}
  });
  assert(cancelled);
  assert.deepEqual(problems,[]);
  console.log('Static Player captured real game pixels, returned bounded project changes, omitted private files and cancelled an active read.');
} finally {await browser?.close();await new Promise(done=>server.close(done));}
