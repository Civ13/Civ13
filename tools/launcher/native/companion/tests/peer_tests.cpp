#include "../peer.hpp"
#include <iostream>
#include <source_location>
#include <stdexcept>
#include <thread>
#include <tuple>
using namespace civ13::social;
namespace {
int assertions = 0;
void check(bool value,
           std::source_location at = std::source_location::current()) {
  ++assertions;
  if (!value)
    throw std::runtime_error("native peer assertion " +
                             std::to_string(assertions) + " at line " +
                             std::to_string(at.line()));
}
struct Fake final : Backend {
  int starts = 0, publishes = 0, clears = 0, stops = 0, pumps = 0;
  uint64_t application = 0;
  Activity activity;
  bool available = true, live = false;
  std::optional<Result> result;
  std::optional<std::string> joined;
  int takes = 0;
  // Social extension: off unless a test turns it on.
  bool social_ok = false;
  std::vector<uint8_t> modes;
  std::vector<std::tuple<uint64_t, std::string, uint64_t>> sent;
  std::vector<SocialEvent> social_out;
  int social_takes = 0;
  bool social(uint8_t mode) override {
    modes.push_back(mode);
    return social_ok;
  }
  bool send_dm(uint64_t to, const std::string &text, uint64_t request) override {
    sent.emplace_back(to, text, request);
    return true;
  }
  std::optional<SocialEvent> take_social() override {
    ++social_takes;
    if (social_out.empty())
      return std::nullopt;
    auto e = social_out.front();
    social_out.erase(social_out.begin());
    return e;
  }
  std::optional<std::string> take_join() override {
    ++takes;
    auto j = std::move(joined);
    joined.reset();
    return j;
  }
  bool start(uint64_t id) override {
    ++starts;
    application = id;
    live = available;
    return available;
  }
  bool publish(const Activity &a) override {
    ++publishes;
    activity = a;
    return available;
  }
  std::optional<Result> pump() override {
    ++pumps;
    auto r = result;
    result.reset();
    return r;
  }
  void clear() noexcept override { ++clears; }
  void stop() noexcept override {
    if (live) {
      ++stops;
      live = false;
    }
  }
};
Profile profile() { return {"ValZarGaming", "18446744073709551615", 1714}; }
Frame hello(uint64_t id = 1) {
  return {Op::hello, id, profile_bytes(profile())};
}
Frame publish(uint64_t id = 2) { return {Op::publish, id, {1, 1, 'D', 'S'}}; }
void send(Peer &p, Frame f, int64_t now = 0) {
  auto b = encode(f);
  p.feed(b, now);
}
void ready(Peer &p) {
  send(p, hello());
  check(p.output().has_value());
  check(p.output()->op == Op::ready);
  check(p.output()->payload == hello().payload);
  p.acknowledge_output();
}
void profiles_and_text() {
  check(application_id(profile()) == UINT64_MAX);
  for (auto s : {"", "0", "00", "01", "+1", "1.0", "1e3", " 1",
                 "18446744073709551616"}) {
    auto v = profile();
    v.application = s;
    check(!valid_profile(v));
  }
  for (auto host : {"Civ13.com", "ValZarGaming"})
    for (uint16_t port : {uint16_t(1714), uint16_t(1715)})
      check(valid_profile({host, "42", port}));
  check(!valid_profile({"other", "42", 1714}));
  check(!valid_profile({"Civ13.com", "42", 1716}));
  check(valid_activity({"Civ13", "playing"}));
  check(valid_activity({"\xc3\xa9", "\xf0\x9f\x8c\x8d"}));
  for (auto s : {std::string(), std::string(97, 'a'), std::string("\xc0\xaf"),
                 std::string("\xed\xa0\x80"), std::string("\xf4\x90\x80\x80"),
                 std::string("\xe2\x82"), std::string("\xc2\x85"),
                 std::string("a\nb"), std::string("a\0b", 3)})
    check(!valid_activity({s, "S"}));
  check(valid_activity({std::string(96, 'a'), std::string(96, 's')}));
}
void framing() {
  auto stop = encode({Op::stop, 1, {}});
  const std::vector<uint8_t> golden{'C', '1', '3', 'S', 1, 7, 0, 0, 1, 0,
                                    0,   0,   0,   0,   0, 0, 0, 0, 0, 0};
  check(stop == golden);
  auto h = encode(hello());
  for (size_t cut = 0; cut <= h.size(); ++cut) {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    p.feed(std::span(h).first(cut), 0);
    p.feed(std::span(h).subspan(cut), 0);
    check(!p.closed());
    check(sdk.starts == 1);
    check(p.output()->payload == hello().payload);
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    for (auto b : h)
      p.feed(std::span(&b, 1), 0);
    check(sdk.starts == 1);
    check(p.output()->op == Op::ready);
  }
  for (size_t at : {size_t(0), size_t(4), size_t(5), size_t(6), size_t(7),
                    size_t(8), size_t(16), size_t(17)}) {
    auto bad = h;
    bad[at] = at == 5                 ? uint8_t(10)
              : (at == 8 || at == 16) ? uint8_t(0)
                                      : uint8_t(bad[at] + 1);
    if (at == 17)
      bad[at] = 2;
    Fake sdk;
    Peer p(profile(), sdk, 0);
    p.feed(bad, 0);
    check(p.closed());
    check(sdk.starts == 0);
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    std::vector<uint8_t> big(277);
    p.feed(big, 0);
    check(p.closed());
    check(sdk.starts == 0);
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    auto f = hello();
    f.payload.back() = '4';
    send(p, f);
    check(p.closed());
    check(sdk.starts == 0);
  }
}
void lifecycle() {
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, publish());
    check(sdk.publishes == 1);
    check(sdk.activity.details == "D");
    sdk.result = Result::accepted;
    p.tick(1);
    check(p.output()->id == 2);
    check(p.output()->payload == std::vector<uint8_t>{0});
    p.acknowledge_output();
    send(p, {Op::clear, 3, {}}, 1);
    check(sdk.clears == 1);
    send(p, publish(4), 1);
    check(sdk.publishes == 2);
    send(p, {Op::stop, 5, {}}, 1);
    check(p.closed());
    check(sdk.stops == 1);
    p.close();
    check(sdk.stops == 1);
  }
  for (auto result : {Result::unavailable, Result::failed}) {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, publish());
    sdk.result = result;
    p.tick(1);
    check(p.output()->payload == std::vector<uint8_t>{uint8_t(result)});
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    send(p, hello());
    send(p, {Op::clear, 2, {}});
    check(sdk.publishes == 0);
    check(sdk.clears == 1);
    p.acknowledge_output();
    send(p, publish(3));
    check(sdk.publishes == 1);
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, publish());
    send(p, {Op::clear, 3, {}});
    check(p.closed());
    sdk.result = Result::accepted;
    p.tick(1);
    check(!p.output());
    check(sdk.stops == 1);
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, publish());
    sdk.result = Result::accepted;
    p.tick(1);
    send(p, {Op::clear, 3, {}}, 1);
    check(p.closed());
    check(!p.output());
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    send(p, hello());
    send(p, publish());
    check(p.closed());
    check(sdk.publishes == 0);
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, publish());
    send(p, publish(3));
    check(p.closed());
    check(sdk.publishes == 1);
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, {Op::pulse, 1, {}});
    check(p.closed());
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, hello(2));
    check(p.closed());
    check(sdk.starts == 1);
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, {Op::ready, 2, {}});
    check(p.closed());
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, {Op::pulse, 2, {1}});
    check(p.closed());
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    auto f = publish();
    f.payload[0] = 96;
    send(p, f);
    check(p.closed());
    check(sdk.publishes == 0);
  }
  {
    Fake sdk;
    sdk.available = false;
    Peer p(profile(), sdk, 0);
    send(p, hello());
    check(p.closed());
    check(!p.output());
  }
}
void clocks_and_owner() {
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    p.tick(2999);
    check(!p.closed());
    p.tick(3000);
    check(p.closed());
    check(sdk.starts == 0);
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    p.tick(4999);
    check(!p.closed());
    p.tick(5000);
    check(p.closed());
    check(sdk.stops == 1);
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, {Op::pulse, 2, {}}, 4999);
    p.tick(9998);
    check(!p.closed());
    p.tick(9999);
    check(p.closed());
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 10);
    p.tick(9);
    check(p.closed());
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    bool rejected = false;
    std::thread t([&] {
      try {
        p.tick(0);
      } catch (const std::logic_error &) {
        rejected = true;
      }
    });
    t.join();
    check(rejected);
    check(sdk.starts == 0);
  }
}
Activity joinable() {
  Activity a{"Playing Civ13", "NOMADS_GAIA on civ13.com"};
  a.party = "civ13-official-1714";
  a.join = R"({"v":1,"target":"official-1714"})";
  a.party_size = 12;
  a.party_max = 13;
  return a;
}
Frame publish_join(uint64_t id, const Activity &a = joinable()) {
  return {Op::publish_join, id, join_activity_bytes(a)};
}
void joins() {
  // Field rules: party and join together, printable ASCII, room in the party.
  check(valid_activity(joinable()));
  for (auto change : {+[](Activity &a) { a.join.clear(); },
                      +[](Activity &a) { a.party.clear(); },
                      +[](Activity &a) { a.party = std::string(33, 'p'); },
                      +[](Activity &a) { a.join = std::string(65, 'j'); },
                      +[](Activity &a) { a.join = "line\nfeed"; a.join[4] = '\n'; },
                      +[](Activity &a) { a.party = "caf\xc3\xa9"; },
                      +[](Activity &a) { a.party_size = 0; },
                      +[](Activity &a) { a.party_size = a.party_max; },
                      +[](Activity &a) { a.party_max = 1001; a.party_size = 1; }}) {
    auto a = joinable();
    change(a);
    check(!valid_activity(a));
  }
  {
    Activity plain{"D", "S"};
    plain.party_size = 1;
    check(!valid_activity(plain)); // Sizes without a party are refused.
  }
  check(valid_join_secret(std::string(64, 'j')));
  check(!valid_join_secret(""));
  {
    auto a = joinable();
    a.details = std::string(96, 'd');
    a.state = std::string(96, 's');
    a.join = std::string(64, 'j');
    a.party = std::string(32, 'p');
    bool refused = false;
    try {
      join_activity_bytes(a); // 297 bytes: over the frame payload limit.
    } catch (const std::invalid_argument &) {
      refused = true;
    }
    check(refused);
  }
  {
    // Publish with join reaches the backend intact and completes as Result.
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, publish_join(2));
    check(!p.closed());
    check(sdk.publishes == 1);
    check(sdk.activity.party == "civ13-official-1714");
    check(sdk.activity.join == joinable().join);
    check(sdk.activity.party_size == 12 && sdk.activity.party_max == 13);
    check(sdk.activity.state == "NOMADS_GAIA on civ13.com");
    sdk.result = Result::accepted;
    p.tick(1);
    check(p.output()->op == Op::result && p.output()->id == 2);
    // A join waits while the output slot is full.
    sdk.joined = "{\"v\":1,\"target\":\"vzg-1715\"}";
    p.tick(2);
    check(p.output()->op == Op::result);
    p.acknowledge_output();
    p.tick(3);
    check(p.output()->op == Op::join);
    check(p.output()->id == 1);
    auto expected = std::vector<uint8_t>{join_version};
    const std::string secret = "{\"v\":1,\"target\":\"vzg-1715\"}";
    expected.insert(expected.end(), secret.begin(), secret.end());
    check(p.output()->payload == expected);
    p.acknowledge_output();
    // Join IDs increase on their own counter; a malformed secret is dropped.
    sdk.joined = std::string("bad\x01secret");
    p.tick(4);
    check(!p.output() && !p.closed());
    sdk.joined = "second";
    p.tick(5);
    check(p.output()->op == Op::join && p.output()->id == 2);
    p.acknowledge_output();
    // Ordinary publish still works after a joinable one.
    send(p, publish(3), 5);
    check(sdk.publishes == 2 && !sdk.activity.joinable());
  }
  {
    // No join before the launcher acknowledged Ready.
    Fake sdk;
    Peer p(profile(), sdk, 0);
    send(p, hello());
    sdk.joined = "early";
    p.tick(1);
    check(p.output()->op == Op::ready);
    check(sdk.takes == 0);
  }
  // Malformed publish_join payloads close the session before any SDK work.
  auto valid = publish_join(2).payload;
  std::vector<std::vector<uint8_t>> broken;
  broken.push_back({});
  broken.push_back(std::vector<uint8_t>(valid.begin(), valid.begin() + 8));
  {
    auto b = valid;
    b[0] = 2; // Unknown payload version.
    broken.push_back(b);
  }
  {
    auto b = valid;
    b.pop_back(); // Lengths no longer consume the payload.
    broken.push_back(b);
  }
  {
    auto b = valid;
    b.push_back('x');
    broken.push_back(b);
  }
  {
    auto b = valid;
    b[5] = 13; // Party full: size == max.
    broken.push_back(b);
  }
  {
    auto b = valid;
    b[3] = 0; // Party id missing; its bytes shift into the secret.
    b[4] = uint8_t(b[4] + valid[3]);
    broken.push_back(b);
  }
  for (auto &payload : broken) {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, {Op::publish_join, 2, payload});
    check(p.closed());
    check(sdk.publishes == 0);
  }
  {
    // Before Ready is acknowledged, and while a publication is pending.
    Fake sdk;
    Peer p(profile(), sdk, 0);
    send(p, hello());
    send(p, publish_join(2));
    check(p.closed() && sdk.publishes == 0);
  }
  {
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, publish_join(2));
    send(p, publish_join(3));
    check(p.closed() && sdk.publishes == 1);
  }
  {
    // The launcher may never send the peer-only join operation.
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, {Op::join, 2, {join_version, 'x'}});
    check(p.closed());
  }
}
std::vector<uint8_t> dm_request(uint64_t to, uint64_t request, const std::string &text) {
  std::vector<uint8_t> b{social_version};
  for (auto n : {to, request})
    for (int i = 0; i < 8; ++i)
      b.push_back(uint8_t(n >> (8 * i)));
  b.insert(b.end(), text.begin(), text.end());
  return b;
}
void social() {
  {
    // An older launcher never sends op social: no social frames, no takes.
    Fake sdk;
    sdk.social_ok = true;
    sdk.social_out.push_back(friend_removed_event(5));
    Peer p(profile(), sdk, 0);
    ready(p);
    for (int t = 1; t < 5; ++t)
      p.tick(t);
    check(!p.output() && sdk.social_takes == 0 && sdk.modes.empty());
    // ...and send_dm without it is a protocol error.
    send(p, {Op::send_dm, 2, dm_request(5, 1, "hi")}, 5);
    check(p.closed() && sdk.sent.empty());
  }
  {
    // op social before ready, a bad version or a bad mode closes.
    for (auto payload : std::vector<std::vector<uint8_t>>{{social_version, 4}, {2, 1}, {social_version}}) {
      Fake sdk;
      Peer p(profile(), sdk, 0);
      ready(p);
      send(p, {Op::social, 2, payload});
      check(p.closed());
    }
    Fake sdk;
    Peer p(profile(), sdk, 0);
    send(p, {Op::social, 1, {social_version, 1}});
    check(p.closed());
  }
  {
    // A backend without social reports unsupported once.
    Fake sdk;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, {Op::social, 2, {social_version, 2}});
    check(!p.closed() && sdk.modes == std::vector<uint8_t>{2});
    p.tick(1);
    check(p.output() && p.output()->op == Op::social_status && p.output()->id == 1);
    check(p.output()->payload[1] == uint8_t(SocialState::unsupported));
    p.acknowledge_output();
    p.tick(2);
    check(!p.output() && sdk.social_takes == 0);
  }
  {
    // On: events flow one at a time, with increasing peer ids.
    Fake sdk;
    sdk.social_ok = true;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, {Op::social, 2, {social_version, 1}});
    sdk.social_out = {social_status_event(SocialState::ready, 7, "Me"),
                      friend_event({9, 1, 0, "Ada", "Civ13.com 1714", "civ13-official-1714"}),
                      dm_event({9, 9, 42, false, "hello"})};
    uint64_t last = 0;
    int64_t now = 0;
    for (auto want : {Op::social_status, Op::friend_update, Op::dm}) {
      p.tick(++now);
      check(p.output() && p.output()->op == want && p.output()->id > last);
      last = p.output()->id;
      p.tick(++now); // Slot busy: nothing more is taken
      p.acknowledge_output();
    }
    check(sdk.social_takes == 3);
    // send_dm: valid requests reach the backend; bad ones close.
    send(p, {Op::send_dm, 3, dm_request(9, 1, "see you")}, ++now);
    check(!p.closed() && sdk.sent.size() == 1 && std::get<1>(sdk.sent[0]) == "see you");
    send(p, {Op::send_dm, 4, dm_request(9, 2, std::string(201, 'x'))}, ++now);
    check(p.closed() && sdk.sent.size() == 1);
  }
  for (auto bad : {dm_request(0, 1, "x"), dm_request(9, 0, "x"), dm_request(9, 1, "a\x01")}) {
    Fake sdk;
    sdk.social_ok = true;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, {Op::social, 2, {social_version, 1}});
    send(p, {Op::send_dm, 3, bad});
    check(p.closed() && sdk.sent.empty());
  }
  {
    // The launcher may never send peer-only social frames.
    Fake sdk;
    sdk.social_ok = true;
    Peer p(profile(), sdk, 0);
    ready(p);
    send(p, {Op::social, 2, {social_version, 1}});
    auto e = dm_event({9, 9, 1, false, "x"});
    send(p, {e.op, 3, e.payload});
    check(p.closed());
  }
  // Encoders.
  auto f = friend_event({9, 0xff, 0, std::string(80, 'n'), "p", std::string(40, 'p')});
  check(f.payload[1] == 7 && f.payload[11] == max_name && f.payload[13] == 0);
  auto d = dm_event({1, 2, 3, true, std::string(250, 'z')});
  check(d.payload[1] == 3 && d.payload.size() == 26 + max_dm);
  bool threw = false;
  try {
    friend_event({0, 1, 0, "x", "", ""});
  } catch (const std::invalid_argument &) {
    threw = true;
  }
  check(threw);
}
} // namespace
int main() {
  try {
    profiles_and_text();
    framing();
    lifecycle();
    clocks_and_owner();
    joins();
    social();
    std::cout << "PASS " << assertions
              << " native peer assertions; fake backend, no SDK or I/O\n";
    return 0;
  } catch (const std::exception &e) {
    std::cerr << e.what() << '\n';
    return 1;
  }
}
