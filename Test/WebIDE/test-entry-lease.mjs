import assert from 'node:assert/strict';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import {build} from 'esbuild';
import vm from 'node:vm';

const root = path.resolve(path.dirname(fileURLToPath(process.env.DORA_IDE_SCRIPT_URL)), '../../..');
let onSleep;
const {outputFiles} = await build({
	entryPoints: [path.join(root, 'Assets/Script/Lib/Agent/Tool/EntryLease.ts')],
	format: 'cjs', platform: 'node', write: false,
});
const box = {
	module: {exports: {}},
	require(name) {
		assert.equal(name, 'Dora');
		return {sleep() { assert.ok(onSleep, 'unexpected wait'); onSleep(); }};
	},
	error(message) { throw new Error(message); },
	tostring: value => value instanceof Error ? value.message : String(value),
};
vm.runInNewContext(outputFiles[0].text, box);
const lease = box.module.exports;
const active = () => false;

function createEntry({running = false, runId = 0, stopResult = true} = {}) {
	const state = {running, runId, stopCalls: 0};
	return {
		state,
		getCurrentEntryStatus() {
			return {success: true, running: state.running, runId: state.runId};
		},
		stop() {
			state.stopCalls++;
			if (stopResult) state.running = false;
			return stopResult;
		},
	};
}

// Acquiring an Agent lease must never interrupt a user's running game.
for (const stopResult of [true, false]) {
	const entry = createEntry({running: true, runId: 7, stopResult});
	assert.throws(() => lease.acquireEntryLease('agent-1', entry, active), /A user game is running/);
	assert.equal(entry.state.stopCalls, 0);
	assert.equal(lease.canClearEntryAfterCommand('agent-1', entry), false);
}

const entry = createEntry({runId: 7});
lease.acquireEntryLease('agent-1', entry, active);
lease.recordEntryLeaseRun('agent-1', entry);
Object.assign(entry.state, {running: true, runId: 8});
assert.equal(lease.ownsEntryLease('agent-1', entry), true);
assert.equal(lease.canClearEntryAfterCommand('agent-2', entry), false);
let cancelled = false;
onSleep = () => { assert.equal(cancelled, false); cancelled = true; };
assert.throws(() => lease.acquireEntryLease('agent-2', entry, () => cancelled), /request cancelled/);
assert.equal(lease.ownsEntryLease('agent-1', entry), true);
assert.equal(lease.releaseEntryLease('agent-2', entry), undefined);
assert.equal(entry.state.stopCalls, 0);

// Waiting is cooperative. The old owner releases and stops its own run once.
onSleep = () => {
	onSleep = undefined;
	assert.equal(lease.releaseEntryLease('agent-1', entry), undefined);
};
lease.acquireEntryLease('agent-2', entry, active);
assert.equal(entry.state.stopCalls, 1);
assert.equal(lease.releaseEntryLease('agent-2', entry), undefined);
assert.equal(entry.state.stopCalls, 1);
assert.equal(lease.canClearEntryAfterCommand('agent-2', entry), true);

const refusing = createEntry({runId: 3, stopResult: false});
lease.acquireEntryLease('agent-3', refusing, active);
lease.recordEntryLeaseRun('agent-3', refusing);
Object.assign(refusing.state, {running: true, runId: 4});
assert.match(lease.releaseEntryLease('agent-3', refusing), /entry refused to stop/);
assert.equal(refusing.state.stopCalls, 1);

// A newer user run must survive cleanup of an older Agent run.
lease.acquireEntryLease('agent-4', entry, active);
lease.recordEntryLeaseRun('agent-4', entry);
Object.assign(entry.state, {running: true, runId: 10});
assert.equal(lease.ownsEntryLease('agent-4', entry), false);
assert.equal(lease.releaseEntryLease('agent-4', entry), undefined);
assert.equal(entry.state.stopCalls, 1);
assert.equal(entry.state.running, true);
console.log('Entry ownership, cancellation, handoff, refusal and user-game preservation passed.');
