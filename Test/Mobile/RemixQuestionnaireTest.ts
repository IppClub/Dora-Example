import { Content, Label, Node, Path, Vec2, sleep, thread } from "Dora";
import { startMobileRemix, type MobileRemixServices } from "Dev/Mobile/Remix";
import { buildQuestionnaireAnswers } from "Dev/Mobile/RemixModel";
import type { AgentQuestion, AgentQuestionnaireAnswers } from "Agent/Runtime/Questionnaire";
import type { AgentSessionItem, AgentSessionDetailResult } from "Agent/Session";

// The question body sits inside a ScrollArea. Normal traversal skips its isolated children.
function find(root: Node.Type, tag: string): Node.Type | undefined {
	if (root.tag === tag) return root;
	let result: Node.Type | undefined;
	root.eachChild(child => { result = find(child, tag); return result !== undefined; });
	return result;
}

thread(() => {
	const marker = Path(Content.appPath, "mobile-remix-questionnaire-test.result");
	let host: Node.Type | undefined;
	Content.save(marker, "running");
	try {
		const session: AgentSessionItem = {
			id: 1, status: "WAITING_USER", workMode: "plan", kind: "main", rootSessionId: 1,
			memoryScope: "main", title: "Layout test", projectRoot: Content.writablePath,
			currentTaskId: 2, currentTaskStatus: "WAITING_USER", createdAt: 1, updatedAt: 1,
		};
		let submitted: AgentQuestionnaireAnswers | undefined;
		const questions: AgentQuestion[] = [{
			id: "layout",
			prompt: "First line of the question\nSecond line of the question\nThird line of the question",
			type: "single_choice",
			required: false,
			allowOther: false,
			options: [{ id: "first", label: "First option" }],
		}];
		const detail: AgentSessionDetailResult = {
			success: true,
			session,
			messages: [],
			relatedSessions: [],
			checkpoints: [],
			steps: [],
			hasActivePlan: false,
			pendingQuestionnaire: {
				id: 3, sessionId: 1, taskId: 2, step: 1, status: "PENDING", createdAt: 1,
				schema: {
					title: "Layout test",
					questions,
				},
			},
		};
		const services: MobileRemixServices = {
			createSession: () => ({ success: true, session }),
			getSession: () => detail,
			setWorkMode: () => ({ success: true }),
			sendPrompt: () => { throw new Error("Skip sent a prompt"); },
			respondQuestionnaire: (id, questionId, answers) => {
				assert(id === session.id && questionId === 3 && !submitted, "wrong or repeated questionnaire response");
				submitted = answers;
				return { success: true, sessionId: id, taskId: 2 };
			},
			stopSessionTask: () => undefined,
			getActiveLLMConfig: () => ({ success: false, message: "not needed" }),
			getLLMConfig: () => ({ success: false, message: "not needed" }),
			getLLMConfigSummaries: () => [{ id: 1, name: "Test", model: "test", active: true }],
		};
		host = startMobileRemix({
			entry: { id: "layout", title: "Layout test", workDir: Content.writablePath },
			onBack: () => {},
			onPlay: () => {},
			services,
		});
		sleep();
		const scroll = find(host, "remix-question-scroll");
		if (!scroll) throw new Error("questionnaire scroll area was not rendered");
		const prompt = find(scroll, "remix-question-prompt") as Label.Type | undefined;
		const option = find(scroll, "remix-question-layout-option-first");
		if (!prompt || !option) throw new Error("questionnaire nodes were not rendered");
		assert(prompt.text === questions[0].prompt && prompt.height > 32, "multi-line prompt was truncated");
		// Compare the actual bottom and top in scroll coordinates, independently of anchor points.
		const promptBottom = scroll.convertToNodeSpace(prompt.convertToWorldSpace(Vec2.zero)).y;
		const optionTop = scroll.convertToNodeSpace(option.convertToWorldSpace(Vec2(0, option.height))).y;
		const gap = promptBottom - optionTop;
		assert(math.abs(gap - 16) < 0.5, `multi-line prompt gap should be 16: ${gap}`);
		const skip = find(host, "remix-question-skip");
		if (!skip || !skip.touchEnabled) throw new Error("optional question did not render an enabled skip action");
		skip.emit("Tapped");
		assert(submitted?.length === 1 && submitted[0].questionId === "layout" && submitted[0].status === "skipped", "skip did not submit the optional answer");
		const answers = buildQuestionnaireAnswers(questions, {}, {});
		assert(answers[0].questionId === "layout" && answers[0].status === "skipped", "empty optional answer was not serialized as skipped");
		Content.save(marker, `passed: multi-line prompt gap ${gap}; optional question skipped`);
	} catch (e) { Content.save(marker, `failed: ${tostring(e)}`); }
	finally { host?.removeFromParent(true); }
});
