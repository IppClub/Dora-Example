import assert from 'node:assert/strict';
import {createRequire} from 'node:module';

const {chromium} = createRequire(import.meta.url)(process.env.STUDIO_PLAYWRIGHT_MODULE || 'playwright');
const studio = new URL(process.env.STUDIO_STATIC_URL || 'http://127.0.0.1:18926/studio/');
const home = new URL('../zh-Hans/', studio);
const browser = await chromium.launch(process.env.STUDIO_BROWSER_CHANNEL ? {channel:process.env.STUDIO_BROWSER_CHANNEL} : {});
try {
  const page = await browser.newPage({viewport:{width:1400,height:900}, locale:'zh-CN'});
  const nav = page.locator('nav.navbar');
  const app = page.frameLocator('iframe[src*="/studio/app.html"]');
  const primaryLinks = () => nav.locator('a.navbar__brand, a.navbar__item.navbar__link').evaluateAll(links =>
    links.map(link => [link.textContent.trim(), link.href]));
  await page.goto(home.href);
  const officialLinks = await primaryLinks();
  assert.ok(officialLinks.some(([label]) => label==='教程'));
  await nav.getByRole('link',{name:'Studio',exact:true}).click();
  await app.locator('#local-game-idea').waitFor();
  assert.deepEqual(await primaryLinks(), officialLinks);
  const zhStudio = new URL(page.url());
  assert.equal(zhStudio.pathname.replace(/\/$/,''),new URL('studio',home).pathname);
  assert.equal(await app.locator('nav.navbar,.studio-site-nav').count(),0);
  assert.equal(await nav.locator('a.navbar__brand:visible').count(),1);
  assert.equal(await app.locator('.sidebar .brand, .sidebar img[src$="dora-symbol.svg"]').count(),0);
  await nav.locator('.navbar__search-input').waitFor();
  const themeButton = nav.getByRole('button',{name:/浅色|暗黑/});
  const studioTheme = async theme => {
    await app.locator(`html[data-theme="${theme}"]`).waitFor({state:'attached'});
    assert.equal(await app.locator('.app-shell').evaluate(element => getComputedStyle(element).colorScheme),theme);
  };
  const theme = await page.locator('html').getAttribute('data-theme');
  const otherTheme = theme==='light'?'dark':'light';
  await studioTheme(theme);
  await themeButton.click();
  await studioTheme(otherTheme);

  // Two tabs may open the same sample for the first time from different languages and entry points.
  const remixContext = await browser.newContext();
  const remixPage = await remixContext.newPage();
  const galleryPage = await remixContext.newPage();
  await remixPage.goto(home.href);
  const homepageRemix = remixPage.locator('#remix a[href*="sample="]');
  const gameId = new URL(await homepageRemix.getAttribute('href'), home).searchParams.get('sample');
  const galleryURL = new URL('../play/',studio);
  const {games} = await (await remixContext.request.get(new URL('catalog.json',galleryURL).href)).json();
  const featured = games.find(game=>game.id===gameId);
  assert.ok(featured?.remix?.editorFile);
  galleryURL.searchParams.set('game',gameId);
  await galleryPage.goto(galleryURL.href);
  const galleryRemix = galleryPage.getByRole('link',{name:'Remix in Studio',exact:true});
  await Promise.all([homepageRemix.waitFor(),galleryRemix.waitFor()]);
  await Promise.all([homepageRemix.click(),galleryRemix.click()]);
  const remixApp = remixPage.frameLocator('iframe[title="Dora Studio"]');
  const galleryApp = galleryPage.frameLocator('iframe[title="Dora Studio"]');
  const remixEditor = remixApp.getByRole('textbox',{name:'项目代码'});
  const galleryEditor = galleryApp.getByRole('textbox',{name:'Project code'});
  await Promise.all([remixEditor.waitFor(),galleryEditor.waitFor()]);
  assert.equal(await remixApp.locator('.files button.active').getAttribute('aria-label'),featured.remix.editorFile);
  const initialModel = await remixEditor.inputValue();
  assert.ok(initialModel.trim());
  const projectId = await remixApp.locator('.project-link.active').getAttribute('title');
  assert.ok(projectId);
  assert.equal(await galleryApp.locator('.project-link.active').getAttribute('title'),projectId,
    'Concurrent homepage and gallery remixes must open the same local project ID');
  await remixPage.waitForURL(url => url.pathname.replace(/\/$/,'')===zhStudio.pathname.replace(/\/$/,'')&&!url.searchParams.has('sample'));

  const comment = featured.remix.editorFile.endsWith('.lua')?'--':'//';
  const savedModel = initialModel + `\n${comment} homepage remix regression\n`;
  await remixEditor.fill(savedModel);
  await remixApp.getByRole('button',{name:'保存项目',exact:true}).click();
  await remixApp.locator('.project-header [role=status]').filter({hasText:'更新于'}).waitFor();
  await remixApp.getByRole('button',{name:'返回创作空间',exact:true}).click();
  await remixApp.locator('#local-game-idea').waitFor();
  await Promise.all([remixPage.goto(home.href),galleryPage.goto(galleryURL.href)]);
  await Promise.all([homepageRemix.click(),galleryRemix.click()]);
  await Promise.all([remixEditor.waitFor(),galleryEditor.waitFor()]);
  for (const [workspace,code] of [[remixApp,remixEditor],[galleryApp,galleryEditor]]) {
    assert.equal(await workspace.locator('.project-link').count(),1,'Repeated remixes must not create additional projects');
    assert.equal(await workspace.locator('.project-link.active').getAttribute('title'),projectId);
    assert.equal(await code.inputValue(),savedModel,'Reopening a sample must preserve the saved remix');
  }
  await remixContext.close();

  // Old external remix links must still select the correct language and import only once.
  await page.goto(new URL('?sample=returning-home&lang=zh',studio).href);
  const editor = app.getByRole('textbox',{name:'项目代码'});
  await editor.waitFor();
  assert.equal(await app.locator('.files button.active').getAttribute('aria-label'),'src/Data.ts');
  assert.match(await editor.inputValue(),/spawn:/);
  await page.waitForURL(url => url.pathname.replace(/\/$/,'')===zhStudio.pathname.replace(/\/$/,'')&&!url.searchParams.has('sample'));
  const remixURL = page.url();
  const draft = (await editor.inputValue()) + '\n// shared navbar regression\n';
  await editor.fill(draft);
  await themeButton.click();
  await studioTheme(theme);
  assert.equal(await editor.inputValue(),draft,'Switching the site theme preserves unsaved code');
  const stay = page.waitForEvent('dialog',{timeout:10000}).then(dialog => dialog.dismiss());
  await Promise.all([stay, nav.getByRole('link',{name:'教程',exact:true}).click()]);
  assert.equal(await editor.inputValue(),draft);
  assert.equal(page.url(),remixURL);
  async function chooseEnglish() {
    await nav.locator('a.navbar__link').filter({hasText:'简体中文'}).hover();
    await nav.getByRole('link',{name:'English',exact:true}).click();
  }
  const keepLanguage = page.waitForEvent('dialog',{timeout:10000}).then(dialog => dialog.dismiss());
  await Promise.all([keepLanguage,chooseEnglish()]);
  assert.equal(page.url(),remixURL);
  assert.equal(await editor.inputValue(),draft);
  await app.getByRole('button',{name:'保存项目',exact:true}).click();
  await app.locator('.project-header [role=status]').filter({hasText:'更新于'}).waitFor();
  await page.reload();
  await app.locator('.project-link').first().click();
  assert.equal(await app.locator('.project-link').count(),1);
  await app.getByRole('button',{name:'src/Data.ts',exact:true}).click();
  assert.equal(await editor.inputValue(),draft);

  await chooseEnglish();
  await app.locator('#local-game-idea').waitFor();
  assert.equal(new URL(page.url()).pathname.replace(/\/$/,''),studio.pathname.replace(/\/$/,''));
  await app.getByRole('button',{name:'Model settings',exact:true}).first().waitFor();
  await app.locator('.project-link').first().click();
  await app.getByRole('button',{name:'src/Data.ts',exact:true}).click();
  assert.equal(await app.getByRole('textbox',{name:'Project code'}).inputValue(),draft);
  await app.getByRole('button',{name:'Back to creation space',exact:true}).click();
  await app.locator('#local-game-idea').waitFor();
  await app.locator('.project-link').first().click();
  await app.locator('.project-header').waitFor();

  // The website's actual mobile drawer stays accessible above the editor.
  await page.setViewportSize({width:390,height:844});
  await nav.locator('.navbar__toggle').click();
  const menu = nav.locator('.navbar-sidebar');
  const play = menu.getByRole('link',{name:'Play',exact:true});
  await play.waitFor();
  await play.click();
  await page.waitForURL(url => url.pathname.replace(/\/$/,'')===new URL('../play',studio).pathname);
  await page.locator('iframe[src*="/studio/app.html"]').waitFor({state:'detached'});
  console.log('PASS · Shared branding and navigation, workspace return, Cloud Cruise remix and legacy Returning Home link.');
} finally {
  await browser.close();
}
