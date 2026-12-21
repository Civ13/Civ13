// Original in-memory C ABI stand-in, handed to the backend as its function
// table. No vendor header, implementation or DLL is used.
#include "../discord_backend.hpp"
#include <iostream>
#include <source_location>
#include <stdexcept>
using namespace civ13::social;
namespace {
int assertions = 0, clients = 0, activities = 0, results = 0, clears = 0,
    pumps = 0, frees = 0;
uint64_t app = 0;
std::string details, state;
bool successful = true, deliver = false, release = false;
bool fail_client = false, fail_activity = false;
Discord_Client_UpdateRichPresenceCallback callback = nullptr;
Discord_FreeFn free_data = nullptr;
void *data = nullptr;
// Join callback registration, owned by the client until it is dropped.
Discord_Client_ActivityJoinCallback join_cb = nullptr;
Discord_FreeFn join_free = nullptr;
void *join_data = nullptr;
int parties = 0, secrets_live = 0, join_frees = 0, discord_frees = 0;
std::string party_id, join_secret;
int32_t party_size = 0, party_max = 0;
bool party_set = false, secrets_set = false, desktop = false;
void deliver_join(const std::string &value) {
  auto *bytes = new uint8_t[value.size() + 1];
  std::copy(value.begin(), value.end(), bytes);
  join_cb({bytes, value.size()}, join_data);
}
void check(bool value,
           std::source_location at = std::source_location::current()) {
  ++assertions;
  if (!value)
    throw std::runtime_error("SDK ABI assertion " + std::to_string(assertions) +
                             " at line " + std::to_string(at.line()));
}
void complete() {
  Discord_ClientResult result{new bool(successful)};
  ++results;
  callback(&result, data);
}
void free_context() {
  auto f = free_data;
  auto d = data;
  data = nullptr;
  callback = nullptr;
  free_data = nullptr;
  f(d);
  ++frees;
}
} // namespace
extern "C" {
void Discord_Client_Init(Discord_Client *self) {
  if (fail_client) {
    self->opaque = nullptr;
    return;
  }
  self->opaque = new int(1);
  ++clients;
}
void Discord_Client_Drop(Discord_Client *self) {
  if (join_free) {
    auto f = join_free;
    join_free = nullptr;
    join_cb = nullptr;
    f(join_data);
    join_data = nullptr;
    ++join_frees;
  }
  delete static_cast<int *>(self->opaque);
  self->opaque = nullptr;
  --clients;
}
void Discord_Client_SetApplicationId(Discord_Client *, uint64_t id) {
  app = id;
}
void Discord_Client_ClearRichPresence(Discord_Client *) { ++clears; }
void Discord_Client_SetActivityJoinCallback(Discord_Client *,
                                            Discord_Client_ActivityJoinCallback cb,
                                            Discord_FreeFn f, void *d) {
  check(join_cb == nullptr);
  join_cb = cb;
  join_free = f;
  join_data = d;
}
void Discord_Free(void *ptr) {
  delete[] static_cast<uint8_t *>(ptr);
  ++discord_frees;
}
void Discord_ActivityParty_Init(Discord_ActivityParty *self) {
  self->opaque = new int(1);
  ++parties;
}
void Discord_ActivityParty_Drop(Discord_ActivityParty *self) {
  delete static_cast<int *>(self->opaque);
  self->opaque = nullptr;
  --parties;
}
void Discord_ActivityParty_SetId(Discord_ActivityParty *, Discord_String value) {
  party_id.assign(reinterpret_cast<char *>(value.ptr), value.size);
}
void Discord_ActivityParty_SetCurrentSize(Discord_ActivityParty *, int32_t v) {
  party_size = v;
}
void Discord_ActivityParty_SetMaxSize(Discord_ActivityParty *, int32_t v) {
  party_max = v;
}
void Discord_ActivitySecrets_Init(Discord_ActivitySecrets *self) {
  self->opaque = new int(1);
  ++secrets_live;
}
void Discord_ActivitySecrets_Drop(Discord_ActivitySecrets *self) {
  delete static_cast<int *>(self->opaque);
  self->opaque = nullptr;
  --secrets_live;
}
void Discord_ActivitySecrets_SetJoin(Discord_ActivitySecrets *, Discord_String value) {
  join_secret.assign(reinterpret_cast<char *>(value.ptr), value.size);
}
void Discord_Activity_SetParty(Discord_Activity *, Discord_ActivityParty *value) {
  check(value && value->opaque);
  party_set = true;
}
void Discord_Activity_SetSecrets(Discord_Activity *, Discord_ActivitySecrets *value) {
  check(value && value->opaque);
  secrets_set = true;
}
void Discord_Activity_SetSupportedPlatforms(Discord_Activity *,
                                            Discord_ActivityGamePlatforms value) {
  desktop = value == Discord_ActivityGamePlatforms_Desktop;
}
void Discord_Activity_Init(Discord_Activity *self) {
  if (fail_activity) {
    self->opaque = nullptr;
    return;
  }
  self->opaque = new int(1);
  ++activities;
}
void Discord_Activity_Drop(Discord_Activity *self) {
  delete static_cast<int *>(self->opaque);
  --activities;
}
void Discord_Activity_SetType(Discord_Activity *, Discord_ActivityTypes type) {
  check(type == Discord_ActivityTypes_Playing);
}
void Discord_Activity_SetDetails(Discord_Activity *, Discord_String *value) {
  details.assign(reinterpret_cast<char *>(value->ptr), value->size);
}
void Discord_Activity_SetState(Discord_Activity *, Discord_String *value) {
  state.assign(reinterpret_cast<char *>(value->ptr), value->size);
}
bool Discord_ClientResult_Successful(Discord_ClientResult *self) {
  return *static_cast<bool *>(self->opaque);
}
void Discord_ClientResult_Drop(Discord_ClientResult *self) {
  delete static_cast<bool *>(self->opaque);
  self->opaque = nullptr;
  --results;
}
void Discord_Client_UpdateRichPresence(
    Discord_Client *, Discord_Activity *,
    Discord_Client_UpdateRichPresenceCallback cb, Discord_FreeFn f, void *d) {
  check(data == nullptr);
  callback = cb;
  free_data = f;
  data = d;
}
void Discord_RunCallbacks() {
  ++pumps;
  if (deliver && data) {
    deliver = false;
    complete();
  }
  if (release && data) {
    release = false;
    free_context();
  }
}
}
const DiscordApi fakes = [] {
  DiscordApi table;
#define CIV13_FAKE(name, ret, params) table.name = &Discord_##name;
  CIV13_DISCORD_FUNCTIONS(CIV13_FAKE)
#undef CIV13_FAKE
  return table;
}();
int main() {
  try {
    {
      // No table (the SDK DLL was not found) or an incomplete one: start fails
      // and touches nothing, so the launcher falls back to its RPC presence.
      check(discord_api() == nullptr);
      DiscordBackend missing;
      check(!missing.start(42));
      DiscordApi partial = fakes;
      partial.ActivitySecrets_SetJoin = nullptr;
      check(!partial.complete() && fakes.complete());
      set_discord_api(&partial);
      check(!missing.start(42));
      check(clients == 0);
      set_discord_api(&fakes);
      check(discord_api() == &fakes);
    }
    {
      DiscordBackend sdk;
      check(clients == 0);
      check(!sdk.start(0));
      check(sdk.start(UINT64_MAX));
      check(app == UINT64_MAX);
      DiscordBackend other;
      check(!other.start(42));
      check(sdk.publish({"\xc3\xa9", "playing"}));
      check(activities == 0);
      check(details == "\xc3\xa9");
      check(state == "playing");
      check(!sdk.publish({"another", "pending"}));
      deliver = true;
      check(sdk.pump() == Result::accepted);
      check(results == 0);
      check(!sdk.publish({"held", "free callback"}));
      complete();
      check(!sdk.pump());
      check(results == 0);
      release = true;
      check(!sdk.pump());
      check(frees == 1);
      check(sdk.publish({"new", "S"}));
      successful = false;
      deliver = release = true;
      check(sdk.pump() == Result::failed);
      sdk.clear();
      check(clears == 1);
      sdk.stop();
      check(clients == 0);
      sdk.stop();
      check(clears == 2);
    }
    {
      DiscordBackend sdk;
      check(sdk.start(42));
      check(sdk.publish({"late", "result"}));
      sdk.stop();
      DiscordBackend next;
      check(!next.start(43));
      complete();
      check(!sdk.pump());
      free_context();
      check(results == 0);
      check(next.start(43));
    }
    {
      auto sdk = std::make_unique<DiscordBackend>();
      check(sdk->start(42));
      check(sdk->publish({"destroyed", "owner"}));
      sdk.reset();
      complete();
      free_context();
      check(clients == 0);
      check(results == 0);
      check(activities == 0);
      check(data == nullptr);
    }
    {
      DiscordBackend sdk;
      check(sdk.start(42));
      check(!sdk.publish({"bad\ntext", "S"}));
      bool rejected = false;
      std::thread t([&] {
        try {
          sdk.pump();
        } catch (const std::logic_error &) {
          rejected = true;
        }
      });
      t.join();
      check(rejected);
    }
    {
      DiscordBackend sdk;
      check(sdk.start(42));
      check(sdk.publish({"cancelled", "first"}));
      sdk.clear();
      complete();
      check(!sdk.pump());
      check(!sdk.publish({"held", "userdata"}));
      free_context();
      check(sdk.publish({"fresh", "second"}));
      deliver = release = true;
      check(sdk.pump() == Result::failed);
      sdk.stop();
      check(!sdk.start(42));
      check(data == nullptr);
    }
    {
      DiscordBackend sdk;
      fail_client = true;
      check(!sdk.start(42));
      check(clients == 0);
      fail_client = false;
      check(sdk.start(42));
      fail_activity = true;
      check(!sdk.publish({"missing", "activity"}));
      check(data == nullptr);
      fail_activity = false;
      check(sdk.publish({"cancelled", "without result"}));
      release = true;
      check(sdk.pump() == Result::unavailable);
      check(data == nullptr);
      check(sdk.publish({"background", "callback"}));
      std::thread callback_thread([] { complete(); });
      callback_thread.join();
      sdk.clear();
      check(!sdk.pump());
      std::thread free_thread([] { free_context(); });
      free_thread.join();
      check(sdk.publish({"fresh", "after cleanup"}));
      deliver = release = true;
      check(sdk.pump() == Result::failed);
    }
    check(clients == 0);
    check(activities == 0);
    check(results == 0);
    check(data == nullptr);
    {
      // Join: party and secret reach the activity; a delivered secret is held
      // once, freed with Discord_Free, and the callback userdata dies with the
      // client.
      DiscordBackend sdk;
      const int frees_before = join_frees;
      check(sdk.start(42));
      check(join_cb != nullptr);
      check(!sdk.take_join());
      Activity a{"Playing Civ13", "NOMADS_GAIA on civ13.com"};
      a.party = "civ13-official-1714";
      a.join = "{\"v\":1,\"target\":\"official-1714\"}";
      a.party_size = 3;
      a.party_max = 4;
      party_set = secrets_set = desktop = false;
      successful = true;
      check(sdk.publish(a));
      check(party_set && secrets_set && desktop);
      check(party_id == a.party && join_secret == a.join);
      check(party_size == 3 && party_max == 4);
      check(parties == 0 && secrets_live == 0);
      deliver = release = true;
      check(sdk.pump() == Result::accepted);
      party_set = false;
      check(sdk.publish({"plain", "activity"}));
      check(!party_set);
      deliver = release = true;
      check(sdk.pump() == Result::accepted);
      const int freed = discord_frees;
      deliver_join("first");
      deliver_join("latest");
      check(discord_frees == freed + 2);
      check(sdk.take_join() == std::optional<std::string>("latest"));
      check(!sdk.take_join());
      deliver_join("dropped on stop");
      sdk.stop();
      check(join_frees == frees_before + 1);
      check(join_cb == nullptr);
      check(!sdk.take_join());
    }
    check(clients == 0);
    {
      DiscordBackend sdk;
      Profile profile{"Civ13.com", "42", 1714};
      Peer peer(profile, sdk, 0);
      auto wrong = profile_bytes(profile);
      wrong.back() = '3';
      auto bytes = encode({Op::hello, 1, wrong});
      peer.feed(bytes, 0);
      check(peer.closed());
      check(clients == 0);
    }
    {
      DiscordBackend sdk;
      Profile profile{"Civ13.com", "42", 1714};
      Peer peer(profile, sdk, 0);
      auto bytes = encode({Op::hello, 1, profile_bytes(profile)});
      peer.feed(bytes, 0);
      check(clients == 1);
      check(app == 42);
      check(peer.output()->op == Op::ready);
      peer.acknowledge_output();
      bytes = encode({Op::publish, 2, {1, 1, 'D', 'S'}});
      peer.feed(bytes, 0);
      check(details == "D");
      check(state == "S");
      successful = true;
      deliver = release = true;
      peer.tick(1);
      check(peer.output()->op == Op::result);
      check(peer.output()->id == 2);
      check(peer.output()->payload == std::vector<uint8_t>{0});
      peer.acknowledge_output();
      bytes = encode({Op::publish, 3, {1, 1, 'N', 'S'}});
      peer.feed(bytes, 1);
      bytes = encode({Op::clear, 4, {}});
      peer.feed(bytes, 1);
      check(peer.closed());
      check(clients == 0);
      complete();
      free_context();
      check(!peer.output());
      check(results == 0);
      check(data == nullptr);
    }
    std::cout
        << "PASS " << assertions
        << " real-adapter/fake-C-ABI assertions; no vendor DLL or network\n";
    return 0;
  } catch (const std::exception &e) {
    std::cerr << e.what() << '\n';
    return 1;
  }
}
