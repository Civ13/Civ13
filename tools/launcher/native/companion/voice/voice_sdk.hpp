#pragma once
// The Discord Social SDK entry points the voice app uses, declared by us (the
// same way as the companion's discord_abi.hpp) so civ13-voice.exe builds with
// no vendor header or import library. discord_partner_sdk.dll is loaded at
// run time from the voice app's own folder (voice_sdk_loader.cpp). The small
// C++ classes below follow the SDK's own C++ wrapper for ownership: returned
// strings, spans and properties are freed, returned handles are dropped, and
// callback results are adopted and dropped. tests/voice_sdk_tests.cpp checks
// that against an in-memory table.
#include "../discord_abi.hpp"

#include <functional>
#include <map>
#include <memory>
#include <optional>
#include <type_traits>
#include <string>
#include <utility>
#include <vector>

extern "C" {
struct Discord_Call { void *opaque[3]; };
struct Discord_LobbyHandle { void *opaque; };
struct Discord_UInt64Span {
  uint64_t *ptr;
  size_t size;
};
enum Discord_AudioModeType { Discord_AudioModeType_MODE_PTT = 2 };
enum Discord_LoggingSeverity { Discord_LoggingSeverity_Warning = 3 };
typedef void (*Discord_Client_EndCallCallback)(void *userData);
typedef void (*Discord_Client_LogCallback)(Discord_String message, Discord_LoggingSeverity severity,
                                           void *userData);
typedef void (*Discord_Client_TokenExpirationCallback)(void *userData);
typedef void (*Discord_Call_OnSpeakingStatusChanged)(uint64_t userId, bool isPlayingSound, void *userData);
typedef void (*Discord_Client_UserAudioReceivedCallback)(uint64_t userId, int16_t *data,
                                                         uint64_t samplesPerChannel, int32_t sampleRate,
                                                         uint64_t channels, bool *outShouldMute, void *userData);
typedef void (*Discord_Client_UserAudioCapturedCallback)(int16_t *data, uint64_t samplesPerChannel,
                                                         int32_t sampleRate, uint64_t channels, void *userData);
}

namespace civ13::voice::sdk {

// X(name, return type, parameters): each entry is exported as Discord_<name>.
#define CIV13_VOICE_FUNCTIONS(X)                                                          \
  X(Free, void, (void *))                                                                 \
  X(FreeProperties, void, (Discord_Properties))                                           \
  X(RunCallbacks, void, ())                                                               \
  X(Client_Init, void, (Discord_Client *))                                                \
  X(Client_Drop, void, (Discord_Client *))                                                \
  X(Client_SetApplicationId, void, (Discord_Client *, uint64_t))                          \
  X(Client_UpdateToken, void,                                                             \
    (Discord_Client *, Discord_AuthorizationTokenType, Discord_String,                    \
     Discord_Client_UpdateTokenCallback, Discord_FreeFn, void *))                         \
  X(Client_Connect, void, (Discord_Client *))                                             \
  X(Client_Disconnect, void, (Discord_Client *))                                          \
  X(Client_SetStatusChangedCallback, void,                                                \
    (Discord_Client *, Discord_Client_OnStatusChanged, Discord_FreeFn, void *))           \
  X(Client_SetTokenExpirationCallback, void,                                              \
    (Discord_Client *, Discord_Client_TokenExpirationCallback, Discord_FreeFn, void *))   \
  X(Client_AddLogCallback, void,                                                          \
    (Discord_Client *, Discord_Client_LogCallback, Discord_FreeFn, void *,                \
     Discord_LoggingSeverity))                                                            \
  X(Client_ErrorToString, void, (Discord_Client_Error, Discord_String *))                 \
  X(ClientResult_Successful, bool, (Discord_ClientResult *))                              \
  X(ClientResult_Error, void, (Discord_ClientResult *, Discord_String *))                 \
  X(ClientResult_Drop, void, (Discord_ClientResult *))                                    \
  X(Client_GetLobbyIds, void, (Discord_Client *, Discord_UInt64Span *))                   \
  X(Client_GetLobbyHandle, bool, (Discord_Client *, uint64_t, Discord_LobbyHandle *))     \
  X(LobbyHandle_Drop, void, (Discord_LobbyHandle *))                                      \
  X(LobbyHandle_Id, uint64_t, (Discord_LobbyHandle *))                                    \
  X(LobbyHandle_Metadata, void, (Discord_LobbyHandle *, Discord_Properties *))            \
  X(Client_StartCall, bool, (Discord_Client *, uint64_t, Discord_Call *))                 \
  X(Client_StartCallWithAudioCallbacks, bool,                                             \
    (Discord_Client *, uint64_t, Discord_Client_UserAudioReceivedCallback,                \
     Discord_FreeFn, void *, Discord_Client_UserAudioCapturedCallback, Discord_FreeFn,    \
     void *, Discord_Call *))                                                             \
  X(Client_GetCall, bool, (Discord_Client *, uint64_t, Discord_Call *))                   \
  X(Client_EndCall, void,                                                                 \
    (Discord_Client *, uint64_t, Discord_Client_EndCallCallback, Discord_FreeFn, void *)) \
  X(Call_Drop, void, (Discord_Call *))                                                    \
  X(Call_SetAudioMode, void, (Discord_Call *, Discord_AudioModeType))                     \
  X(Call_SetPTTReleaseDelay, void, (Discord_Call *, uint32_t))                            \
  X(Call_SetPTTActive, void, (Discord_Call *, bool))                                      \
  X(Call_SetSelfDeaf, void, (Discord_Call *, bool))                                       \
  X(Call_SetLocalMute, void, (Discord_Call *, uint64_t, bool))                            \
  X(Call_SetParticipantVolume, void, (Discord_Call *, uint64_t, float))                   \
  X(Call_GetParticipants, void, (Discord_Call *, Discord_UInt64Span *))                   \
  X(Call_SetSpeakingStatusChangedCallback, void,                                          \
    (Discord_Call *, Discord_Call_OnSpeakingStatusChanged, Discord_FreeFn, void *))       \
  X(Client_SetSelfMuteAll, void, (Discord_Client *, bool))                                \
  X(Client_SetSelfDeafAll, void, (Discord_Client *, bool))                                \
  X(Client_SetOutputVolume, void, (Discord_Client *, float))                              \
  X(Client_GetUser, bool, (Discord_Client *, uint64_t, Discord_UserHandle *))             \
  X(Client_SendLobbyMessage, void,                                                        \
    (Discord_Client *, uint64_t, Discord_String, Discord_Client_SendUserMessageCallback,  \
     Discord_FreeFn, void *))                                                             \
  X(Client_SetMessageCreatedCallback, void,                                               \
    (Discord_Client *, Discord_Client_MessageCreatedCallback, Discord_FreeFn, void *))    \
  X(Client_SetMessageUpdatedCallback, void,                                               \
    (Discord_Client *, Discord_Client_MessageUpdatedCallback, Discord_FreeFn, void *))    \
  X(Client_GetMessageHandle, bool, (Discord_Client *, uint64_t, Discord_MessageHandle *)) \
  X(MessageHandle_Drop, void, (Discord_MessageHandle *))                                  \
  X(MessageHandle_AuthorId, uint64_t, (Discord_MessageHandle *))                          \
  X(MessageHandle_Content, void, (Discord_MessageHandle *, Discord_String *))             \
  X(MessageHandle_SentTimestamp, uint64_t, (Discord_MessageHandle *))                     \
  X(MessageHandle_Metadata, void, (Discord_MessageHandle *, Discord_Properties *))        \
  X(MessageHandle_ModerationMetadata, void, (Discord_MessageHandle *, Discord_Properties *)) \
  X(MessageHandle_AdditionalName, bool, (Discord_MessageHandle *, Discord_String *))      \
  X(MessageHandle_Author, bool, (Discord_MessageHandle *, Discord_UserHandle *))          \
  X(MessageHandle_Lobby, bool, (Discord_MessageHandle *, Discord_LobbyHandle *))          \
  X(UserHandle_Drop, void, (Discord_UserHandle *))                                        \
  X(UserHandle_DisplayName, void, (Discord_UserHandle *, Discord_String *))

struct Api {
#define CIV13_VOICE_MEMBER(name, ret, params) ret(*name) params = nullptr;
  CIV13_VOICE_FUNCTIONS(CIV13_VOICE_MEMBER)
#undef CIV13_VOICE_MEMBER
  bool complete() const noexcept {
    bool ok = true;
#define CIV13_VOICE_PRESENT(name, ret, params) ok = ok && name != nullptr;
    CIV13_VOICE_FUNCTIONS(CIV13_VOICE_PRESENT)
#undef CIV13_VOICE_PRESENT
    return ok;
  }
};

#ifdef _WIN32
// Loads discord_partner_sdk.dll from civ13-voice.exe's folder only (never the
// current directory or PATH) and resolves every entry above, or nullptr.
const Api *load() noexcept;
#endif

// A callable kept alive for the SDK as callback user data.
template <class F> struct Box {
  F f;
  static void free(void *p) { delete static_cast<Box *>(p); }
};
template <class F> Box<F> *box(F f) { return new Box<F>{std::move(f)}; }

inline Discord_String borrow(const std::string &s) {
  return Discord_String{reinterpret_cast<uint8_t *>(const_cast<char *>(s.data())), s.size()};
}
// Copies a string the SDK handed over, then frees it.
inline std::string own(const Api &api, Discord_String s) {
  std::string out(reinterpret_cast<const char *>(s.ptr), s.size);
  api.Free(s.ptr);
  return out;
}
inline std::vector<uint64_t> own(const Api &api, Discord_UInt64Span s) {
  std::vector<uint64_t> out(s.ptr, s.ptr + s.size);
  api.Free(s.ptr);
  return out;
}
inline std::map<std::string, std::string> own(const Api &api, Discord_Properties p) {
  std::map<std::string, std::string> out;
  for (size_t i = 0; i < p.size; ++i)
    out[std::string(reinterpret_cast<const char *>(p.keys[i].ptr), p.keys[i].size)] =
        std::string(reinterpret_cast<const char *>(p.values[i].ptr), p.values[i].size);
  api.FreeProperties(p);
  return out;
}

// A voice call handle: dropped once, move only.
class Call {
public:
  Call(const Api &api, Discord_Call call) : api_(&api), call_(call), owned_(true) {}
  Call(Call &&other) noexcept : api_(other.api_), call_(other.call_), owned_(std::exchange(other.owned_, false)) {}
  Call &operator=(Call &&other) noexcept {
    if (this != &other) {
      reset();
      api_ = other.api_;
      call_ = other.call_;
      owned_ = std::exchange(other.owned_, false);
    }
    return *this;
  }
  Call(const Call &) = delete;
  Call &operator=(const Call &) = delete;
  ~Call() { reset(); }

  void SetAudioModePTT() { api_->Call_SetAudioMode(&call_, Discord_AudioModeType_MODE_PTT); }
  void SetPTTReleaseDelay(uint32_t ms) { api_->Call_SetPTTReleaseDelay(&call_, ms); }
  void SetPTTActive(bool on) { api_->Call_SetPTTActive(&call_, on); }
  void SetSelfDeaf(bool deaf) { api_->Call_SetSelfDeaf(&call_, deaf); }
  void SetLocalMute(uint64_t user, bool mute) { api_->Call_SetLocalMute(&call_, user, mute); }
  void SetParticipantVolume(uint64_t user, float volume) { api_->Call_SetParticipantVolume(&call_, user, volume); }
  std::vector<uint64_t> GetParticipants() {
    Discord_UInt64Span span{};
    api_->Call_GetParticipants(&call_, &span);
    return own(*api_, span);
  }
  // speaking(user, speaking): someone in this call started or stopped making sound.
  void SetSpeakingStatusChangedCallback(std::function<void(uint64_t, bool)> speaking) {
    auto *b = box(std::move(speaking));
    using B = std::remove_pointer_t<decltype(b)>;
    api_->Call_SetSpeakingStatusChangedCallback(
        &call_, [](uint64_t user, bool on, void *data) { static_cast<B *>(data)->f(user, on); }, &B::free, b);
  }

private:
  void reset() {
    if (owned_) api_->Call_Drop(&call_);
    owned_ = false;
  }
  const Api *api_;
  Discord_Call call_;
  bool owned_;
};

struct Message {
  uint64_t id = 0;
  uint64_t lobby = 0; // 0 when not a lobby message
  uint64_t author = 0;
  uint64_t sent_ms = 0;
  std::string content;
  std::string name; // the message's additional name, else the author's display name
  std::map<std::string, std::string> metadata;
  std::map<std::string, std::string> moderation_metadata;
};

// One SDK client. Not movable: the SDK keeps the instance's address.
class Client {
public:
  explicit Client(const Api &api) : api_(api) { api_.Client_Init(&client_); }
  Client(const Client &) = delete;
  Client &operator=(const Client &) = delete;
  ~Client() { api_.Client_Drop(&client_); }

  const Api &api() const { return api_; }
  void SetApplicationId(uint64_t id) { api_.Client_SetApplicationId(&client_, id); }
  void Connect() { api_.Client_Connect(&client_); }
  void Disconnect() { api_.Client_Disconnect(&client_); }

  // The player's own controls, for every call (they override per-call settings).
  void SetSelfMuteAll(bool mute) { api_.Client_SetSelfMuteAll(&client_, mute); }
  void SetSelfDeafAll(bool deaf) { api_.Client_SetSelfDeafAll(&client_, deaf); }
  // percent: 0 to 200, 100 is unchanged.
  void SetOutputVolume(int percent) { api_.Client_SetOutputVolume(&client_, static_cast<float>(percent)); }
  // A user's display name as this client knows it, or empty.
  std::string UserName(uint64_t user) {
    Discord_UserHandle handle{};
    if (!api_.Client_GetUser(&client_, user, &handle)) return {};
    Discord_String name{};
    api_.UserHandle_DisplayName(&handle, &name);
    auto out = own(api_, name);
    api_.UserHandle_Drop(&handle);
    return out;
  }

  // done(ok, error text) once Discord accepted or refused the token.
  void UpdateToken(const std::string &token, std::function<void(bool, std::string)> done) {
    auto *b = box(Done{&api_, std::move(done)});
    using B = std::remove_pointer_t<decltype(b)>;
    api_.Client_UpdateToken(
        &client_, Discord_AuthorizationTokenType_Bearer, borrow(token),
        [](Discord_ClientResult *result, void *user) { static_cast<B *>(user)->f.finish(result); }, &B::free, b);
  }

  // status(status, error): Discord_Client_Status and Discord_Client_Error values.
  void SetStatusChangedCallback(std::function<void(int, int)> status) {
    auto *b = box(std::move(status));
    using B = std::remove_pointer_t<decltype(b)>;
    api_.Client_SetStatusChangedCallback(
        &client_,
        [](Discord_Client_Status s, Discord_Client_Error e, int32_t, void *user) {
          static_cast<B *>(user)->f(static_cast<int>(s), static_cast<int>(e));
        },
        &B::free, b);
  }
  void SetTokenExpirationCallback(std::function<void()> expired) {
    auto *b = box(std::move(expired));
    using B = std::remove_pointer_t<decltype(b)>;
    api_.Client_SetTokenExpirationCallback(&client_, [](void *user) { static_cast<B *>(user)->f(); }, &B::free, b);
  }
  // Warnings and errors only.
  void AddLogCallback(std::function<void(std::string)> log) {
    auto *b = box(Log{&api_, std::move(log)});
    using B = std::remove_pointer_t<decltype(b)>;
    api_.Client_AddLogCallback(
        &client_,
        [](Discord_String message, Discord_LoggingSeverity, void *user) {
          auto *l = static_cast<B *>(user);
          l->f.log(own(*l->f.api, message));
        },
        &B::free, b, Discord_LoggingSeverity_Warning);
  }
  std::string ErrorToString(int error) {
    Discord_String s{};
    api_.Client_ErrorToString(static_cast<Discord_Client_Error>(error), &s);
    return own(api_, s);
  }

  std::vector<uint64_t> GetLobbyIds() {
    Discord_UInt64Span span{};
    api_.Client_GetLobbyIds(&client_, &span);
    return own(api_, span);
  }
  std::optional<std::map<std::string, std::string>> LobbyMetadata(uint64_t lobby) {
    Discord_LobbyHandle handle{};
    if (!api_.Client_GetLobbyHandle(&client_, lobby, &handle)) return std::nullopt;
    Discord_Properties p{};
    api_.LobbyHandle_Metadata(&handle, &p);
    auto out = own(api_, p);
    api_.LobbyHandle_Drop(&handle);
    return out;
  }
  using AudioReceivedCallback =
      std::function<void(uint64_t, int16_t *, uint64_t, int32_t, uint64_t, bool *)>;
  using AudioCapturedCallback = std::function<void(int16_t *, uint64_t, int32_t, uint64_t)>;

  std::optional<Call> StartCall(uint64_t lobby) {
    Discord_Call call{};
    if (!api_.Client_StartCall(&client_, lobby, &call)) return std::nullopt;
    return Call(api_, call);
  }
  std::optional<Call> StartCallWithAudioCallbacks(uint64_t lobby, AudioReceivedCallback received,
                                                  AudioCapturedCallback captured) {
    Discord_Call call{};
    auto *rb = received ? box(std::move(received)) : nullptr;
    auto *cb = captured ? box(std::move(captured)) : nullptr;
    using RB = std::remove_pointer_t<decltype(rb)>;
    using CB = std::remove_pointer_t<decltype(cb)>;
    Discord_Client_UserAudioReceivedCallback rfn =
        rb ? [](uint64_t user, int16_t *data, uint64_t samples, int32_t rate, uint64_t ch,
                bool *mute, void *ud) { static_cast<RB *>(ud)->f(user, data, samples, rate, ch, mute); }
           : nullptr;
    Discord_Client_UserAudioCapturedCallback cfn =
        cb ? [](int16_t *data, uint64_t samples, int32_t rate, uint64_t ch, void *ud) {
               static_cast<CB *>(ud)->f(data, samples, rate, ch);
             }
           : nullptr;
    if (!api_.Client_StartCallWithAudioCallbacks(&client_, lobby, rfn, rb ? &RB::free : nullptr, rb,
                                                 cfn, cb ? &CB::free : nullptr, cb, &call))
      return std::nullopt;
    return Call(api_, call);
  }
  std::optional<Call> GetCall(uint64_t lobby) {
    Discord_Call call{};
    if (!api_.Client_GetCall(&client_, lobby, &call)) return std::nullopt;
    return Call(api_, call);
  }
  void EndCall(uint64_t lobby) {
    struct Nothing {};
    auto *b = box(Nothing{});
    using B = std::remove_pointer_t<decltype(b)>;
    api_.Client_EndCall(&client_, lobby, [](void *) {}, &B::free, b);
  }

  void SendLobbyMessage(uint64_t lobby, const std::string &text, std::function<void(bool)> done) {
    auto *b = box(Sent{&api_, std::move(done)});
    using B = std::remove_pointer_t<decltype(b)>;
    api_.Client_SendLobbyMessage(
        &client_, lobby, borrow(text),
        [](Discord_ClientResult *result, uint64_t, void *user) {
          auto *s = static_cast<B *>(user);
          const bool ok = s->f.api->ClientResult_Successful(result);
          s->f.api->ClientResult_Drop(result);
          s->f.done(ok);
        },
        &B::free, b);
  }
  void SetMessageCreatedCallback(std::function<void(uint64_t)> created) {
    auto *b = box(std::move(created));
    using B = std::remove_pointer_t<decltype(b)>;
    api_.Client_SetMessageCreatedCallback(
        &client_, [](uint64_t id, void *user) { static_cast<B *>(user)->f(id); }, &B::free, b);
  }
  void SetMessageUpdatedCallback(std::function<void(uint64_t)> updated) {
    auto *b = box(std::move(updated));
    using B = std::remove_pointer_t<decltype(b)>;
    api_.Client_SetMessageUpdatedCallback(
        &client_, [](uint64_t id, void *user) { static_cast<B *>(user)->f(id); }, &B::free, b);
  }
  std::optional<Message> GetMessage(uint64_t id) {
    Discord_MessageHandle m{};
    if (!api_.Client_GetMessageHandle(&client_, id, &m)) return std::nullopt;
    Message out;
    out.id = id;
    Discord_LobbyHandle lobby{};
    if (api_.MessageHandle_Lobby(&m, &lobby)) {
      out.lobby = api_.LobbyHandle_Id(&lobby);
      api_.LobbyHandle_Drop(&lobby);
    }
    out.author = api_.MessageHandle_AuthorId(&m);
    out.sent_ms = api_.MessageHandle_SentTimestamp(&m);
    Discord_String s{};
    api_.MessageHandle_Content(&m, &s);
    out.content = own(api_, s);
    Discord_Properties p{};
    api_.MessageHandle_Metadata(&m, &p);
    out.metadata = own(api_, p);
    Discord_Properties mod{};
    api_.MessageHandle_ModerationMetadata(&m, &mod);
    out.moderation_metadata = own(api_, mod);
    Discord_String extra{};
    if (api_.MessageHandle_AdditionalName(&m, &extra)) out.name = own(api_, extra);
    if (out.name.empty()) {
      Discord_UserHandle user{};
      if (api_.MessageHandle_Author(&m, &user)) {
        Discord_String name{};
        api_.UserHandle_DisplayName(&user, &name);
        out.name = own(api_, name);
        api_.UserHandle_Drop(&user);
      }
    }
    api_.MessageHandle_Drop(&m);
    return out;
  }

private:
  struct Done {
    const Api *api;
    std::function<void(bool, std::string)> done;
    void finish(Discord_ClientResult *result) {
      const bool ok = api->ClientResult_Successful(result);
      std::string error;
      if (!ok) {
        Discord_String s{};
        api->ClientResult_Error(result, &s);
        error = own(*api, s);
      }
      api->ClientResult_Drop(result);
      done(ok, std::move(error));
    }
  };
  struct Log {
    const Api *api;
    std::function<void(std::string)> log;
  };
  struct Sent {
    const Api *api;
    std::function<void(bool)> done;
  };
  const Api &api_;
  Discord_Client client_{};
};

} // namespace civ13::voice::sdk
