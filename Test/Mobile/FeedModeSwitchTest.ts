import { Content, Node, Path, sleep, thread } from "Dora";
import { startMobileFeed } from "Dev/Mobile/Feed";

const resultPath = Path(Content.writablePath, "dora-feed-mode-switch.result");
Content.save(resultPath, "running\n");
function expect(condition: boolean, message: string) {
	if (condition) return;
	Content.save(resultPath, `failed ${message}\n`);
	throw new Error(message);
}
function find(root: Node.Type, tag: string): Node.Type | undefined {
	if (root.tag === tag) return root;
	let result: Node.Type | undefined;
	root.eachChild(child => { result = find(child, tag); return result !== undefined; });
	return result;
}
thread(() => {
	let switched = 0;
	let played = 0;
	let progress: ((this: void, progress: number, message: string) => void) | undefined;
	let done: ((this: void, success: boolean, ready?: { fileName: string; workDir: string }) => void) | undefined;
	let synced: ((this: void, success: boolean, message?: string) => void) | undefined;
	let canceled: ((this: void) => boolean) | undefined;
	const host = startMobileFeed({
		getDiscoverEntries: () => [{ id: "test", title: "Mode test", description: "Test", kind: "discover", installed: false }],
		getLocalEntries: () => [],
		onPlay: () => { played++; },
		onRemix: () => { played++; },
		onSwitchMode: () => { switched++; },
		prepare: (_entry, _repair, onProgress, onDone, isCanceled) => { progress = onProgress; done = onDone; canceled = isCanceled; },
		syncDiscover: (_progress, onDone) => { synced = onDone; },
	});
	expect(synced !== undefined, "catalog sync was not started");
	expect(find(host, "mobile-ui-mode-switch") === undefined, "mode button escaped the settings menu");
	find(host, "mobile-feed-play")!.emit("Tapped");
	// The cartridge animation finishes before installation starts, unless reduced motion is enabled.
	if (done === undefined) sleep(0.9);
	expect(progress !== undefined && done !== undefined && canceled?.() === false, "install was not started");
	expect(find(host, "mobile-feed-settings")?.touchEnabled === false, "settings still enabled during installation");
	host.emit("SwitchUIMode");
	expect(switched === 0, "switch allowed during installation");
	host.removeFromParent(true);
	expect(canceled?.() === true, "detached Feed did not cancel installation");
	const childCount = host.children?.count ?? 0;
	progress?.(0.5, "late progress");
	done?.(true, { fileName: "test/init", workDir: "test" });
	synced?.(true);
	host.emit("SwitchUIMode");
	sleep(0.05);
	expect(played === 0 && switched === 0, "late callback activated a disposed Feed");
	expect((host.children?.count ?? 0) === childCount, "late callback rebuilt a disposed Feed");
	const idle = startMobileFeed({
		getDiscoverEntries: () => [],
		getLocalEntries: () => [{ id: "local", title: "Local", description: "Test", kind: "local", fileName: "test/init" }],
		onPlay: () => { played++; },
		onRemix: () => { played++; },
		onSwitchMode: () => { switched++; },
		prepare: () => undefined,
	});
	const settings = find(idle, "mobile-feed-settings")!;
	expect(settings.touchEnabled, "settings disabled while idle");
	settings.emit("Tapped");
	const menu = find(idle, "mobile-feed-settings-menu")!;
	expect(menu !== undefined, "settings menu did not open");
	const mode = find(menu, "mobile-ui-mode-switch")!;
	expect(mode !== undefined && mode.touchEnabled, "mode button missing or disabled");
	mode.emit("Tapped");
	expect(switched === 1, "settings menu failed to switch mode");
	idle.emit("SwitchUIMode");
	find(idle, "mobile-feed-play")!.emit("Tapped");
	find(idle, "mobile-feed-remix")!.emit("Tapped");
	expect(switched === 1 && played === 0, "same-frame double click reopened a leaving Feed");
	idle.removeFromParent(true);
	Content.save(resultPath, "passed installGuard=1 lateCallbacks=1 disposedHost=1 reentryGuard=1\n");
});
