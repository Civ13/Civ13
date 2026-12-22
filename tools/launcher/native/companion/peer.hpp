#pragma once
#include <array>
#include <cstdint>
#include <optional>
#include <span>
#include <string>
#include <thread>
#include <vector>

namespace civ13::social {
enum class Op : uint8_t {
  hello = 1,
  ready,
  publish,
  result,
  clear,
  pulse,
  stop,
  // Wire version 1 additions for the always-on SDK session. An older peer
  // closes on either, so the launcher only sends publish_join to a companion
  // it shipped with.
  publish_join, // Launcher: presence with party and join secret, below
  join,         // Peer: a join secret Discord handed to this player
  // Social extension 1 (friends and direct messages). The launcher sends
  // social only to a companion whose civ13-social.json declares "social": 1,
  // and the peer sends nothing below until the launcher has sent social, so
  // either side may be older. Every payload starts with social_version.
  social,         // Launcher: [v, mode] 0 off, 1 saved sign-in only, 2 may ask, 3 sign out
  social_status,  // Peer: [v, state, self id u64, name length, name]
  friend_update,  // Peer: [v, flags, status, id u64, name, place, party lengths, strings]
  friend_removed, // Peer: [v, id u64]
  send_dm,        // Launcher: [v, recipient u64, request u64, text]
  dm_result,      // Peer: [v, ok, request u64]
  dm,             // Peer: [v, flags, author u64, other u64, sent ms u64, text]
  // Invites extension (civ13-social.json "social": 2). The launcher sends
  // invites only to a companion that declares level 2, after social, and the
  // peer sends nothing below until the launcher has turned invites on. Every
  // payload starts with invite_version. Invite ids are the peer's own local
  // numbers: never a Discord secret, message id or party secret.
  invites,        // Launcher: [v, on] 0 off, 1 forward invites
  invite,         // Peer: [v, kind, local id u64, sender u64, name length, party length, name, party]
  invite_removed, // Peer: [v, local id u64] expired, no longer valid or replaced
  invite_action,  // Launcher: [v, action, request u64, target u64, text]
  invite_result   // Peer: [v, outcome, request u64]
};
// publish_join payload: version byte 1, Details length, State length, party
// id length, join secret length, party size uint16 LE, party max uint16 LE,
// then the four strings. join payload: version byte 1, then the secret.
inline constexpr uint8_t join_version = 1;
inline constexpr size_t max_party_id = 32, max_join_secret = 64;
inline constexpr uint8_t social_version = 1;
inline constexpr size_t max_dm = 200, max_name = 64, max_place = 96;
inline constexpr uint8_t invite_version = 1;
inline constexpr size_t max_invite_text = 100;
// Invite kinds: Discord's activity invite to join someone (Join), or a friend
// asking to join this player (JoinRequest).
enum class InviteKind : uint8_t { join = 0, join_request = 1 };
// invite_action: accept takes the local invite id (a join request is answered
// with SendActivityJoinRequestReply, an invite with AcceptActivityInvite, whose
// join secret then arrives as an ordinary join frame); send_invite and
// ask_to_join take a Discord user id. Only send_invite carries text (0-100
// UTF-8 bytes, no controls). Decline is the launcher's own: nothing is sent.
enum class InviteAction : uint8_t { accept = 1, send_invite = 2, ask_to_join = 3 };
// invite_result outcome. gone: the invite expired or is not known any more.
enum class InviteOutcome : uint8_t { done = 0, failed = 1, gone = 2, signed_out = 3 };
enum class Result : uint8_t { accepted, unavailable, failed };
enum class SocialState : uint8_t {
  off,         // Not started, or stopped by the launcher
  unsupported, // This backend has no social session
  signed_out,  // No saved sign-in; mode 2 asks the player in Discord
  signing_in,  // Waiting for the player to approve in Discord, or a refresh
  connecting,
  ready,
  failed
};
// Friend flags: bit 0 Discord friend, bit 1 game friend, bit 2 provisional
// account. status is the SDK StatusType (0 online, 1 offline, 3 idle, 4 dnd,
// 6 streaming, 7 unknown; blocked and invisible are reported as offline).
struct Friend {
  uint64_t id = 0;
  uint8_t flags = 0, status = 1;
  std::string name, place, party; // place: the friend's game line; party: its party id
};
// Dm flags: bit 0 sent by this player, bit 1 text was shortened to fit.
struct Dm {
  uint64_t author = 0, other = 0, sent = 0;
  bool outgoing = false;
  std::string text;
};
struct Invite {
  uint64_t id = 0, sender = 0;
  InviteKind kind = InviteKind::join;
  std::string name, party; // party: the sender's party id (display data), or empty
};
struct SocialEvent {
  Op op;
  std::vector<uint8_t> payload;
};
// Wire encoders for the peer-to-launcher social frames. Text is made to fit:
// invalid UTF-8 and control characters become '?', and it is shortened on a
// character boundary. Ids of 0 are rejected.
SocialEvent social_status_event(SocialState state, uint64_t self, const std::string &name);
SocialEvent friend_event(const Friend &value);
SocialEvent friend_removed_event(uint64_t id);
SocialEvent dm_result_event(uint64_t request, bool ok);
SocialEvent dm_event(const Dm &value);
SocialEvent invite_event(const Invite &value);
SocialEvent invite_removed_event(uint64_t id);
SocialEvent invite_result_event(uint64_t request, InviteOutcome outcome);
bool valid_invite_text(const std::string &value) noexcept;
std::string fit_text(const std::string &value, size_t limit, bool *shortened = nullptr);
bool valid_dm_text(const std::string &value) noexcept;
struct Profile {
  std::string provider, application;
  uint16_t port{};
};
struct Activity {
  std::string details, state;
  // Optional together: a party id and join secret make the activity joinable.
  // Both are printable ASCII display data, never credentials.
  std::string party, join;
  uint16_t party_size = 0, party_max = 0;
  bool joinable() const noexcept { return !party.empty() || !join.empty(); }
};
struct Frame {
  Op op;
  uint64_t id;
  std::vector<uint8_t> payload;
};
std::vector<uint8_t> encode(const Frame &frame);
std::vector<uint8_t> profile_bytes(const Profile &profile);
bool valid_profile(const Profile &profile) noexcept;
bool valid_activity(const Activity &activity) noexcept;
bool valid_join_secret(const std::string &secret) noexcept;
std::vector<uint8_t> join_activity_bytes(const Activity &activity);
uint64_t application_id(const Profile &profile);

// One SDK instance and its global callback pump belong to one companion owner.
// The host supplies monotonic milliseconds and bounded private-channel I/O.
class Backend {
public:
  virtual ~Backend() = default;
  virtual bool start(uint64_t application) = 0;
  virtual bool publish(const Activity &) = 0;
  virtual std::optional<Result> pump() = 0;
  // A join secret the SDK delivered since the last call, if any. Polled after
  // pump on the owner thread; at most one is held.
  virtual std::optional<std::string> take_join() { return std::nullopt; }
  // Social extension. social() starts or stops the friends and DM session
  // (modes as Op::social); false means this backend has none. Results and
  // updates come back through take_social, polled when the output slot is free.
  virtual bool social(uint8_t) { return false; }
  virtual bool send_dm(uint64_t, const std::string &, uint64_t) { return false; }
  virtual std::optional<SocialEvent> take_social() { return std::nullopt; }
  // Invites extension: invites(true) starts forwarding invite frames through
  // take_social; false means this backend has none. invite_action answers
  // through an invite_result event with the same request id.
  virtual bool invites(bool) { return false; }
  virtual bool invite_action(InviteAction, uint64_t, uint64_t, const std::string &) { return false; }
  virtual void clear() noexcept = 0;
  virtual void stop() noexcept = 0;
};
class Peer final {
public:
  Peer(Profile expected, Backend &backend, int64_t now);
  ~Peer();
  Peer(const Peer &) = delete;
  Peer &operator=(const Peer &) = delete;
  void feed(std::span<const uint8_t> bytes, int64_t now);
  void tick(int64_t now);
  void close() noexcept;
  bool closed() const noexcept { return closed_; }
  const std::optional<Frame> &output() const;
  void acknowledge_output();

private:
  void owner() const;
  bool time(int64_t now);
  void accept(Frame frame, int64_t now);
  void queue(Frame frame);
  Profile expected_;
  Backend &backend_;
  const std::thread::id owner_ = std::this_thread::get_id();
  std::array<uint8_t, 276> buffer_{};
  size_t used_ = 0, needed_ = 20;
  int64_t previous_, lease_;
  uint64_t sequence_ = 0, publication_ = 0, joins_ = 0;
  bool started_ = false, ready_ = false, pending_ = false, closed_ = false;
  bool social_on_ = false, social_refused_ = false, invites_on_ = false;
  std::optional<Frame> output_;
};
} // namespace civ13::social
