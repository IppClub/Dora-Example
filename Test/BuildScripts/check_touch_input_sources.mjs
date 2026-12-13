import assert from "node:assert/strict";
import fs from "node:fs";

const source = fs.readFileSync("Source/Input/TouchDispather.cpp", "utf8");
const sdl3 = source.includes("SDL_EVENT_FINGER_DOWN");

assert.match(
	source,
	sdl3
		? /#if BX_PLATFORM_EMSCRIPTEN \|\| BX_PLATFORM_LINUX\s+Touch::FromMouseAndTouch;/
		: /#if BX_PLATFORM_EMSCRIPTEN\s+Touch::FromMouseAndTouch;/,
	"Web and SDL3 Linux must accept both real mouse and touch events",
);
assert.match(
	source,
	/#elif BX_PLATFORM_OSX\s+Touch::FromMouse;/,
	"macOS must keep its mouse-only input source",
);
assert.match(
	source,
	/#else\s+Touch::FromTouch;/,
	"Windows, mobile, and SDL2 Linux must use SDL's touch input path",
);

for (const event of ["button", "motion"]) {
	assert.match(
		source,
		new RegExp(`Touch::FromMouseAndTouch\\) == Touch::FromMouseAndTouch && event\\.${event}\\.which == SDL_TOUCH_MOUSEID`),
		`Synthetic touch-generated ${event} events must remain filtered`,
	);
}
const helper = source.match(/static bool isSyntheticMouseTouch\(const SDL_Event& event\) \{([^}]+)\}/);
if (helper) {
	assert.match(helper[1], /source = Touch::getSource\(\);\s+return \(source & Touch::FromMouseAndTouch\) == Touch::FromMouseAndTouch\s+&& event\.tfinger\.touchID == SDL_MOUSE_TOUCHID;/);
}
for (const method of ["down", "up", "move"]) {
	const start = source.indexOf(`bool NodeTouchHandler::${method}(`);
	assert.notEqual(start, -1, method);
	const body = source.slice(start, source.indexOf("\n}", start));
	assert.match(body, /Touch::FromMouseAndTouch\) == Touch::FromMouseAndTouch && event\.(button|motion)\.which == SDL_TOUCH_MOUSEID\) return false;/);
	assert.match(body, helper
		? /if \(isSyntheticMouseTouch\(event\)\) return false;/
		: /Touch::FromMouseAndTouch\) == Touch::FromMouseAndTouch && event\.tfinger\.touchId == SDL_MOUSE_TOUCHID\) return false;/,
		`Synthetic mouse-generated touch must be filtered on ${method}`);
}
assert.doesNotMatch(
	source,
	/Touch::FromMouseAndTouch\) && event\./,
	"Single-source input must not discard SDL's synthesized compatibility events",
);
console.log("Touch input source contract passed.");
