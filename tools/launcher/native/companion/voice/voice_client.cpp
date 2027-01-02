// Phase 3 region voice client (issue #5122, docs/launcher-voice-plan.md).
//
// The launcher starts this beside Dream Seeker:
//   civ13-voice.exe --host <address> --port <port> [--watch-pid <pid>]
// and writes the per-connection voice key on stdin (one line). The same key
// went to the game in the join link. After that the key never crosses the
// network: the game is polled with sha1, the bot is asked with sha256 and
// its answer is opened locally (voice/win_crypto.hpp).
//
// The game decides everything (voice/region_voice.hpp): who is in sight and
// how loud, and whether the talk or team-radio keybinding is held. This
// program reads no keyboard state at all. It joins two Discord lobby calls
// the bot set up (this region, this team), keeps both in push-to-talk mode,
// and follows the game ten times a second. Without a fresh answer for three
// seconds both microphones close and the region call goes quiet.
//
// With --chat 1 (a launcher that read voice\civ13-voice.json) it also carries
// the team lobby's text chat to and from the launcher over stdin and stdout
// (voice/team_chat.hpp). With --chat 2 it also takes the launcher's voice
// controls (mute, deafen, volume, leave, retry) and reports its state, who is
// talking and errors (voice/voice_controls.hpp). Older launchers never pass it.
//
// Nothing is recorded or logged beyond status lines; the access token, voice
// key, audio and chat text never reach a log.
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <winhttp.h>
#include <audioclient.h>
#include <mmdeviceapi.h>
#include <objbase.h>

#include "voice_sdk.hpp"

#include "region_voice.hpp"
#include "rigmesh_voice.hpp"
#include "team_chat.hpp"
#include "voice_controls.hpp"
#include "win_crypto.hpp"

#include <atomic>
#include <chrono>
#include <deque>
#include <utility>
#include <cstdio>
#include <iostream>
#include <map>
#include <mutex>
#include <optional>
#include <string>
#include <thread>
#include <vector>

#ifdef _MSC_VER
#pragma comment(lib, "ws2_32.lib")
#pragma comment(lib, "winhttp.lib")
#pragma comment(lib, "ole32.lib")
#endif

using namespace civ13::voice;
using namespace civ13::voice::region;

namespace {

using Exit = controls::AppExit;

int64_t now_ms() {
  return std::chrono::duration_cast<std::chrono::milliseconds>(
             std::chrono::steady_clock::now().time_since_epoch())
      .count();
}

std::atomic<bool> quit_requested{false};
BOOL WINAPI on_console_control(DWORD) {
  quit_requested = true;
  return TRUE;
}

struct Arguments {
  std::string host;
  uint16_t port = 0;
  DWORD watch_pid = 0;
  int chat = 0; // 0 none, 1 team chat, 2 team chat and voice controls
};

std::optional<Arguments> parse_arguments(int argc, char **argv) {
  Arguments out;
  for (int i = 1; i + 1 < argc; i += 2) {
    const std::string name = argv[i], value = argv[i + 1];
    if (name == "--host" && value.size() <= 253) out.host = value;
    else if (name == "--port") {
      const unsigned long port = std::strtoul(value.c_str(), nullptr, 10);
      if (port == 0 || port > 65535) return std::nullopt;
      out.port = static_cast<uint16_t>(port);
    } else if (name == "--watch-pid") {
      out.watch_pid = static_cast<DWORD>(std::strtoul(value.c_str(), nullptr, 10));
    } else if (name == "--chat" && (value == "1" || value == "2")) {
      out.chat = value[0] - '0';
    } else return std::nullopt;
  }
  if (argc % 2 != 1 || out.host.empty() || !out.port) return std::nullopt;
  return out;
}

// ---------------------------------------------------------------- game topic
// One world/Topic call over TCP with short timeouts. Null on any failure or
// on the game's empty "too soon" answer.
std::optional<std::string> topic_call(const std::string &host, uint16_t port,
                                      const std::string &query) {
  addrinfo hints{};
  hints.ai_family = AF_UNSPEC;
  hints.ai_socktype = SOCK_STREAM;
  hints.ai_protocol = IPPROTO_TCP;
  addrinfo *found = nullptr;
  if (getaddrinfo(host.c_str(), std::to_string(port).c_str(), &hints, &found) != 0 || !found)
    return std::nullopt;
  std::optional<std::string> answer;
  for (addrinfo *a = found; a && !answer; a = a->ai_next) {
    SOCKET s = socket(a->ai_family, a->ai_socktype, a->ai_protocol);
    if (s == INVALID_SOCKET) continue;
    DWORD timeout = 1500;
    setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, reinterpret_cast<const char *>(&timeout), sizeof(timeout));
    setsockopt(s, SOL_SOCKET, SO_SNDTIMEO, reinterpret_cast<const char *>(&timeout), sizeof(timeout));
    if (connect(s, a->ai_addr, static_cast<int>(a->ai_addrlen)) == 0) {
      const std::string request = topic_request(query);
      if (send(s, request.data(), static_cast<int>(request.size()), 0) == static_cast<int>(request.size())) {
        std::string bytes;
        char buffer[4096];
        while (bytes.size() < max_answer_bytes + 8) {
          const std::size_t needed = topic_response_needed(bytes);
          if (needed == 0) break;
          const int got = recv(s, buffer, static_cast<int>(sizeof(buffer)), 0);
          if (got <= 0) break;
          bytes.append(buffer, static_cast<std::size_t>(got));
        }
        answer = topic_response_text(bytes);
      }
    }
    closesocket(s);
  }
  freeaddrinfo(found);
  return answer;
}

class GamePoller {
public:
  GamePoller(std::string host, uint16_t port, std::string poll_id)
      : host_(std::move(host)), port_(port), query_("civ13_voice_state=" + std::move(poll_id)) {
    thread_ = std::thread([this] { run(); });
  }
  ~GamePoller() {
    stop_ = true;
    if (thread_.joinable()) thread_.join();
  }
  // The newest good answer and when it arrived.
  std::pair<std::optional<GameState>, int64_t> latest() {
    std::lock_guard<std::mutex> lock(mutex_);
    return {state_, at_};
  }
  int64_t last_reply() const { return last_reply_; }

private:
  void run() {
    while (!stop_) {
      const int64_t started = now_ms();
      if (auto text = topic_call(host_, port_, query_)) {
        last_reply_ = now_ms();
        if (auto parsed = parse_state(*text)) {
          std::lock_guard<std::mutex> lock(mutex_);
          state_ = parsed;
          at_ = now_ms();
        }
      }
      const int64_t spent = now_ms() - started;
      if (spent < poll_interval_ms)
        std::this_thread::sleep_for(std::chrono::milliseconds(poll_interval_ms - spent));
    }
  }
  std::string host_;
  uint16_t port_;
  std::string query_;
  std::thread thread_;
  std::atomic<bool> stop_{false};
  std::atomic<int64_t> last_reply_{0};
  std::mutex mutex_;
  std::optional<GameState> state_;
  int64_t at_ = 0;
};

// ---------------------------------------------------------------- bot token
// POST {"id": token id} to the bot. status 0: no answer at all.
struct HttpAnswer {
  int status = 0;
  std::string body;
};
HttpAnswer http_post(const HttpUrl &url, const std::string &body) {
  HttpAnswer out;
  HINTERNET session = WinHttpOpen(L"Civ13-Voice/1", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY,
                                  WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
  if (!session) return out;
  WinHttpSetTimeouts(session, 5000, 5000, 5000, 5000);
  const std::wstring host(url.host.begin(), url.host.end());
  const std::wstring path(url.path.begin(), url.path.end());
  HINTERNET connection = WinHttpConnect(session, host.c_str(), url.port, 0);
  HINTERNET request = connection
                          ? WinHttpOpenRequest(connection, L"POST", path.c_str(), nullptr,
                                               WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES,
                                               url.https ? WINHTTP_FLAG_SECURE : 0)
                          : nullptr;
  const wchar_t headers[] = L"Content-Type: application/json\r\n";
  if (request &&
      WinHttpSendRequest(request, headers, static_cast<DWORD>(-1L),
                         const_cast<char *>(body.data()), static_cast<DWORD>(body.size()),
                         static_cast<DWORD>(body.size()), 0) &&
      WinHttpReceiveResponse(request, nullptr)) {
    DWORD status = 0, size = sizeof(status);
    WinHttpQueryHeaders(request, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
                        WINHTTP_HEADER_NAME_BY_INDEX, &status, &size, WINHTTP_NO_HEADER_INDEX);
    std::string text;
    DWORD available = 0;
    while (WinHttpQueryDataAvailable(request, &available) && available > 0 &&
           text.size() < max_answer_bytes) {
      std::string chunk(available, '\0');
      DWORD read = 0;
      if (!WinHttpReadData(request, chunk.data(), available, &read) || read == 0) break;
      text.append(chunk.data(), read);
    }
    out.status = static_cast<int>(status);
    if (status == 200 || status == 202) out.body = std::move(text);
  }
  if (request) WinHttpCloseHandle(request);
  if (connection) WinHttpCloseHandle(connection);
  WinHttpCloseHandle(session);
  return out;
}

class TokenFetch {
public:
  // Starts one request in the background.
  TokenFetch(HttpUrl url, std::string key, std::string id)
      : thread_([this, url = std::move(url), key = std::move(key), id = std::move(id)] {
          const auto answer_bytes = http_post(url, "{\"id\":\"" + id + "\"}");
          status_ = answer_bytes.status;
          outcome_ = controls::classify_status(answer_bytes.status);
          if (outcome_ == controls::Fetch::token) {
            auto answer = parse_token_answer(answer_bytes.body);
            if (!answer) outcome_ = controls::Fetch::unreadable;
            else if (!answer->ready) outcome_ = controls::Fetch::pending;
            else {
              auto raw = base64_decode(answer->sealed);
              auto plain = raw ? crypto::open_sealed(key, id, *raw) : std::nullopt;
              result_ = plain ? parse_token(*plain) : std::nullopt;
              if (!result_) outcome_ = controls::Fetch::unreadable;
            }
          }
          done_ = true;
        }) {}
  ~TokenFetch() {
    if (thread_.joinable()) thread_.join();
  }
  bool done() const { return done_; }
  std::optional<Token> result() {
    if (thread_.joinable()) thread_.join();
    return result_;
  }
  // After result(): what the voice service answered.
  controls::Fetch outcome() const { return outcome_; }
  int status() const { return status_; }

private:
  std::optional<Token> result_;
  controls::Fetch outcome_ = controls::Fetch::unreachable;
  int status_ = 0;
  std::atomic<bool> done_{false};
  std::thread thread_;
};

// ---------------------------------------------------------------- WASAPI & Rigmesh transport
// Lightweight shared-mode 48 kHz mono S16LE capture/render for Rigmesh voice.
// Fails open (silent no-op) when no microphone or speakers are available.
class WasapiAudio {
public:
  WasapiAudio() = default;
  ~WasapiAudio() { stop(); }

  bool start() {
    if (started_) return true;
    const HRESULT co = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    com_init_ = SUCCEEDED(co);
    IMMDeviceEnumerator *enumerator = nullptr;
    if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                                __uuidof(IMMDeviceEnumerator), reinterpret_cast<void **>(&enumerator))) ||
        !enumerator) {
      return false;
    }
    WAVEFORMATEX fmt{};
    fmt.wFormatTag = WAVE_FORMAT_PCM;
    fmt.nChannels = 1;
    fmt.nSamplesPerSec = rigmesh::kDefaultSampleRate;
    fmt.wBitsPerSample = 16;
    fmt.nBlockAlign = 2;
    fmt.nAvgBytesPerSec = fmt.nSamplesPerSec * fmt.nBlockAlign;

    IMMDevice *cap_dev = nullptr;
    if (SUCCEEDED(enumerator->GetDefaultAudioEndpoint(eCapture, eCommunications, &cap_dev)) && cap_dev) {
      if (SUCCEEDED(cap_dev->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr,
                                      reinterpret_cast<void **>(&cap_client_))) &&
          cap_client_) {
        const DWORD flags = AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM | AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY;
        if (SUCCEEDED(cap_client_->Initialize(AUDCLNT_SHAREMODE_SHARED, flags, 1000000, 0, &fmt, nullptr)) &&
            SUCCEEDED(cap_client_->GetService(__uuidof(IAudioCaptureClient),
                                              reinterpret_cast<void **>(&capture_))) &&
            SUCCEEDED(cap_client_->Start())) {
          cap_ok_ = true;
        }
      }
      cap_dev->Release();
    }

    IMMDevice *ren_dev = nullptr;
    if (SUCCEEDED(enumerator->GetDefaultAudioEndpoint(eRender, eCommunications, &ren_dev)) && ren_dev) {
      if (SUCCEEDED(ren_dev->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr,
                                      reinterpret_cast<void **>(&ren_client_))) &&
          ren_client_) {
        const DWORD flags = AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM | AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY;
        if (SUCCEEDED(ren_client_->Initialize(AUDCLNT_SHAREMODE_SHARED, flags, 1000000, 0, &fmt, nullptr)) &&
            SUCCEEDED(ren_client_->GetBufferSize(&ren_frames_)) &&
            SUCCEEDED(ren_client_->GetService(__uuidof(IAudioRenderClient),
                                              reinterpret_cast<void **>(&render_))) &&
            SUCCEEDED(ren_client_->Start())) {
          ren_ok_ = true;
        }
      }
      ren_dev->Release();
    }
    enumerator->Release();
    started_ = cap_ok_ || ren_ok_;
    return started_;
  }

  void stop() {
    if (cap_client_) {
      if (cap_ok_) cap_client_->Stop();
      if (capture_) { capture_->Release(); capture_ = nullptr; }
      cap_client_->Release();
      cap_client_ = nullptr;
      cap_ok_ = false;
    }
    if (ren_client_) {
      if (ren_ok_) ren_client_->Stop();
      if (render_) { render_->Release(); render_ = nullptr; }
      ren_client_->Release();
      ren_client_ = nullptr;
      ren_ok_ = false;
    }
    if (com_init_) { CoUninitialize(); com_init_ = false; }
    started_ = false;
  }

  std::vector<int16_t> capture_samples() {
    std::vector<int16_t> out;
    if (!cap_ok_ || !capture_) return out;
    UINT32 packet_len = 0;
    while (SUCCEEDED(capture_->GetNextPacketSize(&packet_len)) && packet_len > 0) {
      BYTE *data = nullptr;
      UINT32 frames = 0;
      DWORD flags = 0;
      if (FAILED(capture_->GetBuffer(&data, &frames, &flags, nullptr, nullptr))) break;
      const std::size_t old = out.size();
      out.resize(old + frames);
      if ((flags & AUDCLNT_BUFFERFLAGS_SILENT) || !data) {
        std::fill(out.begin() + static_cast<std::ptrdiff_t>(old), out.end(), static_cast<int16_t>(0));
      } else {
        std::memcpy(out.data() + old, data, frames * sizeof(int16_t));
      }
      capture_->ReleaseBuffer(frames);
      if (out.size() >= 4800) break;
    }
    return out;
  }

  void render_samples(const std::vector<int16_t> &samples) {
    if (!ren_ok_ || !render_ || !ren_client_ || samples.empty()) return;
    UINT32 padding = 0;
    if (FAILED(ren_client_->GetCurrentPadding(&padding)) || padding >= ren_frames_) return;
    const UINT32 avail = ren_frames_ - padding;
    const UINT32 count = static_cast<UINT32>(std::min<std::size_t>(avail, samples.size()));
    if (count == 0) return;
    BYTE *data = nullptr;
    if (SUCCEEDED(render_->GetBuffer(count, &data)) && data) {
      std::memcpy(data, samples.data(), count * sizeof(int16_t));
      render_->ReleaseBuffer(count, 0);
    }
  }

private:
  bool com_init_ = false;
  bool started_ = false;
  bool cap_ok_ = false;
  bool ren_ok_ = false;
  UINT32 ren_frames_ = 0;
  IAudioClient *cap_client_ = nullptr;
  IAudioCaptureClient *capture_ = nullptr;
  IAudioClient *ren_client_ = nullptr;
  IAudioRenderClient *render_ = nullptr;
};

class RigmeshTransport {
public:
  RigmeshTransport() = default;
  ~RigmeshTransport() { disconnect(); }

  bool connect(const std::string &url, const std::string &world, const std::string &user,
               const std::string &token) {
    disconnect();
    const auto ep = rigmesh::parse_endpoint(url);
    const auto hello = rigmesh::make_hello(world, user, "all", token);
    if (!ep || !hello) return false;
    addrinfo hints{};
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_STREAM;
    hints.ai_protocol = IPPROTO_TCP;
    addrinfo *found = nullptr;
    if (getaddrinfo(ep->host.c_str(), std::to_string(ep->port).c_str(), &hints, &found) != 0 || !found)
      return false;
    SOCKET s = INVALID_SOCKET;
    for (addrinfo *a = found; a; a = a->ai_next) {
      s = socket(a->ai_family, a->ai_socktype, a->ai_protocol);
      if (s == INVALID_SOCKET) continue;
      DWORD timeout = 3000;
      setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, reinterpret_cast<const char *>(&timeout), sizeof(timeout));
      setsockopt(s, SOL_SOCKET, SO_SNDTIMEO, reinterpret_cast<const char *>(&timeout), sizeof(timeout));
      if (::connect(s, a->ai_addr, static_cast<int>(a->ai_addrlen)) == 0) break;
      closesocket(s);
      s = INVALID_SOCKET;
    }
    freeaddrinfo(found);
    if (s == INVALID_SOCKET) return false;
    if (send(s, hello->data(), static_cast<int>(hello->size()), 0) != static_cast<int>(hello->size())) {
      closesocket(s);
      return false;
    }
    std::string reply;
    char ch = 0;
    while (reply.size() < 256) {
      if (recv(s, &ch, 1, 0) != 1) break;
      reply.push_back(ch);
      if (ch == '\n') break;
    }
    if (reply.rfind("OK ", 0) != 0) {
      closesocket(s);
      return false;
    }
    stream_id_ = static_cast<uint32_t>(std::strtoul(reply.c_str() + 3, nullptr, 10));
    u_long nonblock = 1;
    ioctlsocket(s, FIONBIO, &nonblock);
    sock_ = s;
    seq_ = 0;
    rx_.clear();
    return true;
  }

  void disconnect() {
    if (sock_ != INVALID_SOCKET) {
      closesocket(sock_);
      sock_ = INVALID_SOCKET;
    }
    rx_.clear();
    stream_id_ = 0;
  }

  bool connected() const { return sock_ != INVALID_SOCKET; }

  void send_pcm(char channel, const std::vector<int16_t> &samples, int64_t now_ms_val) {
    if (sock_ == INVALID_SOCKET || samples.empty()) return;
    std::size_t offset = 0;
    while (offset < samples.size()) {
      const std::size_t chunk = std::min<std::size_t>(rigmesh::kFrameSamples10ms, samples.size() - offset);
      rigmesh::RmadHeader h;
      h.codec = rigmesh::kCodecS16le;
      h.channels = 1;
      h.stream_id = stream_id_;
      h.seq = ++seq_;
      h.sample_rate = rigmesh::kDefaultSampleRate;
      h.frame_count = static_cast<uint16_t>(chunk);
      h.pts_us = static_cast<uint64_t>(now_ms_val) * 1000ULL;
      const std::string_view payload(reinterpret_cast<const char *>(samples.data() + offset),
                                     chunk * sizeof(int16_t));
      auto rmad = rigmesh::encode_rmad(h, payload);
      auto wire = rmad ? rigmesh::make_wire_frame(channel, *rmad) : std::nullopt;
      if (wire) {
        const int sent = send(sock_, wire->data(), static_cast<int>(wire->size()), 0);
        if (sent == SOCKET_ERROR && WSAGetLastError() != WSAEWOULDBLOCK) {
          disconnect();
          return;
        }
      }
      offset += chunk;
    }
  }

  std::vector<int16_t> poll_receive(bool deafened, int volume_percent) {
    std::vector<int16_t> played;
    if (sock_ == INVALID_SOCKET) return played;
    char buf[4096];
    for (;;) {
      const int got = recv(sock_, buf, static_cast<int>(sizeof(buf)), 0);
      if (got > 0) {
        rx_.append(buf, static_cast<std::size_t>(got));
        if (rx_.size() > 262144) { disconnect(); return played; }
      } else if (got == 0) {
        disconnect();
        return played;
      } else {
        const int err = WSAGetLastError();
        if (err != WSAEWOULDBLOCK) disconnect();
        break;
      }
    }
    bool wire_err = false;
    while (auto wf = rigmesh::take_wire_frame(rx_, wire_err)) {
      if (deafened) continue;
      auto decoded = rigmesh::decode_rmad(wf->rmad);
      if (!decoded || decoded->first.codec != rigmesh::kCodecS16le || decoded->second.empty()) continue;
      const std::size_t n = decoded->second.size() / sizeof(int16_t);
      std::vector<int16_t> pcm(n);
      std::memcpy(pcm.data(), decoded->second.data(), n * sizeof(int16_t));
      rigmesh::scale_pcm_s16le(pcm, volume_percent);
      played.insert(played.end(), pcm.begin(), pcm.end());
    }
    if (wire_err) disconnect();
    return played;
  }

private:
  SOCKET sock_ = INVALID_SOCKET;
  uint32_t stream_id_ = 0;
  uint32_t seq_ = 0;
  std::string rx_;
};

// ---------------------------------------------------------------- Discord
// Lines for the launcher (--chat 2 only; a no-op otherwise).
using Emit = std::function<void(const std::string &)>;

struct Voice {
  std::unique_ptr<sdk::Client> client;
  bool ready = false;
  bool connecting = false;
  std::string server;
  uint64_t me = 0;
  struct ActiveCall {
    sdk::Call call;
    CallMixState mix;
  };
  std::map<uint64_t, ActiveCall> calls; // one mixer per SDK call
  // Voice controls (--chat 2).
  Emit emit = [](const std::string &) {};
  controls::Settings settings;
  controls::Speakers speakers;
  std::map<uint64_t, std::string> names; // Discord ID -> display name, this run only

  void connect(const Token &token) {
    server = token.server;
    me = token.user;
    speakers.set_me(me);
    client->SetApplicationId(token.application);
    connecting = true;
    emit(controls::state_event(controls::State::connecting));
    client->UpdateToken(token.access_token, [this](bool ok, std::string error) {
      if (ok) client->Connect();
      else {
        connecting = false;
        std::cout << "Voice sign-in failed: " << error << "\n";
        emit(controls::error_event("signin", error));
      }
    });
  }

  const std::string &name(uint64_t user) {
    auto found = names.find(user);
    if (found != names.end() && !found->second.empty()) return found->second;
    return names[user] = client->UserName(user);
  }

  // A speaking change in one call: passed on only for players this player hears.
  void speaking(uint64_t lobby, uint64_t user, bool on) {
    auto found = calls.find(lobby);
    if (found == calls.end()) return;
    const auto &mix = found->second.mix;
    const bool audible = !settings.deafened && mix.hears(user);
    const bool team = mix.kind == LobbyKind::team;
    if (auto line = speakers.update(lobby, team, user, on, audible, on ? name(user) : std::string{})) emit(*line);
  }

  // A speaker who went out of sight, or a radio the game closed, is no
  // longer shown as talking.
  void check_speakers() {
    for (const auto &[lobby, user] : speakers.shown()) {
      auto found = calls.find(lobby);
      const bool audible = found != calls.end() && !settings.deafened && found->second.mix.hears(user);
      if (!audible && user != me)
        if (auto line = speakers.quiet(lobby, user)) emit(*line);
    }
  }

  void start_call(uint64_t lobby, LobbyKind kind, const std::string &team) {
    auto started = client->StartCall(lobby);
    if (!started) started = client->GetCall(lobby);
    if (!started) return;
    sdk::Call call = std::move(*started);
    call.SetAudioModePTT();
    call.SetPTTReleaseDelay(20);
    CallMixState mix{kind, kind == LobbyKind::team ? team : std::string{}};
    mix.initialize(call);
    call.SetSpeakingStatusChangedCallback([this, lobby](uint64_t user, bool on) { speaking(lobby, user, on); });
    calls.emplace(lobby, ActiveCall{std::move(call), std::move(mix)});
    settings.reapply(*client);
    std::cout << (kind == LobbyKind::region ? "Joined region voice.\n" : "Joined team radio.\n");
  }

  void end_call(uint64_t lobby) {
    auto found = calls.find(lobby);
    if (found == calls.end()) return;
    found->second.mix.close(found->second.call);
    client->EndCall(lobby);
    calls.erase(found);
    for (const auto &line : speakers.clear_lobby(lobby)) emit(line);
  }

  // Joins the bot's lobbies for this world and team; leaves any that no
  // longer apply (team change, world change, removed by the bot).
  void reconcile(const std::string &team) {
    if (!ready) return;
    std::map<uint64_t, LobbyKind> wanted;
    for (uint64_t lobby : client->GetLobbyIds()) {
      const auto fields = client->LobbyMetadata(lobby);
      if (!fields) continue;
      const LobbyKind kind = lobby_kind(*fields, server, team);
      if (kind != LobbyKind::none) wanted[lobby] = kind;
    }
    for (auto it = calls.begin(); it != calls.end();) {
      const auto &[lobby, active] = *it++;
      auto keep = wanted.find(lobby);
      if (keep == wanted.end() || keep->second != active.mix.kind ||
          (active.mix.kind == LobbyKind::team && active.mix.team != team))
        end_call(lobby);
    }
    for (const auto &[lobby, kind] : wanted)
      if (!calls.count(lobby)) start_call(lobby, kind, team);
  }

  void apply(const std::optional<GameState> &state, int64_t at, int64_t now) {
    const std::optional<GameState> unavailable;
    for (auto &[lobby, active] : calls)
      active.mix.apply(active.call, ready ? state : unavailable, at, now);
  }

  // One launcher control. Returns false for leave (the caller quits).
  bool control(const controls::Command &command) {
    if (command.kind == controls::Kind::leave) return false;
    const bool was_deaf = settings.deafened;
    if (settings.apply(command, *client)) {
      if (was_deaf && !settings.deafened)
        for (auto &[lobby, active] : calls) active.mix.restore(active.call);
      if (settings.deafened)
        for (const auto &line : speakers.clear_all()) emit(line);
    }
    emit(settings.event());
    return true;
  }

  void close_microphones() {
    for (auto &[lobby, active] : calls) active.mix.close(active.call);
  }

  void drop_calls() {
    calls.clear();
    for (const auto &line : speakers.clear_all()) emit(line);
  }

  // The team radio lobby joined now, or 0.
  uint64_t team_lobby() const {
    for (const auto &[lobby, active] : calls)
      if (active.mix.kind == LobbyKind::team) return lobby;
    return 0;
  }
};

// Launcher commands after the key line (--chat 1 or 2). Read on a thread of
// its own; the main loop takes them. End of input just ends the reading.
class Commands {
public:
  void start() {
    std::thread([this] {
      std::string line;
      while (std::getline(std::cin, line)) {
        if (line.size() > chat::max_command) continue;
        std::lock_guard<std::mutex> lock(mutex_);
        if (queue_.size() < 32) queue_.push_back(std::move(line));
      }
    }).detach();
  }
  std::deque<std::string> take() {
    std::lock_guard<std::mutex> lock(mutex_);
    return std::exchange(queue_, {});
  }

private:
  std::mutex mutex_;
  std::deque<std::string> queue_;
};

void chat_out(const std::string &line) { std::cout << line << '\n' << std::flush; }

std::optional<std::string> read_key() {
  std::string line;
  if (!std::getline(std::cin, line)) return std::nullopt;
  while (!line.empty() && (line.back() == '\r' || line.back() == '\n' || line.back() == ' '))
    line.pop_back();
  if (!valid_voice_key(line)) return std::nullopt;
  return line;
}

} // namespace

int main(int argc, char **argv) {
  auto args = parse_arguments(argc, argv);
  if (!args) {
    std::cerr << "usage: civ13-voice --host <address> --port <port> [--watch-pid <pid>] [--chat 1|2]"
                 " (voice key on stdin)\n";
    return static_cast<int>(Exit::arguments);
  }
  const auto key = read_key();
  if (!key) {
    std::cerr << "No voice key on stdin.\n";
    return static_cast<int>(Exit::arguments);
  }
  const auto poll = crypto::poll_id(*key);
  const auto token_id = crypto::token_id(*key);
  if (!poll || !token_id) return static_cast<int>(Exit::arguments);

  WSADATA wsa;
  if (WSAStartup(MAKEWORD(2, 2), &wsa) != 0) return static_cast<int>(Exit::arguments);
  SetConsoleCtrlHandler(on_console_control, TRUE);
  HANDLE watched = args->watch_pid ? OpenProcess(SYNCHRONIZE, FALSE, args->watch_pid) : nullptr;

  // The SDK runtime ships beside this app (discord_partner_sdk.dll); it is
  // optional when Rigmesh transport carries voice audio directly.
  const sdk::Api *api = sdk::load();
  Voice voice;
  const bool controlled = args->chat >= controls::version;
  if (controlled) voice.emit = chat_out;
  bool token_wanted = true;
  if (api) {
    voice.client = std::make_unique<sdk::Client>(*api);
    voice.client->AddLogCallback([](std::string message) { std::cerr << "[discord] " << message << "\n"; });
    voice.client->SetStatusChangedCallback([&voice](int status, int error) {
      voice.ready = status == Discord_Client_Status_Ready;
      if (status == Discord_Client_Status_Ready) {
        voice.connecting = false;
        std::cout << "Voice connected.\n";
        voice.emit(controls::state_event(controls::State::connected));
        voice.settings.reapply(*voice.client);
      } else if (status == Discord_Client_Status_Disconnected) {
        voice.connecting = false;
        voice.close_microphones();
        voice.drop_calls();
        voice.emit(controls::state_event(controls::State::disconnected));
        if (error != Discord_Client_Error_None) {
          const auto reason = voice.client->ErrorToString(error);
          std::cout << "Voice disconnected: " << reason << "\n";
          voice.emit(controls::error_event("discord", reason));
        }
      }
    });
    voice.client->SetTokenExpirationCallback([&token_wanted]() { token_wanted = true; });
  }

  // Team chat (--chat 1 or 2): lines of the team lobby to the launcher, and
  // its sends to that lobby. The Commands object outlives the detached reader.
  static Commands commands;
  std::unique_ptr<chat::Session> team_chat;
  if (args->chat) {
    team_chat = std::make_unique<chat::Session>(
        chat_out,
        [&voice](uint64_t lobby, const std::string &text, chat::Session::Done done) {
          if (voice.client) voice.client->SendLobbyMessage(lobby, text, [done](bool ok) { done(ok); });
          else done(false);
        },
        args->chat);
    if (voice.client) {
      auto to_chat = [&voice](const sdk::Message &message) {
        chat::Line line;
        line.sent_ms = message.sent_ms;
        line.text = message.content;
        line.own = message.author == voice.me;
        auto origin = message.metadata.find("civ13_origin");
        line.from_game = origin != message.metadata.end() && origin->second == "game";
        line.name = message.name;
        return std::pair{std::move(line), chat::parse_moderation(message.moderation_metadata)};
      };
      voice.client->SetMessageCreatedCallback([&voice, &team_chat, to_chat](uint64_t id) {
        if (!team_chat || !voice.client) return;
        auto message = voice.client->GetMessage(id);
        if (!message || !message->lobby) return;
        auto [line, mod] = to_chat(*message);
        team_chat->message(message->lobby, message->id, line, mod);
      });
      voice.client->SetMessageUpdatedCallback([&voice, &team_chat, to_chat](uint64_t id) {
        if (!team_chat || !voice.client) return;
        auto message = voice.client->GetMessage(id);
        if (!message || !message->lobby) return;
        auto [line, mod] = to_chat(*message);
        team_chat->message_updated(message->lobby, message->id, line, mod);
      });
    }
    commands.start();
  }
  if (controlled) {
    voice.emit(controls::state_event(controls::State::waiting));
    voice.emit(voice.settings.event());
  }

  WasapiAudio wasapi;
  RigmeshTransport rigmesh_tx;
  std::string active_transport = "none";
  GamePoller game(args->host, args->port, *poll);
  std::unique_ptr<TokenFetch> fetch;
  controls::TokenHealth token_health;
  int64_t next_fetch = 0, next_reconcile = 0, refresh_at = 0;
  int64_t fetch_delay = 2000;
  bool signed_in = false, left = false;
  const int64_t started = now_ms();
  int exit_code = static_cast<int>(Exit::closed);

  while (!quit_requested && !left) {
    if (api) api->RunCallbacks();
    const int64_t now = now_ms();
    if (watched && WaitForSingleObject(watched, 0) == WAIT_OBJECT_0) break; // the game closed
    auto [state, at] = game.latest();
    // The game stopped knowing this key (disconnected), or never answered.
    if (state && state->ready == -1 && now - at < 1000 && now - started > 30000) {
      exit_code = static_cast<int>(Exit::game_gone);
      break;
    }
    if (!state && now - started > 120000) {
      exit_code = static_cast<int>(Exit::game_gone);
      break;
    }
    // Token: once the game has a token address, ask the bot until it is ready.
    if (refresh_at && now >= refresh_at) token_wanted = true;
    if (token_wanted && !fetch && now >= next_fetch && state && state->ready >= 0 &&
        !state->token_url.empty()) {
      if (auto url = parse_url(state->token_url))
        fetch = std::make_unique<TokenFetch>(*url, *key, *token_id);
    }
    if (fetch && fetch->done()) {
      auto token = fetch->result();
      if (auto line = token_health.record(fetch->outcome(), fetch->status())) voice.emit(*line);
      fetch.reset();
      if (token) {
        token_wanted = false;
        fetch_delay = 2000;
        // Tokens cannot be refreshed; ask for a fresh one halfway through.
        refresh_at = now + std::min<int64_t>(token->expires_in, 7 * 24 * 3600) * 500;
        const bool use_rigmesh = token->transport == "rigmesh" || token->transport == "hybrid";
        const bool use_discord = (token->transport == "discord" || token->transport == "hybrid") && voice.client != nullptr;
        if (token->transport == "discord" && !voice.client) {
          std::cerr << "Voice chat needs discord_partner_sdk.dll beside civ13-voice.exe.\n";
          exit_code = static_cast<int>(Exit::sdk_missing);
          break;
        }
        if (use_rigmesh) {
          wasapi.start();
          if (rigmesh_tx.connect(token->rigmesh_url, token->server, token->rigmesh_user, token->rigmesh_token)) {
            active_transport = use_discord ? "hybrid" : "rigmesh";
            if (controlled) voice.emit(controls::transport_event(active_transport));
            if (!use_discord) {
              std::cout << "Voice connected (Rigmesh).\n";
              voice.emit(controls::state_event(controls::State::connected));
            }
          }
        }
        if (use_discord) {
          if (!use_rigmesh) {
            active_transport = "discord";
            if (controlled) voice.emit(controls::transport_event("discord"));
          }
          if (!signed_in || token->server != voice.server) {
            signed_in = true;
            voice.connect(*token);
          } else {
            voice.client->UpdateToken(token->access_token, [](bool, std::string) {});
          }
        }
      } else {
        next_fetch = now + fetch_delay;
        fetch_delay = std::min<int64_t>(fetch_delay * 2, 15000);
      }
    }
    if (now >= next_reconcile) {
      next_reconcile = now + 500;
      const std::string team = fresh_state(state, at, now) ? state->team : std::string{};
      if (voice.client) voice.reconcile(team);
      if (team_chat) team_chat->set_lobby(voice.team_lobby(), team);
    }
    if (team_chat)
      for (const auto &line : commands.take()) {
        if (auto command = controlled ? controls::parse_command(line) : std::nullopt) {
          if (command->kind == controls::Kind::retry) {
            token_health.retry();
            next_fetch = now;
            fetch_delay = 2000;
          } else if (voice.client) {
            if (!voice.control(*command)) left = true;
          } else {
            if (command->kind == controls::Kind::leave) left = true;
            else if (command->kind == controls::Kind::mute) { voice.settings.muted = (command->value != 0); voice.emit(voice.settings.event()); }
            else if (command->kind == controls::Kind::deafen) { voice.settings.deafened = (command->value != 0); voice.emit(voice.settings.event()); }
            else if (command->kind == controls::Kind::volume) { voice.settings.volume = command->value; voice.emit(voice.settings.event()); }
          }
        } else {
          team_chat->command(line, now);
        }
      }
    const bool is_fresh = fresh_state(state, at, now);
    const bool eff_muted = voice.settings.muted || (is_fresh && state->self_mute.value_or(false));
    const bool eff_deaf = voice.settings.deafened || (is_fresh && state->self_deaf.value_or(false));
    const int eff_vol = (is_fresh && state->in_game_volume.has_value()) ? *state->in_game_volume : voice.settings.volume;
    if (rigmesh_tx.connected()) {
      const char ch = rigmesh::active_channel(is_fresh, eff_muted, eff_deaf,
                                              is_fresh && state->speak,
                                              is_fresh && state->talk,
                                              is_fresh && state->radio_talk,
                                              is_fresh && state->team_talk);
      auto captured = wasapi.capture_samples();
      if (ch != 0 && !captured.empty()) rigmesh_tx.send_pcm(ch, captured, now);
      auto received = rigmesh_tx.poll_receive(eff_deaf, eff_vol);
      if (!received.empty()) wasapi.render_samples(received);
    }
    if (voice.client) voice.apply(state, at, now);
    if (controlled && voice.client) voice.check_speakers();
    std::this_thread::sleep_for(std::chrono::milliseconds(10));
  }

  rigmesh_tx.disconnect();
  wasapi.stop();
  if (voice.client) {
    voice.close_microphones();
    for (auto it = voice.calls.begin(); it != voice.calls.end();) voice.end_call((it++)->first);
    voice.client->Disconnect();
    for (int i = 0; i < 30; ++i) {
      api->RunCallbacks();
      std::this_thread::sleep_for(std::chrono::milliseconds(10));
    }
    voice.drop_calls();
  }
  if (left) voice.emit(controls::state_event(controls::State::left));
  team_chat.reset();
  voice.client.reset();
  if (watched) CloseHandle(watched);
  WSACleanup();
  std::cout << "Voice closed.\n";
  return exit_code;
}
