#pragma once
// Team chat through the voice app (civ13-voice.exe --chat 1). Portable rules
// only: no SDK types, so tests/team_chat_tests.cpp checks all of it offline
// with a fake lobby sender standing in for Client::SendLobbyMessage.
//
// The launcher starts the voice app with --chat 1 only when
// voice\civ13-voice.json declares {"schema":1,"team_chat":1}; older launchers
// never pass it and older voice apps never get it, so both keep working.
//
// Protocol, version 1, one line each, text fields standard base64 of UTF-8:
//   voice app -> launcher (stdout; every other stdout line is a status line):
//     C13V 1 hello
//     C13V 1 team <name>|-            the team lobby joined, or none
//     C13V 1 line <flags> <sent ms> <name> <text>
//                                     flags: 1 own, 2 from the game, 4 shortened
//     C13V 1 sent <request> <0|1>     the result of one send
//   launcher -> voice app (stdin, after the voice key line):
//     send <request> <text>           request: 1 to 2^63, text 1 to 1024 characters
// Message text never reaches a status line or a log.
#include <cstdint>
#include <deque>
#include <functional>
#include <map>
#include <memory>
#include <optional>
#include <string>
#include <string_view>

namespace civ13::voice::chat {

constexpr int version = 1;
constexpr std::size_t max_chars = 1024;   // Unicode characters per line
constexpr std::size_t max_name = 64;      // characters of a display or team name
constexpr std::size_t max_command = 8192; // bytes of one stdin command line
constexpr std::size_t max_pending = 4;    // sends waiting for Discord
constexpr int64_t send_window_ms = 10000; // at most send_window_count sends per window
constexpr std::size_t send_window_count = 5;

enum Flags : unsigned { own = 1, game = 2, shortened = 4 };
enum class ModerationAction { show, hide, blur, replace };

struct ModerationDecision {
  ModerationAction action = ModerationAction::show;
  std::string replacement;
  std::string reason;
  std::string severity;
};

inline constexpr const char *moderated_placeholder = "[Message hidden by moderation]";

inline ModerationDecision parse_moderation(const std::map<std::string, std::string> &metadata) {
  ModerationDecision out;
  if (auto it = metadata.find("action"); it != metadata.end()) {
    if (it->second == "hide") out.action = ModerationAction::hide;
    else if (it->second == "blur") out.action = ModerationAction::blur;
    else if (it->second == "replace") out.action = ModerationAction::replace;
    else out.action = ModerationAction::show; // "show" or unknown falls back to show
  }
  if (auto it = metadata.find("replacement"); it != metadata.end()) out.replacement = it->second;
  if (auto it = metadata.find("reason"); it != metadata.end()) out.reason = it->second;
  if (auto it = metadata.find("severity"); it != metadata.end()) out.severity = it->second;
  return out;
}

inline const char *moderation_action_name(ModerationAction action) {
  switch (action) {
  case ModerationAction::hide: return "hide";
  case ModerationAction::blur: return "blur";
  case ModerationAction::replace: return "replace";
  default: return "show";
  }
}

inline std::string base64_encode(std::string_view in) {
  static constexpr char digits[] =
      "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  std::string out;
  out.reserve((in.size() + 2) / 3 * 4);
  for (std::size_t i = 0; i < in.size(); i += 3) {
    const uint32_t a = static_cast<unsigned char>(in[i]);
    const uint32_t b = i + 1 < in.size() ? static_cast<unsigned char>(in[i + 1]) : 0;
    const uint32_t c = i + 2 < in.size() ? static_cast<unsigned char>(in[i + 2]) : 0;
    const uint32_t n = (a << 16) | (b << 8) | c;
    out.push_back(digits[(n >> 18) & 63]);
    out.push_back(digits[(n >> 12) & 63]);
    out.push_back(i + 1 < in.size() ? digits[(n >> 6) & 63] : '=');
    out.push_back(i + 2 < in.size() ? digits[n & 63] : '=');
  }
  return out;
}

inline std::optional<std::string> base64_decode(std::string_view in) {
  if (in.size() % 4 != 0) return std::nullopt;
  auto digit = [](char c) -> int {
    if (c >= 'A' && c <= 'Z') return c - 'A';
    if (c >= 'a' && c <= 'z') return c - 'a' + 26;
    if (c >= '0' && c <= '9') return c - '0' + 52;
    if (c == '+') return 62;
    if (c == '/') return 63;
    return -1;
  };
  std::string out;
  for (std::size_t i = 0; i < in.size(); i += 4) {
    int v[4];
    int pad = 0;
    for (std::size_t j = 0; j < 4; ++j) {
      const char c = in[i + j];
      if (c == '=') {
        if (i + 4 != in.size() || j < 2) return std::nullopt;
        v[j] = 0;
        ++pad;
      } else {
        if (pad) return std::nullopt;
        v[j] = digit(c);
        if (v[j] < 0) return std::nullopt;
      }
    }
    const uint32_t n = (static_cast<uint32_t>(v[0]) << 18) | (static_cast<uint32_t>(v[1]) << 12) |
                       (static_cast<uint32_t>(v[2]) << 6) | static_cast<uint32_t>(v[3]);
    out.push_back(static_cast<char>((n >> 16) & 0xff));
    if (pad < 2) out.push_back(static_cast<char>((n >> 8) & 0xff));
    if (pad < 1) out.push_back(static_cast<char>(n & 0xff));
  }
  return out;
}

// One UTF-8 character starting at s[i]: its length in bytes and code point,
// or 0 for an invalid, overlong or surrogate sequence.
inline std::size_t utf8_char(std::string_view s, std::size_t i, uint32_t &cp) {
  const auto at = [&](std::size_t k) { return static_cast<unsigned char>(s[k]); };
  const unsigned char c = at(i);
  std::size_t n;
  if (c < 0x80) { cp = c; return 1; }
  if (c >= 0xC2 && c <= 0xDF) { n = 2; cp = c & 0x1F; }
  else if (c >= 0xE0 && c <= 0xEF) { n = 3; cp = c & 0x0F; }
  else if (c >= 0xF0 && c <= 0xF4) { n = 4; cp = c & 0x07; }
  else return 0;
  if (i + n > s.size()) return 0;
  for (std::size_t k = 1; k < n; ++k) {
    if ((at(i + k) & 0xC0) != 0x80) return 0;
    cp = (cp << 6) | (at(i + k) & 0x3F);
  }
  if ((n == 3 && cp < 0x800) || (n == 4 && (cp < 0x10000 || cp > 0x10FFFF)) ||
      (cp >= 0xD800 && cp <= 0xDFFF))
    return 0;
  return n;
}

constexpr bool control(uint32_t cp) { return cp < 0x20 || (cp >= 0x7F && cp < 0xA0); }

// A line the launcher may send: valid UTF-8, 1 to max_chars characters, no
// control characters, and not only spaces.
inline bool valid_text(std::string_view s) {
  std::size_t chars = 0;
  bool visible = false;
  for (std::size_t i = 0; i < s.size();) {
    uint32_t cp = 0;
    const std::size_t n = utf8_char(s, i, cp);
    if (n == 0 || control(cp) || ++chars > max_chars) return false;
    if (cp != ' ') visible = true;
    i += n;
  }
  return visible;
}

struct Fitted {
  std::string text;
  bool shortened = false;
};

// Text from Discord made safe to show: bad bytes become '?', control
// characters (line breaks included) become spaces, at most `limit` characters.
inline Fitted fit(std::string_view s, std::size_t limit) {
  Fitted out;
  std::size_t chars = 0;
  for (std::size_t i = 0; i < s.size();) {
    if (chars == limit) { out.shortened = true; break; }
    uint32_t cp = 0;
    const std::size_t n = utf8_char(s, i, cp);
    if (n == 0) { out.text.push_back('?'); ++i; }
    else {
      if (control(cp)) out.text.push_back(' ');
      else out.text.append(s.substr(i, n));
      i += n;
    }
    ++chars;
  }
  return out;
}

struct Line {
  uint64_t sent_ms = 0;
  std::string name;
  std::string text;
  bool own = false;
  bool from_game = false;
};

// v: the protocol version the launcher asked for (--chat 1 or 2); version 2
// carries the same team chat lines (voice_controls.hpp adds the rest).
inline std::string prefix(int v = version) { return "C13V " + std::to_string(v) + " "; }
inline std::string hello_event(int v = version) { return prefix(v) + "hello"; }
inline std::string team_event(std::string_view team, int v = version) {
  return prefix(v) + "team " + (team.empty() ? std::string("-") : base64_encode(fit(team, max_name).text));
}
inline std::string line_event(const Line &line, int v = version) {
  auto name = fit(line.name, max_name);
  if (name.text.empty()) name.text = "Player";
  const auto text = fit(line.text, max_chars);
  const unsigned flags = (line.own ? own : 0) | (line.from_game ? game : 0) | (text.shortened ? shortened : 0);
  return prefix(v) + "line " + std::to_string(flags) + " " + std::to_string(line.sent_ms) + " " +
         base64_encode(name.text) + " " + base64_encode(text.text);
}
// Server-side moderation or content edit update for one lobby message id:
//   C13V <v> mod <id> <show|hide|blur|replace> <flags> <sent ms> <name> <text|->
// Hidden and blurred updates carry "-" so unmoderated text never crosses stdout.
inline std::string mod_event(uint64_t id, ModerationAction action, const Line &line, int v = version) {
  auto name = fit(line.name, max_name);
  if (name.text.empty()) name.text = "Player";
  const bool send_text = action == ModerationAction::show || action == ModerationAction::replace;
  const auto text = send_text ? fit(line.text, max_chars) : Fitted{};
  const unsigned flags = (line.own ? own : 0) | (line.from_game ? game : 0) | (text.shortened ? shortened : 0);
  return prefix(v) + "mod " + std::to_string(id) + " " + moderation_action_name(action) + " " +
         std::to_string(flags) + " " + std::to_string(line.sent_ms) + " " +
         base64_encode(name.text) + " " + (send_text ? base64_encode(text.text) : std::string("-"));
}
inline std::string sent_event(uint64_t request, bool ok, int v = version) {
  return prefix(v) + "sent " + std::to_string(request) + " " + (ok ? "1" : "0");
}

struct Send {
  uint64_t request = 0;
  std::string text;
};

// "send <request> <base64 text>"; anything else is ignored.
inline std::optional<Send> parse_command(std::string_view line) {
  while (!line.empty() && (line.back() == '\r' || line.back() == '\n')) line.remove_suffix(1);
  if (line.size() > max_command || line.substr(0, 5) != "send ") return std::nullopt;
  line.remove_prefix(5);
  const auto space = line.find(' ');
  if (space == std::string_view::npos || space == 0 || space > 19) return std::nullopt;
  uint64_t request = 0;
  for (char c : line.substr(0, space)) {
    if (c < '0' || c > '9') return std::nullopt;
    request = request * 10 + static_cast<uint64_t>(c - '0');
  }
  if (request == 0 || request > (uint64_t{1} << 63) || line[0] == '0') return std::nullopt;
  auto text = base64_decode(line.substr(space + 1));
  if (!text) return std::nullopt;
  return Send{request, std::move(*text)};
}

// One voice app's team chat: which team lobby it is in, which lobby lines the
// launcher sees, and how fast it may send. Runs on the voice app's main
// thread; the SDK's callbacks run there too (RunCallbacks).
class Session {
public:
  using Emit = std::function<void(const std::string &)>;
  using Done = std::function<void(bool)>;
  using Sender = std::function<void(uint64_t lobby, const std::string &text, Done done)>;

  Session(Emit emit, Sender sender, int protocol = version)
      : emit_(std::move(emit)), sender_(std::move(sender)), protocol_(protocol) {
    emit_(hello_event(protocol_));
  }

  uint64_t lobby() const { return lobby_; }
  std::size_t pending() const { return *pending_; }

  // The team lobby the voice app is in now (0 and "" for none).
  void set_lobby(uint64_t lobby, const std::string &team) {
    if (lobby == 0) {
      if (lobby_ == 0) return;
      lobby_ = 0;
      team_.clear();
      emit_(team_event("", protocol_));
      return;
    }
    if (lobby == lobby_ && team == team_) return;
    lobby_ = lobby;
    team_ = team;
    emit_(team_event(team.empty() ? std::string("Team") : team, protocol_));
  }

  // A created message from the SDK. Only lines in the current team lobby go
  // to the launcher; region lobby text and DMs never do.
  void message(uint64_t lobby, const Line &line) {
    if (lobby == 0 || lobby != lobby_) return;
    emit_(line_event(line, protocol_));
  }

  // A created message with server-side moderation_metadata evaluated.
  // Hidden messages are suppressed; blurred messages emit a mod event with no
  // raw text; replaced messages substitute the replacement text.
  void message(uint64_t lobby, uint64_t id, const Line &line, const ModerationDecision &mod) {
    if (lobby == 0 || lobby != lobby_) return;
    if (mod.action == ModerationAction::hide) return;
    Line eff = line;
    if (mod.action == ModerationAction::replace)
      eff.text = mod.replacement.empty() ? std::string(moderated_placeholder) : mod.replacement;
    if (mod.action == ModerationAction::blur) {
      if (id != 0) emit_(mod_event(id, ModerationAction::blur, eff, protocol_));
      return;
    }
    emit_(line_event(eff, protocol_));
  }

  // A MessageUpdatedCallback from the SDK (moderation_metadata applied, or
  // message content edited and metadata cleared for re-moderation).
  void message_updated(uint64_t lobby, uint64_t id, const Line &line, const ModerationDecision &mod) {
    if (lobby == 0 || lobby != lobby_ || id == 0) return;
    Line eff = line;
    if (mod.action == ModerationAction::replace)
      eff.text = mod.replacement.empty() ? std::string(moderated_placeholder) : mod.replacement;
    emit_(mod_event(id, mod.action, eff, protocol_));
  }

  // One stdin command. Refusals answer at once with "sent <request> 0".
  void command(std::string_view raw, int64_t now_ms) {
    auto send = parse_command(raw);
    if (!send) return;
    while (!sent_at_.empty() && now_ms - sent_at_.front() >= send_window_ms) sent_at_.pop_front();
    if (lobby_ == 0 || !valid_text(send->text) || *pending_ >= max_pending ||
        sent_at_.size() >= send_window_count) {
      emit_(sent_event(send->request, false, protocol_));
      return;
    }
    sent_at_.push_back(now_ms);
    ++*pending_;
    auto pending = pending_;
    auto emit = emit_;
    const uint64_t request = send->request;
    const int protocol = protocol_;
    sender_(lobby_, send->text, [pending, emit, request, protocol](bool ok) {
      if (*pending) --*pending;
      emit(sent_event(request, ok, protocol));
    });
  }

private:
  Emit emit_;
  Sender sender_;
  int protocol_;
  uint64_t lobby_ = 0;
  std::string team_;
  std::deque<int64_t> sent_at_;
  std::shared_ptr<std::size_t> pending_ = std::make_shared<std::size_t>(0);
};

} // namespace civ13::voice::chat
