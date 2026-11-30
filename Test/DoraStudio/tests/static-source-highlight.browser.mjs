import assert from 'node:assert/strict';
import {createRequire} from 'node:module';

const {chromium} = createRequire(import.meta.url)(process.env.STUDIO_PLAYWRIGHT_MODULE || 'playwright');
const studio = new URL(process.env.STUDIO_STATIC_URL || 'http://127.0.0.1:18926/studio/');
const browser = await chromium.launch(process.env.STUDIO_BROWSER_CHANNEL ? {channel: process.env.STUDIO_BROWSER_CHANNEL} : {});

try {
  const page = await browser.newPage({locale: 'en-US', viewport: {width: 1440, height: 900}});
  page.setDefaultTimeout(30000);
  const editor = page.getByRole('textbox', {name: 'Project code'});

  async function openFile(game, path) {
    await page.goto('about:blank');
    await page.goto(new URL(`app.html#lang=en&sample=${game}`, studio).href);
    await page.getByRole('button', {name: path, exact: true}).click();
    return editor.inputValue();
  }

  async function checkVisibleTokens() {
    await page.waitForFunction(() => {
      const area = document.querySelector('.source-editor');
      const source = area?.querySelector('pre');
      if (!source || source.textContent !== area.querySelector('textarea').value) return false;
      const bounds = area.getBoundingClientRect();
      return Array.from(source.querySelectorAll('.token')).some(token => {
        const rect = token.getBoundingClientRect();
        return rect.bottom > bounds.top && rect.top < bounds.bottom && rect.right > bounds.left &&
          rect.left < bounds.right && getComputedStyle(token).color !== getComputedStyle(source).color;
      });
    });
  }

  const game = await openFile('returning-home', 'src/Game.ts');
  assert.ok(game.length > 48 * 1024);
  assert.ok(await editor.evaluate(input => { input.scrollTop = input.scrollHeight; return input.scrollTop > 0; }));
  await checkVisibleTokens();
  const edited = game + '\n// Studio highlighting regression\n';
  await editor.fill(edited);
  await page.getByRole('button', {name: 'Save project', exact: true}).click();
  await page.locator('.project-header [role="status"]').filter({hasText: 'Updated'}).waitFor();

  const xml = await openFile('loli-war', 'Model/flandre.model');
  assert.ok(xml.split('\n').some(line => line.length > 2048));
  assert.ok(await editor.evaluate(input => { input.scrollLeft = input.scrollWidth; return input.scrollLeft > 0; }));
  await checkVisibleTokens();

  assert.equal(await openFile('returning-home', 'src/Game.ts'), edited);
  console.log('PASS long TypeScript and single-line model XML show visible tokens, edited source survives reopening');
} finally {
  await browser.close();
}
