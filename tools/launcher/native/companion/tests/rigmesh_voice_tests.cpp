// Offline contract tests for Rigmesh RMAD v1 wire framing, audio scaling,
// endpoint parsing, and dual-transport game state / token parsing.
#include "../voice/rigmesh_voice.hpp"
#include "../voice/region_voice.hpp"
#include "../voice/voice_controls.hpp"

#include <cassert>
#include <cstdio>
#include <string>
#include <vector>

using namespace civ13::voice;

int main() {
  // RMAD v1 round-trip.
  std::string payload(320, '\x12');
  rigmesh::RmadHeader h;
  h.codec = rigmesh::kCodecS16le;
  h.channels = 1;
  h.stream_id = 42;
  h.seq = 7;
  h.sample_rate = 48000;
  h.frame_count = 160;
  h.pts_us = 123456789ULL;
  auto encoded = rigmesh::encode_rmad(h, payload);
  assert(encoded.has_value());
  assert(encoded->size() == 32 + payload.size());
  auto decoded = rigmesh::decode_rmad(*encoded);
  assert(decoded.has_value());
  assert(decoded->first.stream_id == 42);
  assert(decoded->first.seq == 7);
  assert(decoded->first.frame_count == 160);
  assert(decoded->first.pts_us == 123456789ULL);
  assert(decoded->second == payload);

  // Wire framing round-trip and bad length rejection.
  auto wire = rigmesh::make_wire_frame('r', *encoded);
  assert(wire.has_value());
  std::string buf = *wire;
  bool err = false;
  auto frame = rigmesh::take_wire_frame(buf, err);
  assert(!err && frame.has_value() && frame->channel == 'r' && frame->rmad == *encoded);
  assert(buf.empty());

  std::string bad("\x00\x00\x00\x05xxxxx", 9);
  auto bad_frame = rigmesh::take_wire_frame(bad, err);
  assert(err && !bad_frame.has_value());

  // Handshake formatting.
  auto hello = rigmesh::make_hello("tdm", "1001", "all", std::string(32, 'a'));
  assert(hello.has_value() && *hello == "HELLO tdm 1001 all " + std::string(32, 'a') + "\n");
  assert(!rigmesh::make_hello("tdm bad", "1001", "all", std::string(32, 'a')).has_value());
  assert(!rigmesh::make_hello("tdm", "1001", "all", "short").has_value());

  // Endpoint parsing.
  auto ep = rigmesh::parse_endpoint("tcp://127.0.0.1:49200");
  assert(ep.has_value() && ep->host == "127.0.0.1" && ep->port == 49200);
  assert(!rigmesh::parse_endpoint("127.0.0.1:0").has_value());
  assert(!rigmesh::parse_endpoint("badhost").has_value());

  // PCM scaling and clamping.
  std::vector<int16_t> samples = {1000, -1000, 30000, -30000};
  rigmesh::scale_pcm_s16le(samples, 50);
  assert(samples[0] == 500 && samples[1] == -500);
  rigmesh::scale_pcm_s16le(samples, 200);
  assert(samples[0] == 1000 && samples[2] == 30000);
  rigmesh::scale_pcm_s16le(samples, 0);
  assert(samples[0] == 0 && samples[2] == 0);

  // Active channel selection rules.
  assert(rigmesh::active_channel(true, false, false, true, true, false, false) == 'p');
  assert(rigmesh::active_channel(true, false, false, true, true, false, true) == 't');
  assert(rigmesh::active_channel(true, false, false, true, true, true, true) == 'r');
  assert(rigmesh::active_channel(false, false, false, true, true, false, false) == 0);
  assert(rigmesh::active_channel(true, true, false, true, true, false, false) == 0);
  assert(rigmesh::active_channel(true, false, true, true, true, false, false) == 0);

  // Extended GameState fields.
  auto gs = region::parse_state(
      R"({"v":1,"gen":3,"me":"100000000000000001","hear":{"100000000000000002":75},"muffle":{"100000000000000002":65},"radio_hear":{"100000000000000003":100},"mode":"whisper","radio_freq":"150 kHz","speak":1,"talk":1,"radio_talk":1,"self_mute":1,"self_deaf":0,"in_game_volume":120})");
  assert(gs.has_value());
  assert(gs->mode == "whisper");
  assert(gs->radio_freq == "150 kHz");
  assert(gs->radio_talk);
  assert(gs->muffle.at(100000000000000002ULL) == 65);
  assert(gs->radio_hear.at(100000000000000003ULL) == 100);
  assert(gs->self_mute.has_value() && *gs->self_mute);
  assert(gs->self_deaf.has_value() && !*gs->self_deaf);
  assert(gs->in_game_volume.has_value() && *gs->in_game_volume == 120);

  // Rigmesh-only token (no Discord application_id/access_token required).
  auto rt = region::parse_token(
      R"({"v":1,"server":"tdm","expires_in":300,"transport":"rigmesh","rigmesh_url":"tcp://127.0.0.1:49200","rigmesh_token":"0123456789abcdef0123456789abcdef","rigmesh_user":"100000000000000001"})");
  assert(rt.has_value());
  assert(rt->transport == "rigmesh");
  assert(rt->rigmesh_url == "tcp://127.0.0.1:49200");
  assert(rt->rigmesh_user == "100000000000000001");

  // Missing rigmesh fields rejected for rigmesh transport.
  assert(!region::parse_token(R"({"v":1,"server":"tdm","expires_in":300,"transport":"rigmesh"})").has_value());

  // Transport control line.
  assert(controls::transport_event("rigmesh") == "C13V 2 transport rigmesh");

  std::puts("rigmesh voice tests: OK");
  return 0;
}
