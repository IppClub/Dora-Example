// Exercise the real input handlers with local state and SDL events, without
// moving the desktop cursor or injecting keys into the running application.
#include "SDL.h"
#if SDL_MAJOR_VERSION >= 3
#include "Event/Event.h"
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

#if BX_PLATFORM_LINUX
void testLinuxPointerSources() {
	auto node = Node::create();
	node->setTouchEnabled(true);
	int began = 0, tapped = 0;
	node->slot("TapBegan"sv, [&](Event*) { ++began; });
	node->slot("Tapped"sv, [&](Event*) { ++tapped; });
	node->onEnter();
	auto mouse = [&](SDL_MouseID id, bool down) {
		SDL_Event e{};
		e.button.type = down ? SDL_EVENT_MOUSE_BUTTON_DOWN : SDL_EVENT_MOUSE_BUTTON_UP;
		e.button.which = id;
		e.button.button = SDL_BUTTON_LEFT;
		e.button.down = down;
		node->getTouchHandler()->handle(e);
	};
	auto finger = [&](SDL_TouchID id, bool down) {
		SDL_Event e{};
		e.tfinger.type = down ? SDL_EVENT_FINGER_DOWN : SDL_EVENT_FINGER_UP;
		e.tfinger.windowID = 1;
		e.tfinger.touchID = id;
		e.tfinger.fingerID = 1;
		node->getTouchHandler()->handle(e);
	};
	// X11 can omit emulated fingers. Wayland can send them before the mouse.
	mouse(0, true);
	mouse(0, false);
	check(began == 1 && tapped == 1, "native mouse click lost");
	for (bool down : {true, false}) {
		finger(SDL_MOUSE_TOUCHID, down);
		mouse(0, down);
	}
	check(began == 2 && tapped == 2, "mouse click duplicated by synthetic touch");
	for (bool down : {true, false}) {
		mouse(SDL_TOUCH_MOUSEID, down);
		finger(7, down);
	}
	check(began == 3 && tapped == 3, "touch duplicated by synthetic mouse");
	node->onExit();
	node->cleanup();
}
#endif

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
	// Removing a third finger must immediately restore the two-finger
	// baseline. Late motion after cancellation must not revive it.
	top->events.clear();
	send(SDL_EVENT_FINGER_DOWN, 1, .25f, .5f, 9);
	send(SDL_EVENT_FINGER_DOWN, 2, .75f, .5f, 9);
	send(SDL_EVENT_FINGER_DOWN, 3, .5f, .5f, 9);
	send(SDL_EVENT_FINGER_MOTION, 3, .5f, .875f, 9);
	send(SDL_EVENT_FINGER_CANCELED, 3, .5f, .875f, 9);
	send(SDL_EVENT_FINGER_MOTION, 3, .5f, .75f, 9);
	send(SDL_EVENT_FINGER_MOTION, 2, 1, .5f, 9);
	send(SDL_EVENT_FINGER_UP, 1, .25f, .5f, 9);
	send(SDL_EVENT_FINGER_MOTION, 2, .75f, .5f, 9);
	frame();
	check(top->events.size() == 2, "stale gesture after finger count changed");
	const auto& three = top->events[0];
	check(three.numFingers == 3 && three.center.x == .5f && three.center.y == .375f
		&& three.deltaAngle == 0 && std::isfinite(three.deltaDist), "invalid rotation from a zero radius");
	const auto& two = top->events[1];
	check(two.numFingers == 2 && two.center.x == .625f && two.center.y == .5f
		&& two.deltaDist == .125f && two.deltaAngle == 0, "canceled finger shifted the gesture baseline");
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
	// Focus changes can leave a repeat as the first observed key event.
	SDL_Event e{};
	e.key.type = SDL_EVENT_KEY_DOWN;
	e.key.scancode = SDL_SCANCODE_F9;
	e.key.key = SDLK_F9;
	e.key.down = e.key.repeat = true;
	keyboard.handleEvent(e);
	keyboard.clearChanges();
	check(!keyboard.isKeyDown("F9"_slice) && keyboard.isKeyPressed("F9"_slice), "repeat left a stuck down edge");
}

void testDelete() {
	LocalKeyboard keyboard;
	check(keyboard.init(), "keyboard initialization failed");
	std::vector<std::string> events;
	keyboard.handler = [&](Event* e) { events.push_back(e->getName().toString()); };
	SDL_Event event{};
	event.key.scancode = SDL_SCANCODE_DELETE;
	event.key.key = SDLK_DELETE;
	event.key.type = SDL_EVENT_KEY_DOWN;
	event.key.down = true;
	keyboard.handleEvent(event);
	event.key.repeat = true;
	keyboard.handleEvent(event);
	event.key.type = SDL_EVENT_KEY_UP;
	event.key.repeat = false;
	event.key.down = false;
	keyboard.handleEvent(event);
	check(events == std::vector<std::string>{"KeyDown", "KeyPressed", "KeyRepeat", "KeyPressed", "KeyUp"},
		"Delete dispatched twice through its scancode and keycode");
}

void testKeypad() {
	LocalKeyboard keyboard;
	check(keyboard.init(), "keyboard initialization failed");
	auto send = [&](SDL_Scancode scan, SDL_Keycode key, bool down) {
		SDL_Event event{};
		event.key.scancode = scan;
		event.key.key = key;
		event.key.type = down ? SDL_EVENT_KEY_DOWN : SDL_EVENT_KEY_UP;
		event.key.down = down;
		keyboard.handleEvent(event);
	};
	send(SDL_SCANCODE_KP_1, SDLK_KP_1, true);
	check(keyboard.isKeyDown("1"_slice), "keypad digit missing from keyboard polling");
	keyboard.clearChanges();
	send(SDL_SCANCODE_1, SDLK_1, true);
	check(keyboard.isKeyPressed("1"_slice) && !keyboard.isKeyDown("1"_slice), "overlapping digit press created a second edge");
	keyboard.clearChanges();
	send(SDL_SCANCODE_KP_1, SDLK_KP_1, false);
	check(keyboard.isKeyPressed("1"_slice) && !keyboard.isKeyUp("1"_slice), "keypad release cleared a held digit");
	keyboard.clearChanges();
	send(SDL_SCANCODE_1, SDLK_1, false);
	check(keyboard.isKeyUp("1"_slice), "missing final digit release");
	send(SDL_SCANCODE_KP_ENTER, SDLK_KP_ENTER, true);
	check(keyboard.isKeyDown("Return"_slice), "keypad Enter missing from keyboard polling");
	keyboard.clearStates();
	check(!keyboard.isKeyPressed("Return"_slice), "keypad Enter stayed pressed on focus loss");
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
#if BX_PLATFORM_LINUX
	SDL3InputTests::testLinuxPointerSources();
#endif
	SDL3InputTests::testGestures();
	SDL3InputTests::testKeys();
	SDL3InputTests::testDelete();
	SDL3InputTests::testKeypad();
	SDL3InputTests::testMappings();
	return true;
}
#endif
