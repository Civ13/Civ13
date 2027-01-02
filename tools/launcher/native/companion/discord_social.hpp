#pragma once
#include "discord_abi.hpp"
#include "peer.hpp"
#include <memory>
#include <optional>
#include <string>

namespace civ13::social {
// Where the companion keeps the player's Discord refresh token between
// sessions. The Windows store encrypts it for the current Windows user
// (token_store_windows.cpp); tests use an in-memory one. Never the launcher.
class TokenStore {
public:
  virtual ~TokenStore() = default;
  virtual std::optional<std::string> load() = 0;
  virtual bool save(const std::string &refresh) = 0;
  virtual void erase() noexcept = 0;
};

#ifdef _WIN32
// %LOCALAPPDATA%\Civ13\discord-social\discord-signin.bin, encrypted with DPAPI for
// the current Windows user. Null when LOCALAPPDATA is unavailable.
std::unique_ptr<TokenStore> windows_token_store();
#endif

// The friends and direct-message session on an SDK client that DiscordBackend
// owns. Sign-in uses the SDK's OAuth flow for a public client (PKCE): Authorize
// asks the player in Discord, GetToken and RefreshToken exchange codes, and only
// the refresh token is kept, in the TokenStore. Owner thread only; callbacks
// arrive from Discord_RunCallbacks.
class DiscordSocial {
public:
  DiscordSocial(Discord_Client *client, uint64_t application, TokenStore *store);
  ~DiscordSocial();
  DiscordSocial(const DiscordSocial &) = delete;
  DiscordSocial &operator=(const DiscordSocial &) = delete;
  bool mode(uint8_t value);
  bool send(uint64_t to, const std::string &text, uint64_t request);
  std::optional<SocialEvent> take();
  // Invites and Ask to Join. invites(true) forwards incoming invites (false
  // without the SDK's invite entry points); act() answers with an
  // invite_result event. An accepted invite's join secret waits in take_join.
  bool invites(bool on);
  bool act(InviteAction action, uint64_t request, uint64_t target, const std::string &text);
  std::optional<std::string> take_join();
  // Friend requests, removing and blocking. relations(true) adds relation
  // events for pending requests and blocks (false without the SDK's relation
  // entry points) and one relations_loaded once the first list after Ready is
  // out; relate() answers with a relation_result event.
  bool relations(bool on);
  bool relate(RelationAction action, uint64_t request, uint64_t target, const std::string &name);
  // Server-side DM moderation metadata (social extension 4). moderation(true)
  // emits dm_moderated events with message_id and ModerationAction for created
  // and updated DMs (false without the SDK's moderation entry points).
  bool moderation(bool on);
  // Disconnects; callbacks registered on the client stay harmless until the
  // client is dropped and frees them.
  void stop() noexcept;

  struct State;

private:
  std::shared_ptr<State> state_;
};
} // namespace civ13::social
