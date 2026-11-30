import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {createRequire} from 'node:module';

const {chromium} = createRequire(import.meta.url)(process.env.STUDIO_PLAYWRIGHT_MODULE || 'playwright');
const studio = new URL(process.env.STUDIO_STATIC_URL || 'http://127.0.0.1:18926/studio/');
const gallery = new URL('../play/', studio);
const proofFile = '/user/gallery-remix-proof.txt';

function editSource(file, source, marker) {
  if (/\.tsx?$/.test(file)) {
    return `import {Content as RemixProof} from 'Dora';\nRemixProof.save('${proofFile}', '${marker}');\n` + source;
  }
  if (file.endsWith('.lua')) return `require('Dora').Content:save('${proofFile}', '${marker}')\n` + source;
  if (file.endsWith('.yue')) {
    // Keep Dora's _ENV setup at the start of the compiled chunk, then edit inside the game's scope.
    const imports = /^(import global[^\S\n]*\n)/m;
    assert.match(source, imports, `${file} needs a probe within its Dora scope`);
    return source.replace(imports, `$1Content\\save '${proofFile}', '${marker}'\n`);
  }
}

async function checkGame(page, game) {
  const {editorFile} = game.remix;
  await page.goto(gallery.href);
  const card = page.locator('main article').filter({has: page.getByRole('heading', {name:game.title, exact:true})});
  const link = card.getByRole('link', {name:`Remix ${game.title} in Studio`, exact:true});
  assert.equal(new URL(await link.getAttribute('href'), gallery).searchParams.get('sample'), game.id);
  await link.click();

  const app = page.frameLocator('iframe[title="Dora Studio"]');
  const selected = app.locator('.code-pane .files button.active');
  await selected.waitFor();
  assert.equal(await selected.getAttribute('aria-label'), editorFile);
  if (!/\.(?:tsx?|lua|yue)$/.test(editorFile)) return 'imported';

  const editor = app.locator('.code-pane textarea');
  const source = await editor.inputValue();
  assert.ok(source.trim().length, `Empty editor for ${editorFile}`);
  const marker = randomUUID();
  await editor.fill(editSource(editorFile, source, marker));
  await app.getByRole('button', {name:'Save project', exact:true}).click();
  await app.locator('.project-header [role="status"]').filter({hasText:'Updated'}).waitFor();
  await app.locator('.compile-button').click();
  const build = app.locator('.build-status').filter({hasText:/Compiled successfully|Compilation (failed|canceled|incomplete)/});
  // The native Yue/XML build may report its own deadline after two minutes.
  await build.waitFor({timeout:150000});
  assert.match(await build.innerText(), /Compiled successfully/, (await app.locator('.diagnostics button, .floating-alert').allTextContents()).join('\n'));

  await app.getByRole('button', {name:'Run game', exact:true}).click();
  const running = app.locator('.runtime-toolbar-state').filter({hasText:'Running'});
  const failed = app.locator('.runtime-empty-state').filter({hasText:'Playtest failed'});
  await running.or(failed).waitFor({timeout:90000});
  assert.ok(await running.isVisible(), (await failed.allTextContents()).join('\n'));
  const runtimeFrame = await app.locator('iframe.runtime-frame').elementHandle();
  const player = await runtimeFrame.contentFrame();
  assert.ok(player, 'Missing Studio player frame');
  // A stale generated Lua sibling can still start the game. Only executing the edited file writes this value.
  await player.waitForFunction(({file, marker}) =>
    Module.FS.analyzePath(file).exists && Module.FS.readFile(file, {encoding:'utf8'}) === marker,
  {file:proofFile, marker}, {timeout:15000});
  await app.getByRole('button', {name:'Stop', exact:true}).click();
  return 'edited, built and executed';
}

const browser = await chromium.launch({
  ...(process.env.STUDIO_BROWSER_CHANNEL ? {channel:process.env.STUDIO_BROWSER_CHANNEL} : {}),
  args:['--enable-unsafe-swiftshader', '--use-angle=swiftshader'],
});
try {
  const context = await browser.newContext({locale:'en-US', viewport:{width:1400, height:900}});
  const response = await context.request.get(new URL('catalog.json', gallery).href);
  assert.ok(response.ok(), `Gallery catalog returned HTTP ${response.status()}`);
  const {games} = await response.json();
  assert.ok(games.length, 'The gallery is empty');
  const failures = [];
  for (const game of games) {
    const page = await context.newPage();
    page.setDefaultTimeout(30000);
    try {
      assert.ok(game.remix?.editorFile, 'Missing gallery remix metadata');
      console.log(`PASS ${game.title} (${game.remix.editorFile}) · ${await checkGame(page, game)}`);
    } catch (error) {
      console.error(`FAIL ${game.title}: ${error.message}`);
      failures.push(new Error(`${game.title}: ${error.message}`, {cause:error}));
    } finally {
      await page.close();
    }
  }
  if (failures.length) throw new AggregateError(failures, `${failures.length} gallery remix checks failed`);
} finally {
  await browser.close();
}
