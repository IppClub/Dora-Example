import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import {doraSSRRoot} from "./TestPaths.mjs";

const sdl3 = fs.existsSync(path.join(doraSSRRoot, "Source/3rdParty/SDL3/include/SDL3/SDL.h"));

function requireText(relativePath, needles) {
	const filename = path.join(doraSSRRoot, relativePath);
	const content = fs.readFileSync(filename, "utf8");
	for (const needle of needles) {
		if (!content.includes(needle)) {
			throw new Error(`${relativePath} is missing mobile system host contract: ${needle}`);
		}
	}
}

requireText("Source/Basic/Application.h", [
	"void vibrate(double seconds);",
	"bool hasBackgroundMusic() const;",
]);
requireText("Source/Basic/Application.cpp", [
	sdl3 ? "SDL_GetAndroidActivity()" : "SDL_AndroidGetActivity()",
	'GetMethodID(clazz, "vibrate", "(D)V")',
	'GetMethodID(clazz, "hasBackgroundMusic", "()Z")',
]);
requireText("Source/Basic/Application.mm", [
	"AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)",
	"secondaryAudioShouldBeSilencedHint",
]);
requireText("Source/Love/LoveNode.cpp", [
	"SharedApplication.vibrate(seconds);",
	"return SharedApplication.hasBackgroundMusic();",
]);
requireText("Projects/Android/Dora/app/src/main/AndroidManifest.xml", [
	'android.permission.VIBRATE',
]);
requireText("Projects/Android/Dora/app/src/main/java/org/ippclub/dorassr/MainActivity.java", [
	"public void vibrate(double seconds)",
	"VibrationEffect.createOneShot",
	"vibrator.cancel();",
	"public boolean hasBackgroundMusic()",
	"audioManager.isMusicActive()",
]);
if (sdl3) {
	// SDL3 runs a scene delegate on iOS 13+. Its cold and warm URL paths
	// must both preserve the file provider grant without a second raw drop.
	requireText("Source/3rdParty/SDL3/src/video/uikit/SDL_uikitappdelegate.m", [
		"[SDLUIKitSceneDelegate getSceneDelegateClassName]",
		"[self handleURL:context.URL]", "[self handleURL:url]",
	]);
	requireText("Source/Basic/Application.mm", [
		"DoraGameSceneDelegate : SDLUIKitSceneDelegate",
		"getSceneDelegateClassName", "config.delegateClass = [DoraGameSceneDelegate class]",
		"receiveGameDocuments(connectionOptions.URLContexts)", "receiveGameDocuments(URLContexts)",
		"if (!url.isFileURL) [super handleURL:url]",
		"[url startAccessingSecurityScopedResource]", "[receiver copyURL:url]",
	]);
	const bridge = "Source/3rdParty/SDL3/android-project/app/src/main/java";
	const java = fs.readFileSync(path.join(doraSSRRoot, bridge, "org/libsdl/app/SDLActivity.java"), "utf8");
	const version = fs.readFileSync(path.join(doraSSRRoot, "Source/3rdParty/SDL3/include/SDL3/SDL_version.h"), "utf8");
	for (const part of ["MAJOR", "MINOR", "MICRO"]) {
		const macro = `SDL_${part}_VERSION`;
		const native = version.match(new RegExp(`#define\\s+${macro}\\s+(\\d+)`));
		assert(native, `Missing ${macro} in SDL_version.h`);
		assert.match(java, new RegExp(`${macro}\\s*=\\s*${native[1]};`));
	}
	requireText("Projects/Android/Dora/app/build.gradle", [bridge, "targets 'Dora', 'SDL3'"]);
	requireText(`${bridge}/org/libsdl/app/SDLActivity.java`, [
		'"SDL3",', '"main"', "mDispatchingKeyEvent = true;", "super.dispatchKeyEvent(event)",
	]);
	requireText(`${bridge}/org/libsdl/app/SDLInputConnection.java`, [
		"if (!SDLActivity.dispatchingKeyEvent())", "nativeGenerateScancodeForUnichar((char)codePoint)",
	]);
	requireText("Projects/Android/Dora/app/src/main/java/org/libsdl/app/DoraSDLActivity.java", [
		"dispatchKeyEventPreIme", "handleAppShortcut(event)", "connection.finishComposingText()",
	]);
} else {
	requireText("Projects/Android/Dora/app/src/main/java/org/libsdl/app/SDLActivity.java", [
		"commitTextFromKeyEvent",
		"mGenerateScancodes = false",
		"codePoint < 128 && mGenerateScancodes",
	]);
}
requireText("Source/Input/Keyboard.cpp", [
	"SDL_HINT_ENABLE_SCREEN_KEYBOARD",
	...(sdl3 ? [
		"byScan ? _newCodeStates : _newKeyStates",
		"const bool wasDown = states[index]",
		"if (down != wasDown)",
	] : [
		"bool oldDown = _newCodeStates[key]",
		"bool oldDown = _newKeyStates[key]",
	]),
]);

console.log("LOVE_MOBILE_SYSTEM_HOST_AUDIT_PASS ios=AudioToolbox+AVAudioSession android=Vibrator+AudioManager+IME");
