#pragma once
#include "discord_abi.hpp"
#include "discord_social.hpp"
#include "peer.hpp"
#include <memory>
namespace civ13::social {
// Calls the SDK through discord_api(); start() fails without a complete table.
// Construction itself is inert.
class DiscordBackend final : public Backend {
public:
  // store keeps the social sign-in between sessions; null keeps nothing.
  explicit DiscordBackend(TokenStore *store = nullptr);
  ~DiscordBackend() override;
  bool start(uint64_t application) override;
  bool publish(const Activity &) override;
  std::optional<Result> pump() override;
  std::optional<std::string> take_join() override;
  bool social(uint8_t mode) override;
  bool send_dm(uint64_t to, const std::string &text, uint64_t request) override;
  std::optional<SocialEvent> take_social() override;
  void clear() noexcept override;
  void stop() noexcept override;

private:
  struct State;
  std::shared_ptr<State> state_;
  TokenStore *store_;
  uint64_t application_ = 0;
  std::unique_ptr<DiscordSocial> social_;
};
} // namespace civ13::social
