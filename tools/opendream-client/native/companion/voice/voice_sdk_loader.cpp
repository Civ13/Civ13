// Run-time binding of the Discord Social SDK for civ13-voice.exe.
#include "voice_sdk.hpp"
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>

namespace civ13::voice::sdk {
const Api *load() noexcept {
  static Api table;
  static bool tried = false, loaded = false;
  if (tried) return loaded ? &table : nullptr;
  tried = true;
  // Only the folder holding civ13-voice.exe (and System32 for the DLL's own
  // dependencies): never the current directory or PATH.
  HMODULE dll = LoadLibraryExW(L"discord_partner_sdk.dll", nullptr,
                               LOAD_LIBRARY_SEARCH_APPLICATION_DIR | LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
  if (!dll) return nullptr;
  Api found;
#define CIV13_VOICE_RESOLVE(name, ret, params)                                                    \
  found.name = reinterpret_cast<ret(*) params>(reinterpret_cast<void *>(GetProcAddress(dll, "Discord_" #name)));
  CIV13_VOICE_FUNCTIONS(CIV13_VOICE_RESOLVE)
#undef CIV13_VOICE_RESOLVE
  if (!found.complete()) {
    FreeLibrary(dll);
    return nullptr;
  }
  table = found; // the module stays loaded for the life of the process
  loaded = true;
  return &table;
}
} // namespace civ13::voice::sdk
