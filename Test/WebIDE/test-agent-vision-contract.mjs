import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import path from "node:path";
import {loadAgentTsModule} from "./load-agent-ts-module.mjs";

const repoRoot = path.resolve("../..");
const readAgentSource = relativePath => readFile(path.join(repoRoot, relativePath), "utf8");

const [workspaceSource, handlersSource, registrySource, visionSource, bindingSource, memorySource, workspaceLua, handlersLua, registryLua, visionLua, bindingLua, memoryLua, directorHeader, directorSource, view3DSource] = await Promise.all([
	readAgentSource("Assets/Script/Lib/Agent/Tool/Workspace.ts"),
	readAgentSource("Assets/Script/Lib/Agent/Tool/Handlers.ts"),
	readAgentSource("Assets/Script/Lib/Agent/Tool/Registry.ts"),
	readAgentSource("Assets/Script/Lib/Agent/Tool/VisionAnalysis.ts"),
	readAgentSource("Assets/Script/Lib/Agent/Tool/VisionBinding.ts"),
	readAgentSource("Assets/Script/Lib/Agent/Runtime/Memory.ts"),
	readAgentSource("Assets/Script/Lib/Agent/Tool/Workspace.lua"),
	readAgentSource("Assets/Script/Lib/Agent/Tool/Handlers.lua"),
	readAgentSource("Assets/Script/Lib/Agent/Tool/Registry.lua"),
	readAgentSource("Assets/Script/Lib/Agent/Tool/VisionAnalysis.lua"),
	readAgentSource("Assets/Script/Lib/Agent/Tool/VisionBinding.lua"),
	readAgentSource("Assets/Script/Lib/Agent/Runtime/Memory.lua"),
	readAgentSource("Source/Basic/Director.h"),
	readAgentSource("Source/Basic/Director.cpp"),
	readAgentSource("Source/Node/View3D.cpp"),
]);

assert.match(workspaceSource, /preferSourceVariants\?: boolean/);
assert.match(
	workspaceSource,
	/Content\.glob\(searchRoot, globs, req\.preferSourceVariants === false \? \{\} : extensionLevels\)/,
	"file inventory must be able to retain same-basename variants",
);
assert.match(
	handlersSource,
	/preferSourceVariants: false/,
	"Agent glob_files must request a complete inventory",
);
assert.doesNotMatch(
	workspaceSource.match(/export function listFiles[\s\S]*?\n\}/)?.[0] ?? "",
	/preferSourceVariants === true/,
	"internal callers must keep source preference by default",
);

for (const requiredRule of [
	"A capped, truncated, or non-exact listing does not prove that a file is absent",
	"Preserve the report's confidence and uncertainty",
	"Only images listed in the tool result were visually inspected",
	"label filename-based or creative use ideas as suggestions",
]) {
	assert.ok(registrySource.includes(requiredRule), `missing Agent evidence rule: ${requiredRule}`);
}

for (const requiredInstruction of [
	"answer under a separate label for every image",
	"Separate directly visible observations from inferences and candidate creative uses",
	"must never be stated as definite facts",
	"For sprite strips or sheets, compare the visible frames",
	"For tiny or dense sprite sheets, prefer neutral descriptions",
	"do not assign an animation, action, state, or direction unless the pixels show it",
	"Do not infer file existence, metadata, source-code causes, or gameplay/input testing from images",
]) {
	assert.ok(visionSource.includes(requiredInstruction), `missing vision grounding instruction: ${requiredInstruction}`);
}
const {VISION_PROFILE_VERSION, FIXED_VISION_ROUTES, VISION_REQUEST_PROFILES} =
	await loadAgentTsModule(path.join(repoRoot, "Assets/Script/Lib/Agent/Config/ProviderProfiles.ts"));
assert.equal(VISION_PROFILE_VERSION, 9);
assert.deepEqual(FIXED_VISION_ROUTES.map(({provider, model}) => [provider, model]), [
	["deepseek", "deepseek-flash"], ["deepseek", "deepseek-flash"], ["glm-coding-cn", "glm-5.3-flash"],
]);
assert.deepEqual(VISION_REQUEST_PROFILES["glm-coding-cn"].options, {
	max_tokens: 8192, thinking: {type: "enabled"}, reasoning_effort: "low", temperature: 0.1, top_p: 0.6,
});
assert.deepEqual(VISION_REQUEST_PROFILES.deepseek.options, {max_tokens: 4096, thinking: {type: "disabled"}});
assert.match(bindingSource, /export \{ VISION_PROFILE_VERSION, VISION_UNAVAILABLE_MESSAGE \} from 'Agent\/Config\/ProviderProfiles'/);
assert.match(bindingSource, /for \(const route of FIXED_VISION_ROUTES\)/);
assert.match(visionSource, /const profile = VISION_REQUEST_PROFILES\[binding\.provider\];[\s\S]*stream:false,\.\.\.profile\.options/);
assert.ok(visionSource.includes("reportGuidance:\"Qualitative visual observation only"));
assert.ok(memorySource.includes("earlier-turn listing does not prove absence"));
assert.ok(memorySource.includes("Preserve confidence and uncertainty from visual reports"));

assert.match(workspaceLua, /req\.preferSourceVariants == false and \(\{\}\) or extensionLevels/);
assert.match(handlersLua, /preferSourceVariants = false/);
for (const requiredRule of ["does not prove that a file is absent", "confidence and uncertainty", "were visually inspected"]) {
	assert.ok(registryLua.includes(requiredRule), `generated registry is missing evidence rule: ${requiredRule}`);
}
for (const requiredInstruction of ["separate label for every image", "sprite strips or sheets", "must never be stated as definite facts"]) {
	assert.ok(visionLua.includes(requiredInstruction), `generated vision prompt is missing instruction: ${requiredInstruction}`);
}
const profilesLua = await readAgentSource("Assets/Script/Lib/Agent/Config/ProviderProfiles.lua");
assert.match(profilesLua, /VISION_PROFILE_VERSION = 9/);
assert.match(profilesLua, /local DEEPSEEK_FLASH = "deepseek-flash"/);
assert.match(profilesLua, /local GLM_FLASH = "glm-5\.3-flash"/);
assert.match(profilesLua, /model = DEEPSEEK_FLASH/);
assert.match(profilesLua, /model = GLM_FLASH/);
assert.match(profilesLua, /reasoning_effort = "low",[\s\S]*temperature = 0\.1,[\s\S]*top_p = 0\.6/);
assert.match(bindingLua, /VISION_PROFILE_VERSION = ____ProviderProfiles\.VISION_PROFILE_VERSION/);
assert.match(visionLua, /local profile = VISION_REQUEST_PROFILES\[binding\.provider\][\s\S]*profile\.options/);
assert.ok(visionLua.includes("reportGuidance = \"Qualitative visual observation only"));
assert.ok(memoryLua.includes("earlier-turn listing does not prove absence"));
assert.ok(memoryLua.includes("Preserve confidence and uncertainty from visual reports"));

assert.match(directorHeader, /void bindGameCaptureView\(bgfx::ViewId viewId\)/);
assert.match(
	directorSource,
	/if \(_captureTarget && RenderTarget::getCurrent\(\) == nullptr\)/,
	"game capture must not replace a nested offscreen render target",
);
assert.match(
	view3DSource,
	/void View3D::render3D[\s\S]*?SharedDirector\.bindGameCaptureView\(viewId\)/,
	"dynamically-created View3D color passes must join game capture",
);
assert.match(
	view3DSource,
	/SharedView\.pushBack\("Surface3D"_slice[\s\S]*?SharedDirector\.bindGameCaptureView\(SharedView\.getId\(\)\)/,
	"the final Surface3D composite pass must join game capture",
);

console.log("Agent image-analysis evidence contract tests passed.");
