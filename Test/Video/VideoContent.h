// Copyright (c) 2026 Li Jin. SPDX-License-Identifier: MIT
#pragma once

#include <cstdint>
#include <fstream>
#include <memory>
#include <string>
#include <utility>

template <class T>
using OwnArray = std::unique_ptr<T[]>;

struct String : std::string {
 using std::string::string;
 std::string toString() const { return *this; }
};

#ifdef DORA_TEST_SDL3_IO
#include <SDL3/SDL_iostream.h>
#else
// The focused test compiles the production reader and substitutes only the
// platform file handle and Content resolver.
using SDL_RWops = std::ifstream;
inline constexpr auto RW_SEEK_SET = std::ios::beg;

inline int SDL_RWclose(SDL_RWops* file) {
 delete file;
 return 0;
}

inline int64_t SDL_RWsize(SDL_RWops* file) {
 file->seekg(0, std::ios::end);
 const auto size = file->tellg();
 file->seekg(0, std::ios::beg);
 return size;
}

inline int64_t SDL_RWseek(SDL_RWops* file, int64_t offset, std::ios::seekdir origin) {
 file->clear();
 file->seekg(offset, origin);
 return file->tellg();
}

inline size_t SDL_RWread(SDL_RWops* file, void* buffer, size_t size, size_t count) {
 file->read(static_cast<char*>(buffer), size * count);
 return static_cast<size_t>(file->gcount()) / size;
}

// SDL3 uses byte counts throughout its IOStream API.
using SDL_IOStream = SDL_RWops;
inline constexpr auto SDL_IO_SEEK_SET = RW_SEEK_SET;

inline bool SDL_CloseIO(SDL_IOStream* file) {
 return SDL_RWclose(file) == 0;
}

inline int64_t SDL_GetIOSize(SDL_IOStream* file) {
 return SDL_RWsize(file);
}

inline int64_t SDL_SeekIO(SDL_IOStream* file, int64_t offset, std::ios::seekdir origin) {
 return SDL_RWseek(file, offset, origin);
}

inline size_t SDL_ReadIO(SDL_IOStream* file, void* buffer, size_t count) {
 return SDL_RWread(file, buffer, 1, count);
}

#endif

inline struct VideoContent {
 SDL_IOStream* openReadFile(const String& name) {
#ifdef DORA_TEST_SDL3_IO
  return usePackage ? nullptr : SDL_IOFromFile(name.c_str(), "rb");
#else
  if (usePackage) return nullptr;
  auto file = std::make_unique<SDL_RWops>(name, std::ios::binary);
  return *file ? file.release() : nullptr;
#endif
 }
 std::pair<OwnArray<uint8_t>, size_t> load(const String& name) {
  if (!usePackage) return {};
  std::ifstream file(name, std::ios::binary | std::ios::ate);
  if (!file) return {};
  const auto size = file.tellg();
  if (size <= 0) return {};
  auto bytes = std::make_unique<uint8_t[]>(size);
  file.seekg(0, std::ios::beg);
  file.read(reinterpret_cast<char*>(bytes.get()), size);
  return {std::move(bytes), static_cast<size_t>(file.gcount())};
 }
 bool usePackage = false;
} SharedContent;
