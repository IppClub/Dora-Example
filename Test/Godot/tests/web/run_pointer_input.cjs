// Drives the actual Web Player through browser input and checks Godot's _input logs.
const assert = require('node:assert/strict');
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const {chromium, firefox, webkit} = require(process.env.DORA_PLAYWRIGHT_MODULE || 'playwright');
if (!process.argv[2]) {
    throw new Error('usage: node run_pointer_input.cjs <staged-player> [chrome|firefox|webkit]');
}
const pkg = path.resolve(process.argv[2]);
const browserName = process.argv[3] || 'chrome';
const options = {
    chrome: [chromium, {channel: 'chrome', args: process.platform === 'darwin' ? ['--use-angle=metal'] : []}],
    firefox: [firefox, {}],
    webkit: [webkit, {}],
};
assert(options[browserName], `Unknown browser: ${browserName}`);
const [engine, launch] = options[browserName];
const mime = {'.json':'application/json', '.html':'text/html', '.js':'text/javascript', '.mjs':'text/javascript', '.wasm':'application/wasm'};
(async () => {
    const server = http.createServer((req, res) => {
        const {pathname, searchParams} = new URL(req.url, 'http://localhost');
        const origin = `http://127.0.0.1:${server.address().port}`;
        res.setHeader('Cross-Origin-Opener-Policy', 'same-origin');
        res.setHeader('Cross-Origin-Embedder-Policy', 'require-corp');
        res.setHeader('Cross-Origin-Resource-Policy', 'cross-origin');
        res.setHeader('Permissions-Policy', `cross-origin-isolated=(self "${origin}")`);
        res.setHeader('Cache-Control', 'no-store');
        if (pathname === '/parent') {
            res.setHeader('Content-Type', 'text/html');
            return res.end(`<iframe src="${searchParams.has('cross') ? origin : ''}/index.html" allow="cross-origin-isolated" style="position:absolute;left:20px;top:20px;width:800px;height:520px;border:0"></iframe><button style="position:absolute;left:980px;top:50px">outside</button>`);
        }
        if (pathname === '/favicon.ico') return res.writeHead(204).end();
        const name = path.join(pkg, pathname);
        if (!name.startsWith(pkg + path.sep) || !fs.existsSync(name)) return res.writeHead(404).end();
        res.setHeader('Content-Type', mime[path.extname(name)] || 'application/octet-stream');
        fs.createReadStream(name).pipe(res);
    });
    await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
    let browser;
    try {
        browser = await engine.launch(launch);
        const page = await browser.newPage({viewport:{width:1120,height:700}, hasTouch:true});
        let logs = [];
        page.on('console', message => { logs.push(message.text()); console.log(message.text()); });
        const errors = [];
        page.on('pageerror', error => errors.push(String(error)));
        await page.goto(`http://localhost:${server.address().port}/parent${process.env.CROSS ? '?cross' : ''}`);
        const frame = page.frames()[1];
        assert(await frame.evaluate(() => crossOriginIsolated), 'The Godot player must be cross-origin isolated');
        async function wait(check, timeout = 18000) {
            const until = Date.now() + timeout;
            while (Date.now() < until) {
                const result = check(logs.join('\n'));
                if (result) return result;
                await page.waitForTimeout(50);
            }
            throw new Error('Missing fixture output');
        }
        const [, x, y] = await wait(text => text.match(/POINTER_TARGET (\d+(?:\.\d+)?) (\d+(?:\.\d+)?)/));
        const px = 20 + Number(x), py = 20 + Number(y);
        const buttonEvents = () => logs.map(line => line.match(/POINTER_BUTTON (\d+) (\d) (\d) (\d+) (-?\d+) (-?\d+) (\d)/)).filter(Boolean).map(match => match.slice(1).map(Number));
        const short = () => buttonEvents().map(row => row.slice(0,4));
        async function check(expected, {ignoreDoubleClick = false} = {}) {
            await wait(() => buttonEvents().length >= expected.length, 5000);
            await page.waitForTimeout(100);
            const actual = short();
            if (ignoreDoubleClick) for (const row of actual) row[2] = 0;
            assert.deepEqual(actual, expected);
            logs = [];
        }
        await page.mouse.move(px - 30, py);
        await page.mouse.move(px, py);
        await wait(text => /POINTER_HOVER (23[89]|24[012]) (9[89]|10[012])/.test(text));
        assert.deepEqual(short(), []);
        await page.mouse.down({button:'left'});
        await page.mouse.down({button:'middle'});
        await page.mouse.up({button:'left'});
        await page.mouse.up({button:'middle'});
        await wait(text => text.includes('FILTER_REJECT_LEFT') && text.includes('FILTER_ACCEPT 3 1'));
        assert(!logs.some(line => line.endsWith('FILTER_TAP_BEGAN 1')));
        await check([[3,1,0,4], [3,0,0,0]]);
        await page.waitForTimeout(650);
        await page.mouse.click(px, py);
        await check([[1,1,0,1], [1,0,0,0]]);
        await page.waitForTimeout(650);
        await page.mouse.dblclick(px, py, {delay: 35});
        await check([[1,1,0,1], [1,0,0,0], [1,1,1,1], [1,0,0,0]]);
        // Start outside the node, then drag inside before releasing.
        await page.mouse.move(790, py);
        await page.mouse.down();
        await page.mouse.move(px, py, {steps: 4});
        await page.mouse.up();
        await page.waitForTimeout(100);
        assert.deepEqual(short(), []);
        await page.waitForTimeout(650);
        await page.mouse.move(px, py);
        await page.mouse.down();
        await page.mouse.move(790, py, {steps: 4}); // inside the iframe, outside GodotNode
        await page.mouse.move(px, py, {steps: 4});
        await page.mouse.move(975, py, {steps: 4}); // outside both
        await page.mouse.up();
        await page.mouse.move(px, py);
        await page.mouse.click(px, py);
        const drag = logs.filter(line => line.startsWith('POINTER_DRAG'));
        assert(drag.some(line => /POINTER_DRAG 1 (6[4-9]\d|[7-9]\d\d)/.test(line)), `No drag outside node: ${drag}`);
        // SDL can count the immediate click at the drag's starting point as a double-click.
        await check([[1,1,0,1], [1,0,0,0], [1,1,0,1], [1,0,0,0]], {ignoreDoubleClick: true});
        await page.waitForTimeout(650);
        await page.mouse.down({button:'left'});
        await page.mouse.down({button:'middle'});
        await page.mouse.up({button:'left'});
        await page.mouse.up({button:'middle'});
        await check([[1,1,0,1], [3,1,0,5], [1,0,0,4], [3,0,0,0]]);
        await page.keyboard.down('Shift');
        await page.mouse.click(px, py, {button:'right'});
        await wait(() => buttonEvents().length >= 2, 5000);
        assert.equal(buttonEvents()[0][6], 1, 'Shift reached Godot with right-button down');
        await check([[2,1,0,2], [2,0,0,0]]);
        await page.keyboard.up('Shift');
        await page.mouse.wheel(200, -300);
        await wait(() => buttonEvents().length >= 10, 5000);
        const wheelPair = button => [[button,1,0,1 << (button - 1)], [button,0,0,0]];
        await check([4,4,4,7,7].flatMap(wheelPair));
        await page.mouse.wheel(-200, 300);
        await wait(() => buttonEvents().length >= 10, 5000);
        await check([5,5,5,6,6].flatMap(wheelPair));
        await page.touchscreen.tap(px, py);
        await check([[1,1,0,1], [1,0,0,0]]);
        await page.waitForTimeout(650);
        await page.mouse.down({button:'left'});
        await wait(() => buttonEvents().length === 1, 5000);
        await frame.evaluate(() => window.DoraWebPlatform.releaseInput('qa'));
        await check([[1,1,0,1], [1,0,0,0]]);
        await page.mouse.up();
        for (let click = 0; click < 12; ++click) await page.mouse.click(px, py);
        await wait(() => buttonEvents().length >= 24, 5000);
        assert.deepEqual(short().map(([button, down, doubleClick, mask]) => [button, down, mask]),
            Array.from({length: 24}, (_, index) => index % 2 === 0 ? [1,1,1] : [1,0,0]));
        await frame.evaluate(() => window.doraStop());
        await frame.waitForFunction(() => document.documentElement.dataset.doraState === 'stopped');
        assert.deepEqual(errors, []);
        console.log('PASS: actual Godot pointer input');
    } finally {
        if (browser) await browser.close();
        await new Promise(resolve => server.close(resolve));
    }
})().catch(error => {console.error(error); process.exitCode = 1;});
