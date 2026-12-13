// Exercise the real input handlers with local state and SDL events, without
// moving the desktop cursor or injecting keys into the running application.
#include "SDL.h"
#if SDL_MAJOR_VERSION >= 3
#include "Input/Controller.h"
#include "Input/Keyboard.h"
#include "Input/TouchDispather.h"
#include <cmath>
#include <stdexcept>

namespace SDL3InputTests {
void check(bool result, const char* reason) {
	if (!result) throw std::runtime_error(reason);
}

struct LocalDispatcher : TouchDispatcher {};
struct LocalKeyboard : Keyboard {};
struct LocalController : Controller {};

struct Recorder : TouchHandler {
	bool consumeMotion = false;
	bool consumeGesture = false;
	std::vector<Gesture> events;
	bool handle(const SDL_Event& event) override {
		return consumeMotion && event.type == SDL_EVENT_FINGER_MOTION;
	}
	bool gesture(const Gesture& event) override {
		events.push_back(event);
		return consumeGesture;
	}
};

void testGestures() {
	LocalDispatcher dispatcher;
	auto bottom = std::make_shared<Recorder>();
	auto top = std::make_shared<Recorder>();
	top->consumeMotion = true;
	auto send = [&](SDL_EventType type, SDL_FingerID finger, float x, float y,
	                SDL_TouchID device = 7, SDL_WindowID window = 1) {
		SDL_Event e{};
		e.tfinger.type = type;
		e.tfinger.touchID = device;
		e.tfinger.fingerID = finger;
		e.tfinger.windowID = window;
		e.tfinger.x = x;
		e.tfinger.y = y;
		dispatcher.add(e);
	};
	auto frame = [&] {
		dispatcher.add(bottom);
		dispatcher.add(top);
		dispatcher.dispatch();
		dispatcher.clearEvents();
	};
	send(SDL_EVENT_FINGER_DOWN, 1, .25f, .25f);
	send(SDL_EVENT_FINGER_DOWN, 2, .75f, .25f, 8);
	send(SDL_EVENT_FINGER_MOTION, 1, .25f, .25f);
	frame();
	check(top->events.empty(), "contacts on different devices were combined");
	send(SDL_EVENT_FINGER_DOWN, 2, .75f, .25f);
	send(SDL_EVENT_FINGER_MOTION, 2, 1, .25f);
	frame();
	check(top->events.size() == 1 && bottom->events.size() == 1, "swallowing motion also swallowed gesture");
	const auto zoom = bottom->events.front();
	check(zoom.numFingers == 2 && zoom.center.x == .625f && zoom.center.y == .75f, "incorrect finger count or center");
	check(zoom.deltaDist == .125f && zoom.deltaAngle == 0, "incorrect radial delta");
	top->consumeGesture = true;
	send(SDL_EVENT_FINGER_MOTION, 2, .25f, 1);
	frame();
	check(top->events.size() == 2 && bottom->events.size() == 1, "gesture was not swallowed");
	check(std::abs(top->events.back().deltaAngle - 90) < 1e-4f, "incorrect rotation sign or units");
	send(SDL_EVENT_FINGER_CANCELED, 1, 0, 0);
	send(SDL_EVENT_FINGER_MOTION, 1, .2f, .3f);
	send(SDL_EVENT_FINGER_MOTION, 2, .3f, .8f);
	frame();
	check(top->events.size() == 2, "canceled contact kept producing gestures");
	for (SDL_WindowID window : {1u, 0u}) {
		// Cocoa trackpad contacts use the mouse touch ID with no window.
		send(SDL_EVENT_FINGER_DOWN, 4, .2f, .5f, SDL_MOUSE_TOUCHID, window);
		send(SDL_EVENT_FINGER_DOWN, 5, .5f, .5f, SDL_MOUSE_TOUCHID, window);
		send(SDL_EVENT_FINGER_MOTION, 5, .9f, .5f, SDL_MOUSE_TOUCHID, window);
		send(SDL_EVENT_FINGER_UP, 4, .2f, .5f, SDL_MOUSE_TOUCHID, window);
		send(SDL_EVENT_FINGER_UP, 5, .9f, .5f, SDL_MOUSE_TOUCHID, window);
		frame();
		check(top->events.size() == (window ? 2u : 3u), "trackpad and emulated mouse contacts confused");
	}
}

void testKeys() {
	LocalKeyboard keyboard;
	check(keyboard.init(), "keyboard initialization failed");
	auto press = [&](SDL_Scancode scan, SDL_Keycode code, String name) {
		SDL_Event e{};
		e.key.scancode = scan;
		e.key.key = code;
		e.key.type = SDL_EVENT_KEY_DOWN;
		e.key.down = true;
		keyboard.handleEvent(e);
		check(keyboard.isKeyDown(name), "missing down edge");
		keyboard.clearChanges();
		check(!keyboard.isKeyDown(name) && keyboard.isKeyPressed(name), "stale down edge");
		e.key.type = SDL_EVENT_KEY_UP;
		e.key.down = false;
		keyboard.handleEvent(e);
		check(keyboard.isKeyUp(name), "missing up edge");
		keyboard.clearChanges();
		check(!keyboard.isKeyUp(name) && !keyboard.isKeyPressed(name), "stale up edge");
	};
	press(SDL_SCANCODE_APPLICATION, SDLK_MULTI_KEY_COMPOSE, "Application"_slice);
	press(SDL_SCANCODE_LGUI, SDLK_LMETA, "LGui"_slice);
	press(SDL_SCANCODE_F9, SDLK_F9, "F9"_slice);
	press(SDL_SCANCODE_A, SDLK_A, "A"_slice);
}

void testMappings() {
	LocalController controller;
	std::string error;
	const std::string guid = "03000000e80300007a00000000000000";
	const std::string mapping = guid + ",Test Pad,a:b1,platform:";
	const bool mac = std::string_view(SDL_GetPlatform()) == "macOS";
	check(controller.loadGamepadMappings(mapping + (mac ? "Mac OS X" : SDL_GetPlatform()) + ",\n", error), "mapping rejected");
	check(controller.getGamepadMappingString(guid).find("a:b1,") != std::string::npos, "local platform mapping skipped");
	check(controller.loadGamepadMappings(guid + ",Wrong Pad,a:b2,platform:OtherOS,\n", error), "foreign mapping parse failed");
	check(controller.getGamepadMappingString(guid).find("a:b1,") != std::string::npos, "foreign mapping replaced local mapping");
}
}

DORA_TEST_ENTRY(SDL3InputCpp) {
	SDL3InputTests::testGestures();
	SDL3InputTests::testKeys();
	SDL3InputTests::testMappings();
	return true;
}
#endif
