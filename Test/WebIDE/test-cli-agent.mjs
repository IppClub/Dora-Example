import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {createServer} from 'node:http';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import {mkdtemp, rm, writeFile} from 'node:fs/promises';
import {tmpdir} from 'node:os';

const root = process.env.DORA_IDE_SCRIPT_URL
	? path.resolve(path.dirname(fileURLToPath(process.env.DORA_IDE_SCRIPT_URL)), '../../..')
	: path.resolve(process.env.DORA_ENGINE_ROOT ?? '.');
const host = process.platform === 'darwin' ? 'macosx' : process.platform === 'win32' ? 'windows' : 'linux';
const arch = process.platform === 'win32' ? 'x64' : process.arch === 'arm64' ? 'arm64' : 'x86_64';
const binary = process.env.DORA_TEST_BIN ?? path.join(root, 'build', host, arch, 'debug',
  process.platform === 'darwin' ? 'Dora.app/Contents/MacOS/Dora' : process.platform === 'win32' ? 'Dora.exe' : 'Dora');
const asset = path.join(root, 'Assets');

const requests = [];
const statusResult = {success: true, generation: 1, busy: false, automatic: true, pending: false};
const reloadResult = {success: true, generation: 2, busy: false};
const files = ['.agent/vision/1-1.png', '.agent/vision/1-2.png'];
const previewResult = {
	success: true, requestId: 'preview-1', queueWaitSeconds: 0, files,
	frames: files.map((file, i) => ({path: file, width: 800, height: 600, elapsedSeconds: [0.5, 2][i]})),
};
const server = createServer((req, res) => {
	const chunks = [];
	req.on('data', chunk => chunks.push(chunk));
	req.on('end', () => {
		const raw = Buffer.concat(chunks).toString('utf8');
		let body;
		try {
			body = JSON.parse(raw);
		} catch {
			res.writeHead(400).end();
			return;
		}
		requests.push({method: req.method, url: req.url, body, type: req.headers['content-type'], site: req.headers['sec-fetch-site']});
		res.setHeader('content-type', 'application/json');
		if (req.url === '/agent/runtime/status') res.end(JSON.stringify(statusResult));
		else if (req.url === '/agent/runtime/reload') res.end(JSON.stringify(reloadResult));
		else if (req.url === '/log') res.end(JSON.stringify({success: true, log: `last ${body.count} lines`}));
		else if (req.url === '/agent/preview') res.end(JSON.stringify(previewResult));
		else if (req.url === '/agent/command') {
			res.end(JSON.stringify({success: true, mode: body.mode, output: 'command ok'}));
		} else {
			res.statusCode = 404;
			res.end(JSON.stringify({success: false, message: 'not found'}));
		}
	});
});
const temp = await mkdtemp(path.join(tmpdir(), 'dora-cli-agent-'));

function run(args) {
	return new Promise((resolve, reject) => {
		const child = spawn(binary, ['--asset', asset, 'cli', ...args], {
			cwd: root,
			env: {
				...process.env,
				DORA_CLI_SCRIPT: fileURLToPath(new URL('../support/cli_loopback.lua', import.meta.url)),
				DORA_TEST_CLI_PATH: path.join(asset, 'Script', 'Dev', 'cli.lua'),
				DORA_TEST_CLI_PORT: String(server.address().port),
			},
		});
		let stdout = '';
		let stderr = '';
		child.stdout.on('data', chunk => { stdout += chunk; });
		child.stderr.on('data', chunk => { stderr += chunk; });
		child.on('error', reject);
		child.on('close', code => resolve({code, stdout, stderr}));
	});
}

try {
	await new Promise((resolve, reject) => {
		server.once('error', reject);
		server.listen(0, '127.0.0.1', resolve);
	});
	assert.notEqual(server.address().port, 8866);
	const commandHelp = await run(['agent', 'command', '--help']);
	assert.equal(commandHelp.code, 0, commandHelp.stderr);
	assert.match(commandHelp.stdout, /--input request\.json/);
	assert.match(commandHelp.stdout, /"mode":"lua"/);

	const legacyPort = await run(['agent', 'status', '--port', String(server.address().port)]);
	assert.equal(legacyPort.code, 1);
	assert.deepEqual(JSON.parse(legacyPort.stdout), {success: false, code: 'CLI_ERROR', message: 'Unexpected argument: --port'});

	const status = await run(['agent', 'status']);
	assert.equal(status.code, 0, status.stderr || status.stdout);
	assert.deepEqual(JSON.parse(status.stdout), statusResult);

	const reload = await run(['agent', 'reload']);
	assert.equal(reload.code, 0, reload.stderr || reload.stdout);
	assert.deepEqual(JSON.parse(reload.stdout), reloadResult);

	const preview = await run(['agent', 'preview', '-p', root, '--entry', 'init.ts', '--capture-at', '0.5,2', '--queue-timeout', '17']);
	assert.equal(preview.code, 0, preview.stderr || preview.stdout);
	assert.deepEqual(JSON.parse(preview.stdout), previewResult);

	const commandInput = path.join(temp, 'command.json');
	const input = {mode: 'lua', code: 'print(App.platform)', timeoutSeconds: 5};
	await writeFile(commandInput, JSON.stringify(input));
	const command = await run(['agent', 'command', '-p', root, '--input', commandInput]);
	assert.equal(command.code, 0, command.stderr || command.stdout);
	assert.deepEqual(JSON.parse(command.stdout), {success: true, mode: 'lua', output: 'command ok'});

	const missingCommandInput = await run(['agent', 'command', '-p', root]);
	assert.equal(missingCommandInput.code, 1);
	assert.equal(JSON.parse(missingCommandInput.stdout).code, 'MISSING_COMMAND_INPUT');

	const log = await run(['agent', 'log', '-n', '7']);
	assert.equal(log.code, 0, log.stderr || log.stdout);
	assert.deepEqual(JSON.parse(log.stdout), {success: true, log: 'last 7 lines'});

	const unknown = await run(['agent', 'unknown']);
	assert.equal(unknown.code, 1);
	assert.equal(JSON.parse(unknown.stdout).code, 'UNKNOWN_AGENT_COMMAND');

	// CLI.absolute emits native filesystem paths, including Windows backslashes.
	const post = (url, body) => ({method: 'POST', url, body, type: 'application/json', site: 'same-origin'});
	assert.deepEqual(requests, [
		post('/agent/runtime/status', {}),
		post('/agent/runtime/reload', {}),
		post('/agent/preview', {projectRoot: root, entry: 'init.ts', captureAtSeconds: [0.5, 2], queueTimeoutSeconds: 17}),
		post('/agent/command', {projectRoot: root, ...input}),
		post('/log', {count: 7}),
	]);
} finally {
	if (server.listening) await new Promise(resolve => server.close(resolve));
	await rm(temp, {recursive: true, force: true});
}

console.log('Dora CLI agent protocol tests passed');
