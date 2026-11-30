import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {createRequire} from 'node:module';
import {randomUUID} from 'node:crypto';

const {chromium}=createRequire(import.meta.url)(process.env.STUDIO_PLAYWRIGHT_MODULE||'playwright');
const studio=new URL(process.env.STUDIO_STATIC_URL||'http://127.0.0.1:18926/studio/');
const key='fixture-'+randomUUID();
const calls=[],backendRequests=[];
const initial='Create a small game with a teal square.';
const followup='What color did you use?';
const source='import { Director, DrawNode, Vec2, Color } from "Dora";\nconst node = DrawNode();\nnode.drawPolygon([Vec2(-70,-70),Vec2(70,-70),Vec2(70,70),Vec2(-70,70)],Color(0xff138d88));\nDirector.ui.addChild(node);\nprint("BYOK_GAME_READY");\n';
const seed='// Dora Studio · TypeScript\nimport { Vec2 } from "Dora";\n\nexport const start = Vec2(0, 0);\n';
function tool(id,name,args){return {index:0,id,type:'function',function:{name,arguments:JSON.stringify(args)}};}
const provider=createServer(async(req,res)=>{
  res.setHeader('Access-Control-Allow-Origin',studio.origin);
  res.setHeader('Access-Control-Allow-Methods','POST, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers','Content-Type, Authorization');
  if(req.method==='OPTIONS'){res.writeHead(204);res.end();return;}
  if(req.method!=='POST'||req.url!=='/v1/chat/completions'||req.headers.authorization!=='Bearer '+key){res.writeHead(401);res.end();return;}
  let raw='';for await(const chunk of req)raw+=chunk;
  const body=JSON.parse(raw);
  calls.push(body);
  if(process.env.STUDIO_DEBUG)console.log('Model call',calls.length,body.messages.map(m=>m.tool_call_id||m.role).slice(-5));
  const results=body.messages.filter(m=>m.role==='tool');
  const isFollowup=body.messages.some(msg=>msg.role==='user'&&JSON.stringify(msg.content).includes(followup));
  const next=isFollowup?undefined:!results.some(m=>m.tool_call_id==='edit_teal')?tool('edit_teal','edit_file',{path:'main.ts',old_str:seed,new_str:source})
    :!results.some(m=>m.tool_call_id==='build_teal')?tool('build_teal','build',{paths:['main.ts']}):undefined;
  const delta=next?{role:'assistant',tool_calls:[next]}:{role:'assistant',content:isFollowup?'The square is teal.':'The teal game is ready.'};
  const choice={index:0,[body.stream?'delta':'message']:delta,finish_reason:next?'tool_calls':'stop'};
  const reply={id:'test-'+calls.length,choices:[choice],usage:{prompt_tokens:30,completion_tokens:10,total_tokens:40}};
  res.writeHead(200,{'Content-Type':body.stream?'text/event-stream':'application/json'});
  res.end(body.stream?'data: '+JSON.stringify(reply)+'\n\ndata: [DONE]\n\n':JSON.stringify(reply));
});
await new Promise(resolve=>provider.listen(0,'127.0.0.1',resolve));
const endpoint='http://127.0.0.1:'+provider.address().port;
const browser=await chromium.launch({...(process.env.STUDIO_BROWSER_CHANNEL?{channel:process.env.STUDIO_BROWSER_CHANNEL}:{}),args:['--enable-unsafe-swiftshader','--use-angle=swiftshader']});
const context=await browser.newContext({viewport:{width:1440,height:1000}});
const page=await context.newPage();
const workbench=page.frameLocator('iframe[src*="/studio/app.html"]');
page.setDefaultTimeout(60000);
page.on('dialog',dialog=>void dialog.accept());
page.on('request',req=>{if(new URL(req.url()).origin===studio.origin&&new URL(req.url()).pathname.startsWith('/api/'))backendRequests.push(req.url());});
if(process.env.STUDIO_DEBUG){
  page.on('console',msg=>{if(['error','warning'].includes(msg.type()))console.log('Browser',msg.text().slice(0,400));});
  page.on('pageerror',e=>console.log('Browser error',e.message));
}
async function configure(){
  await workbench.locator('.static-model-trigger').click();
  const dialog=workbench.getByRole('dialog');
  assert.equal(await dialog.locator('[name=key]').inputValue(),'');
  await dialog.locator('[name=address]').fill(endpoint+'/v1');
  await dialog.locator('[name=model]').fill('fixture-model');
  await dialog.locator('[name=key]').fill(key);
  await dialog.locator('[type=submit]').click();
}
try{
  await page.goto(new URL('?lang=en',studio).href);
  await configure();
  await workbench.locator('#local-game-idea').fill(initial);
  await workbench.locator('form.idea-form button.primary').click();
  await workbench.getByText('The teal game is ready.',{exact:true}).first().waitFor();
  const toolResults=calls.flatMap(call=>call.messages).filter(m=>m.role==='tool');
  for(const id of ['edit_teal','build_teal']){
    const msg=toolResults.find(m=>m.tool_call_id===id);
    assert.ok(msg,id+' tool response missing');
    assert.equal(JSON.parse(msg.content).success,true,msg.content);
  }
  console.log('Verified native edit and build tools');
  await workbench.locator('.tabs button').last().click();
  const app=await (await workbench.locator('.editor-pane textarea').elementHandle()).ownerFrame();
  await app.waitForFunction(()=>document.querySelector('.editor-pane textarea')?.value.includes('BYOK_GAME_READY'));
  await workbench.locator('.runtime-toolbar-actions button').last().click();
  await app.waitForFunction(()=>document.querySelector('.runtime-logs pre')?.textContent.includes('BYOK_GAME_READY')||document.querySelector('.runtime-empty-state')?.textContent.includes('failed'));
  assert.match(await workbench.locator('.runtime-logs pre').textContent(),/BYOK_GAME_READY/);
  await workbench.locator('.runtime-toolbar-actions button').last().click();
  await workbench.locator('.tabs button').first().click();
  const prompt=workbench.locator('.agent-workspace-view textarea');
  console.log('Verified runtime game log');
  await prompt.fill(followup);
  await prompt.press('Enter');
  await workbench.getByText('The square is teal.',{exact:true}).first().waitFor();
  assert.ok(calls.some(call=>JSON.stringify(call.messages).includes(followup)&&JSON.stringify(call.messages).includes(initial)),'follow-up lost earlier context');
  console.log('Verified follow-up history');
  // Reload the workbench directly after the final project writeback reaches disk.
  await page.waitForFunction(async()=>{
    const db=await new Promise((ok,fail)=>{const r=indexedDB.open('dora-studio-projects');r.onsuccess=()=>ok(r.result);r.onerror=()=>fail(r.error);});
    try{
      const projects=await new Promise((ok,fail)=>{const r=db.transaction('projects').objectStore('projects').getAll();r.onsuccess=()=>ok(r.result);r.onerror=()=>fail(r.error);});
      return projects.some(project=>project.iterations?.at(-1)?.writebackState==='confirmed');
    }finally{db.close();}
  });
  await page.reload();
  const completedCalls=calls.length;
  await workbench.locator('.project-link').first().click();
  if(process.env.STUDIO_DEBUG)console.log('Reopened project after reload');
  await workbench.locator('.tabs button').first().click();
  await workbench.getByText('The square is teal.',{exact:true}).first().waitFor();
  assert.equal(calls.length,completedCalls,'Opening history sent another model request');
  await prompt.fill('Draft while the key is cleared');
  assert.ok(await workbench.locator('.agent-workspace-view').getByRole('button',{name:/^Send/}).isDisabled());
  if(process.env.STUDIO_DEBUG)console.log('Restored history without API key');
  const leaked=await page.evaluate(async secret=>{
    if([localStorage,sessionStorage].some(store=>Object.values(store).some(value=>String(value).includes(secret))))return true;
    const db=await new Promise((resolve,reject)=>{
      const open=indexedDB.open('dora-studio-static-agent');open.onsuccess=()=>resolve(open.result);open.onerror=()=>reject(open.error);
    });
    try{
      const snapshots=await new Promise((resolve,reject)=>{
        const read=db.transaction('snapshots').objectStore('snapshots').getAll();
        read.onsuccess=()=>resolve(read.result);read.onerror=()=>reject(read.error);
      });
      return snapshots.some(files=>files.some(file=>new TextDecoder().decode(file.bytes).includes(secret)));
    }finally{db.close();}
  },key);
  assert.equal(leaked,false,'A project session contained the API key');
  await configure();
  assert.ok(await workbench.getByText(initial,{exact:true}).count()>0);
  assert.ok(calls.every(call=>call.model==='fixture-model'&&!JSON.stringify(call).includes(key)));
  assert.deepEqual(backendRequests,[]);
  console.log('PASS · Original WASM Agent edited and built TypeScript, played the saved game, continued a conversation and restored its history after reload.');
}catch(error){
  console.error('Local fixture calls',calls.length,'Last Studio state', (await workbench.locator('body').innerText({timeout:1500}).catch(()=>page.locator('body').innerText())).slice(-2600));
  throw error;
}finally{await browser.close();provider.closeAllConnections();provider.close();}
