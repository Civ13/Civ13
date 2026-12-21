#pragma once
// The few Discord Social SDK C entry points the companion uses, declared by
// us so the companion builds without the vendor headers or import library.
// The SDK DLL (discord_partner_sdk.dll) is loaded at run time from the
// companion's own folder; tests hand in a table of in-memory stand-ins.
#include <cstddef>
#include <cstdint>

extern "C" {
struct Discord_Client { void *opaque; };
struct Discord_Activity { void *opaque; };
struct Discord_ActivityParty { void *opaque; };
struct Discord_ActivitySecrets { void *opaque; };
struct Discord_ClientResult { void *opaque; };
struct Discord_String {
  uint8_t *ptr;
  size_t size;
};
enum Discord_ActivityTypes { Discord_ActivityTypes_Playing = 0 };
enum Discord_ActivityGamePlatforms { Discord_ActivityGamePlatforms_Desktop = 1 };
typedef void (*Discord_FreeFn)(void *ptr);
typedef void (*Discord_Client_ActivityJoinCallback)(Discord_String joinSecret, void *userData);
typedef void (*Discord_Client_UpdateRichPresenceCallback)(Discord_ClientResult *result,
                                                          void *userData);
}

namespace civ13::social {
// X(name, return type, parameters): each entry is exported as Discord_<name>.
#define CIV13_DISCORD_FUNCTIONS(X)                                                        \
  X(Free, void, (void *))                                                                 \
  X(RunCallbacks, void, ())                                                               \
  X(Client_Init, void, (Discord_Client *))                                                \
  X(Client_Drop, void, (Discord_Client *))                                                \
  X(Client_SetApplicationId, void, (Discord_Client *, uint64_t))                          \
  X(Client_SetActivityJoinCallback, void,                                                 \
    (Discord_Client *, Discord_Client_ActivityJoinCallback, Discord_FreeFn, void *))      \
  X(Client_UpdateRichPresence, void,                                                      \
    (Discord_Client *, Discord_Activity *, Discord_Client_UpdateRichPresenceCallback,     \
     Discord_FreeFn, void *))                                                             \
  X(Client_ClearRichPresence, void, (Discord_Client *))                                   \
  X(ClientResult_Successful, bool, (Discord_ClientResult *))                              \
  X(ClientResult_Drop, void, (Discord_ClientResult *))                                    \
  X(Activity_Init, void, (Discord_Activity *))                                            \
  X(Activity_Drop, void, (Discord_Activity *))                                            \
  X(Activity_SetType, void, (Discord_Activity *, Discord_ActivityTypes))                  \
  X(Activity_SetDetails, void, (Discord_Activity *, Discord_String *))                    \
  X(Activity_SetState, void, (Discord_Activity *, Discord_String *))                      \
  X(Activity_SetParty, void, (Discord_Activity *, Discord_ActivityParty *))               \
  X(Activity_SetSecrets, void, (Discord_Activity *, Discord_ActivitySecrets *))           \
  X(Activity_SetSupportedPlatforms, void, (Discord_Activity *, Discord_ActivityGamePlatforms)) \
  X(ActivityParty_Init, void, (Discord_ActivityParty *))                                  \
  X(ActivityParty_Drop, void, (Discord_ActivityParty *))                                  \
  X(ActivityParty_SetId, void, (Discord_ActivityParty *, Discord_String))                 \
  X(ActivityParty_SetCurrentSize, void, (Discord_ActivityParty *, int32_t))               \
  X(ActivityParty_SetMaxSize, void, (Discord_ActivityParty *, int32_t))                   \
  X(ActivitySecrets_Init, void, (Discord_ActivitySecrets *))                              \
  X(ActivitySecrets_Drop, void, (Discord_ActivitySecrets *))                              \
  X(ActivitySecrets_SetJoin, void, (Discord_ActivitySecrets *, Discord_String))

struct DiscordApi {
#define CIV13_DISCORD_MEMBER(name, ret, params) ret(*name) params = nullptr;
  CIV13_DISCORD_FUNCTIONS(CIV13_DISCORD_MEMBER)
#undef CIV13_DISCORD_MEMBER
  bool complete() const noexcept {
    bool ok = true;
#define CIV13_DISCORD_PRESENT(name, ret, params) ok = ok && name != nullptr;
    CIV13_DISCORD_FUNCTIONS(CIV13_DISCORD_PRESENT)
#undef CIV13_DISCORD_PRESENT
    return ok;
  }
};

// The table DiscordBackend calls. Set once, before any backend starts; the
// table must outlive every backend. Without a complete table start() fails.
void set_discord_api(const DiscordApi *api) noexcept;
const DiscordApi *discord_api() noexcept;

#ifdef _WIN32
// Loads discord_partner_sdk.dll from the companion executable's folder only
// (never the current directory or PATH) and resolves every entry above.
// Returns nullptr when the DLL or an entry point is missing.
const DiscordApi *load_discord_api() noexcept;
#endif
} // namespace civ13::social
