// Team chat through the voice app (voice/team_chat.hpp). A fake SDK lobby
// stands in for Client::SendLobbyMessage and the message-created callback:
// sends are held until the test "runs callbacks", as RunCallbacks would.
#include "../voice/team_chat.hpp"

#include <cstdio>
#include <string>
#include <vector>

using namespace civ13::voice::chat;

static int failures = 0;
static int checks = 0;
static void check(bool ok, const char *what) {
  ++checks;
  if (!ok) {
    ++failures;
    std::printf("FAIL: %s\n", what);
  }
}

// The SDK side: lobby sends wait here until run() delivers their results.
struct FakeLobby {
  struct Sent {
    uint64_t lobby;
    std::string text;
    Session::Done done;
  };
  std::vector<Sent> sent;
  std::vector<std::string> out; // what the launcher would read
  void run(bool ok) {
    auto due = std::move(sent);
    sent.clear();
    for (auto &s : due) s.done(ok);
  }
  Session session() {
    return Session([this](const std::string &line) { out.push_back(line); },
                   [this](uint64_t lobby, const std::string &text, Session::Done done) {
                     sent.push_back({lobby, text, std::move(done)});
                   });
  }
};

static std::string send_command(uint64_t request, std::string_view text) {
  return "send " + std::to_string(request) + " " + base64_encode(text);
}

static void base64_tests() {
  check(base64_encode("") == "", "empty encodes empty");
  check(base64_encode("f") == "Zg==" && base64_encode("fo") == "Zm8=" && base64_encode("foo") == "Zm9v", "RFC 4648 vectors");
  check(base64_decode("Zm9vYmFy") == std::optional<std::string>("foobar"), "decode");
  const std::string bytes = "\xE2\x9C\x93 ok \xF0\x9F\x8E\xB2";
  check(base64_decode(base64_encode(bytes)) == std::optional<std::string>(bytes), "UTF-8 round trip");
  check(!base64_decode("Zm9"), "a bad length is refused");
  check(!base64_decode("Zm9v!A==") && !base64_decode("Z=9v"), "bad digits and padding are refused");
}

static void text_tests() {
  check(valid_text("hold the bridge"), "plain text");
  check(valid_text("caf\xC3\xA9 \xE2\x9C\x93"), "UTF-8 text");
  check(!valid_text("") && !valid_text("   "), "empty and blank lines are refused");
  check(!valid_text("two\nlines") && !valid_text("tab\there") && !valid_text("del\x7F"), "control characters are refused");
  check(!valid_text("bad \xC3"), "cut UTF-8 is refused");
  check(!valid_text("\xC0\xAF") && !valid_text("\xED\xA0\x80"), "overlong and surrogate UTF-8 are refused");
  check(valid_text(std::string(max_chars, 'a')), "1024 characters are allowed");
  check(!valid_text(std::string(max_chars + 1, 'a')), "1025 characters are refused");
  std::string wide;
  for (std::size_t i = 0; i < max_chars; ++i) wide += "\xC3\xA9";
  check(valid_text(wide), "the limit counts characters, not bytes");

  auto f = fit("a\nb\x01" "c", 10);
  check(f.text == "a b c" && !f.shortened, "fit turns control characters into spaces");
  f = fit("ab\xFF" "c", 10);
  check(f.text == "ab?c", "fit replaces bad bytes");
  f = fit(std::string(max_chars + 5, 'x'), max_chars);
  check(f.text.size() == max_chars && f.shortened, "fit cuts long text and says so");
  f = fit("\xC3\xA9\xC3\xA9\xC3\xA9", 2);
  check(f.text == "\xC3\xA9\xC3\xA9" && f.shortened, "fit never splits a character");
}

static void command_tests() {
  auto s = parse_command(send_command(7, "hello"));
  check(s && s->request == 7 && s->text == "hello", "a send command");
  check(parse_command(send_command(7, "hello") + "\r\n").has_value(), "a CRLF line");
  check(!parse_command("send 0 aGk="), "request 0 is refused");
  check(!parse_command("send 07 aGk="), "a leading zero is refused");
  check(!parse_command("send 99999999999999999999 aGk="), "a 20-digit request is refused");
  check(!parse_command("send 1 not-base64"), "bad base64 is refused");
  check(!parse_command("say 1 aGk=") && !parse_command("send 1") && !parse_command("send  aGk="), "other lines are ignored");
  check(!parse_command("send 1 " + std::string(max_command, 'A')), "an oversized line is refused");
}

static void event_tests() {
  check(hello_event() == "C13V 1 hello", "hello");
  check(team_event("") == "C13V 1 team -", "no team");
  check(team_event("GERMAN") == "C13V 1 team " + base64_encode("GERMAN"), "a team");
  check(sent_event(12, true) == "C13V 1 sent 12 1" && sent_event(12, false) == "C13V 1 sent 12 0", "send results");
  Line l{1700000000000ULL, "Hans", "Hold\nthe line", true, true};
  check(line_event(l) == "C13V 1 line 3 1700000000000 " + base64_encode("Hans") + " " + base64_encode("Hold the line"),
        "a line: own and game flags, line breaks flattened");
  l = Line{5, "", std::string(max_chars + 1, 'x'), false, false};
  check(line_event(l) == "C13V 1 line 4 5 " + base64_encode("Player") + " " + base64_encode(std::string(max_chars, 'x')),
        "a long line is cut to 1024 characters and flagged; a nameless author shows as Player");
  l = Line{5, std::string(100, 'n'), "x", false, false};
  check(line_event(l).find(base64_encode(std::string(max_name, 'n')) + " ") != std::string::npos, "names are cut to 64 characters");
}

static void session_tests() {
  FakeLobby fake;
  auto s = fake.session();
  check(fake.out.size() == 1 && fake.out[0] == hello_event(), "the session says hello first");

  // No team lobby yet: lines are ignored and sends refused.
  s.message(100, {1, "A", "early", false, false});
  s.command(send_command(1, "hi"), 0);
  check(fake.out.size() == 2 && fake.out[1] == sent_event(1, false) && fake.sent.empty(), "nothing is sent before a team lobby");

  s.set_lobby(100, "GERMAN");
  check(fake.out.back() == team_event("GERMAN"), "joining the team lobby is reported");
  const auto before = fake.out.size();
  s.set_lobby(100, "GERMAN");
  check(fake.out.size() == before, "the same lobby is not reported twice");

  s.message(100, {2, "Hans", "line one", false, true});
  s.message(200, {3, "Region", "not team", false, false});
  check(fake.out.back() == line_event({2, "Hans", "line one", false, true}) && fake.out.size() == before + 1,
        "team lobby lines reach the launcher; other lobbies' lines do not");

  s.command(send_command(2, "on my way"), 1000);
  check(fake.sent.size() == 1 && fake.sent[0].lobby == 100 && fake.sent[0].text == "on my way" && s.pending() == 1,
        "a send goes to the team lobby");
  fake.run(true);
  check(fake.out.back() == sent_event(2, true) && s.pending() == 0, "Discord's answer is reported");

  s.command(send_command(3, "lost"), 1100);
  fake.run(false);
  check(fake.out.back() == sent_event(3, false), "a failed send is reported");

  s.command(send_command(4, "two\nlines"), 1200);
  check(fake.out.back() == sent_event(4, false) && fake.sent.empty(), "an invalid line is refused without sending");
  s.command(send_command(5, std::string(max_chars + 1, 'a')), 1200);
  check(fake.out.back() == sent_event(5, false) && fake.sent.empty(), "a too-long line is refused");

  // Rate: five sends in any ten seconds (two already used at 1000 and 1100).
  s.command(send_command(6, "a"), 2000);
  s.command(send_command(7, "b"), 2001);
  s.command(send_command(8, "c"), 2002);
  check(fake.sent.size() == 3, "three more sends fit the window");
  s.command(send_command(9, "d"), 2003);
  check(fake.sent.size() == 3 && fake.out.back() == sent_event(9, false), "a sixth send in ten seconds is refused");
  fake.run(true);
  s.command(send_command(10, "e"), 11001);
  check(fake.sent.size() == 1, "the window moves on");
  fake.run(true);

  // At most four sends wait for Discord at once.
  FakeLobby busy;
  auto b = busy.session();
  b.set_lobby(5, "USSR");
  for (uint64_t r = 1; r <= 4; ++r) b.command(send_command(r, "x"), static_cast<int64_t>(r) * 3000);
  b.command(send_command(5, "x"), 15000);
  check(busy.sent.size() == 4 && busy.out.back() == sent_event(5, false), "a fifth waiting send is refused");
  busy.run(true);
  check(b.pending() == 0, "answers free the slots");

  // Leaving the team: lines stop, sends are refused, a late answer still arrives.
  s.command(send_command(11, "late"), 30000);
  s.set_lobby(0, "");
  check(fake.out.back() == team_event(""), "leaving the team lobby is reported");
  s.message(100, {9, "Hans", "after", false, false});
  check(fake.out.back() == team_event(""), "lines from the old lobby stop");
  s.command(send_command(12, "x"), 30001);
  check(fake.out.back() == sent_event(12, false), "sends are refused without a team");
  fake.run(true);
  check(fake.out.back() == sent_event(11, true), "a send already made still reports its result");

  // Switching teams moves to the new lobby.
  s.set_lobby(300, "BRITISH");
  check(fake.out.back() == team_event("BRITISH") && s.lobby() == 300, "a new team lobby is reported");
  s.message(100, {10, "Hans", "old team", false, false});
  check(fake.out.back() == team_event("BRITISH"), "the old team's lobby is no longer read");
  s.set_lobby(300, "");
  check(fake.out.back() == team_event("Team"), "a lobby without a team name shows as Team");

  // Nothing the session emits carries raw text: every field is base64 or a number.
  bool clean = true;
  for (const auto &line : fake.out)
    for (char c : line)
      if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == ' ' || c == '+' ||
            c == '/' || c == '=' || c == '-'))
        clean = false;
  check(clean, "every event is one printable ASCII line");
}

void moderation_tests() {
  check(parse_moderation({}).action == ModerationAction::show, "empty moderation metadata defaults to show");
  check(parse_moderation({{"action", "show"}}).action == ModerationAction::show, "show action");
  check(parse_moderation({{"action", "hide"}, {"reason", "toxicity"}}).action == ModerationAction::hide, "hide action");
  check(parse_moderation({{"action", "blur"}}).action == ModerationAction::blur, "blur action");
  auto rep = parse_moderation({{"action", "replace"}, {"replacement", "Be kind!"}, {"severity", "medium"}});
  check(rep.action == ModerationAction::replace && rep.replacement == "Be kind!" && rep.severity == "medium",
        "replace action carries replacement and severity");
  check(parse_moderation({{"action", "unknown_future"}}).action == ModerationAction::show,
        "unknown moderation action falls back to show");

  // Hidden and blurred mod events never carry raw message text.
  check(mod_event(77, ModerationAction::hide, {100, "Hans", "bad text", false, false}) ==
            "C13V 1 mod 77 hide 0 100 " + base64_encode("Hans") + " -",
        "hide mod event omits text");
  check(mod_event(78, ModerationAction::blur, {101, "Hans", "bad text", false, false}) ==
            "C13V 1 mod 78 blur 0 101 " + base64_encode("Hans") + " -",
        "blur mod event omits text");
  check(mod_event(79, ModerationAction::replace, {102, "Hans", "Be kind!", false, true}) ==
            "C13V 1 mod 79 replace 2 102 " + base64_encode("Hans") + " " + base64_encode("Be kind!"),
        "replace mod event carries replacement text");

  FakeLobby fake;
  auto s = fake.session();
  s.set_lobby(100, "GERMAN");
  const auto base = fake.out.size();
  // Created hidden message is suppressed.
  s.message(100, 10, {50, "Hans", "toxic", false, false}, parse_moderation({{"action", "hide"}}));
  check(fake.out.size() == base, "hidden created message is suppressed");
  // Created replaced message substitutes replacement text.
  s.message(100, 11, {51, "Hans", "toxic", false, false},
            parse_moderation({{"action", "replace"}, {"replacement", "Censored"}}));
  check(fake.out.back() == line_event({51, "Hans", "Censored", false, false}), "replaced created message");
  // Created blurred message emits mod event with no raw text.
  s.message(100, 12, {52, "Hans", "secret", false, false}, parse_moderation({{"action", "blur"}}));
  check(fake.out.back() == mod_event(12, ModerationAction::blur, {52, "Hans", "", false, false}),
        "blurred created message emits mod blur");
  // Updated message (moderation decision or content edit) emits mod event.
  s.message_updated(100, 13, {53, "Hans", "original", false, false}, parse_moderation({{"action", "hide"}}));
  check(fake.out.back() == mod_event(13, ModerationAction::hide, {53, "Hans", "", false, false}),
        "updated hide emits mod hide");
  s.message_updated(100, 13, {53, "Hans", "edited clean", false, false}, parse_moderation({}));
  check(fake.out.back() == mod_event(13, ModerationAction::show, {53, "Hans", "edited clean", false, false}),
        "edited message with cleared metadata emits mod show");
  // Updates for other lobbies or id 0 are ignored.
  const auto before_ignored = fake.out.size();
  s.message_updated(200, 14, {54, "Other", "x", false, false}, parse_moderation({{"action", "hide"}}));
  s.message_updated(100, 0, {54, "Hans", "x", false, false}, parse_moderation({{"action", "hide"}}));
  check(fake.out.size() == before_ignored, "other lobby and zero id updates are ignored");
}

int main() {
  base64_tests();
  text_tests();
  command_tests();
  event_tests();
  session_tests();
  moderation_tests();
  std::printf("team-chat-tests: %d checks, %d failures\n", checks, failures);
  return failures == 0 ? 0 : 1;
}
