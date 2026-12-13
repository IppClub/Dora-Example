// Copyright (c) 2026 Li Jin. SPDX-License-Identifier: MIT
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <string_view>
#include <vector>

// Invoke the private production mixer directly to reproduce large resampler requests.
#include "backend/sdl2_static/soloud_sdl2_static.cpp"
#include "soloud_wavstream.h"

// The standalone test has no Dora event queue for voice completion.
void soloud_stop_voice(unsigned int) {}

static void check(bool ok, const char* what) {
	if (!ok) {
		std::fprintf(stderr, "%s: %s\n", what, SDL_GetError());
		std::exit(1);
	}
}

static void playback(int rate, int channels) {
	SoLoud::Soloud engine;
	check(engine.init(SoLoud::Soloud::CLIP_ROUNDOFF, SoLoud::Soloud::SDL2, rate, 512, channels) == 0, "SoLoud init");
	auto* backend = static_cast<SoLoud::SDL2StaticBackendData*>(engine.mBackendData);
	check(backend && SDL_GetAudioStreamDevice(backend->audioStream), "playback device");
	auto* stream = SDL_CreateAudioStream(&backend->activeAudioSpec, &backend->activeAudioSpec);
	check(stream && SDL_PauseAudioStreamDevice(backend->audioStream), "pause SDL device");
	SoLoud::WavStream source;
	check(source.load(DORA_VIDEO_FIXTURES "/missing.ogg") != 0, "accepted missing audio");
	check(source.load(DORA_VIDEO_FIXTURES "/tone.ogg") == 0, "open Vorbis fixture");
	const auto h = engine.play(source);
	check(engine.isValidVoiceHandle(h), "play");
	check(SDL_LockAudioStream(backend->audioStream), "lock callback");
	// More than the engine scratch capacity, with a non-aligned final chunk.
	constexpr int frames = 17777;
	std::vector<float> raw(frames * channels);
	const int bytes = static_cast<int>(raw.size() * sizeof(float));
	SoLoud::soloud_sdl2static_audiomixer(backend, stream, bytes, bytes);
	check(SDL_GetAudioStreamQueued(stream) == bytes, "short mix");
	check(SDL_GetAudioStreamData(stream, raw.data(), bytes) == bytes, "short read");
	double sum = 0;
	for (float sample : raw) {
		check(std::isfinite(sample), "non-finite sample");
		sum += std::abs(sample);
	}
	check(sum > 1, "unexpected silence");
	check(engine.seek(h, 0.25) == 0, "seek");
	engine.setPause(h, true);
	const auto at = engine.getStreamPosition(h);
	SoLoud::soloud_sdl2static_audiomixer(backend, stream, bytes, bytes);
	check(engine.getStreamPosition(h) == at, "paused position advanced");
	engine.setPause(h, false);
	engine.setLooping(h, true);
	check(SDL_UnlockAudioStream(backend->audioStream), "unlock callback");
	SDL_DestroyAudioStream(stream);
	check(SDL_ResumeAudioStreamDevice(backend->audioStream), "resume SDL device");
	for (int i = 0; i < 300 && engine.getStreamPosition(h) == at; ++i) SDL_Delay(2);
	check(engine.getStreamPosition(h) != at, "resumed position did not advance");
	engine.stop(h);
	check(!engine.isValidVoiceHandle(h), "stop");
	for (int i = 0; i < 48; ++i) {
		const auto next = engine.play(source);
		check(engine.isValidVoiceHandle(next), "restart");
		if (i % 3 == 0) SDL_Delay(1);
		engine.stop(next);
	}
	const auto last = engine.play(source);
	check(engine.isValidVoiceHandle(last), "last playback");
	SDL_Delay(3);
	engine.deinit();
	check(!engine.mBackendData && !engine.isValidVoiceHandle(last), "deinit during playback");
	engine.deinit();
}

int main() {
	check(SDL_SetHintWithPriority(SDL_HINT_AUDIO_DRIVER, "dummy", SDL_HINT_OVERRIDE), "set dummy driver");
	check(SDL_Init(SDL_INIT_AUDIO) && std::string_view(SDL_GetCurrentAudioDriver()) == "dummy", "dummy init");
	for (int rate : {16000, 44100, 48000, 96000})
		for (int channels : {1, 2, 4, 6, 8})
			playback(rate, channels);
	SDL_Quit();
	std::puts("SDL3_AUDIO_PASS 20 formats, 17777 frames, pause/seek/resume, 1000 starts, active shutdown");
}
