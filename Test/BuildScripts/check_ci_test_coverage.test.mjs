import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import {spawnSync} from 'node:child_process';

const engine = process.env.DORA_ENGINE_ROOT;
const repo = process.env.DORA_TEST_REPO;
const manifest = JSON.parse(fs.readFileSync(path.join(repo, 'Test/manifest.json'))).files;
const suites = JSON.parse(fs.readFileSync(path.join(repo, 'Test/suites.json')));
const baseline = JSON.parse(fs.readFileSync(path.join(repo, 'Test/ci-coverage.json')));
const workflow = name => fs.readFileSync(path.join(engine, '.github/workflows', name), 'utf8');
const names = manifest.filter(file => /Test\/(BuildScripts|WebIDE|StudioPrototype|Art|Agent|Engine|Frontend|Godot|LibGodotMetalProbe|Model3D)\//.test(file.path) && /\.(mjs|lua|cjs|py|sh)$/.test(file.path)).map(file => file.name || path.basename(file.path, path.extname(file.path)));
// The test repository is published first. Older engine checkouts keep their
// existing contract suite until the CI migration lands. Missing files in an
// already migrated engine must still fail this audit.
const launcher = fs.readFileSync(path.join(engine, 'Projects/xmake/tasks/test.lua'), 'utf8');
const splitCi = launcher.includes('contract|engine|ui|')
  || fs.existsSync(path.join(engine, '.github/workflows/engine-tests.yml'))
  || fs.existsSync(path.join(engine, '.github/workflows/studio.yml'));
const applicability = {skip: !splitCi && 'CI split has not landed in this engine revision'};
const planned = [];
if (splitCi) for (const owner of ['ui.yml', 'engine-tests.yml', 'studio.yml']) {
  for (const match of workflow(owner).matchAll(/^\s*(?:run:\s*)?xmake test-suite(?=\s|$)([^\n]*)/gm)) {
    const single = match[1].match(/--case=([^\s]+)/)?.[1];
    const suite = match[1].match(/--suite=([^\s]+)/)?.[1] || 'contract';
    for (const name of single ? [single] : suites[suite]) planned.push({name, owner});
  }
}

test('every previous UI CI test remains assigned exactly once', applicability, () => {
  for (const name of [...baseline.previousUiCases, ...baseline.addedCases]) {
    assert.equal(planned.filter(item => item.name === name).length, 1, name);
  }
  assert.equal(planned.length, baseline.previousUiCases.length + baseline.addedCases.length);
  assert.equal(new Set(planned.map(item => item.name)).size, planned.length, 'duplicate case across workflows');
  assert.match(workflow('engine-tests.yml'), /go test -mod=vendor \.\/internal\/gitjobs/);
  assert.match(workflow('ui.yml'), /pnpm lint/);
  assert.match(workflow('ui.yml'), /pnpm typecheck/);
  assert.match(workflow('ui.yml'), /pnpm build/);
  assert.match(workflow('ui.yml'), /pnpm verify:web-release-assets/);
});

test('migrated tests have one external owner and manual acceptance stays discoverable', applicability, () => {
  assert.equal(new Set(names).size, names.length, 'ambiguous test case name');
  for (const file of manifest) {
    assert.ok(fs.existsSync(path.join(repo, file.path)), file.path);
    if (!file.path.startsWith('Test/Frontend/') && !file.path.startsWith('Test/Engine/')) continue;
    assert.ok(!fs.existsSync(path.join(engine, file.source)), `engine still contains ${file.source}`);
    if (!/\.(?:py|lua|mjs)$/.test(file.path)) continue;
    const name = path.basename(file.path, path.extname(file.path));
    if (['test_macos_bundle', 'web-package-names.test', 'test_webbuild'].includes(name)) continue;
    if (baseline.manualCases.includes(name)) continue;
    assert.equal(planned.filter(item => item.name === name).length, 1, name);
  }
  assert.match(workflow('macos.yml'), /xmake test-suite --case=test_macos_bundle -- --bundle/);
  assert.match(workflow('web.yml'), /xmake test-suite --case=web-package-names.test/);
  assert.match(workflow('webbuilder.yml'), /xmake test-suite --case=test_webbuild/);
});

function matches(glob, filename) {
  const pattern = glob.replaceAll('\\+', '+').split(/(\*\*|\*)/).map(part =>
    part === '**' ? '.*' : part === '*' ? '[^/]*' : part.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')).join('');
  return new RegExp(`^${pattern}$`).test(filename);
}

test('push and PR triggers cover source inputs, shared dependencies and test entrypoints', applicability, () => {
  const compilerModuleConfig = 'Tools/dora-dora/config/compiler-runtime-modules.json';
  const compilerModuleConfigExists = fs.existsSync(path.join(engine, compilerModuleConfig));
  const snapshotModuleDiscovery = !compilerModuleConfigExists && fs.readFileSync(
    path.join(engine, 'Tools/dora-dora/src/TranspileTS.ts'), 'utf8',
  ).includes('snapshot.luaRuntimeModules');
  for (const [name, inputs] of Object.entries(baseline.triggerInputs)) {
    const source = workflow(name);
    const filters = [...source.matchAll(/    paths:\n((?:      - '[^\n]+'\n)+)/g)].map(match =>
      [...match[1].matchAll(/      - '([^']+)'/g)].map(value => value[1]));
    assert.equal(filters.length, 2, name);
    assert.deepEqual(filters[0], filters[1], `${name}: push/PR drift`);
    assert.equal(new Set(filters[0]).size, filters[0].length, `${name}: duplicate paths`);
    for (const input of inputs) {
      if (input === compilerModuleConfig) {
        // The compiler configuration trigger applies after module discovery moves out of snapshots.
        if (snapshotModuleDiscovery) continue;
        assert.ok(compilerModuleConfigExists, `missing ${input}`);
      }
      assert.ok(filters[0].some(glob => matches(glob, input)), `${name} misses ${input}`);
    }
    // Asset-only changes keep their lightweight Engine Tests owner. The build
    // workflow policy deliberately excludes these formerly broad triggers.
    for (const input of baseline.triggerExcludedInputs?.[name] || []) {
      assert.ok(!filters[0].some(glob => matches(glob, input)), `${name} unexpectedly triggers on ${input}`);
    }
    assert.match(source, /xmake test-deps --env-file="\$GITHUB_ENV"/);
  }
  assert.doesNotMatch(workflow('ui.yml'), /setup-go|suite=studio|test_http_|test_shutdown_watchdog/);
  assert.doesNotMatch(workflow('engine-tests.yml'), /pnpm install|setup-pnpm/);
  assert.match(workflow('ui.yml'), /node Studio\/packages\/agent-contracts\/build\.mjs/);
  for (const name of ['web.yml', 'webbuilder.yml', 'macos.yml', 'static.yml', 'release.yml']) {
    assert.match(workflow(name), /xmake test-deps --env-file="\$GITHUB_ENV"/);
  }
});

test('branch-only source checks are not repeated in platform build workflows', applicability, () => {
  assert.doesNotMatch(workflow('windows.yml'), /--case=check_touch_input_sources/);
  assert.doesNotMatch(workflow('static.yml'), /--case=(?:test_web_gallery|test_web_audio_state)(?:\s|$)/);
  const web = workflow('web.yml');
  const gate = web.slice(web.indexOf('- name: Verify source contracts for tag publication'), web.indexOf('- name: Verify Web package'));
  assert.match(gate, /if: startsWith\(github.ref, 'refs\/tags\/'\)/);
  for (const name of ['check_web_builtin_libraries.test', 'check_web_loader', 'check_web_package']) {
    assert.equal(web.split(`--case=${name}\n`).length - 1, 1, name);
    assert.ok(gate.includes(`--case=${name}`), name);
  }
});

const engineLuaAction = path.join(engine, '.github/actions/setup-engine-lua/action.yml');
const engineLuaSetup = {skip: !fs.existsSync(engineLuaAction) && 'Engine Lua CI setup has not landed in this revision'};

test('Lua CI consumers share engine sources and trigger on interpreter setup changes', engineLuaSetup, () => {
  for (const name of ['engine-tests.yml', 'studio.yml']) {
    const source = workflow(name);
    assert.equal(source.split("      - '.github/actions/setup-engine-lua/**'").length - 1, 2, name);
    assert.equal(source.split('uses: ./.github/actions/setup-engine-lua').length - 1, 1, name);
    assert.ok(source.indexOf('uses: ./.github/actions/setup-engine-lua') < source.indexOf('run: xmake test-suite --suite='), name);
  }
  for (const name of fs.readdirSync(path.join(engine, '.github/workflows')).filter(name => name.endsWith('.yml'))) {
    assert.doesNotMatch(workflow(name), /lua5\.[0-4]\b|DORA_LUA:\s*lua\b/, name);
  }
  const setup = fs.readFileSync(path.join(path.dirname(engineLuaAction), 'setup.sh'), 'utf8');
  assert.match(setup, /Source\/3rdParty\/Lua\/lua\.h/);
  assert.match(setup, /cp Source\/3rdParty\/Lua\/\*\.\[ch\]/);
  assert.match(setup, /GITHUB_ENV/);
  assert.match(setup, /GITHUB_PATH/);
  assert.match(setup, /cp Source\/3rdParty\/Lua\/cli\/\{lua\.c,luac\.c,Makefile\}/);
  assert.doesNotMatch(setup, /\b(?:curl|wget|tar|shasum)\b|https?:\/\//, 'Lua setup must use bundled sources without downloads');
  for (const file of ['lua.c', 'luac.c', 'Makefile']) {
    assert.ok(fs.existsSync(path.join(engine, 'Source/3rdParty/Lua/cli', file)), file);
  }
});

test('configured and PATH Lua interpreters match the engine release', {
  skip: engineLuaSetup.skip || (!process.env.DORA_LUA && 'DORA_LUA is only required by Lua-consuming CI jobs'),
}, () => {
  const header = fs.readFileSync(path.join(engine, 'Source/3rdParty/Lua/lua.h'), 'utf8');
  const version = ['MAJOR', 'MINOR', 'RELEASE'].map(name => header.match(new RegExp(`#define LUA_VERSION_${name}_N\\s+(\\d+)`))[1]).join('.');
  for (const command of new Set([process.env.DORA_LUA, 'lua'])) {
    const result = spawnSync(command, ['-v'], {encoding: 'utf8'});
    assert.equal(result.status, 0, result.error?.message || result.stderr);
    assert.ok((result.stdout + result.stderr).startsWith(`Lua ${version} `), `${command}: ${result.stdout}${result.stderr}`);
  }
});
