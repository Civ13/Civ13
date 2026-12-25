#pragma once
// Portable Rigmesh ProximityVoiceRouter wire protocol (RMAD v1 + TCP framing)
// for civ13-voice.exe (issue #5122 Phase 4/5). Zero Windows or SDK headers so
// tests/rigmesh_voice_tests.cpp verifies every rule offline.
#include <algorithm>
#include <array>
#include <cstdint>
#include <cstring>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace civ13::voice::rigmesh {

constexpr std::array<uint8_t, 4> kRmadMagic = {'R', 'M', 'A', 'D'};
constexpr uint8_t kRmadVersion = 1;
constexpr std::size_t kRmadHeaderSize = 32;
constexpr uint16_t kRmadMaxPayload = 65535;
constexpr uint8_t kCodecS16le = 0;
constexpr uint32_t kDefaultSampleRate = 48000;
constexpr std::size_t kFrameSamples10ms = 480;
constexpr std::size_t kMaxWireFrame = 65600;

struct RmadHeader {
  uint8_t codec = kCodecS16le;
  uint8_t channels = 1;
  uint8_t flags = 0;
  uint32_t stream_id = 0;
  uint32_t seq = 0;
  uint32_t sample_rate = kDefaultSampleRate;
  uint16_t frame_count = 0;
  uint64_t pts_us = 0;
  uint16_t payload_len = 0;
};

inline void write_be16(uint8_t *dst, uint16_t v) {
  dst[0] = static_cast<uint8_t>((v >> 8) & 0xFFu);
  dst[1] = static_cast<uint8_t>(v & 0xFFu);
}

inline uint16_t read_be16(const uint8_t *src) {
  return static_cast<uint16_t>((static_cast<uint16_t>(src[0]) << 8) | src[1]);
}

inline void write_be32(uint8_t *dst, uint32_t v) {
  dst[0] = static_cast<uint8_t>((v >> 24) & 0xFFu);
  dst[1] = static_cast<uint8_t>((v >> 16) & 0xFFu);
  dst[2] = static_cast<uint8_t>((v >> 8) & 0xFFu);
  dst[3] = static_cast<uint8_t>(v & 0xFFu);
}

inline uint32_t read_be32(const uint8_t *src) {
  return (static_cast<uint32_t>(src[0]) << 24) |
         (static_cast<uint32_t>(src[1]) << 16) |
         (static_cast<uint32_t>(src[2]) << 8) |
         static_cast<uint32_t>(src[3]);
}

inline void write_be64(uint8_t *dst, uint64_t v) {
  write_be32(dst, static_cast<uint32_t>((v >> 32) & 0xFFFFFFFFu));
  write_be32(dst + 4, static_cast<uint32_t>(v & 0xFFFFFFFFu));
}

inline uint64_t read_be64(const uint8_t *src) {
  return (static_cast<uint64_t>(read_be32(src)) << 32) |
         static_cast<uint64_t>(read_be32(src + 4));
}

inline std::optional<std::string> encode_rmad(const RmadHeader &h, std::string_view payload) {
  if (h.channels < 1 || h.channels > 16 || h.sample_rate < 8000 || h.sample_rate > 384000)
    return std::nullopt;
  if (payload.size() > kRmadMaxPayload) return std::nullopt;
  std::string out(kRmadHeaderSize + payload.size(), '\0');
  auto *b = reinterpret_cast<uint8_t *>(out.data());
  b[0] = kRmadMagic[0];
  b[1] = kRmadMagic[1];
  b[2] = kRmadMagic[2];
  b[3] = kRmadMagic[3];
  b[4] = kRmadVersion;
  b[5] = h.codec;
  b[6] = h.channels;
  b[7] = h.flags;
  write_be32(b + 8, h.stream_id);
  write_be32(b + 12, h.seq);
  write_be32(b + 16, h.sample_rate);
  write_be16(b + 20, h.frame_count);
  write_be64(b + 22, h.pts_us);
  write_be16(b + 30, static_cast<uint16_t>(payload.size()));
  if (!payload.empty()) std::memcpy(out.data() + kRmadHeaderSize, payload.data(), payload.size());
  return out;
}

inline std::optional<std::pair<RmadHeader, std::string_view>> decode_rmad(std::string_view bytes) {
  if (bytes.size() < kRmadHeaderSize) return std::nullopt;
  const auto *b = reinterpret_cast<const uint8_t *>(bytes.data());
  if (b[0] != kRmadMagic[0] || b[1] != kRmadMagic[1] || b[2] != kRmadMagic[2] || b[3] != kRmadMagic[3])
    return std::nullopt;
  if (b[4] != kRmadVersion) return std::nullopt;
  RmadHeader h;
  h.codec = b[5];
  h.channels = b[6];
  h.flags = b[7];
  h.stream_id = read_be32(b + 8);
  h.seq = read_be32(b + 12);
  h.sample_rate = read_be32(b + 16);
  h.frame_count = read_be16(b + 20);
  h.pts_us = read_be64(b + 22);
  h.payload_len = read_be16(b + 30);
  if (h.channels < 1 || h.channels > 16) return std::nullopt;
  if (bytes.size() != kRmadHeaderSize + h.payload_len) return std::nullopt;
  return std::make_pair(h, bytes.substr(kRmadHeaderSize, h.payload_len));
}

inline std::optional<std::string> make_hello(std::string_view world, std::string_view user_id,
                                             std::string_view channel, std::string_view token) {
  if (world.empty() || user_id.empty() || channel.empty() || token.size() < 16)
    return std::nullopt;
  auto has_bad = [](std::string_view s) {
    for (char c : s) {
      if (c == ' ' || c == '\r' || c == '\n' || c == '\t' || static_cast<unsigned char>(c) < 0x20)
        return true;
    }
    return false;
  };
  if (has_bad(world) || has_bad(user_id) || has_bad(channel) || has_bad(token))
    return std::nullopt;
  std::string line = "HELLO ";
  line.append(world).push_back(' ');
  line.append(user_id).push_back(' ');
  line.append(channel).push_back(' ');
  line.append(token).push_back('\n');
  if (line.size() > 512) return std::nullopt;
  return line;
}

inline std::optional<std::string> make_wire_frame(char channel_byte, std::string_view rmad_bytes) {
  if (channel_byte != 'p' && channel_byte != 'r' && channel_byte != 't') return std::nullopt;
  if (rmad_bytes.size() < kRmadHeaderSize || 1 + rmad_bytes.size() > kMaxWireFrame)
    return std::nullopt;
  std::string out(5 + rmad_bytes.size(), '\0');
  write_be32(reinterpret_cast<uint8_t *>(out.data()), static_cast<uint32_t>(1 + rmad_bytes.size()));
  out[4] = channel_byte;
  std::memcpy(out.data() + 5, rmad_bytes.data(), rmad_bytes.size());
  return out;
}

struct WireFrame {
  char channel = 'p';
  std::string rmad;
};

// Pulls one complete wire frame from `buffer` when available. Sets `error` on malformed length.
inline std::optional<WireFrame> take_wire_frame(std::string &buffer, bool &error) {
  error = false;
  if (buffer.size() < 4) return std::nullopt;
  const uint32_t len = read_be32(reinterpret_cast<const uint8_t *>(buffer.data()));
  if (len < 1 + kRmadHeaderSize || len > kMaxWireFrame) {
    error = true;
    return std::nullopt;
  }
  if (buffer.size() < 4 + len) return std::nullopt;
  WireFrame out;
  out.channel = buffer[4];
  out.rmad.assign(buffer.data() + 5, len - 1);
  buffer.erase(0, 4 + len);
  if (out.channel != 'p' && out.channel != 'r' && out.channel != 't') {
    error = true;
    return std::nullopt;
  }
  return out;
}

struct Endpoint {
  std::string host;
  uint16_t port = 0;
};

inline std::optional<Endpoint> parse_endpoint(std::string_view url) {
  if (url.substr(0, 6) == "tcp://") url.remove_prefix(6);
  const std::size_t colon = url.rfind(':');
  if (colon == std::string_view::npos || colon == 0 || colon + 1 >= url.size())
    return std::nullopt;
  std::string_view host = url.substr(0, colon);
  std::string_view port_str = url.substr(colon + 1);
  if (port_str.size() > 5) return std::nullopt;
  unsigned port = 0;
  for (char c : port_str) {
    if (c < '0' || c > '9') return std::nullopt;
    port = port * 10 + static_cast<unsigned>(c - '0');
  }
  if (port == 0 || port > 65535) return std::nullopt;
  for (char c : host) {
    const bool ok = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
                    (c >= '0' && c <= '9') || c == '.' || c == '-' || c == '_';
    if (!ok) return std::nullopt;
  }
  return Endpoint{std::string(host), static_cast<uint16_t>(port)};
}

// Scales interleaved S16LE samples in place by percent (0..200) with saturation.
inline void scale_pcm_s16le(std::vector<int16_t> &samples, int volume_percent) {
  const int clamped = std::clamp(volume_percent, 0, 200);
  if (clamped == 100) return;
  if (clamped == 0) {
    std::fill(samples.begin(), samples.end(), static_cast<int16_t>(0));
    return;
  }
  for (int16_t &s : samples) {
    const int scaled = (static_cast<int>(s) * clamped) / 100;
    s = static_cast<int16_t>(std::clamp(scaled, -32768, 32767));
  }
}

// Active outbound channel byte chosen from fresh game PTT flags, or 0 when silent.
inline char active_channel(bool fresh, bool muted, bool deafened, bool speak,
                           bool talk, bool radio_talk, bool team_talk) {
  if (!fresh || muted || deafened || !speak) return 0;
  if (radio_talk) return 'r';
  if (team_talk) return 't';
  if (talk) return 'p';
  return 0;
}

} // namespace civ13::voice::rigmesh
