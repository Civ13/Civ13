#include "discord_backend.hpp"
#include <atomic>
#include <mutex>
#include <stdexcept>
#include <thread>

namespace civ13::social {
namespace {
std::atomic_flag runtime_owned = ATOMIC_FLAG_INIT;
std::atomic<const DiscordApi *> installed{nullptr};
// Only called after start() saw a complete table; the table outlives backends.
const DiscordApi &api() noexcept { return *installed.load(); }
struct RuntimeLease {
  ~RuntimeLease() { runtime_owned.clear(); }
};
} // namespace
struct DiscordBackend::State {
  Discord_Client client{};
  const std::thread::id owner = std::this_thread::get_id();
  bool live = false, busy = false, started = false;
  uint64_t epoch = 0;
  std::optional<Result> result;
  std::optional<std::string> join; // Latest delivered secret, at most one.
  std::mutex gate;
  std::shared_ptr<RuntimeLease> runtime;
  void check() const {
    if (owner != std::this_thread::get_id())
      throw std::logic_error("SDK owner");
  }
  struct Context {
    std::weak_ptr<State> state;
    std::shared_ptr<RuntimeLease> runtime;
    uint64_t epoch;
    bool completed = false;
  };
  Context *slot = nullptr; // Non-owning: only the SDK free callback deletes it.
  static void completed(Discord_ClientResult *value, void *data) noexcept {
    auto &c = *static_cast<Context *>(data);
    // The generated official wrapper adopts this result as Owned.
    auto owned = *value;
    const bool ok = api().ClientResult_Successful(&owned);
    api().ClientResult_Drop(&owned);
    if (auto s = c.state.lock()) {
      std::lock_guard lock(s->gate);
      if (s->live && s->epoch == c.epoch && !c.completed) {
        c.completed = true;
        s->result = ok ? Result::accepted : Result::failed;
      }
    }
  }
  // Join callback userdata lives until the SDK frees it (client drop).
  struct JoinContext {
    std::weak_ptr<State> state;
    std::shared_ptr<RuntimeLease> runtime;
  };
  static void joined(Discord_String secret, void *data) noexcept {
    auto &c = *static_cast<JoinContext *>(data);
    try {
      // The generated wrapper copies the string, then frees it with Discord_Free.
      std::string value(reinterpret_cast<const char *>(secret.ptr), secret.size);
      if (auto s = c.state.lock()) {
        std::lock_guard lock(s->gate);
        if (s->live)
          s->join = std::move(value);
      }
    } catch (...) {
    }
    api().Free(secret.ptr);
  }
  static void join_freed(void *data) noexcept {
    delete static_cast<JoinContext *>(data);
  }
  static void freed(void *data) noexcept {
    auto *c = static_cast<Context *>(data);
    if (auto s = c->state.lock()) {
      std::lock_guard lock(s->gate);
      if (s->slot == c) {
        s->busy = false;
        s->slot = nullptr;
        if (s->live && s->epoch == c->epoch && !c->completed)
          s->result = Result::unavailable;
      }
    }
    delete c;
  }
};
std::string launch_command(const std::string &path) {
  const auto cut = path.find_last_of("\\/");
  if (cut == std::string::npos || cut == 0)
    return {};
  const auto folder_end = cut;
  const auto parent_cut = path.find_last_of("\\/", folder_end - 1);
  if (parent_cut == std::string::npos)
    return {};
  std::string folder = path.substr(parent_cut + 1, folder_end - parent_cut - 1);
  for (auto &c : folder)
    if (c >= 'A' && c <= 'Z')
      c = char(c - 'A' + 'a');
  if (folder != "social")
    return {};
  const auto root = path.substr(0, parent_cut + 1); // Keeps its separator
  // A quote cannot be escaped in a Windows command line; controls never belong.
  for (unsigned char c : root)
    if (c == '"' || c < 0x20 || c == 0x7f)
      return {};
  return "\"" + root + "Civ13.exe\" " + launch_flag;
}
void set_discord_api(const DiscordApi *value) noexcept { installed.store(value); }
const DiscordApi *discord_api() noexcept { return installed.load(); }
DiscordBackend::DiscordBackend(TokenStore *store, std::string launch)
    : state_(std::make_shared<State>()), store_(store), launch_(std::move(launch)) {}
DiscordBackend::~DiscordBackend() { stop(); }
bool DiscordBackend::start(uint64_t application) {
  auto &s = *state_;
  s.check();
  if (!application || s.started)
    return false;
  if (auto *table = installed.load(); !table || !table->complete())
    return false;
  if (runtime_owned.test_and_set())
    return false;
  try {
    s.runtime = std::make_shared<RuntimeLease>();
  } catch (...) {
    runtime_owned.clear();
    throw;
  }
  api().Client_Init(&s.client);
  if (!s.client.opaque) {
    s.runtime.reset();
    return false;
  }
  s.live = true;
  s.started = true;
  application_ = application;
  api().Client_SetApplicationId(&s.client, application);
  // Registered before any presence so a Join clicked in Discord reaches us.
  api().Client_SetActivityJoinCallback(&s.client, State::joined,
                                         State::join_freed,
                                         new State::JoinContext{state_, s.runtime});
  // So Discord can start the launcher for a Join while it is closed; the join
  // itself then arrives through the callback above once this companion runs.
  if (!launch_.empty() && api().Client_RegisterLaunchCommand)
    api().Client_RegisterLaunchCommand(
        &s.client, application,
        {reinterpret_cast<uint8_t *>(const_cast<char *>(launch_.data())), launch_.size()});
  return true;
}
bool DiscordBackend::publish(const Activity &value) {
  auto &s = *state_;
  s.check();
  {
    std::lock_guard lock(s.gate);
    if (!s.live || s.busy || s.result || !valid_activity(value))
      return false;
  }
  struct ActivityScope {
    Discord_Activity value{};
    ActivityScope() { api().Activity_Init(&value); }
    ~ActivityScope() {
      if (value.opaque)
        api().Activity_Drop(&value);
    }
  } activity;
  if (!activity.value.opaque)
    return false;
  auto *context = new State::Context{state_, s.runtime, s.epoch};
  {
    std::lock_guard lock(s.gate);
    s.busy = true;
    s.slot = context;
  }
  api().Activity_SetType(&activity.value, Discord_ActivityTypes_Playing);
  Discord_String details{
      reinterpret_cast<uint8_t *>(const_cast<char *>(value.details.data())),
      value.details.size()};
  Discord_String status{
      reinterpret_cast<uint8_t *>(const_cast<char *>(value.state.data())),
      value.state.size()};
  api().Activity_SetDetails(&activity.value, &details);
  api().Activity_SetState(&activity.value, &status);
  if (value.joinable()) {
    // The setters copy; the wrapper drops its own party and secrets after.
    Discord_ActivityParty party{};
    api().ActivityParty_Init(&party);
    Discord_ActivitySecrets secrets{};
    api().ActivitySecrets_Init(&secrets);
    if (party.opaque && secrets.opaque) {
      api().ActivityParty_SetId(
          &party, {reinterpret_cast<uint8_t *>(const_cast<char *>(value.party.data())),
                   value.party.size()});
      api().ActivityParty_SetCurrentSize(&party, value.party_size);
      api().ActivityParty_SetMaxSize(&party, value.party_max);
      api().ActivitySecrets_SetJoin(
          &secrets, {reinterpret_cast<uint8_t *>(const_cast<char *>(value.join.data())),
                     value.join.size()});
      api().Activity_SetParty(&activity.value, &party);
      api().Activity_SetSecrets(&activity.value, &secrets);
      api().Activity_SetSupportedPlatforms(&activity.value,
                                             Discord_ActivityGamePlatforms_Desktop);
    }
    if (party.opaque)
      api().ActivityParty_Drop(&party);
    if (secrets.opaque)
      api().ActivitySecrets_Drop(&secrets);
  }
  api().Client_UpdateRichPresence(&s.client, &activity.value,
                                    State::completed, State::freed, context);
  return true;
}
std::optional<Result> DiscordBackend::pump() {
  auto &s = *state_;
  s.check();
  if (!s.live)
    return std::nullopt;
  api().RunCallbacks();
  std::lock_guard lock(s.gate);
  auto result = s.result;
  s.result.reset();
  return result;
}
bool DiscordBackend::social(uint8_t mode) {
  auto &s = *state_;
  s.check();
  if (!s.live)
    return false;
  if (!social_) {
    if (mode == 0)
      return true;
    if (!discord_api()->social_complete())
      return false;
    social_ = std::make_unique<DiscordSocial>(&s.client, application_, store_);
  }
  return social_->mode(mode);
}
bool DiscordBackend::send_dm(uint64_t to, const std::string &text, uint64_t request) {
  state_->check();
  return state_->live && social_ && social_->send(to, text, request);
}
std::optional<SocialEvent> DiscordBackend::take_social() {
  state_->check();
  if (!state_->live || !social_)
    return std::nullopt;
  return social_->take();
}
bool DiscordBackend::invites(bool on) {
  state_->check();
  return state_->live && social_ && social_->invites(on);
}
bool DiscordBackend::invite_action(InviteAction action, uint64_t request, uint64_t target,
                                   const std::string &text) {
  state_->check();
  return state_->live && social_ && social_->act(action, request, target, text);
}
bool DiscordBackend::relations(bool on) {
  state_->check();
  return state_->live && social_ && social_->relations(on);
}
bool DiscordBackend::relation_action(RelationAction action, uint64_t request, uint64_t target,
                                     const std::string &name) {
  state_->check();
  return state_->live && social_ && social_->relate(action, request, target, name);
}
bool DiscordBackend::moderation(bool on) {
  state_->check();
  return state_->live && social_ && social_->moderation(on);
}
std::optional<std::string> DiscordBackend::take_join() {
  auto &s = *state_;
  s.check();
  {
    std::lock_guard lock(s.gate);
    if (s.join) {
      auto join = std::move(s.join);
      s.join.reset();
      return join;
    }
  }
  // An invite the player accepted in the launcher joins the same way.
  if (s.live && social_)
    return social_->take_join();
  return std::nullopt;
}
void DiscordBackend::clear() noexcept {
  auto &s = *state_;
  if (s.owner != std::this_thread::get_id())
    std::terminate();
  if (!s.live)
    return;
  {
    std::lock_guard lock(s.gate);
    ++s.epoch;
    s.result.reset();
  }
  api().Client_ClearRichPresence(&s.client);
  // A cancelled callback still owns userdata until its SDK free callback.
  // Keep busy set; a fresh publication cannot allocate another pending slot.
}
void DiscordBackend::stop() noexcept {
  auto &s = *state_;
  if (s.owner != std::this_thread::get_id())
    std::terminate();
  if (!s.live)
    return;
  {
    std::lock_guard lock(s.gate);
    s.live = false;
    ++s.epoch;
    s.result.reset();
    s.join.reset();
  }
  api().Client_ClearRichPresence(&s.client);
  if (social_)
    social_->stop();
  api().Client_Drop(&s.client);
  social_.reset(); // Its callbacks were freed with the client
  // Deferred userdata keeps the global runtime lease until its free callback.
  s.runtime.reset();
}
} // namespace civ13::social
