import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {createRequire} from 'node:module';
import {build} from 'esbuild';
const require=createRequire(import.meta.url);
const {chromium}=require(process.env.STUDIO_PLAYWRIGHT_MODULE||'playwright');
const bundle=await build({stdin:{contents:`import {createRoot} from 'react-dom/client';import {RuntimePreview} from './RuntimePreview';import {StudioI18nProvider} from './i18n';
const root=createRoot(document.getElementById('root'));window.consumed=0;window.renderPreview=(artifact,autoRunBuildId,resolved)=>root.render(<StudioI18nProvider><RuntimePreview artifact={artifact} resolveArtifact={resolved?async()=>resolved:undefined} autoRunBuildId={autoRunBuildId} onAutoRunConsumed={()=>{window.consumed++;window.renderPreview(artifact);}}/></StudioI18nProvider>);window.renderPreview({revision:1});`,loader:'tsx',resolveDir:new URL('../apps/web/src/',import.meta.url).pathname},bundle:true,write:false,format:'esm',jsx:'automatic',define:{'import.meta.env.VITE_DORA_RUNTIME_URL':'window.fixtureRuntimeURL','import.meta.env.VITE_DORA_ENGINE_BUILD':'window.fixtureEngineBuild'},plugins:[{name:'controlled-runtime',setup(build){
 build.onResolve({filter:/^\.\/runtime-host$/},()=>({path:'host',namespace:'fixture'}));
 build.onResolve({filter:/^\.\/runtime-support$/},()=>({path:'support',namespace:'fixture'}));
 build.onLoad({filter:/.*/,namespace:'fixture'},args=>({contents:args.path==='support'?'export const runtimeSupportProblem=()=>undefined;':`export class RuntimeHost {constructor(container,options){window.starts=[];window.stops=0;window.failPreview=()=>options.onEvent({type:"error",message:"Failed to initialize the Web runtime"});}start(artifact){window.starts.push(artifact.revision);}stop(){window.stops++;}}`,loader:'js'}));
}}]});
const server=createServer((req,res)=>{res.setHeader('Content-Type',req.url==='/app.js'?'text/javascript':'text/html');res.end(req.url==='/app.js'?bundle.outputFiles[0].text:'<!doctype html><div id="root"></div><script>const missing=location.search.slice(1);window.fixtureRuntimeURL=missing==="url"?"":"https://runtime.example";window.fixtureEngineBuild=missing==="build"?"":"fixture"</script><script type="module" src="/app.js"></script>');});
await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));let browser;
try{
 browser=await chromium.launch({headless:true,...(process.env.STUDIO_CHROME_PATH?{executablePath:process.env.STUDIO_CHROME_PATH}:{})});
 const page=await browser.newPage();await page.goto(`http://127.0.0.1:${server.address().port}`);
 await page.getByText('等待运行中',{exact:true}).waitFor();
 assert.equal(await page.getByText('等待运行',{exact:true}).count(),0);
 await page.getByRole('button',{name:'运行游戏',exact:true}).click();
 await page.waitForFunction(()=>window.starts.length===1);
 assert.equal(await page.getByText('等待运行中',{exact:true}).count(),0);
 assert.equal(await page.getByRole('button',{name:'运行游戏',exact:true}).count(),0);
 assert.equal(await page.getByRole('button',{name:'停止',exact:true}).count(),1);
 await page.evaluate(()=>window.renderPreview({revision:2}));
 assert.deepEqual(await page.evaluate(()=>window.starts),[1]);
 const stops=await page.evaluate(()=>window.stops);
 assert.equal(await page.evaluate(()=>window.stops),stops);
 await page.getByRole('button',{name:'停止',exact:true}).click();
 assert.equal(await page.getByText('等待运行中',{exact:true}).count(),1);
 assert.equal(await page.getByText('已停止',{exact:true}).count(),0);
 assert.equal(await page.getByRole('button',{name:'停止',exact:true}).count(),0);
 assert.equal(await page.getByRole('button',{name:'运行游戏',exact:true}).count(),1);
 await page.evaluate(()=>window.renderPreview(null,undefined,{revision:2}));
 assert.equal(await page.getByRole('button',{name:'运行游戏',exact:true}).isDisabled(),false);
 assert.equal(await page.getByText(/尚无可运行产物/).count(),0);
 await page.getByRole('button',{name:'运行游戏',exact:true}).click();
 await page.waitForFunction(()=>window.starts.length===2);
 assert.deepEqual(await page.evaluate(()=>window.starts),[1,2]);
 await page.getByRole('button',{name:'停止',exact:true}).click();
 await page.evaluate(()=>window.renderPreview({revision:3}));
 await page.getByText('等待运行中',{exact:true}).waitFor();
 assert.deepEqual(await page.evaluate(()=>window.starts),[1,2]);
 await page.getByRole('button',{name:'运行游戏',exact:true}).click();
 await page.waitForFunction(()=>window.starts.length===3);
 assert.deepEqual(await page.evaluate(()=>window.starts),[1,2,3]);
 await page.getByRole('button',{name:'停止',exact:true}).click();
 await page.evaluate(()=>window.renderPreview({revision:4,buildId:'three'},'old-build'));
 assert.deepEqual(await page.evaluate(()=>window.starts),[1,2,3]);
 await page.evaluate(()=>window.renderPreview({revision:4,buildId:'four'},'four'));
 await page.waitForFunction(()=>window.starts.length===4&&window.consumed===1);
 assert.deepEqual(await page.evaluate(()=>window.starts),[1,2,3,4]);
 await page.evaluate(()=>window.failPreview());
 await page.getByText('试玩失败。Failed to initialize the Web runtime',{exact:true}).waitFor();
 assert.equal(await page.getByText('等待运行中',{exact:true}).count(),0);
 await page.getByRole('button',{name:'重新试玩',exact:true}).click();
 await page.waitForFunction(()=>window.starts.length===5);
 assert.deepEqual(await page.evaluate(()=>window.starts),[1,2,3,4,4]);
 for (const [query, reason] of [['url','试玩 Player 未配置运行页地址'], ['build','试玩 Player 未配置引擎版本']]) {
   await page.goto(`http://127.0.0.1:${server.address().port}/?${query}`);
   await page.getByText(reason,{exact:true}).waitFor();
   await page.getByRole('button',{name:'运行游戏',exact:true}).click();
   for (let attempt=0;attempt<2;attempt++) {
     await page.getByText(`试玩失败。${reason}`,{exact:true}).waitFor();
     await page.getByRole('button',{name:'重新试玩',exact:true}).click();
   }
 }
 console.log('PASS RuntimePreview runs resolved workspace content without artifact gating and shows mutually exclusive controls.');
}finally{await browser?.close();await new Promise(resolve=>server.close(resolve));}
