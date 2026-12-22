// Run-time binding of the Discord Social SDK for the real companion build.
#include "discord_abi.hpp"
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>

namespace civ13::social {
const DiscordApi *load_discord_api() noexcept {
  static DiscordApi table;
  static bool tried = false, loaded = false;
  if (tried)
    return loaded ? &table : nullptr;
  tried = true;
  // Only the folder holding civ13-social-companion.exe (and System32 for the
  // DLL's own dependencies): never the current directory or PATH.
  HMODULE sdk = LoadLibraryExW(L"discord_partner_sdk.dll", nullptr,
                               LOAD_LIBRARY_SEARCH_APPLICATION_DIR |
                                   LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
  if (!sdk)
    return nullptr;
  DiscordApi found;
#define CIV13_DISCORD_RESOLVE(name, ret, params)                                          \
  found.name = reinterpret_cast<ret(*) params>(                                           \
      reinterpret_cast<void *>(GetProcAddress(sdk, "Discord_" #name)));
  CIV13_DISCORD_FUNCTIONS(CIV13_DISCORD_RESOLVE)
#undef CIV13_DISCORD_RESOLVE
  if (!found.complete()) {
    FreeLibrary(sdk);
    return nullptr;
  }
  // Social entry points are optional (social_complete); the module stays loaded for the life of the process.
  table = found;
  loaded = true;
  return &table;
}
} // namespace civ13::social
