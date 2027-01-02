#pragma once
#include "discord_abi.hpp"
#include "discord_social.hpp"
#include "peer.hpp"
#include <memory>
#include <string>
namespace civ13::social {
// The command Discord runs to start the launcher for a Join while it is
// closed: the companion lives in social\ beside Civ13.exe, so this is
// "<that folder>\Civ13.exe" --from-discord, quoted. Empty when the companion
// is not in a folder named social or the path cannot be quoted safely.
inline constexpr const char *launch_flag = "--from-discord";
std::string launch_command(const std::string &companion_path);
// Calls the SDK through discord_api(); start() fails without a complete table.
// Construction itself is inert.
class DiscordBackend final : public Backend {
public:
  // store keeps the social sign-in between sessions; null keeps nothing.
  // launch, when not empty, is registered with Discord at start (launch_command).
  explicit DiscordBackend(TokenStore *store = nullptr, std::string launch = {});
  ~DiscordBackend() override;
  bool start(uint64_t application) override;
  bool publish(const Activity &) override;
  std::optional<Result> pump() override;
  std::optional<std::string> take_join() override;
  bool social(uint8_t mode) override;
  bool send_dm(uint64_t to, const std::string &text, uint64_t request) override;
  std::optional<SocialEvent> take_social() override;
  bool invites(bool on) override;
  bool invite_action(InviteAction action, uint64_t request, uint64_t target,
                     const std::string &text) override;
  bool relations(bool on) override;
  bool relation_action(RelationAction action, uint64_t request, uint64_t target,
                       const std::string &name) override;
  bool moderation(bool on) override;
  void clear() noexcept override;
  void stop() noexcept override;

private:
  struct State;
  std::shared_ptr<State> state_;
  TokenStore *store_;
  std::string launch_;
  uint64_t application_ = 0;
  std::unique_ptr<DiscordSocial> social_;
};
} // namespace civ13::social
