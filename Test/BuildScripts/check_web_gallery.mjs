// Deployment gate: inspect the actual published files, without a browser/GPU.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import {gunzipSync} from 'node:zlib';

const root = path.resolve(process.argv[2] || 'Docs/static/play');
function file(relative, base = root) {
	assert.equal(typeof relative, 'string', 'asset path must be a string');
	assert.ok(relative && !path.isAbsolute(relative) && !relative.includes('\\'), `invalid asset path: ${relative}`);
	const target = path.resolve(base, relative);
	assert.ok(target.startsWith(`${root}${path.sep}`), `asset escapes gallery: ${relative}`);
	assert.ok(fs.statSync(target, {throwIfNoEntry:false})?.isFile(), `missing gallery asset: ${target}`);
	const data = fs.readFileSync(target);
	assert.ok(data.length, `empty gallery asset: ${target}`);
	return data;
}
const catalog = JSON.parse(file('catalog.json'));
assert.equal(catalog.version, 1);
assert.match(catalog.player, /^player\/[0-9a-f]{16}\/$/);
assert.ok(Array.isArray(catalog.games) && catalog.games.length, 'gallery has no games');
const player = path.join(root, catalog.player);
const directories = (relative) => fs.readdirSync(path.join(root, relative), {withFileTypes: true})
	.filter(item => item.isDirectory()).map(item => item.name).sort();
assert.deepEqual(directories('player'), [catalog.player.split('/')[1]], 'gallery must contain exactly one player build');
const playerShell = file('index.html', player).toString();
assert.ok(playerShell.includes('gallery-player.js'));
assert.ok(playerShell.includes('id="progress-bar"') && playerShell.includes('doraReportProgress'), 'player shell is missing resource progress UI');
function assetBytes(asset, base) {
	const encoded = file(asset.url, base);
	let data = encoded;
	if (asset.encoding !== undefined) {
		assert.equal(asset.encoding, 'gzip', asset.path);
		assert.equal(encoded.length, asset.encodedSize, asset.path);
		assert.ok(encoded.length < asset.size, asset.path);
		data = gunzipSync(encoded, {maxOutputLength: asset.size});
	}
	assert.equal(data.length, asset.size, `incorrect size for ${asset.path}`);
	assert.equal(crypto.createHash('sha256').update(data).digest('hex'), asset.sha256, `incorrect hash for ${asset.path}`);
	return data;
}
for (const name of ['gallery-player.js', 'dora-player-runtime.js', 'audio-worklet.js']) file(name, player);
const engineManifestPath = path.join(player, 'runtime-assets.json');
if (fs.existsSync(engineManifestPath)) {
	const runtime = JSON.parse(file('runtime-assets.json', player));
	assert.equal(runtime.format, 'dora-web-runtime');
	assert.deepEqual(runtime.files.map(asset => asset.path), ['dora-player-runtime.wasm', 'dora-player-runtime.data']);
	assert.ok(WebAssembly.validate(assetBytes(runtime.files[0], player)), 'invalid player WASM');
	assetBytes(runtime.files[1], player);
	file('asset-reader.js', player);
} else {
	file('dora-player-runtime.data', player);
	assert.ok(WebAssembly.validate(file('dora-player-runtime.wasm', player)), 'invalid player WASM');
}
assert.ok(WebAssembly.validate(file('dora-audio-mixer.wasm', player)), 'invalid audio mixer WASM');
const features = JSON.parse(file('dora-web-features.json', player));
assert.equal(features.activeProfile, 'dora-preset');
assert.equal(features.modules.crossOriginIsolationRequired, false);
assert.notEqual(features.modules.godotNode, true, 'Docs gallery must not enable Godot');
assert.ok(!fs.existsSync(path.join(player, 'godot')), 'Docs gallery must not ship a Godot runtime');
for (const name of ['machineLearning', 'yueCompiler', 'playRho2D', 'entity', 'platformer', 'builtinLuaLibraries', 'model3D', 'jolt3D', 'rustBridge']) assert.equal(features.modules[name], true, `missing runtime feature: ${name}`);
const ids = new Set();
let count = 0;
for (const game of catalog.games) {
	assert.match(game.id, /^[a-z0-9-]+$/);
	assert.ok(!ids.has(game.id), `duplicate game: ${game.id}`);
	ids.add(game.id);
	const manifest = JSON.parse(file(game.manifest));
	const manifestParts = game.manifest.split('/');
	assert.deepEqual(directories(`games/${game.id}`), [manifestParts[2]], `${game.id}: gallery must contain exactly one packaged revision`);
	assert.equal(manifest.format, 'dora-web-game');
	assert.equal(manifest.profile, 'dora-preset');
	assert.ok(manifest.files.some(item => item.path === 'init.lua' && item.startup), `missing startup script: ${game.id}`);
	const base = path.dirname(path.resolve(root, game.manifest));
	for (const asset of manifest.files) {
		assetBytes(asset, base);
		count++;
	}
	if (game.sourceManifest) {
		const source = JSON.parse(file(game.sourceManifest));
		assert.equal(path.dirname(game.sourceManifest), path.dirname(game.manifest));
		assert.equal(source.format, manifest.format);
		assert.equal(source.entry, manifest.entry);
		assert.deepEqual(source.files.slice(0, manifest.files.length), manifest.files, `${game.id}: runtime files must be shared`);
		const extras = source.files.slice(manifest.files.length);
		const paths = new Set(manifest.files.map(asset => asset.path));
		for (const asset of extras) {
			assert.ok(!paths.has(asset.path), `duplicate source file: ${asset.path}`);
			paths.add(asset.path);
			const data = assetBytes(asset, base);
			if (asset.path === 'SOURCE.txt') assert.equal(data.toString('utf8').trim(), game.source);
		}
		assert.ok(paths.has('SOURCE.txt') && paths.has('LICENSE') && paths.has(game.remix.editorFile), game.id);
	}
	if (game.cover) file(game.cover);
}
assert.deepEqual(directories('games'), [...ids].sort(), 'gallery game directories must match the catalog');
if (process.argv[3]) {
	const demo = path.resolve(process.argv[3]);
	const expected = fs.readdirSync(demo, {withFileTypes:true}).filter(item => item.isDirectory() && !item.name.startsWith('.')).map(item => item.name).sort();
	const showcase = catalog.games.find(game => game.id === 'signal-run');
	if (catalog.exampleCommit || process.argv[4]) {
		assert.match(catalog.exampleCommit, /^[0-9a-f]{40}$/);
		assert.equal(showcase?.title, 'Signal Run');
		assert.equal(showcase?.source, `https://github.com/ippclub/Dora-Example/tree/${catalog.exampleCommit}/Example/SignalRun`);
		assert.equal(showcase?.remix?.editorFile, 'Relay.lua');
		if (process.argv[4]) assert.deepEqual(file('games/signal-run/cover.jpg'),
			fs.readFileSync(path.join(process.argv[4], 'Example/SignalRun/Image/banner.jpg')));
		expected.push('Signal Run');
	}
	assert.deepEqual(catalog.games.map(game => game.title).sort(), expected.sort(), 'published gallery must contain all expected games');
}
file('LICENSE-Dora-Demo');
console.log(`[INFO] Gallery deployment verified: one player, ${ids.size} games, ${count} verified assets (${root})`);
