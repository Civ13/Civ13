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
#ifdef CIV13_COMPANION_DISCORD_BACKEND
// The launcher this companion belongs to, for Discord to start on a Join while
// it is closed: Civ13.exe in the folder above social\. Empty when that file
// is not there (a companion run from anywhere else registers nothing).
std::string own_launch_command() {
  std::wstring path(32768, L'\0');
  const auto n = GetModuleFileNameW(nullptr, path.data(), DWORD(path.size()));
  if (n == 0 || n >= path.size())
    return {};
  path.resize(n);
  const auto cut = path.find_last_of(L"\\/");
  if (cut == std::wstring::npos)
    return {};
  const auto parent = path.find_last_of(L"\\/", cut - 1);
  if (parent == std::wstring::npos ||
      GetFileAttributesW((path.substr(0, parent + 1) + L"Civ13.exe").c_str()) == INVALID_FILE_ATTRIBUTES)
    return {};
  const int bytes = WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, path.data(), int(path.size()), nullptr, 0, nullptr, nullptr);
  if (bytes <= 0)
    return {};
  std::string utf8(size_t(bytes), '\0');
  WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, path.data(), int(path.size()), utf8.data(), bytes, nullptr, nullptr);
  return civ13::social::launch_command(utf8);
}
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
  civ13::social::DiscordBackend backend(store.get(), own_launch_command());
#else
  civ13::social::UnavailableBackend backend;
#endif
  civ13::social::SteadyClock clock;
  return int(civ13::social::run_endpoint(*profile, backend, *io, clock,
                                         cancelled));
}
