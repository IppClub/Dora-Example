import assert from "node:assert/strict";
import fs from "node:fs";

const source = fs.readFileSync("Source/Input/TouchDispather.cpp", "utf8");

assert.match(
	source,
	/#if BX_PLATFORM_EMSCRIPTEN\s+Touch::FromMouseAndTouch;/,
	"Web input must accept both real mouse and touch events",
);
assert.match(
	source,
	/#elif BX_PLATFORM_OSX\s+Touch::FromMouse;/,
	"macOS must keep its mouse-only input source",
);
assert.match(
	source,
	/#else\s+Touch::FromTouch;/,
	"Windows, mobile, and Linux must use SDL's touch input path",
);

for (const event of ["button", "motion"]) {
	assert.match(
		source,
		new RegExp(`Touch::FromMouseAndTouch\\) == Touch::FromMouseAndTouch && event\\.${event}\\.which == SDL_TOUCH_MOUSEID`),
		`Synthetic touch-generated ${event} events must remain filtered`,
	);
}
assert.match(
	source,
	/static bool isSyntheticMouseTouch\(const SDL_Event& event\) \{\s*const uint32_t source = Touch::getSource\(\);\s*return \(source & Touch::FromMouseAndTouch\) == Touch::FromMouseAndTouch\s*&& event\.tfinger\.touchID == SDL_MOUSE_TOUCHID;\s*\}/,
	"Synthetic mouse-generated touch events must remain filtered by SDL3 touchID",
);
assert.doesNotMatch(
	source,
	/event\.tfinger\.touchId/,
	"SDL3 touch events must use touchID rather than SDL2 touchId",
);
assert.doesNotMatch(
	source,
	/Touch::FromMouseAndTouch\) && event\./,
	"Single-source input must not discard SDL's synthesized compatibility events",
);
assert.equal(
	(source.match(/Touch::FromMouseAndTouch\) == Touch::FromMouseAndTouch && event\./g) ?? []).length,
	3,
	"Mouse down, up, and move duplicate guards must require dual-source input",
);
assert.equal(
	(source.match(/if \(isSyntheticMouseTouch\(event\)\) return false;/g) ?? []).length,
	3,
	"Finger down, up, and move must use the shared synthetic-touch filter",
);

console.log("Touch input source contract passed.");
