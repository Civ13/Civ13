// The voice app's run-time SDK binding (voice/voice_sdk.hpp) against an
// in-memory stand-in for the C ABI: every string, span and property list the
// "SDK" hands over is freed once, every handle dropped once, every callback's
// user data released, and callback results dropped. No vendor file or DLL.
#include "../voice/voice_sdk.hpp"
#include "../voice/region_voice.hpp"

#include <cstdio>
#include <cstring>
#include <set>
#include <string>

using namespace civ13::voice;

namespace {
int checks = 0, failures = 0;
void check(bool ok, const char *what) {
  ++checks;
  if (!ok) {
    ++failures;
    std::printf("FAIL: %s\n", what);
  }
}

// Allocations the fake SDK handed out and not yet freed.
std::set<void *> live;
int frees = 0, bad_frees = 0;
template <class T> T *alloc(size_t n) {
  T *p = new T[n ? n : 1];
  live.insert(p);
  return p;
}
Discord_String str(const std::string &s) {
  auto *p = alloc<uint8_t>(s.size());
  std::memcpy(p, s.data(), s.size());
  return {p, s.size()};
}
void fake_free(void *p) {
  ++frees;
  if (!live.erase(p)) ++bad_frees;
}
Discord_Properties props(std::map<std::string, std::string> m) {
  Discord_Properties p{m.size(), alloc<Discord_String>(m.size()), alloc<Discord_String>(m.size())};
  size_t i = 0;
  for (auto &[k, v] : m) {
    p.keys[i] = str(k);
    p.values[i] = str(v);
    ++i;
  }
  return p;
}
void fake_free_properties(Discord_Properties p) {
  for (size_t i = 0; i < p.size; ++i) {
    fake_free(p.keys[i].ptr);
    fake_free(p.values[i].ptr);
  }
  fake_free(p.keys);
  fake_free(p.values);
}

// Handles: each opaque pointer is a token that must be dropped once.
std::set<void *> handles;
int drops = 0, bad_drops = 0;
void *handle() {
  void *h = new int(0);
  handles.insert(h);
  return h;
}
void drop(void *h) {
  ++drops;
  if (!handles.erase(h)) ++bad_drops;
}

// Callbacks registered with the client: held until the client is dropped.
struct Held {
  Discord_FreeFn free;
  void *data;
};
std::vector<Held> held;
int user_frees = 0;
void hold(Discord_FreeFn f, void *d) { held.push_back({f, d}); }
void release_all() {
  for (auto &h : held)
    if (h.free) {
      h.free(h.data);
      ++user_frees;
    }
  held.clear();
}

bool inited = false, connected = false, ptt = false, deaf = false;
uint64_t app = 0, ended = 0;
std::string token, sent_text;
float volume = 0;
std::map<uint64_t, bool> mutes;
Discord_Client_UpdateTokenCallback token_cb = nullptr;
void *token_data = nullptr;
Discord_FreeFn token_free = nullptr;
Discord_Client_OnStatusChanged status_cb = nullptr;
void *status_data = nullptr;
Discord_Client_MessageCreatedCallback created_cb = nullptr;
void *created_data = nullptr;
Discord_Client_MessageUpdatedCallback updated_cb = nullptr;
void *updated_data = nullptr;
std::map<std::string, std::string> next_mod_meta;
Discord_Client_UserAudioReceivedCallback audio_rx_cb = nullptr;
void *audio_rx_data = nullptr;
Discord_Client_UserAudioCapturedCallback audio_tx_cb = nullptr;
void *audio_tx_data = nullptr;
Discord_Client_SendUserMessageCallback send_cb = nullptr;
void *send_data = nullptr;
Discord_FreeFn send_free = nullptr;
Discord_Client_LogCallback log_cb = nullptr;
void *log_data = nullptr;
int results_dropped = 0;
bool next_result_ok = true;
bool have_author_name = false, have_additional = true;
bool mute_all = false, deaf_all = false;
float output_volume = -1;
Discord_Call_OnSpeakingStatusChanged speaking_cb = nullptr;
void *speaking_data = nullptr;

Discord_ClientResult *result(bool ok) { return new Discord_ClientResult{new bool(ok)}; }

const sdk::Api fake = [] {
  sdk::Api a;
  a.Free = fake_free;
  a.FreeProperties = fake_free_properties;
  a.RunCallbacks = [] {};
  a.Client_Init = [](Discord_Client *c) { c->opaque = handle(); inited = true; };
  a.Client_Drop = [](Discord_Client *c) { release_all(); drop(c->opaque); };
  a.Client_SetApplicationId = [](Discord_Client *, uint64_t id) { app = id; };
  a.Client_UpdateToken = [](Discord_Client *, Discord_AuthorizationTokenType type, Discord_String t,
                            Discord_Client_UpdateTokenCallback cb, Discord_FreeFn f, void *d) {
    check(type == Discord_AuthorizationTokenType_Bearer, "bearer token");
    token.assign(reinterpret_cast<char *>(t.ptr), t.size);
    token_cb = cb; token_data = d; token_free = f;
  };
  a.Client_Connect = [](Discord_Client *) { connected = true; };
  a.Client_Disconnect = [](Discord_Client *) { connected = false; };
  a.Client_SetStatusChangedCallback = [](Discord_Client *, Discord_Client_OnStatusChanged cb, Discord_FreeFn f, void *d) {
    status_cb = cb; status_data = d; hold(f, d);
  };
  a.Client_SetTokenExpirationCallback = [](Discord_Client *, Discord_Client_TokenExpirationCallback, Discord_FreeFn f, void *d) { hold(f, d); };
  a.Client_AddLogCallback = [](Discord_Client *, Discord_Client_LogCallback cb, Discord_FreeFn f, void *d, Discord_LoggingSeverity s) {
    check(s == Discord_LoggingSeverity_Warning, "warnings and errors only");
    log_cb = cb; log_data = d; hold(f, d);
  };
  a.Client_ErrorToString = [](Discord_Client_Error, Discord_String *out) { *out = str("ConnectionFailed"); };
  a.ClientResult_Successful = [](Discord_ClientResult *r) { return *static_cast<bool *>(r->opaque); };
  a.ClientResult_Error = [](Discord_ClientResult *, Discord_String *out) { *out = str("refused"); };
  a.ClientResult_Drop = [](Discord_ClientResult *r) { delete static_cast<bool *>(r->opaque); ++results_dropped; };
  a.Client_GetLobbyIds = [](Discord_Client *, Discord_UInt64Span *out) {
    auto *p = alloc<uint64_t>(2);
    p[0] = 10; p[1] = 20;
    *out = {p, 2};
  };
  a.Client_GetLobbyHandle = [](Discord_Client *, uint64_t id, Discord_LobbyHandle *out) {
    if (id == 99) return false;
    out->opaque = handle();
    return true;
  };
  a.LobbyHandle_Drop = [](Discord_LobbyHandle *h) { drop(h->opaque); };
  a.LobbyHandle_Id = [](Discord_LobbyHandle *) -> uint64_t { return 20; };
  a.LobbyHandle_Metadata = [](Discord_LobbyHandle *, Discord_Properties *out) {
    *out = props({{"civ13_server", "gaia"}, {"civ13_kind", "team"}, {"civ13_team", "GERMAN"}});
  };
  a.Client_StartCall = [](Discord_Client *, uint64_t id, Discord_Call *out) {
    if (id == 99) return false;
    out->opaque[0] = handle();
    return true;
  };
  a.Client_StartCallWithAudioCallbacks = [](Discord_Client *, uint64_t id,
                                            Discord_Client_UserAudioReceivedCallback rcb, Discord_FreeFn rf, void *rd,
                                            Discord_Client_UserAudioCapturedCallback ccb, Discord_FreeFn cf, void *cd,
                                            Discord_Call *out) {
    audio_rx_cb = rcb; audio_rx_data = rd; if (rf) hold(rf, rd);
    audio_tx_cb = ccb; audio_tx_data = cd; if (cf) hold(cf, cd);
    if (id == 99) return false;
    out->opaque[0] = handle();
    return true;
  };
  a.Client_GetCall = [](Discord_Client *, uint64_t id, Discord_Call *out) {
    if (id != 98) return false;
    out->opaque[0] = handle();
    return true;
  };
  a.Client_EndCall = [](Discord_Client *, uint64_t id, Discord_Client_EndCallCallback cb, Discord_FreeFn f, void *d) {
    ended = id;
    cb(d);
    f(d);
  };
  a.Call_Drop = [](Discord_Call *c) { drop(c->opaque[0]); };
  a.Call_SetAudioMode = [](Discord_Call *, Discord_AudioModeType m) { check(m == Discord_AudioModeType_MODE_PTT, "push to talk"); };
  a.Call_SetPTTReleaseDelay = [](Discord_Call *, uint32_t ms) { check(ms == 20, "release delay"); };
  a.Call_SetPTTActive = [](Discord_Call *, bool on) { ptt = on; };
  a.Call_SetSelfDeaf = [](Discord_Call *, bool d) { deaf = d; };
  a.Call_SetLocalMute = [](Discord_Call *, uint64_t who, bool m) { mutes[who] = m; };
  a.Call_SetParticipantVolume = [](Discord_Call *, uint64_t, float v) { volume = v; };
  a.Call_GetParticipants = [](Discord_Call *, Discord_UInt64Span *out) {
    auto *p = alloc<uint64_t>(1);
    p[0] = 7;
    *out = {p, 1};
  };
  a.Client_SendLobbyMessage = [](Discord_Client *, uint64_t lobby, Discord_String text,
                                 Discord_Client_SendUserMessageCallback cb, Discord_FreeFn f, void *d) {
    check(lobby == 20, "sent to the lobby");
    sent_text.assign(reinterpret_cast<char *>(text.ptr), text.size);
    send_cb = cb; send_data = d; send_free = f;
  };
  a.Client_SetMessageCreatedCallback = [](Discord_Client *, Discord_Client_MessageCreatedCallback cb, Discord_FreeFn f, void *d) {
    created_cb = cb; created_data = d; hold(f, d);
  };
  a.Client_SetMessageUpdatedCallback = [](Discord_Client *, Discord_Client_MessageUpdatedCallback cb, Discord_FreeFn f, void *d) {
    updated_cb = cb; updated_data = d; hold(f, d);
  };
  a.Client_GetMessageHandle = [](Discord_Client *, uint64_t id, Discord_MessageHandle *out) {
    if (id == 0) return false;
    out->opaque = handle();
    return true;
  };
  a.MessageHandle_Drop = [](Discord_MessageHandle *m) { drop(m->opaque); };
  a.MessageHandle_AuthorId = [](Discord_MessageHandle *) -> uint64_t { return 5; };
  a.MessageHandle_Content = [](Discord_MessageHandle *, Discord_String *out) { *out = str("hold the line"); };
  a.MessageHandle_SentTimestamp = [](Discord_MessageHandle *) -> uint64_t { return 1700000000000ULL; };
  a.MessageHandle_Metadata = [](Discord_MessageHandle *, Discord_Properties *out) { *out = props({{"civ13_origin", "game"}}); };
  a.MessageHandle_ModerationMetadata = [](Discord_MessageHandle *, Discord_Properties *out) { *out = props(next_mod_meta); };
  a.MessageHandle_AdditionalName = [](Discord_MessageHandle *, Discord_String *out) {
    if (!have_additional) return false;
    *out = str("Hans");
    return true;
  };
  a.MessageHandle_Author = [](Discord_MessageHandle *, Discord_UserHandle *out) {
    if (!have_author_name) return false;
    out->opaque = handle();
    return true;
  };
  a.MessageHandle_Lobby = [](Discord_MessageHandle *, Discord_LobbyHandle *out) {
    out->opaque = handle();
    return true;
  };
  a.UserHandle_Drop = [](Discord_UserHandle *u) { drop(u->opaque); };
  a.UserHandle_DisplayName = [](Discord_UserHandle *, Discord_String *out) { *out = str("Fritz"); };
  a.Call_SetSpeakingStatusChangedCallback = [](Discord_Call *, Discord_Call_OnSpeakingStatusChanged cb, Discord_FreeFn f, void *d) {
    speaking_cb = cb; speaking_data = d; hold(f, d);
  };
  a.Client_SetSelfMuteAll = [](Discord_Client *, bool on) { mute_all = on; };
  a.Client_SetSelfDeafAll = [](Discord_Client *, bool on) { deaf_all = on; };
  a.Client_SetOutputVolume = [](Discord_Client *, float v) { output_volume = v; };
  a.Client_GetUser = [](Discord_Client *, uint64_t id, Discord_UserHandle *out) {
    if (id != 9) return false;
    out->opaque = handle();
    return true;
  };
  return a;
}();
} // namespace

int main() {
  sdk::Api partial = fake;
  partial.Call_GetParticipants = nullptr;
  check(fake.complete() && !partial.complete(), "every entry point is required");
  {
    sdk::Client client(fake);
    check(inited, "the client is initialised");
    client.SetApplicationId(1234);
    check(app == 1234, "application id");

    // Token: a refusal carries the SDK's error text; the result is dropped.
    bool ok = true;
    std::string error;
    client.UpdateToken("secret-token", [&](bool o, std::string e) { ok = o; error = std::move(e); });
    check(token == "secret-token", "the token reaches the SDK");
    token_cb(result(false), token_data);
    token_free(token_data);
    check(!ok && error == "refused" && results_dropped == 1, "a refused token reports the error and drops the result");
    client.UpdateToken("again", [&](bool o, std::string) { ok = o; });
    token_cb(result(true), token_data);
    token_free(token_data);
    check(ok && results_dropped == 2, "an accepted token");

    int status = -1, err = -1;
    client.SetStatusChangedCallback([&](int s, int e) { status = s; err = e; });
    status_cb(Discord_Client_Status_Ready, Discord_Client_Error_None, 0, status_data);
    check(status == Discord_Client_Status_Ready && err == 0, "status reaches the app");
    check(client.ErrorToString(1) == "ConnectionFailed", "error text");
    client.SetTokenExpirationCallback([] {});
    std::string logged;
    client.AddLogCallback([&](std::string m) { logged = std::move(m); });
    log_cb(str("lobby warning"), Discord_LoggingSeverity_Warning, log_data);
    check(logged == "lobby warning", "log lines");

    check(client.GetLobbyIds() == std::vector<uint64_t>{10, 20}, "lobby ids");
    auto meta = client.LobbyMetadata(20);
    check(meta && meta->at("civ13_kind") == "team" && meta->at("civ13_team") == "GERMAN", "lobby metadata");
    check(region::lobby_kind(*meta, "gaia", "GERMAN") == region::LobbyKind::team, "metadata feeds the lobby rules");
    check(!client.LobbyMetadata(99), "an unknown lobby");

    {
      auto call = client.StartCall(20);
      check(call.has_value(), "a call starts");
      call->SetAudioModePTT();
      call->SetPTTReleaseDelay(20);
      region::CallMixState mix{region::LobbyKind::team, "GERMAN"};
      mix.initialize(*call);
      check(!ptt && deaf, "a team call starts deaf with the microphone closed");
      call->SetLocalMute(7, true);
      call->SetParticipantVolume(7, 0.5f);
      check(mutes[7] && volume == 0.5f, "mute and volume");
      check(call->GetParticipants() == std::vector<uint64_t>{7}, "participants");
      sdk::Call moved = std::move(*call);
      moved.SetPTTActive(true);
      check(ptt, "a moved call still works");

      // Speaking changes in this call reach the app with the user and state.
      uint64_t who = 0;
      bool talking = false;
      moved.SetSpeakingStatusChangedCallback([&](uint64_t u, bool on) { who = u; talking = on; });
      speaking_cb(9, true, speaking_data);
      check(who == 9 && talking, "speaking started");
      speaking_cb(9, false, speaking_data);
      check(!talking, "speaking stopped");
    }
    check(!client.StartCall(99).has_value() && client.GetCall(98).has_value(), "failed start, existing call");
    {
      // Voice moderation: StartCallWithAudioCallbacks delivers received and captured PCM.
      uint64_t rx_user = 0, rx_samples = 0, tx_samples = 0;
      bool muted_by_cb = false;
      auto mod_call = client.StartCallWithAudioCallbacks(
          20,
          [&](uint64_t u, int16_t *, uint64_t n, int32_t rate, uint64_t ch, bool *mute) {
            rx_user = u; rx_samples = n;
            check(rate == 48000 && ch == 1, "received audio format");
            if (mute) { *mute = true; muted_by_cb = true; }
          },
          [&](int16_t *, uint64_t n, int32_t rate, uint64_t ch) {
            tx_samples = n;
            check(rate == 48000 && ch == 1, "captured audio format");
          });
      check(mod_call.has_value() && audio_rx_cb && audio_tx_cb, "call with audio callbacks starts");
      int16_t pcm[4] = {10, -10, 20, -20};
      bool should_mute = false;
      audio_rx_cb(7, pcm, 4, 48000, 1, &should_mute, audio_rx_data);
      audio_tx_cb(pcm, 4, 48000, 1, audio_tx_data);
      check(rx_user == 7 && rx_samples == 4 && tx_samples == 4 && should_mute && muted_by_cb, "audio moderation callbacks fired");
    }
    client.EndCall(20);
    check(ended == 20, "end call");

    // Team chat: a sent line and its result; a created message's fields.
    bool sent_ok = false;
    client.SendLobbyMessage(20, "on my way", [&](bool o) { sent_ok = o; });
    check(sent_text == "on my way", "lobby message text");
    send_cb(result(true), 555, send_data);
    send_free(send_data);
    check(sent_ok && results_dropped == 3, "send result reported and dropped");

    uint64_t created = 0, updated = 0;
    client.SetMessageCreatedCallback([&](uint64_t id) { created = id; });
    client.SetMessageUpdatedCallback([&](uint64_t id) { updated = id; });
    created_cb(42, created_data);
    check(created == 42, "created message id");
    next_mod_meta = {{"action", "replace"}, {"replacement", "Be kind!"}, {"reason", "toxicity"}};
    updated_cb(42, updated_data);
    check(updated == 42, "updated message id");
    auto m = client.GetMessage(42);
    check(m && m->id == 42 && m->lobby == 20 && m->author == 5 && m->sent_ms == 1700000000000ULL &&
              m->content == "hold the line" && m->name == "Hans" && m->metadata.at("civ13_origin") == "game" &&
              m->moderation_metadata.at("action") == "replace" &&
              m->moderation_metadata.at("replacement") == "Be kind!",
          "a lobby message's fields and moderation metadata");
    next_mod_meta.clear();
    have_additional = false;
    have_author_name = true;
    m = client.GetMessage(43);
    check(m && m->name == "Fritz", "without an additional name the author's display name is used");
    have_author_name = false;
    m = client.GetMessage(44);
    check(m && m->name.empty(), "no name at all");
    check(!client.GetMessage(0), "an unknown message");

    // The launcher's voice controls: client-wide mute, deafen and volume.
    client.SetSelfMuteAll(true);
    client.SetSelfDeafAll(true);
    client.SetOutputVolume(150);
    check(mute_all && deaf_all && output_volume == 150.0f, "mute, deafen and volume reach the client-wide calls");
    client.SetSelfMuteAll(false);
    client.SetSelfDeafAll(false);
    check(!mute_all && !deaf_all, "and back off");
    check(client.UserName(9) == "Fritz", "a speaker's display name");
    check(client.UserName(10).empty(), "an unknown user has no name");
  }
  check(live.empty(), "every string, span and property list the SDK handed over was freed");
  check(bad_frees == 0, "nothing was freed twice or freed that the SDK did not hand over");
  check(handles.empty() && bad_drops == 0, "every handle (client, lobby, call, message, user) was dropped exactly once");
  check(held.empty() && user_frees == 8, "the client's callback user data was released when it was dropped");
  std::printf("voice-sdk-tests: %d checks, %d failures\n", checks, failures);
  return failures == 0 ? 0 : 1;
}
