// Native regression: run inside a matching Dora engine, not via Node::emit.
// On macOS compile as a bundle with Dora's include paths and
// -std=c++20 -bundle -undefined dynamic_lookup; load using package.loadlib.
#include "Const/Header.h"
#include "Node/Node.h"
#include "Input/TouchDispather.h"
#include "SDL.h"
#include "lua.h"
#include <stdexcept>

using namespace Dora;

namespace {
#if SDL_MAJOR_VERSION < 3
constexpr auto SDL_EVENT_FINGER_DOWN = SDL_FINGERDOWN;
constexpr auto SDL_EVENT_FINGER_UP = SDL_FINGERUP;
constexpr auto SDL_EVENT_FINGER_MOTION = SDL_FINGERMOTION;
constexpr auto SDL_EVENT_MOUSE_BUTTON_DOWN = SDL_MOUSEBUTTONDOWN;
constexpr auto SDL_EVENT_MOUSE_BUTTON_UP = SDL_MOUSEBUTTONUP;
constexpr auto SDL_EVENT_MOUSE_MOTION = SDL_MOUSEMOTION;
#endif

struct TestNode : Node {
	bool& destroyed;
	explicit TestNode(bool& flag) : Node(false), destroyed(flag) { }
	~TestNode() override { destroyed = true; }
};

void check(bool value, const char* message) {
	if (!value) throw std::runtime_error(message);
}

#if SDL_MAJOR_VERSION >= 3
void runDeviceCase() {
	bool destroyed = false;
	Ref<TestNode> owner(new TestNode(destroyed));
	check(owner->init(), "node init");
	owner->setTouchEnabled(true);
	owner->onEnter();
	NodeTouchHandler handler(owner.get());
	std::vector<int> began, ended, moved, tapped;
	auto record = [](std::vector<int>& ids, Event* event) {
		Touch* touch = nullptr;
		check(event->get(touch) && touch, "missing touch");
		ids.push_back(touch->getId());
	};
	owner->slot("TapBegan"_slice, [&](Event* e) { record(began, e); });
	owner->slot("TapMoved"_slice, [&](Event* e) { record(moved, e); });
	owner->slot("TapEnded"_slice, [&](Event* e) { record(ended, e); });
	owner->slot("Tapped"_slice, [&](Event* e) { record(tapped, e); });
	auto send = [&](SDL_EventType type, SDL_TouchID device) {
		SDL_Event e{};
		e.tfinger.type = type;
		e.tfinger.touchID = device;
		e.tfinger.fingerID = 7;
		e.tfinger.x = e.tfinger.y = .5f;
		handler.handle(e);
	};
	send(SDL_EVENT_FINGER_DOWN, 1);
	send(SDL_EVENT_FINGER_DOWN, 2);
	send(SDL_EVENT_FINGER_CANCELED, 1);
	send(SDL_EVENT_FINGER_MOTION, 1);
	send(SDL_EVENT_FINGER_MOTION, 2);
	send(SDL_EVENT_FINGER_UP, 2);
	send(SDL_EVENT_FINGER_UP, 1);
	owner->onExit();
	owner->cleanup();
	check(began.size() == 2 && began[0] != began[1], "same finger ID on two devices shared a touch");
	check(ended == began && moved == std::vector<int>{began[1]} && tapped == moved,
		"cancellation affected another device or generated a tap");
}
#endif

void runCase(const char* action, uint32_t eventType) {
	bool destroyed = false;
	Ref<TestNode> owner(new TestNode(destroyed));
	check(owner->init(), "node init");
	owner->setTouchEnabled(true);
	owner->onEnter();
	auto handler = std::make_shared<NodeTouchHandler>(owner.get());
	int began = 0, ended = 0, tapped = 0, moved = 0;
	auto invalidate = [&] {
		if (std::string_view(action) == "destroy") {
			owner->onExit();
			owner->cleanup();
			owner = nullptr;
			check(!destroyed, "target destroyed inside active touch callback");
		} else if (std::string_view(action) == "disable") {
			owner->setTouchEnabled(false);
		} else if (std::string_view(action) == "detach") {
			owner->onExit();
		}
	};
	owner->slot("TapFilter"_slice, [&](Event*) { if (eventType == SDL_EVENT_FINGER_DOWN) invalidate(); });
	owner->slot("TapBegan"_slice, [&](Event*) { ++began; });
	owner->slot("TapMoved"_slice, [&](Event*) { ++moved; if (eventType == SDL_EVENT_FINGER_MOTION) invalidate(); });
	owner->slot("TapEnded"_slice, [&](Event*) { ++ended; if (eventType == SDL_EVENT_FINGER_UP) invalidate(); });
	owner->slot("Tapped"_slice, [&](Event*) { ++tapped; });
	SDL_Event event{};
	event.type = SDL_EVENT_FINGER_DOWN;
#if SDL_MAJOR_VERSION >= 3
	event.tfinger.fingerID = 123;
#else
	event.tfinger.fingerId = 123;
#endif
	event.tfinger.x = event.tfinger.y = 0.5f;
	auto dispatch = [&] {
		if (Touch::getSource() & Touch::FromTouch) return handler->handle(event);
		SDL_Event mouse{};
		mouse.type = event.type == SDL_EVENT_FINGER_DOWN ? SDL_EVENT_MOUSE_BUTTON_DOWN
			: event.type == SDL_EVENT_FINGER_UP ? SDL_EVENT_MOUSE_BUTTON_UP : SDL_EVENT_MOUSE_MOTION;
		mouse.button.button = SDL_BUTTON_LEFT;
		mouse.button.x = mouse.button.y = 100;
		return handler->handle(mouse);
	};
	dispatch();
	if (eventType == SDL_EVENT_FINGER_MOTION) {
		event.type = SDL_EVENT_FINGER_MOTION;
		event.tfinger.x = 0.8f;
		dispatch();
	}
#if SDL_MAJOR_VERSION >= 3
	if (eventType == SDL_EVENT_FINGER_CANCELED) {
		event.type = SDL_EVENT_FINGER_CANCELED;
		dispatch();
		check(began == 1 && ended == 1 && tapped == 0, "cancel must end without a click");
		event.type = SDL_EVENT_FINGER_UP;
		dispatch();
		check(ended == 1 && tapped == 0, "canceled finger still active");
		owner->onExit();
		owner->cleanup();
		return;
	}
#endif
	event.type = SDL_EVENT_FINGER_UP;
	dispatch();
	if (std::string_view(action) == "normal") {
		check(began == 1 && ended == 1 && tapped == 1, "normal tap order/count");
	} else {
		check(tapped == 0, "invalidated node received Tapped");
		check(began == (eventType == SDL_EVENT_FINGER_DOWN ? 0 : 1), "TapBegan after invalidation");
		check(ended == (eventType == SDL_EVENT_FINGER_UP ? 1 : 0), "TapEnded after invalidation");
		check(moved == (eventType == SDL_EVENT_FINGER_MOTION ? 1 : 0), "TapMoved count");
		// Dispatcher may retain the handler while processing more queued SDL events.
		event.type = SDL_EVENT_FINGER_DOWN;
		check(!dispatch(), "stale handler consumed new touch");
		if (std::string_view(action) == "destroy") check(destroyed, "target retained between events");
	}
	if (owner) { owner->onExit(); owner->cleanup(); }
}
}

extern "C" int luaopen_TouchLifetimeTest(lua_State* L) {
	try {
#if SDL_MAJOR_VERSION >= 3
		if (Touch::getSource() & Touch::FromTouch) {
			runCase("cancel", SDL_EVENT_FINGER_CANCELED);
			runDeviceCase();
		}
#endif
		for (int repeat = 0; repeat < 100; ++repeat) {
			runCase("normal", SDL_EVENT_FINGER_UP);
			for (auto action : {"destroy", "disable", "detach"}) {
				for (auto type : {SDL_EVENT_FINGER_DOWN, SDL_EVENT_FINGER_MOTION, SDL_EVENT_FINGER_UP}) runCase(action, type);
			}
		}
		lua_pushstring(L, "PASS: 1000 native SDL touch lifetime cases");
	} catch (const std::exception& e) {
		lua_pushstring(L, e.what());
	}
	return 1;
}
