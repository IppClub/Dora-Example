import assert from 'node:assert/strict';
import {createRequire} from 'node:module';

const {chromium} = createRequire(import.meta.url)(process.env.STUDIO_PLAYWRIGHT_MODULE || 'playwright');
const studio = new URL(process.env.STUDIO_STATIC_URL || 'http://127.0.0.1:18926/studio/');
const endpoint = new URL('__compact_fixture__/v1/chat/completions', studio);
const browser = await chromium.launch({
  ...(process.env.STUDIO_BROWSER_CHANNEL ? {channel: process.env.STUDIO_BROWSER_CHANNEL} : {}),
  args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader'],
});
try {
  const page = await browser.newPage();
  const workbench = page.frameLocator('iframe[src*="/studio/app.html"]');
  page.setDefaultTimeout(45000);
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  let handoff = false, stored = false, restored = false;
  const savedFact = 'CITRUS-482';
  await page.route(endpoint.href, async route => {
    const body = route.request().postDataJSON();
    let message = {role: 'assistant', content: 'A yellow square.'};
    if (!body.stream && body.tools?.some(tool => tool.function.name === 'context_handoff')) {
      // A valid text-only response makes the Agent try its structured fallback.
      // The completion callback schedules the next engine task between frames.
      handoff = true;
      message.content = 'Use the structured memory update.';
    } else if (!body.stream && body.tools?.some(tool => tool.function.name === 'save_memory')) {
      stored = true;
      const memory = 'The square is yellow. Checkpoint ' + savedFact;
      message = {role: 'assistant', tool_calls: [{id: 'memory-1', type: 'function', function: {
        name: 'save_memory', arguments: JSON.stringify({history_entry: memory, memory_update: memory,
          project_memory_update: '', session_summary_update: memory}),
      }}]};
    } else if (stored) {
      restored = JSON.stringify(body.messages).includes(savedFact);
      message.content = 'The saved color is yellow.';
    }
    const choice = {index: 0, [body.stream ? 'delta' : 'message']: message,
      finish_reason: message.tool_calls ? 'tool_calls' : 'stop'};
    const result = JSON.stringify({choices: [choice]});
    await route.fulfill(body.stream ? {contentType: 'text/event-stream', body: 'data: ' + result + '\n\ndata: [DONE]\n\n'}
      : {contentType: 'application/json', body: result});
  });

  studio.searchParams.set('lang', 'en');
  await page.goto(studio.href);
  await workbench.locator('.static-model-trigger').click();
  const settings = workbench.getByRole('dialog');
  await settings.locator('[name=address]').fill(endpoint.href);
  await settings.locator('[name=model]').fill('fixture-model');
  await settings.locator('[name=key]').fill('local-compaction-test');
  await settings.locator('[type=submit]').click();
  await workbench.locator('#local-game-idea').fill('Remember the color yellow.');
  await workbench.locator('.idea-form button.primary').click();
  await workbench.getByText('A yellow square.', {exact: true}).first().waitFor();
  const composer = workbench.locator('.agent-workspace-view textarea');
  async function sendAndComplete(prompt) {
    await composer.fill(prompt);
    await workbench.getByRole('button', {name: 'Send ↑', exact: true}).click();
    const currentTask = workbench.locator('.agent-task.current').filter({hasText: prompt});
    await currentTask.locator('h3 small').filter({hasText: 'Completed'}).waitFor();
  }
  await workbench.locator('.agent-task.current h3 small').filter({hasText: 'Completed'}).waitFor();
  await sendAndComplete('Please confirm the shade.');
  await sendAndComplete('/compact');
  assert.ok(handoff && stored, 'The Agent must complete the memory fallback through native HTTP callbacks');
  await sendAndComplete('Which color did we save?');
  await workbench.getByText('The saved color is yellow.', {exact: true}).first().waitFor();
  assert.ok(restored, 'The subsequent model request must include the saved checkpoint');
  assert.deepEqual(errors, []);
  console.log('PASS · Original Web Agent compacted memory and continued with its saved checkpoint.');
} finally {
  await browser.close();
}
