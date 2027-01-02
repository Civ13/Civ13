#include "peer.hpp"
#include <algorithm>
#include <limits>
#include <stdexcept>

namespace civ13::social {
namespace {
uint64_t little(std::span<const uint8_t> b) {
  uint64_t n = 0;
  for (size_t i = 0; i < b.size(); ++i)
    n |= uint64_t(b[i]) << (8 * i);
  return n;
}
void put(std::vector<uint8_t> &b, size_t at, uint64_t n, size_t size) {
  for (size_t i = 0; i < size; ++i)
    b[at + i] = uint8_t(n >> (8 * i));
}
bool text(const std::string &s, size_t limit = 96) noexcept {
  if (s.empty() || s.size() > limit)
    return false;
  for (size_t i = 0; i < s.size();) {
    auto c = uint8_t(s[i++]);
    uint32_t cp = c;
    size_t more = 0;
    uint32_t minimum = 0;
    if (c >= 0xc2 && c <= 0xdf) {
      cp = c & 31;
      more = 1;
      minimum = 0x80;
    } else if (c >= 0xe0 && c <= 0xef) {
      cp = c & 15;
      more = 2;
      minimum = 0x800;
    } else if (c >= 0xf0 && c <= 0xf4) {
      cp = c & 7;
      more = 3;
      minimum = 0x10000;
    } else if (c >= 0x80)
      return false;
    if (i + more > s.size())
      return false;
    for (size_t j = 0; j < more; ++j) {
      auto d = uint8_t(s[i++]);
      if ((d & 0xc0) != 0x80)
        return false;
      cp = (cp << 6) | (d & 63);
    }
    if (cp < minimum || cp > 0x10ffff || (cp >= 0xd800 && cp <= 0xdfff) ||
        cp <= 31 || (cp >= 127 && cp <= 159))
      return false;
  }
  return true;
}
bool ascii(const std::string &s, size_t limit) noexcept {
  if (s.empty() || s.size() > limit)
    return false;
  for (char c : s)
    if (c < 0x20 || c > 0x7e)
      return false;
  return true;
}
// Length of the valid, non-control UTF-8 character at s[i], or 0.
size_t character(const std::string &s, size_t i) noexcept {
  auto c = uint8_t(s[i]);
  size_t n = c < 0x80 ? 1 : c >= 0xc2 && c <= 0xdf ? 2 : c >= 0xe0 && c <= 0xef ? 3
           : c >= 0xf0 && c <= 0xf4 ? 4 : 0;
  if (n == 0 || i + n > s.size())
    return 0;
  return text(s.substr(i, n), 4) ? n : 0;
}
void add(std::vector<uint8_t> &b, uint64_t n, size_t size) {
  auto at = b.size();
  b.resize(at + size);
  put(b, at, n, size);
}
} // namespace
std::string fit_text(const std::string &value, size_t limit, bool *shortened) {
  std::string out;
  bool cut = false;
  for (size_t i = 0; i < value.size();) {
    auto n = character(value, i);
    std::string piece = n ? value.substr(i, n) : std::string(1, '?');
    i += n ? n : 1;
    if (out.size() + piece.size() > limit) {
      cut = true;
      break;
    }
    out += piece;
  }
  if (shortened)
    *shortened = cut;
  return out;
}
bool valid_dm_text(const std::string &value) noexcept { return text(value, max_dm); }
SocialEvent social_status_event(SocialState state, uint64_t self, const std::string &name) {
  if (uint8_t(state) > uint8_t(SocialState::failed))
    throw std::invalid_argument("social state");
  auto shown = fit_text(name, max_name);
  std::vector<uint8_t> b{social_version, uint8_t(state)};
  add(b, self, 8);
  b.push_back(uint8_t(shown.size()));
  b.insert(b.end(), shown.begin(), shown.end());
  return {Op::social_status, std::move(b)};
}
SocialEvent friend_event(const Friend &f) {
  if (f.id == 0)
    throw std::invalid_argument("friend");
  auto name = fit_text(f.name, max_name), place = fit_text(f.place, max_place);
  std::string party = ascii(f.party, max_party_id) ? f.party : std::string();
  std::vector<uint8_t> b{social_version, uint8_t(f.flags & 7), f.status};
  add(b, f.id, 8);
  for (auto *t : {&name, &place, &party})
    b.push_back(uint8_t(t->size()));
  for (auto *t : {&name, &place, &party})
    b.insert(b.end(), t->begin(), t->end());
  return {Op::friend_update, std::move(b)};
}
SocialEvent friend_removed_event(uint64_t id) {
  if (id == 0)
    throw std::invalid_argument("friend");
  std::vector<uint8_t> b{social_version};
  add(b, id, 8);
  return {Op::friend_removed, std::move(b)};
}
SocialEvent dm_result_event(uint64_t request, bool ok) {
  if (request == 0)
    throw std::invalid_argument("request");
  std::vector<uint8_t> b{social_version, uint8_t(ok ? 1 : 0)};
  add(b, request, 8);
  return {Op::dm_result, std::move(b)};
}
SocialEvent dm_event(const Dm &d) {
  if (d.author == 0 || d.other == 0)
    throw std::invalid_argument("dm");
  bool cut = false;
  auto shown = fit_text(d.text, max_dm, &cut);
  std::vector<uint8_t> b{social_version, uint8_t((d.outgoing ? 1 : 0) | (cut ? 2 : 0))};
  add(b, d.author, 8);
  add(b, d.other, 8);
  add(b, d.sent, 8);
  b.insert(b.end(), shown.begin(), shown.end());
  return {Op::dm, std::move(b)};
}
SocialEvent dm_moderated_event(const Dm &d) {
  if (d.id == 0 || d.author == 0 || d.other == 0 ||
      uint8_t(d.action) > uint8_t(ModerationAction::replace))
    throw std::invalid_argument("dm_moderated");
  bool cut = false;
  std::string shown;
  if (d.action == ModerationAction::show || d.action == ModerationAction::replace)
    shown = fit_text(d.text, max_dm, &cut);
  std::vector<uint8_t> b{moderation_version, uint8_t((d.outgoing ? 1 : 0) | (cut ? 2 : 0)),
                         uint8_t(d.action)};
  add(b, d.id, 8);
  add(b, d.author, 8);
  add(b, d.other, 8);
  add(b, d.sent, 8);
  b.insert(b.end(), shown.begin(), shown.end());
  return {Op::dm_moderated, std::move(b)};
}
bool valid_invite_text(const std::string &value) noexcept {
  return value.empty() || text(value, max_invite_text);
}
SocialEvent invite_event(const Invite &v) {
  if (v.id == 0 || v.sender == 0 || uint8_t(v.kind) > uint8_t(InviteKind::join_request))
    throw std::invalid_argument("invite");
  auto name = fit_text(v.name, max_name);
  if (name.empty())
    name = std::to_string(v.sender);
  std::string party = ascii(v.party, max_party_id) ? v.party : std::string();
  std::vector<uint8_t> b{invite_version, uint8_t(v.kind)};
  add(b, v.id, 8);
  add(b, v.sender, 8);
  b.push_back(uint8_t(name.size()));
  b.push_back(uint8_t(party.size()));
  b.insert(b.end(), name.begin(), name.end());
  b.insert(b.end(), party.begin(), party.end());
  return {Op::invite, std::move(b)};
}
SocialEvent invite_removed_event(uint64_t id) {
  if (id == 0)
    throw std::invalid_argument("invite");
  std::vector<uint8_t> b{invite_version};
  add(b, id, 8);
  return {Op::invite_removed, std::move(b)};
}
SocialEvent invite_result_event(uint64_t request, InviteOutcome outcome) {
  if (request == 0 || uint8_t(outcome) > uint8_t(InviteOutcome::signed_out))
    throw std::invalid_argument("invite result");
  std::vector<uint8_t> b{invite_version, uint8_t(outcome)};
  add(b, request, 8);
  return {Op::invite_result, std::move(b)};
}
bool valid_username(const std::string &value) noexcept {
  if (value.size() < min_username || !ascii(value, max_username))
    return false;
  return value.find(' ') == std::string::npos;
}
SocialEvent relation_event(const Relation &r) {
  if (r.id == 0)
    throw std::invalid_argument("relation");
  auto type = [](RelationType t) {
    return uint8_t(t) > uint8_t(RelationType::pending_outgoing) ? uint8_t(0) : uint8_t(t);
  };
  auto name = fit_text(r.name, max_name);
  if (name.empty())
    name = std::to_string(r.id);
  std::vector<uint8_t> b{relation_version, type(r.discord), type(r.game), uint8_t(r.provisional ? 1 : 0)};
  add(b, r.id, 8);
  b.push_back(uint8_t(name.size()));
  b.insert(b.end(), name.begin(), name.end());
  return {Op::relation, std::move(b)};
}
SocialEvent relation_result_event(uint64_t request, RelationOutcome outcome) {
  if (request == 0 || uint8_t(outcome) > uint8_t(RelationOutcome::signed_out))
    throw std::invalid_argument("relation result");
  std::vector<uint8_t> b{relation_version, uint8_t(outcome)};
  add(b, request, 8);
  return {Op::relation_result, std::move(b)};
}
SocialEvent relations_loaded_event() { return {Op::relations_loaded, {relation_version}}; }
uint64_t application_id(const Profile &p) {
  if (p.application.empty() || p.application.size() > 20 ||
      p.application[0] == '0')
    throw std::invalid_argument("application");
  uint64_t n = 0;
  for (char c : p.application) {
    if (c < '0' || c > '9' ||
        n > (std::numeric_limits<uint64_t>::max() - uint64_t(c - '0')) / 10)
      throw std::invalid_argument("application");
    n = n * 10 + uint64_t(c - '0');
  }
  return n;
}
bool valid_profile(const Profile &p) noexcept {
  try {
    return (p.provider == "Civ13.com" || p.provider == "ValZarGaming") &&
           (p.port == 1714 || p.port == 1715) && application_id(p) != 0;
  } catch (...) {
    return false;
  }
}
bool valid_join_secret(const std::string &secret) noexcept {
  return ascii(secret, max_join_secret);
}
bool valid_activity(const Activity &a) noexcept {
  if (!text(a.details) || !text(a.state))
    return false;
  if (!a.joinable())
    return a.party_size == 0 && a.party_max == 0;
  // Discord shows Join only while the party has room.
  return ascii(a.party, max_party_id) && valid_join_secret(a.join) &&
         a.party_size >= 1 && a.party_size < a.party_max &&
         a.party_max <= 1000;
}
std::vector<uint8_t> join_activity_bytes(const Activity &a) {
  if (!a.joinable() || !valid_activity(a))
    throw std::invalid_argument("activity");
  std::vector<uint8_t> b(9);
  b[0] = join_version;
  b[1] = uint8_t(a.details.size());
  b[2] = uint8_t(a.state.size());
  b[3] = uint8_t(a.party.size());
  b[4] = uint8_t(a.join.size());
  put(b, 5, a.party_size, 2);
  put(b, 7, a.party_max, 2);
  for (auto *field : {&a.details, &a.state, &a.party, &a.join})
    b.insert(b.end(), field->begin(), field->end());
  if (b.size() > 256)
    throw std::invalid_argument("activity");
  return b;
}
std::vector<uint8_t> profile_bytes(const Profile &p) {
  if (!valid_profile(p))
    throw std::invalid_argument("profile");
  std::vector<uint8_t> b(4 + p.provider.size() + p.application.size());
  put(b, 0, p.port, 2);
  b[2] = uint8_t(p.provider.size());
  b[3] = uint8_t(p.application.size());
  std::copy(p.provider.begin(), p.provider.end(), b.begin() + 4);
  std::copy(p.application.begin(), p.application.end(),
            b.begin() + 4 + p.provider.size());
  return b;
}
std::vector<uint8_t> encode(const Frame &f) {
  if (f.id == 0 || f.payload.size() > 256 || uint8_t(f.op) < 1 ||
      uint8_t(f.op) > uint8_t(Op::relations_loaded))
    throw std::invalid_argument("frame");
  std::vector<uint8_t> b(20 + f.payload.size());
  b[0] = 'C';
  b[1] = '1';
  b[2] = '3';
  b[3] = 'S';
  b[4] = 1;
  b[5] = uint8_t(f.op);
  put(b, 8, f.id, 8);
  put(b, 16, f.payload.size(), 4);
  std::copy(f.payload.begin(), f.payload.end(), b.begin() + 20);
  return b;
}
Peer::Peer(Profile p, Backend &backend, int64_t now)
    : expected_(std::move(p)), backend_(backend), previous_(now), lease_(now) {
  if (now < 0 || !valid_profile(expected_))
    throw std::invalid_argument("profile/clock");
}
Peer::~Peer() { close(); }
void Peer::owner() const {
  if (std::this_thread::get_id() != owner_)
    throw std::logic_error("peer owner");
}
bool Peer::time(int64_t now) {
  if (closed_)
    return false;
  if (now < previous_ || now - lease_ >= (started_ ? 5000 : 3000)) {
    close();
    return false;
  }
  previous_ = now;
  return true;
}
void Peer::queue(Frame f) {
  if (output_) {
    close();
    return;
  }
  output_ = std::move(f);
}
void Peer::feed(std::span<const uint8_t> bytes, int64_t now) {
  owner();
  if (!time(now))
    return;
  if (bytes.size() > 276) {
    close();
    return;
  }
  try {
    while (!bytes.empty() && !closed_) {
      auto count = std::min(needed_ - used_, bytes.size());
      std::copy_n(bytes.begin(), count, buffer_.begin() + used_);
      used_ += count;
      bytes = bytes.subspan(count);
      if (used_ < needed_)
        continue;
      auto b = std::span<const uint8_t>(buffer_);
      if (b[0] != 'C' || b[1] != '1' || b[2] != '3' || b[3] != 'S' ||
          b[4] != 1 || b[5] < 1 || b[5] > uint8_t(Op::relations_loaded) || b[6] || b[7] ||
          little(b.subspan(8, 8)) == 0 || little(b.subspan(16, 4)) > 256) {
        close();
        return;
      }
      needed_ = 20 + size_t(little(b.subspan(16, 4)));
      if (used_ < needed_)
        continue;
      Frame f{Op(b[5]),
              little(b.subspan(8, 8)),
              {b.begin() + 20, b.begin() + needed_}};
      used_ = 0;
      needed_ = 20;
      accept(std::move(f), now);
    }
  } catch (...) {
    close();
  }
}
void Peer::accept(Frame f, int64_t now) {
  if (f.id <= sequence_) {
    close();
    return;
  }
  sequence_ = f.id;
  if (!started_) {
    if (f.op != Op::hello || f.payload != profile_bytes(expected_)) {
      close();
      return;
    }
    started_ = true;
    lease_ = now;
    if (!backend_.start(application_id(expected_))) {
      close();
      return;
    }
    queue({Op::ready, f.id, std::move(f.payload)});
    return;
  }
  if (f.op == Op::publish) {
    if (!ready_ || pending_ || output_ || f.payload.size() < 4) {
      close();
      return;
    }
    size_t a = f.payload[0], b = f.payload[1];
    if (a + b + 2 != f.payload.size()) {
      close();
      return;
    }
    Activity value{
        std::string(f.payload.begin() + 2, f.payload.begin() + 2 + a),
        std::string(f.payload.begin() + 2 + a, f.payload.end())};
    if (!valid_activity(value)) {
      close();
      return;
    }
    pending_ = true;
    publication_ = f.id;
    if (!backend_.publish(value))
      close();
  } else if (f.op == Op::publish_join) {
    if (!ready_ || pending_ || output_ || f.payload.size() < 9 ||
        f.payload[0] != join_version) {
      close();
      return;
    }
    const auto &p = f.payload;
    size_t lengths[4] = {p[1], p[2], p[3], p[4]};
    if (9 + lengths[0] + lengths[1] + lengths[2] + lengths[3] != p.size()) {
      close();
      return;
    }
    Activity value;
    value.party_size = uint16_t(p[5] | (p[6] << 8));
    value.party_max = uint16_t(p[7] | (p[8] << 8));
    size_t at = 9;
    for (auto [field, n] : {std::pair{&value.details, lengths[0]},
                            std::pair{&value.state, lengths[1]},
                            std::pair{&value.party, lengths[2]},
                            std::pair{&value.join, lengths[3]}}) {
      field->assign(p.begin() + at, p.begin() + at + n);
      at += n;
    }
    if (!value.joinable() || !valid_activity(value)) {
      close();
      return;
    }
    pending_ = true;
    publication_ = f.id;
    if (!backend_.publish(value))
      close();
  } else if (f.op == Op::clear && f.payload.empty()) {
    if (pending_ || (output_ && output_->op == Op::result)) {
      close();
      return;
    }
    backend_.clear();
  } else if (f.op == Op::social) {
    if (!ready_ || f.payload.size() != 2 || f.payload[0] != social_version ||
        f.payload[1] > 3) {
      close();
      return;
    }
    if (backend_.social(f.payload[1]))
      social_on_ = f.payload[1] != 0;
    else {
      social_on_ = false;
      social_refused_ = true; // tick reports unsupported
    }
    if (!social_on_ && invites_on_) {
      invites_on_ = false;
      backend_.invites(false);
    }
    if (!social_on_ && relations_on_) {
      relations_on_ = false;
      backend_.relations(false);
    }
    if (!social_on_ && moderation_on_) {
      moderation_on_ = false;
      backend_.moderation(false);
    }
  } else if (f.op == Op::moderation) {
    if (!ready_ || f.payload.size() != 2 || f.payload[0] != moderation_version ||
        f.payload[1] > 1) {
      close();
      return;
    }
    moderation_on_ = f.payload[1] == 1 && social_on_ && backend_.moderation(true);
    if (!moderation_on_)
      backend_.moderation(false);
  } else if (f.op == Op::relations) {
    if (!ready_ || f.payload.size() != 2 || f.payload[0] != relation_version ||
        f.payload[1] > 1) {
      close();
      return;
    }
    // Like invites: without a social session, or a backend without the
    // relation entry points, the launcher just sees no requests or blocks.
    relations_on_ = f.payload[1] == 1 && social_on_ && backend_.relations(true);
    if (!relations_on_)
      backend_.relations(false);
  } else if (f.op == Op::relation_action) {
    const auto &p = f.payload;
    if (!ready_ || !relations_on_ || p.size() < 18 || p[0] != relation_version ||
        p[1] < uint8_t(RelationAction::add_game_friend) || p[1] > uint8_t(RelationAction::unblock)) {
      close();
      return;
    }
    auto action = RelationAction(p[1]);
    auto request = little(std::span(p).subspan(2, 8));
    auto target = little(std::span(p).subspan(10, 8));
    std::string name(p.begin() + 18, p.end());
    const bool by_name = action == RelationAction::add_game_friend_by_name ||
                         action == RelationAction::add_discord_friend_by_name;
    if (request == 0 || (by_name ? target != 0 || !valid_username(name) : target == 0 || !name.empty())) {
      close();
      return;
    }
    if (!backend_.relation_action(action, request, target, name))
      close();
  } else if (f.op == Op::invites) {
    if (!ready_ || f.payload.size() != 2 || f.payload[0] != invite_version ||
        f.payload[1] > 1) {
      close();
      return;
    }
    // Without a social session, or a backend without invites, nothing is
    // forwarded; the launcher just never sees an invite.
    invites_on_ = f.payload[1] == 1 && social_on_ && backend_.invites(true);
    if (!invites_on_)
      backend_.invites(false);
  } else if (f.op == Op::invite_action) {
    const auto &p = f.payload;
    if (!ready_ || !invites_on_ || p.size() < 18 || p[0] != invite_version ||
        p[1] < uint8_t(InviteAction::accept) || p[1] > uint8_t(InviteAction::ask_to_join)) {
      close();
      return;
    }
    auto action = InviteAction(p[1]);
    auto request = little(std::span(p).subspan(2, 8));
    auto target = little(std::span(p).subspan(10, 8));
    std::string message(p.begin() + 18, p.end());
    if (request == 0 || target == 0 || !valid_invite_text(message) ||
        (action != InviteAction::send_invite && !message.empty())) {
      close();
      return;
    }
    if (!backend_.invite_action(action, request, target, message))
      close();
  } else if (f.op == Op::send_dm) {
    const auto &p = f.payload;
    if (!ready_ || !social_on_ || p.size() < 18 || p[0] != social_version) {
      close();
      return;
    }
    auto to = little(std::span(p).subspan(1, 8));
    auto request = little(std::span(p).subspan(9, 8));
    std::string message(p.begin() + 17, p.end());
    if (to == 0 || request == 0 || !valid_dm_text(message)) {
      close();
      return;
    }
    if (!backend_.send_dm(to, message, request))
      close();
  } else if (f.op == Op::pulse && f.payload.empty())
    lease_ = now;
  else if (f.op == Op::stop && f.payload.empty())
    close();
  else
    close();
}
void Peer::tick(int64_t now) {
  owner();
  if (!time(now) || !started_)
    return;
  try {
    if (auto result = backend_.pump()) {
      if (!pending_) {
        close();
        return;
      }
      pending_ = false;
      queue({Op::result, publication_, {uint8_t(*result)}});
    }
    // A join secret waits in the backend until the single output slot is free
    // and the launcher has the session. A malformed one is dropped, not fatal:
    // it came from another player's presence, not from the launcher.
    if (!closed_ && ready_ && !output_) {
      if (auto secret = backend_.take_join(); secret && valid_join_secret(*secret)) {
        std::vector<uint8_t> payload{join_version};
        payload.insert(payload.end(), secret->begin(), secret->end());
        queue({Op::join, ++joins_, std::move(payload)});
      }
    }
    // Social frames go out only after the launcher asked for them.
    if (!closed_ && ready_ && !output_ && social_refused_) {
      social_refused_ = false;
      auto e = social_status_event(SocialState::unsupported, 0, {});
      queue({e.op, ++joins_, std::move(e.payload)});
    }
    if (!closed_ && ready_ && !output_ && social_on_) {
      if (auto e = backend_.take_social()) {
        const bool invite = e->op == Op::invite || e->op == Op::invite_removed ||
                            e->op == Op::invite_result;
        const bool relation = e->op == Op::relation || e->op == Op::relation_result ||
                              e->op == Op::relations_loaded;
        const bool moderated = e->op == Op::dm_moderated;
        if (moderated) {
          if (e->payload.empty() || e->payload.size() > 256 || e->payload[0] != moderation_version)
            throw std::logic_error("moderation event");
          // Only after the launcher turned moderation on; otherwise dropped.
          if (moderation_on_)
            queue({e->op, ++joins_, std::move(e->payload)});
        } else if (relation) {
          if (e->payload.empty() || e->payload.size() > 256 || e->payload[0] != relation_version)
            throw std::logic_error("relation event");
          // Only after the launcher turned relations on; otherwise dropped.
          if (relations_on_)
            queue({e->op, ++joins_, std::move(e->payload)});
        } else if (invite) {
          if (e->payload.empty() || e->payload.size() > 256 || e->payload[0] != invite_version)
            throw std::logic_error("invite event");
          // Only after the launcher turned invites on; otherwise dropped.
          if (invites_on_)
            queue({e->op, ++joins_, std::move(e->payload)});
        } else {
          if (e->op < Op::social_status || e->op > Op::dm || e->op == Op::send_dm ||
              e->payload.empty() || e->payload.size() > 256 ||
              e->payload[0] != social_version)
            throw std::logic_error("social event");
          queue({e->op, ++joins_, std::move(e->payload)});
        }
      }
    }
  } catch (...) {
    close();
  }
}
const std::optional<Frame> &Peer::output() const {
  owner();
  return output_;
}
void Peer::acknowledge_output() {
  owner();
  if (output_ && output_->op == Op::ready)
    ready_ = true;
  output_.reset();
}
void Peer::close() noexcept {
  if (std::this_thread::get_id() != owner_)
    std::terminate();
  if (closed_)
    return;
  closed_ = true;
  output_.reset();
  pending_ = false;
  used_ = 0;
  backend_.stop();
}
} // namespace civ13::social
