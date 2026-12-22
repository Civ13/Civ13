// The companion's saved Discord sign-in: a refresh token encrypted with DPAPI
// (CurrentUser) under %LOCALAPPDATA%\Civ13\discord-social. Nothing is logged.
#include "discord_social.hpp"
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <dpapi.h>
#include <fstream>
#include <iterator>
#include <vector>

namespace civ13::social {
namespace {
const wchar_t entropy_text[] = L"civ13-social-signin-v1";
class WindowsTokenStore final : public TokenStore {
public:
  explicit WindowsTokenStore(std::wstring folder) : folder_(std::move(folder)), file_(folder_ + L"\\discord-signin.bin") {}
  std::optional<std::string> load() override {
    std::ifstream in(file_, std::ios::binary);
    if (!in)
      return std::nullopt;
    std::vector<char> sealed((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
    if (sealed.empty() || sealed.size() > 16384)
      return std::nullopt;
    DATA_BLOB input{DWORD(sealed.size()), reinterpret_cast<BYTE *>(sealed.data())}, output{};
    DATA_BLOB extra = entropy();
    if (!CryptUnprotectData(&input, nullptr, &extra, nullptr, nullptr, CRYPTPROTECT_UI_FORBIDDEN, &output))
      return std::nullopt;
    std::string value(reinterpret_cast<char *>(output.pbData), output.cbData);
    SecureZeroMemory(output.pbData, output.cbData);
    LocalFree(output.pbData);
    return value;
  }
  bool save(const std::string &refresh) override {
    if (refresh.empty() || refresh.size() > 4096)
      return false;
    DATA_BLOB input{DWORD(refresh.size()), reinterpret_cast<BYTE *>(const_cast<char *>(refresh.data()))}, output{};
    DATA_BLOB extra = entropy();
    if (!CryptProtectData(&input, L"Civ13 Discord sign-in", &extra, nullptr, nullptr, CRYPTPROTECT_UI_FORBIDDEN, &output))
      return false;
    CreateDirectoryW(folder_.c_str(), nullptr);
    const auto temp = file_ + L".new";
    bool ok = false;
    {
      std::ofstream out(temp, std::ios::binary | std::ios::trunc);
      out.write(reinterpret_cast<char *>(output.pbData), output.cbData);
      ok = bool(out);
    }
    LocalFree(output.pbData);
    ok = ok && MoveFileExW(temp.c_str(), file_.c_str(), MOVEFILE_REPLACE_EXISTING);
    if (!ok)
      DeleteFileW(temp.c_str());
    return ok;
  }
  void erase() noexcept override { DeleteFileW(file_.c_str()); }

private:
  static DATA_BLOB entropy() {
    return {DWORD(sizeof(entropy_text)), reinterpret_cast<BYTE *>(const_cast<wchar_t *>(entropy_text))};
  }
  std::wstring folder_, file_;
};
} // namespace
std::unique_ptr<TokenStore> windows_token_store() {
  wchar_t base[MAX_PATH];
  const DWORD n = GetEnvironmentVariableW(L"LOCALAPPDATA", base, MAX_PATH);
  if (n == 0 || n >= MAX_PATH)
    return nullptr;
  std::wstring folder = std::wstring(base) + L"\\Civ13";
  CreateDirectoryW(folder.c_str(), nullptr);
  // Not social\: that folder beside Civ13.exe is the companion install, replaced
  // on update and removed when the player turns it off.
  return std::make_unique<WindowsTokenStore>(folder + L"\\discord-social");
}
} // namespace civ13::social
