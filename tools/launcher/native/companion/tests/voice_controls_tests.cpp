// Launcher voice controls through the voice app (voice/voice_controls.hpp):
// the --chat 2 lines, command parsing, settings dispatched to a fake SDK
// client, speaking lines, token errors and exit codes. No SDK, DLL or network.
#include "../voice/voice_controls.hpp"
#include "../voice/region_voice.hpp"

#include <cstdio>
#include <string>
#include <vector>

using namespace civ13::voice;
using namespace civ13::voice::controls;

static int failures = 0;
static int checks = 0;
static void check(bool ok, const char *what) {
  ++checks;
  if (!ok) {
    ++failures;
    std::printf("FAIL: %s\n", what);
  }
}

// Stands in for sdk::Client's client-wide controls.
struct FakeClient {
  std::vector<std::string> calls;
  void SetSelfMuteAll(bool on) { calls.push_back(std::string("mute ") + (on ? "1" : "0")); }
  void SetSelfDeafAll(bool on) { calls.push_back(std::string("deaf ") + (on ? "1" : "0")); }
  void SetOutputVolume(int v) { calls.push_back("volume " + std::to_string(v)); }
};

// Stands in for sdk::Call for the team call's deaf state.
struct FakeCall {
  bool ptt = false, deaf = false;
  std::vector<uint64_t> participants;
  std::vector<std::pair<uint64_t, float>> volumes;
  void SetPTTActive(bool on) { ptt = on; }
  void SetSelfDeaf(bool d) { deaf = d; }
  void SetLocalMute(uint64_t, bool) {}
  void SetParticipantVolume(uint64_t who, float v) { volumes.push_back({who, v}); }
  std::vector<uint64_t> GetParticipants() { return participants; }
};

static void commands() {
  check(parse_command("mute 1")->kind == Kind::mute && parse_command("mute 1")->value == 1, "mute on");
  check(parse_command("mute 0")->value == 0, "mute off");
  check(parse_command("deafen 1")->kind == Kind::deafen && parse_command("deafen 1\r")->value == 1, "deafen, CRLF tolerated");
  check(parse_command("volume 0")->value == 0 && parse_command("volume 200")->value == 200 &&
            parse_command("volume 85")->kind == Kind::volume,
        "volume 0 to 200");
  check(parse_command("leave")->kind == Kind::leave && parse_command("retry")->kind == Kind::retry, "leave and retry");
  for (const char *bad : {"mute", "mute 2", "mute yes", "deafen ", "volume 201", "volume -1", "volume 050", "volume",
                          "volume 1000", "leave now", "send 1 aGk=", "", "MUTE 1"})
    check(!parse_command(bad), bad);
}

static void lines() {
  check(state_event(State::waiting) == "C13V 2 voice waiting", "waiting");
  check(state_event(State::connected) == "C13V 2 voice connected", "connected");
  check(state_event(State::left) == "C13V 2 voice left", "left");
  check(settings_event(true, false, 150) == "C13V 2 settings 1 0 150", "settings");
  check(speaking_event(0, false, true, "Val") == "C13V 2 speaking 0 r 1 VmFs", "you, region, talking");
  check(speaking_event(3, true, false, "") == "C13V 2 speaking 3 t 0 UGxheWVy", "a nameless speaker shows as Player");
  check(speaking_event(1, false, true, "a\nb") == "C13V 2 speaking 1 r 1 " + chat::base64_encode("a b"), "names lose control characters");
  check(error_event("token_unreachable", "no answer") == "C13V 2 error token_unreachable " + chat::base64_encode("no answer"),
        "error line");
  check(error_event("discord", std::string(500, 'x')).size() < 300, "error text is short");
  // Team chat keeps its lines and gains the version the launcher asked for.
  check(chat::hello_event(2) == "C13V 2 hello" && chat::hello_event() == "C13V 1 hello", "hello per version");
  check(chat::sent_event(5, true, 2) == "C13V 2 sent 5 1" && chat::team_event("", 2) == "C13V 2 team -", "chat lines per version");
  std::vector<std::string> out;
  chat::Session v1([&](const std::string &l) { out.push_back(l); }, [](uint64_t, const std::string &, chat::Session::Done) {});
  chat::Session v2([&](const std::string &l) { out.push_back(l); }, [](uint64_t, const std::string &, chat::Session::Done) {}, 2);
  v2.set_lobby(20, "GERMAN");
  v2.command("send 1 aGk=", 0);
  check(out.size() == 3 && out[0] == "C13V 1 hello" && out[1] == "C13V 2 hello" && out[2].rfind("C13V 2 team ", 0) == 0,
        "an older launcher still gets version 1 lines; the send waits for Discord");
}

static void settings() {
  FakeClient client;
  Settings s;
  check(!s.apply(Command{Kind::mute, 0}, client) && client.calls.empty(), "no change, no SDK call");
  check(s.apply(Command{Kind::mute, 1}, client) && s.muted && client.calls.back() == "mute 1", "mute reaches SetSelfMuteAll");
  check(s.apply(Command{Kind::deafen, 1}, client) && s.deafened && client.calls.back() == "deaf 1", "deafen reaches SetSelfDeafAll");
  check(s.apply(Command{Kind::volume, 40}, client) && s.volume == 40 && client.calls.back() == "volume 40",
        "volume reaches SetOutputVolume");
  check(!s.apply(Command{Kind::leave, 0}, client) && !s.apply(Command{Kind::retry, 0}, client) && client.calls.size() == 3,
        "leave and retry are not settings");
  check(s.event() == "C13V 2 settings 1 1 40", "settings line");
  client.calls.clear();
  s.reapply(client);
  check(client.calls == std::vector<std::string>{"mute 1", "deaf 1", "volume 40"}, "a new call gets the same settings");
  client.calls.clear();
  Settings fresh;
  fresh.reapply(client);
  check(client.calls.empty(), "defaults are left to Discord");

  // Lifting deafen restores the team call's own deaf state.
  FakeCall team;
  region::CallMixState mix{region::LobbyKind::team, "GERMAN"};
  mix.initialize(team);
  team.deaf = false; // SetSelfDeafAll(false) may have cleared it
  mix.restore(team);
  check(team.deaf, "a radio the game keeps closed stays deaf after undeafen");
  region::GameState state;
  state.ready = 1;
  state.speak = true;
  state.team = "GERMAN";
  mix.apply(team, state, 1000, 1000);
  team.deaf = true;
  mix.restore(team);
  check(!team.deaf && mix.hears(42), "an open radio is heard again after undeafen");
}

static void speakers() {
  Speakers who(100);
  auto line = who.update(10, false, 100, true, false, "Val");
  check(line && *line == speaking_event(0, false, true, "Val"), "you talking, always shown");
  check(!who.update(10, false, 100, true, false, "Val"), "no repeat");
  check(!who.update(10, false, 7, true, false, "Hidden"), "a region player out of sight is never shown");
  line = who.update(10, false, 8, true, true, "Hans");
  check(line && *line == speaking_event(1, false, true, "Hans"), "the first other speaker is 1");
  line = who.update(20, true, 9, true, true, "Fritz");
  check(line && *line == speaking_event(2, true, true, "Fritz"), "team radio speaker");
  line = who.update(10, false, 8, false, true, "");
  check(line && *line == speaking_event(1, false, false, "Hans"), "stopping keeps the name");
  line = who.update(10, false, 8, true, true, "Hans");
  check(line && *line == speaking_event(1, false, true, "Hans"), "the same player keeps the same id");
  line = who.quiet(10, 8);
  check(line && *line == speaking_event(1, false, false, "Hans") && !who.quiet(10, 8), "out of sight goes quiet once");
  auto cleared = who.clear_lobby(20);
  check(cleared.size() == 1 && cleared[0] == speaking_event(2, true, false, "Fritz"), "leaving the radio clears its speakers");
  check(who.shown().size() == 1 && who.any(), "you are still shown");
  cleared = who.clear_all();
  check(cleared.size() == 1 && !who.any(), "disconnect clears everyone");

  // Region audibility comes from what the mixer applied.
  FakeCall region_call;
  region_call.participants = {8, 7};
  region::CallMixState mix{region::LobbyKind::region};
  region::GameState state;
  state.ready = 1;
  state.speak = true;
  state.hear[8] = 50;
  mix.apply(region_call, state, 1000, 1000);
  check(mix.hears(8) && !mix.hears(7) && !mix.hears(99), "only players in sight are heard");
}

static void tokens() {
  TokenHealth health;
  check(!health.record(Fetch::unreachable) && !health.record(Fetch::unreachable), "two failures stay quiet");
  auto line = health.record(Fetch::unreachable);
  check(line && line->rfind("C13V 2 error token_unreachable ", 0) == 0 && health.failing(), "the third is reported");
  check(!health.record(Fetch::unreachable), "once per streak");
  health.retry();
  line = health.record(Fetch::refused, 403);
  check(line && *line == error_event("token_refused", "HTTP 403"), "after retry the next failure is reported at once");
  check(!health.record(Fetch::pending) && !health.failing(), "a not-ready answer ends the streak");
  health.record(Fetch::unreadable);
  health.record(Fetch::unreadable);
  line = health.record(Fetch::unreadable);
  check(line && line->rfind("C13V 2 error token_refused ", 0) == 0, "an unreadable answer counts as refused");
  check(!health.record(Fetch::token) && !health.failing(), "a token clears it");
  check(classify_status(0) == Fetch::unreachable && classify_status(200) == Fetch::token &&
            classify_status(202) == Fetch::token && classify_status(403) == Fetch::refused &&
            classify_status(500) == Fetch::refused,
        "HTTP status");
}

static void exits() {
  check(static_cast<int>(AppExit::closed) == 0 && static_cast<int>(AppExit::arguments) == 2 &&
            static_cast<int>(AppExit::game_gone) == 7 && static_cast<int>(AppExit::sdk_missing) == 8,
        "exit codes the launcher maps (VoiceControl.cs)");
}

int main() {
  commands();
  lines();
  settings();
  speakers();
  tokens();
  exits();
  std::printf("voice-controls-tests: %d checks, %d failures\n", checks, failures);
  return failures == 0 ? 0 : 1;
}
