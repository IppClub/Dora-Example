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

// The focused test compiles the production reader and substitutes only the
// platform file handle and Content resolver.
using SDL_IOStream = std::ifstream;
inline constexpr auto SDL_IO_SEEK_SET = std::ios::beg;

inline bool SDL_CloseIO(SDL_IOStream* file) {
 delete file;
 return true;
}

inline int64_t SDL_GetIOSize(SDL_IOStream* file) {
 file->seekg(0, std::ios::end);
 const auto size = file->tellg();
 file->seekg(0, std::ios::beg);
 return size;
}

inline int64_t SDL_SeekIO(SDL_IOStream* file, int64_t offset, std::ios::seekdir origin) {
 file->clear();
 file->seekg(offset, origin);
 return file->tellg();
}

inline size_t SDL_ReadIO(SDL_IOStream* file, void* buffer, size_t count) {
 file->read(static_cast<char*>(buffer), static_cast<std::streamsize>(count));
 return static_cast<size_t>(file->gcount());
}

inline struct VideoContent {
 SDL_IOStream* openReadFile(const String& name) {
  if (usePackage) return nullptr;
  auto file = std::make_unique<SDL_IOStream>(name, std::ios::binary);
  return *file ? file.release() : nullptr;
 }
 std::pair<OwnArray<uint8_t>, size_t> load(const String& name) {
  if (!usePackage) return {};
  SDL_IOStream file(name, std::ios::binary);
  if (!file) return {};
  const auto size = SDL_GetIOSize(&file);
  if (size <= 0) return {};
  auto bytes = std::make_unique<uint8_t[]>(size);
  const auto count = SDL_ReadIO(&file, bytes.get(), static_cast<size_t>(size));
  return {std::move(bytes), count};
 }
 bool usePackage = false;
} SharedContent;
