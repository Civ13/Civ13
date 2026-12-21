#pragma once
#include "discord_abi.hpp"
#include "peer.hpp"
#include <memory>
namespace civ13::social {
// Calls the SDK through discord_api(); start() fails without a complete table.
// Construction itself is inert.
class DiscordBackend final : public Backend {
public:
  DiscordBackend();
  ~DiscordBackend() override;
  bool start(uint64_t application) override;
  bool publish(const Activity &) override;
  std::optional<Result> pump() override;
  std::optional<std::string> take_join() override;
  void clear() noexcept override;
  void stop() noexcept override;

private:
  struct State;
  std::shared_ptr<State> state_;
};
} // namespace civ13::social
