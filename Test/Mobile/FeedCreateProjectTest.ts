import { App, Content, Director, emit, Label, Node, Path, sleep, thread } from "Dora";
import { startMobileFeed } from "Dev/Mobile/Feed";
import { startMobileRemix, type MobileRemixServices } from "Dev/Mobile/Remix";
import type { AgentSessionItem } from "Agent/Session";
import type { LLMConfig } from "Agent/Utils";
import type { FeedEntry } from "Dev/Mobile/FeedModel";

const resultPath = Path(Content.writablePath, "dora-feed-create-project.result");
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
	const local: FeedEntry[] = [];
	let attempts = 0;
	let remixCount = 0;
	let remix: Node.Type | undefined;
	let submit: Node.Type | undefined;
	let sessions = 0;
	let sent = 0;
	let changed = 0;
	const root = "/workspace/New Game";
	const session: AgentSessionItem = {
		id: 93101, projectRoot: root, title: "New Game", kind: "main", rootSessionId: 93101,
		memoryScope: "main", workMode: "code", status: "IDLE", createdAt: 1, updatedAt: 1,
	};
	const config: LLMConfig = { url: "https://example.invalid", model: "test", apiKey: "test", contextWindow: 64000, temperature: 0.1, maxTokens: 1024 };
	// Exercise real Feed and Remix nodes. Only filesystem creation and Agent services are fixtures.
	const services: MobileRemixServices = {
		createSession: (path, title) => {
			expect(path === root && title === session.title, "Remix started a session for the wrong project");
			sessions++;
			return { success: true, session };
		},
		getSession: () => ({ success: true, session, messages: [], steps: [], checkpoints: [], relatedSessions: [], hasActivePlan: false }),
		setWorkMode: () => ({ success: true }),
		sendPrompt: (id, text) => {
			expect(id === session.id && text === "Start game", "first request lost its session or draft");
			sent++;
			return { success: true, sessionId: id, taskId: 93102 };
		},
		respondQuestionnaire: () => { throw new Error("Unexpected questionnaire"); },
		stopSessionTask: () => undefined,
		getActiveLLMConfig: () => ({ success: true, id: 93103, config }),
		getLLMConfig: () => ({ success: true, id: 93103, config }),
		getLLMConfigSummaries: () => [{ id: 93103, name: "Test", model: "test", active: true }],
	};
	let host: Node.Type;
	host = startMobileFeed({
		getDiscoverEntries: () => [{ id: "catalog", title: "Catalog", description: "", kind: "discover" }],
		getLocalEntries: () => local,
		onPlay: () => undefined,
		onRemix: (entry, createProject) => {
			remixCount++;
			expect(entry.title === "New Game" && entry.id === "new-project" && !entry.workDir && !!createProject, "invalid pending project");
			// A stale second tap must not dispatch another draft.
			if (remixCount === 1) submit?.emit("Tapped");
			host.emit("SuspendLocalUI");
			host.visible = false;
			remix = startMobileRemix({
				entry, createProject, services,
				onPlay: () => { throw new Error("Unexpected Play"); },
				onProjectChanged: project => {
					expect(project.workDir === root && project.id === "new-game", "wrong created project");
					changed++;
				},
				onBack: () => {
					host.emit("RestoreFeedEntry", entry);
					host.visible = true;
					host.emit("ResumeLocalUI");
				},
			});
		},
		prepare: () => undefined,
		createProject: (name, language) => {
			expect(name === "New Game" && language === "typescript", "creation lost its name or language");
			attempts++;
			if (attempts === 1) return { success: false, error: "target-existed" };
			const entry = { id: "new-game", title: name, description: "Local", kind: "local" as const, fileName: root + "/init", workDir: root };
			local.push(entry);
			return { success: true, entry };
		},
	});

	// The header exposes Create on both tabs. Cancelling must keep the original selection.
	expect(find(host, "mobile-feed-card-catalog") !== undefined, "Discover fixture missing");
	find(host, "mobile-feed-create")!.emit("Tapped");
	expect(find(host, "mobile-project-create-sheet") !== undefined, "create sheet did not open");
	find(host, "mobile-project-create-cancel")!.emit("Tapped");
	expect(!find(host, "mobile-project-create-sheet") && !!find(host, "mobile-feed-card-catalog"), "cancel changed the Discover selection");
	expect(attempts === 0 && remixCount === 0, "cancel created a draft");
	find(host, "mobile-feed-scene-toggle")!.emit("Tapped");
	// The outgoing card animates in a sibling of the active scene after a tab switch.
	const scene = find(host, "mobile-feed-scene")!;
	expect(!find(scene, "mobile-feed-card-catalog"), "Discover card remained in the active Local scene");
	expect(find(scene, "mobile-feed-create")?.touchEnabled === true, "Local header has no enabled create button");
	const create = find(scene, "mobile-empty-new");
	expect(create?.touchEnabled === true && !!find(scene, "mobile-empty-import"), "empty Local actions missing");
	create!.emit("Tapped");
	expect(!find(host, "mobile-feed-card-catalog"), "stale Discover card survived the creation sheet rebuild");
	find(host, "mobile-project-create-input")!.emit("TextInput", "New Game");
	submit = find(host, "mobile-project-create-submit")!;
	submit.emit("Tapped");
	expect(remixCount === 1 && !!remix && !find(host, "mobile-project-create-sheet"), "duplicate submission or draft handoff failed");
	expect(attempts === 0 && sessions === 0 && local.length === 0, "project created before first request");
	const editor = remix!;
	find(editor, "remix-input")!.emit("TextInput", "Start game");
	find(editor, "remix-send")!.emit("Tapped");
	expect(attempts === 1 && sessions === 0 && sent === 0 && changed === 0, "failed creation leaked a session or request");
	expect(editor.visible && !!find(editor, "remix-error"), "recoverable creation failure not shown in Remix");
	expect((find(editor, "remix-input-text") as Label.Type).text === "Start game", "creation failure discarded the draft");

	find(editor, "remix-send")!.emit("Tapped");
	expect(attempts === 2 && remixCount === 1 && sent === 1 && sessions === 1 && changed === 1 && local.length === 1,
		"retry should create one project and send the original request once");
	expect(!find(editor, "remix-error"), "retry retained the creation error");
	find(editor, "remix-back")!.emit("Tapped");
	expect(host.visible && !editor.parent, "Back did not return from Remix");
	expect(find(host, "mobile-feed-card-new-game") !== undefined, "return from Remix lost the new project card");
	expect(find(host, "mobile-feed-index") !== undefined, "refined Feed card has no compact index badge");

	find(host, "mobile-feed-create")?.emit("Tapped");
	expect(find(host, "mobile-project-create-sheet") !== undefined, "create sheet did not reopen over an existing project");
	sleep(0.35);
	expect(App.saveScreenshot("/tmp/dora-mobile-feed-create-sheet") !== "", "create sheet screenshot failed");
	sleep(0.3);
	// Back is a global AppEvent, not a node-local signal. Isolate the fixture
	// from the user's shell so this test cannot navigate another open screen.
	const muted: { enabled: boolean }[] = [];
	const muteOtherBackHandlers = (node: Node.Type) => {
		if (node !== host) (node.gslot("AppEvent") ?? []).forEach(slot => {
			if (slot.enabled) { slot.enabled = false; muted.push(slot); }
		});
		node.eachChild(child => { muteOtherBackHandlers(child); return false; });
	};
	muteOtherBackHandlers(Director.systemUI);
	muteOtherBackHandlers(Director.entry);
	emit("AppEvent", "BackButton");
	muted.forEach(slot => { slot.enabled = true; });
	expect(find(host, "mobile-project-create-sheet") === undefined, "Back did not close create sheet");

	host.removeFromParent(true);
	sleep(0.05);
	Content.save(resultPath, "passed empty=1 cancel=1 reentry=1 recovery=1 success=1 restore=1 back=1\n");
});
