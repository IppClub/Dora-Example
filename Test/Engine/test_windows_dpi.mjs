import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {spawnSync} from 'node:child_process';

const engine = process.argv[2];
assert.ok(engine, 'Pass the executable of the running Dora service as the test argument');
const fixture = fileURLToPath(new URL('./windows-dpi-hud/init.lua', import.meta.url));
function cli(...args) {
  const result = spawnSync(engine, ['cli', ...args, '--json'], {encoding: 'utf8', timeout: 90000});
  if (result.error) throw result.error;
  assert.ok(result.stdout, result.stderr);
  return JSON.parse(result.stdout);
}

const status = cli('status');
assert.equal(status.success, true, JSON.stringify(status));
assert.equal(status.result.running.running, false, 'Stop the current project before running this case');
const project = fs.mkdtempSync(path.join(os.tmpdir(), 'dora-dpi-'));
let attemptedRun = false;
try {
  fs.copyFileSync(fixture, path.join(project, 'init.lua'));
  const response = cli('agent', 'preview', '-p', project, '--entry', 'init.lua',
    '--capture-at', '0.5', '--queue-timeout', '15', '--timeout', '60');
  const preview = response.result ?? response;
  assert.equal(preview.success, true, JSON.stringify(response));
  assert.equal(preview.frames.length, 1);
  const frame = preview.frames[0];
  const png = fs.readFileSync(path.join(project, frame.path));
  assert.equal(png.subarray(12, 16).toString(), 'IHDR');
  assert.deepEqual([frame.width, frame.height], [png.readUInt32BE(16), png.readUInt32BE(20)]);
  const scale = Math.min(1, 1280 / Math.max(frame.bufferWidth, frame.bufferHeight));
  assert.ok(frame.bufferWidth > 0 && frame.bufferHeight > 0);
  assert.ok(Math.abs(frame.width - frame.bufferWidth * scale) <= 1);
  assert.ok(Math.abs(frame.height - frame.bufferHeight * scale) <= 1);
  console.log('PNG/frame pixel dimensions verified', frame);

  const badProject = path.join(project, 'long-script-path-'.repeat(6));
  fs.mkdirSync(badProject);
  fs.writeFileSync(path.join(badProject, 'init.lua'), 'local x = 1\nfunction accidental_global() return x end\n');
  attemptedRun = true;
  const diagnostic = cli('run', '-p', badProject, '--entry', 'init.lua');
  assert.equal(diagnostic.success, false, JSON.stringify(diagnostic));
  const firstLine = (diagnostic.message ?? diagnostic.error?.message ?? '').split('\n', 1)[0];
  assert.match(firstLine, /long-script-path-(?:long-script-path-){5}[/\\]init(?:\.lua)?:2:/);
  assert.match(firstLine, /accidental_global.*forget 'local'/);
  console.log('Global diagnostic verified', firstLine);
} finally {
  try { if (attemptedRun) cli('stop'); }
  finally { fs.rmSync(project, {recursive: true, force: true}); }
}
