import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {createRequire} from 'node:module';
import {resolve} from 'node:path';

const require = createRequire(import.meta.url);
const {chromium} = require(process.env.STUDIO_PLAYWRIGHT_MODULE || 'playwright');
const {build} = require(resolve('node_modules/esbuild'));
const template = await readFile('apps/web/src/static-player.html', 'utf8');
const bridge = await build({entryPoints:['apps/web/src/runtime-entry.ts'], bundle:true, write:false,
  format:'iife', define:{__STUDIO_ENGINE_BUILD__:'"abcd"', __STUDIO_ENGINE_VERSION__:'"1.0.0"'}});
const player = template.replace('<!-- STATIC_RUNTIME_BRIDGE -->', () => '<script>' + bridge.outputFiles[0].text + '</script>');
const origin = 'http://127.0.0.1';
const browser = await chromium.launch({executablePath: process.env.STUDIO_CHROME_PATH});
try {
  const page = await browser.newPage();
  await page.route(origin + '/', route => route.fulfill({
    contentType: 'text/html', body: '<iframe sandbox="allow-scripts"></iframe><script>' +
      'const identity={version:1,sessionId:"s",projectId:"p",revision:0,requestId:"r",runId:"run"};' +
      'document.querySelector("iframe").src="/player.html#"+new URLSearchParams({parentOrigin:location.origin,nonce:"test",identity:JSON.stringify(identity)});</script>',
  }));
  await page.route(origin + '/player.html', route => route.fulfill({contentType: 'text/html', body: player}));
  await page.goto(origin);
  await page.evaluate(() => {
    window.playerEvents = [];
    const channel = new MessageChannel();
    channel.port1.onmessage = ({data}) => {
      if (data.state !== 'loading') window.playerEvents.push(data.type === 'state' ? {type:'state', state:data.state} : {type:data.type, message:data.message});
    };
    document.querySelector('iframe').contentWindow.postMessage({type:'dora-runtime-connect', nonce:'test'}, '*', [channel.port2]);
    document.querySelector('iframe').contentWindow.postMessage({type:'dora-static-engine',nonce:'test',resources:{
      wasm: new Blob(), data: new Blob(),
      script: `window.crashEngine = () => setTimeout(() => { throw new Error('Engine frame failed'); });
        doraSetState('running');`,
    }}, '*');
  });
  await page.waitForFunction(() => window.playerEvents.some(event => event.state === 'running'));
  const frame = page.frames().find(frame => frame.url().startsWith(origin + '/player.html'));
  assert.equal(await frame.evaluate(() => self.origin), 'null');
  const externalMessages = ['Failed to connect to MetaMask', 'External timer failed'];
  const observed = externalMessages.map(message => page.waitForEvent('pageerror', error => error.message === message));
  await frame.evaluate(([rejection, exception]) => {
    // An injected inline script can share the player's document URL.
    const external = document.createElement('script');
    external.textContent = `Promise.reject(new Error(${JSON.stringify(rejection)}));
      setTimeout(() => { throw new Error(${JSON.stringify(exception)}); });`;
    document.body.append(external);
  }, externalMessages);
  await Promise.all(observed);
  await frame.evaluate(() => window.crashEngine());
  await page.waitForFunction(() => window.playerEvents.some(event => event.message?.includes('Engine frame failed')));
  assert.deepEqual(await page.evaluate(() => window.playerEvents), [
    {type: 'state', state: 'running'}, {type: 'error', message: 'Engine frame failed'},
  ]);
  console.log('Static Player reports the engine exception and ignores external script errors.');
} finally {
  await browser.close();
}
