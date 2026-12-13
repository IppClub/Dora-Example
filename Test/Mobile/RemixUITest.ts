import { App, Content, Node, Path, Size, sleep, thread } from "Dora";
import type { AgentQuestionnaireAnswers } from "Agent/Runtime/Questionnaire";
import type { AgentSessionDetailResult, AgentSessionItem, AgentSessionStatus } from "Agent/Session";
import type { LLMConfig } from "Agent/Utils";
import { startMobileRemix, type MobileRemixServices } from "Dev/Mobile/Remix";

const resultPath = "/tmp/dora-mobile-remix-ui.result";

function expect(condition: boolean, message: string) {
	if (!condition) throw new Error(message);
}

function findTagged(root: Node.Type, tag: string): Node.Type | undefined {
	if (root.tag === tag) return root;
	let result: Node.Type | undefined;
	root.eachChild(child => {
		const found = findTagged(child, tag);
		if (!found) return false;
		result = found;
		return true;
	});
	return result;
}

const llmConfig: LLMConfig = {
	url: "https://example.invalid",
	model: "ui-test-model",
	apiKey: "test",
	contextWindow: 64000,
	temperature: 0.1,
	maxTokens: 1024,
};

let status: AgentSessionStatus = "WAITING_USER";
let questionnairePending = true;
let respondedAnswers: AgentQuestionnaireAnswers | undefined;
let stopCount = 0;
let playCount = 0;
let projectChangedCount = 0;
let backCount = 0;
let projectFilesChanged = false;

const session = (): AgentSessionItem => ({
	id: 91001,
	projectRoot: Content.assetPath,
	title: "Mobile Remix UI Test",
	kind: "main",
	rootSessionId: 91001,
	memoryScope: "main",
	workMode: "code",
	status,
	currentTaskId: 92001,
	currentTaskStatus: status,
	createdAt: 1,
	updatedAt: 1,
});

const detail = (): AgentSessionDetailResult => ({
	success: true,
	session: session(),
	relatedSessions: [],
	messages: [],
	steps: projectFilesChanged ? [{
		id: 95001,
		sessionId: 91001,
		taskId: 92001,
		step: 1,
		tool: "edit_file",
		status: "DONE",
		reason: "updated game",
		reasoningContent: "",
		files: [{ path: "init.ts", op: "write" }],
		createdAt: 1,
		updatedAt: 2,
	}] : [],
	checkpoints: [],
	pendingQuestionnaire: questionnairePending ? {
		id: 93001,
		sessionId: 91001,
		taskId: 92001,
		step: 1,
		status: "PENDING",
		schema: {
			title: "选择 Remix 方向",
			questions: [{
				id: "style",
				prompt: "希望调整成哪种节奏？",
				type: "single_choice",
				required: true,
				allowOther: true,
				options: [
					{ id: "relaxed", label: "轻松", recommended: true },
					{ id: "fast", label: "紧张", recommended: false },
				],
			}],
		},
		createdAt: 1,
	} : undefined,
	hasActivePlan: false,
});

const services: MobileRemixServices = {
	createSession: () => ({ success: true, session: session() }),
	getSession: () => detail(),
	setWorkMode: () => ({ success: true }),
	sendPrompt: () => ({ success: true, sessionId: 91001, taskId: 92001 }),
	respondQuestionnaire: (_sessionId, _questionnaireId, answers) => {
		respondedAnswers = answers;
		questionnairePending = false;
		status = "RUNNING";
		return { success: true, sessionId: 91001, taskId: 92001 };
	},
	stopSessionTask: () => {
		stopCount++;
		status = "STOPPED";
		return { success: true };
	},
	getActiveLLMConfig: () => ({ success: true, id: 94001, config: llmConfig }),
	getLLMConfig: () => ({ success: true, id: 94001, config: llmConfig }),
	getLLMConfigSummaries: () => [{ id: 94001, name: "UI Test", model: "ui-test-model", active: true }],
};

App.winSize = Size(390, 844);
thread(() => {
	sleep(0.4);
	// GO! requires a non-template preview entry. This test intercepts onPlay.
	const preview = Path(Content.assetPath, "Script", "Dev", "Mobile", "Feed");
	expect(Content.exist(preview + ".lua"), "preview fixture is missing");
	const host = startMobileRemix({
		entry: { id: "remix-ui-test", title: "轨道花园", workDir: Content.assetPath, fileName: preview },
		onBack: () => undefined,
		onPlay: entry => { expect(entry.fileName === preview, "wrong preview selected"); playCount++; },
		onProjectChanged: () => { projectChangedCount++; },
		services,
	});
	sleep(0.5);

	expect(findTagged(host, "remix-questionnaire") !== undefined, "questionnaire UI was not rendered");
	expect(findTagged(host, "remix-stop") !== undefined && findTagged(host, "remix-send") === undefined, "Questionnaire must retain only the shared Stop control");
	expect(App.saveScreenshot("/tmp/dora-mobile-remix-questionnaire-ui") !== "", "questionnaire screenshot failed");
	sleep(0.25);

	findTagged(host, "remix-question-submit")?.emit("Tapped");
	expect(respondedAnswers === undefined, "required questionnaire submitted without an answer");

	const option = findTagged(host, "remix-question-style-option-relaxed");
	expect(option !== undefined, "questionnaire choice was not rendered");
	option?.emit("Tapped");
	findTagged(host, "remix-question-submit")?.emit("Tapped");
	expect(respondedAnswers !== undefined, "questionnaire answer was not submitted");
	expect(respondedAnswers?.[0]?.selectedOptionIds?.[0] === "relaxed", "questionnaire selected option mismatch");

	const stop = findTagged(host, "remix-stop");
	expect(stop !== undefined, "Stop action was not rendered after questionnaire resume");
	expect(findTagged(host, "remix-send") === undefined && stop?.width === 32 && stop.height === 32 && stop.touchEnabled,
		"Stop must replace Send in its compact slot");
	const stopPosition = stop!.position;
	stop?.emit("Tapped");
	expect(stopCount === 1 && status === "STOPPED", "Stop action did not stop the Agent");

	projectFilesChanged = true;
	status = "DONE";
	sleep(0.35);
	const play = findTagged(host, "remix-play");
	const send = findTagged(host, "remix-send");
	expect(send !== undefined && send.touchEnabled && send.width === 32 && send.height === 32
		&& send.x === stopPosition.x && send.y === stopPosition.y && !findTagged(host, "remix-stop"),
		"Send must reclaim the Stop slot after completion");
	expect(play !== undefined && play.touchEnabled, "Play now action was not enabled for DONE state");
	expect(App.saveScreenshot("/tmp/dora-mobile-remix-done-ui") !== "", "done screenshot failed");
	sleep(0.25);
	play?.emit("Tapped");
	expect(playCount === 1, "Play now did not invoke the game callback");
	expect(projectChangedCount === 1, "Play now did not report changed project files exactly once");
	expect(!host.visible, "Remix host must hide before game launch");

	projectFilesChanged = false;
	status = "STOPPED";
	const unchangedHost = startMobileRemix({
		entry: { id: "remix-ui-unchanged", title: "未修改项目", workDir: Content.assetPath },
		onBack: () => { backCount++; },
		onPlay: () => undefined,
		onProjectChanged: () => { projectChangedCount++; },
		services,
	});
	sleep(0.2);
	findTagged(unchangedHost, "remix-back")?.emit("Tapped");
	expect(backCount === 1, "Back did not close the unchanged Remix session");
	expect(projectChangedCount === 1, "Unchanged Remix incorrectly reported project changes");

	Content.save(resultPath, "passed questionnaire=1 stop=1 play=1 unchangedBack=1\n");
	host.removeFromParent(true);
});
