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
  join          // Peer: a join secret Discord handed to this player
};
// publish_join payload: version byte 1, Details length, State length, party
// id length, join secret length, party size uint16 LE, party max uint16 LE,
// then the four strings. join payload: version byte 1, then the secret.
inline constexpr uint8_t join_version = 1;
inline constexpr size_t max_party_id = 32, max_join_secret = 64;
enum class Result : uint8_t { accepted, unavailable, failed };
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
  std::optional<Frame> output_;
};
} // namespace civ13::social
