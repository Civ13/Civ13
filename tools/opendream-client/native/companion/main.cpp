// Private Windows child endpoint for the launcher's social companion.
// Launched only by WindowsCompanionFactory (inactive by default) as
//   civ13-social-companion.exe --social-peer-v1 provider port application
// with the private pipe pair on stdin/stdout and NUL on stderr.
//
// The default build answers Hello with an unavailable backend and exits.
// CIV13_COMPANION_DISCORD_BACKEND (Build-Companion.ps1) builds the real Social
// SDK backend; it loads discord_partner_sdk.dll from its own folder at run time
// and reports an unavailable backend when the DLL is missing. CIV13_COMPANION_LOOPBACK_BACKEND builds a
// vendor-free test child for the Windows integration suite only.
#include "endpoint.hpp"
#include "windows_pipe_io.hpp"
#ifdef CIV13_COMPANION_DISCORD_BACKEND
#include "discord_backend.hpp"
#endif

namespace {
std::atomic<bool> cancelled{false};
BOOL WINAPI on_console_event(DWORD) {
  cancelled.store(true);
  return TRUE;
}
#ifdef CIV13_COMPANION_LOOPBACK_BACKEND
// Test-only: accepts start/publish and reports accepted on the next pump.
// A joinable activity's secret comes back once as if Discord delivered it.
class LoopbackBackend final : public civ13::social::Backend {
public:
  bool start(uint64_t application) override { return application != 0; }
  bool publish(const civ13::social::Activity &activity) override {
    pending_ = true;
    if (activity.joinable())
      join_ = activity.join;
    return true;
  }
  std::optional<std::string> take_join() override {
    if (pending_)
      return std::nullopt; // Result first, then the join.
    auto join = std::move(join_);
    join_.reset();
    return join;
  }
  std::optional<civ13::social::Result> pump() override {
    if (!pending_)
      return std::nullopt;
    pending_ = false;
    return civ13::social::Result::accepted;
  }
  void clear() noexcept override {}
  void stop() noexcept override {
    pending_ = false;
    join_.reset();
  }

private:
  bool pending_ = false;
  std::optional<std::string> join_;
};
#endif
} // namespace

int main(int argc, char **argv) {
  // No error dialogs, and later DLL loads only from System32 or our own folder.
  SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX |
               SEM_NOOPENFILEERRORBOX);
  SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_SYSTEM32 |
                           LOAD_LIBRARY_SEARCH_APPLICATION_DIR);
  using civ13::social::Exit;
  const auto profile = civ13::social::parse_arguments(argc, argv);
  if (!profile)
    return int(Exit::arguments);
  auto io = civ13::social::WindowsPipeIo::from_standard_handles();
  if (!io)
    return int(Exit::startup);
  SetConsoleCtrlHandler(on_console_event, TRUE);
  // Backend is declared before run_endpoint's Host so it outlives Peer teardown.
#if defined(CIV13_COMPANION_LOOPBACK_BACKEND)
  LoopbackBackend backend;
#elif defined(CIV13_COMPANION_DISCORD_BACKEND)
  civ13::social::set_discord_api(civ13::social::load_discord_api());
  auto store = civ13::social::windows_token_store();
  civ13::social::DiscordBackend backend(store.get());
#else
  civ13::social::UnavailableBackend backend;
#endif
  civ13::social::SteadyClock clock;
  return int(civ13::social::run_endpoint(*profile, backend, *io, clock,
                                         cancelled));
}
