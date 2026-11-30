import assert from 'node:assert/strict';
import {createRequire} from 'node:module';

const {chromium}=createRequire(import.meta.url)(process.env.STUDIO_PLAYWRIGHT_MODULE||'playwright');
const studio=new URL(process.env.STUDIO_STATIC_URL||'http://127.0.0.1:18926/studio/');
const browser=await chromium.launch(process.env.STUDIO_BROWSER_CHANNEL?{channel:process.env.STUDIO_BROWSER_CHANNEL}:{});
try {
  const page=await browser.newPage({viewport:{width:1440,height:900},locale:'en-US'});
  page.setDefaultTimeout(60000);
  await page.goto(new URL('app.html#lang=en',studio).href);
  const zip=await page.evaluate(async()=>{
    await import(new URL('./web-package.js',location.href).href);
    const files={
      'init.lua':'local value = require("lib.Value")\nlocal scene = require("lib.Scene")({})\nprint(string.format("script-build:%s:%d:%s", value, scene.x, require("lib.Atlas")))',
      'lib/Value.yue':'return "original"',
      'lib/Value.lua':'return "stale"',
      'lib/Scene.xml':'<Node X="3"/>',
      'lib/Scene.lua':'return function() return {x = 99} end',
      'lib/Atlas.xml':'<TextureAtlas/>',
      'lib/Atlas.lua':'return "atlas"',
    };
    return [...globalThis.DoraWebPackage.createArchive(Object.entries(files).map(([path,text])=>({path,data:new TextEncoder().encode(text)})))];
  });
  const chooser=page.waitForEvent('filechooser');
  await page.getByRole('button',{name:'Import game package',exact:true}).click();
  await (await chooser).setFiles({name:'mixed-source.zip',mimeType:'application/zip',buffer:Buffer.from(zip)});

  const editor=page.getByRole('textbox',{name:'Project code'});
  async function edit(path,source) {
    await page.getByRole('button',{name:path,exact:true}).click();
    await editor.fill(source);
  }
  await edit('lib/Value.yue','return "edited"');
  await edit('lib/Scene.xml','<Node X="17"/>');
  await page.getByRole('button',{name:'Compile project',exact:false}).click();
  await page.locator('.build-status').filter({hasText:'Compiled successfully'}).waitFor();
  await page.getByRole('button',{name:'Run game',exact:true}).click();
  await page.locator('.runtime-logs pre').filter({hasText:'script-build:edited:17:atlas'}).waitFor({state:'attached'});
  await page.getByRole('button',{name:'Stop',exact:true}).click();

  // A dirty module must fail in its own source file instead of starting the old Lua.
  await edit('lib/Scene.xml','<Node X="17">');
  await page.getByRole('button',{name:/^(Run game|Retry playtest)$/}).click();
  await page.locator('.build-status').filter({hasText:'Compilation failed'}).waitFor();
  await page.locator('.diagnostics').filter({hasText:'lib/Scene.xml'}).waitFor();
  await page.locator('.runtime-empty-state').filter({hasText:'Playtest failed'}).waitFor();
  assert.equal(await page.locator('.runtime-host-surface iframe').count(),0);
  console.log('PASS · Edited Yue and XML run from a Lua entry, and invalid XML blocks stale Lua playback.');
} finally {
  await browser.close();
}
