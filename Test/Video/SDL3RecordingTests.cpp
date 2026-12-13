// Copyright (c) 2026 Li Jin. SPDX-License-Identifier: MIT
// Compile the actual LoveNode recording methods with an isolated resource map.
// The SDL dummy driver handles device lifecycle. Known PCM verifies overflow.
#include "SDL.h"
#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <limits>
#include <map>
#include <memory>
#include <mutex>
#include <stdexcept>
#include <string>
#include <string_view>
#include <vector>

namespace Love { struct AudioBackend { using RecordingHandle = std::uint64_t; }; }
#include "LoveRecordingResource.inc"
struct LoveNode {
	using Handle = Love::AudioBackend::RecordingHandle;
	std::map<Handle, std::unique_ptr<LoveRecordingResource>> _audioRecordings;
	Handle _nextAudioRecordingHandle = 1;
	std::vector<std::string> getRecordingDeviceNames() const;
	Handle startRecording(std::string_view, int, int, int, int, std::string&);
	void stopRecording(Handle);
	int getRecordingSampleCount(Handle) const;
	bool getRecordingData(Handle, std::vector<std::uint8_t>&, std::string&);
};
#include "LoveRecordingCallback.inc"
#include "LoveRecordingMethods.inc"

static void check(bool ok, const char* message) {
	if (!ok) throw std::runtime_error(message);
}

static void overflowTest() {
	SDL_AudioSpec spec{SDL_AUDIO_S16, 1, 16000};
	LoveRecordingResource capture;
	capture.maxBytes = 4;
	capture.bytesPerFrame = 2;
	std::unique_ptr<SDL_AudioStream, decltype(&SDL_DestroyAudioStream)> stream(
		SDL_CreateAudioStream(&spec, &spec), SDL_DestroyAudioStream);
	check(stream && SDL_SetAudioStreamPutCallback(stream.get(), loveRecordingCallback, &capture), "callback setup");
	for (std::int16_t i = 1; i <= 1000; ++i) {
		const std::int16_t samples[] = {i, i, i, i};
		check(SDL_PutAudioStreamData(stream.get(), samples, sizeof(samples)), "feed input");
	}
	check(capture.pcm.size() == capture.maxBytes, "recording exceeded the requested capacity");
	check(SDL_GetAudioStreamQueued(stream.get()) == 0, "overflow accumulated in SDL");
	capture.pcm.clear();
	const std::int16_t fresh[] = {1001, 1002};
	check(SDL_PutAudioStreamData(stream.get(), fresh, sizeof(fresh)), "feed fresh input");
	check(capture.pcm.size() == sizeof(fresh) && !std::memcmp(capture.pcm.data(), fresh, sizeof(fresh)),
		"stale samples replayed after getData");
}

static void deviceTest() {
	LoveNode node;
	std::string error;
	const auto names = node.getRecordingDeviceNames();
	check(!names.empty(), "missing dummy recording device");
	const auto absent = node.startRecording("disconnected input", 128, 16000, 16, 1, error);
	node.stopRecording(absent);
	check(!absent && error.empty(), "missing device opened a different input");
	for (int depth : {8, 16}) for (int channels : {1, 2}) for (const auto& name : {names.front(), std::string{}}) {
		const auto h = node.startRecording(name, 128, 16000, depth, channels, error);
		check(h && error.empty(), "device start");
		for (int i = 0; i < 400 && node.getRecordingSampleCount(h) < 128; ++i) SDL_Delay(5);
		const int count = node.getRecordingSampleCount(h);
		std::vector<std::uint8_t> pcm;
		const bool read = node.getRecordingData(h, pcm, error);
		node.stopRecording(h);
		node.stopRecording(h);
		check(count == 128 && read && pcm.size() == 128u * depth / 8 * channels, "wrong capture format or size");
		check(node.getRecordingSampleCount(h) == 0, "samples retained after stop");
	}
}

int main() {
	try {
		check(SDL_SetHintWithPriority(SDL_HINT_AUDIO_DRIVER, "dummy", SDL_HINT_OVERRIDE), "set dummy driver");
		check(SDL_Init(SDL_INIT_AUDIO) && std::string_view(SDL_GetCurrentAudioDriver()) == "dummy", "dummy init");
		overflowTest();
		deviceTest();
		SDL_Quit();
		std::puts("SDL3_RECORDING_PASS bounded overflow, fresh samples, missing/named/default devices, 8/16-bit mono/stereo");
	} catch (const std::exception& e) {
		std::fprintf(stderr, "%s: %s\n", e.what(), SDL_GetError());
		SDL_Quit();
		return 1;
	}
}
