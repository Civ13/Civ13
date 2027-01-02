#include "discord_social.hpp"
#include <algorithm>
#include <deque>
#include <map>
#include <set>

namespace civ13::social {
namespace {
const DiscordApi &api() { return *discord_api(); }
Discord_String view(const std::string &s) {
  return {reinterpret_cast<uint8_t *>(const_cast<char *>(s.data())), s.size()};
}
// Copies an SDK-owned string and releases it, as the generated wrapper does.
std::string own(Discord_String s) {
  std::string value;
  if (s.ptr)
    value.assign(reinterpret_cast<const char *>(s.ptr), s.size);
  api().Free(s.ptr);
  return value;
}
std::map<std::string, std::string> own_properties(Discord_Properties p) {
  std::map<std::string, std::string> out;
  for (size_t i = 0; i < p.size; ++i) {
    std::string k, v;
    if (p.keys[i].ptr)
      k.assign(reinterpret_cast<const char *>(p.keys[i].ptr), p.keys[i].size);
    if (p.values[i].ptr)
      v.assign(reinterpret_cast<const char *>(p.values[i].ptr), p.values[i].size);
    out[std::move(k)] = std::move(v);
  }
  api().FreeProperties(p);
  return out;
}
inline constexpr const char *moderated_placeholder = "[Message hidden by moderation]";
void wipe(std::string &s) noexcept {
  std::fill(s.begin(), s.end(), '\0');
  s.clear();
}
bool adopt(Discord_ClientResult *result) noexcept {
  if (!result)
    return false;
  auto owned = *result; // The wrapper adopts callback results as Owned.
  const bool ok = api().ClientResult_Successful(&owned);
  api().ClientResult_Drop(&owned);
  return ok;
}
constexpr size_t max_events = 128;
constexpr size_t max_invites = 16;
// The SDK's relationship type as the wire carries it; implicit and suggested
// relationships are not shown.
RelationType relation_type(Discord_RelationshipType t) noexcept {
  switch (t) {
  case Discord_RelationshipType_Friend: return RelationType::friend_;
  case Discord_RelationshipType_Blocked: return RelationType::blocked;
  case Discord_RelationshipType_PendingIncoming: return RelationType::pending_incoming;
  case Discord_RelationshipType_PendingOutgoing: return RelationType::pending_outgoing;
  default: return RelationType::none;
  }
}
} // namespace

struct DiscordSocial::State {
  Discord_Client *client;
  uint64_t application;
  TokenStore *store;
  uint8_t mode = 0;
  SocialState state = SocialState::off;
  bool hooked = false, live = true;
  uint64_t self = 0, generation = 0;
  std::string self_name, verifier;
  std::deque<SocialEvent> events;
  std::set<uint64_t> dirty, known;
  // Relations extension: requests and blocks are reported too, and the end of
  // the first list after Ready is announced once (loading).
  bool relations_on = false, loading = false;
  bool moderation_on = false;
  std::set<uint64_t> relation_ids;
  // Invites the player may still answer, by the companion's own local id.
  // Each handle is owned here and dropped when removed. Never logged.
  struct Kept {
    Discord_ActivityInvite handle{};
    uint64_t sender = 0, message = 0;
    InviteKind kind = InviteKind::join;
  };
  bool invites_on = false;
  uint64_t next_invite = 0;
  std::map<uint64_t, Kept> invites;
  std::optional<std::string> join; // An accepted invite's secret, at most one.

  struct Hook {
    std::weak_ptr<State> state;
    uint64_t generation = 0, request = 0;
  };
  static void release(void *data) noexcept { delete static_cast<Hook *>(data); }
  // The state a callback may still act on: alive, running and not superseded.
  static std::shared_ptr<State> current(void *data, bool any_generation = false) {
    auto &hook = *static_cast<Hook *>(data);
    auto s = hook.state.lock();
    if (!s || !s->live || s->mode == 0 ||
        (!any_generation && hook.generation != s->generation))
      return nullptr;
    return s;
  }
  Hook *hook(uint64_t request = 0) { return new Hook{weak, generation, request}; }
  std::weak_ptr<State> weak;

  void push(SocialEvent e) {
    if (events.size() >= max_events)
      events.pop_front();
    events.push_back(std::move(e));
  }
  void set(SocialState value) {
    state = value;
    push(social_status_event(value, value == SocialState::ready ? self : 0,
                             value == SocialState::ready ? self_name : std::string()));
  }

  void begin_authorize() {
    Discord_AuthorizationCodeVerifier v{};
    api().Client_CreateAuthorizationCodeVerifier(client, &v);
    if (!v.opaque) {
      set(SocialState::failed);
      return;
    }
    Discord_String raw{};
    api().AuthorizationCodeVerifier_Verifier(&v, &raw);
    wipe(verifier);
    verifier = own(raw);
    Discord_AuthorizationCodeChallenge challenge{};
    api().AuthorizationCodeVerifier_Challenge(&v, &challenge);
    Discord_AuthorizationArgs args{};
    api().AuthorizationArgs_Init(&args);
    Discord_String scopes{};
    api().Client_GetDefaultCommunicationScopes(&scopes);
    auto scope = own(scopes);
    if (args.opaque && challenge.opaque && !verifier.empty()) {
      api().AuthorizationArgs_SetClientId(&args, application);
      api().AuthorizationArgs_SetScopes(&args, view(scope));
      api().AuthorizationArgs_SetCodeChallenge(&args, &challenge);
      set(SocialState::signing_in);
      api().Client_Authorize(client, &args, authorized, release, hook());
    } else
      set(SocialState::failed);
    if (args.opaque)
      api().AuthorizationArgs_Drop(&args);
    if (challenge.opaque)
      api().AuthorizationCodeChallenge_Drop(&challenge);
    api().AuthorizationCodeVerifier_Drop(&v);
  }
  static void authorized(Discord_ClientResult *result, Discord_String code,
                         Discord_String redirect, void *data) noexcept {
    const bool ok = adopt(result);
    std::string c, r;
    try {
      c = own(code);
      r = own(redirect);
    } catch (...) {
    }
    if (auto s = current(data)) {
      if (ok && !c.empty() && !s->verifier.empty()) {
        api().Client_GetToken(s->client, s->application, view(c), view(s->verifier),
                              view(r), exchanged, release, s->hook());
      } else
        s->set(SocialState::signed_out); // Declined or closed in Discord
      wipe(s->verifier);
    }
    wipe(c);
  }
  static void exchanged(Discord_ClientResult *result, Discord_String access,
                        Discord_String refresh, Discord_AuthorizationTokenType,
                        int32_t, Discord_String scopes, void *data) noexcept {
    const bool ok = adopt(result);
    std::string a, r;
    try {
      a = own(access);
      r = own(refresh);
      own(scopes);
    } catch (...) {
    }
    if (auto s = current(data)) {
      if (ok && !a.empty()) {
        if (s->store && !r.empty())
          s->store->save(r);
        api().Client_UpdateToken(s->client, Discord_AuthorizationTokenType_Bearer, view(a),
                                 updated, release, s->hook());
      } else {
        // A refused refresh means the saved sign-in is no longer good.
        if (s->store)
          s->store->erase();
        if (s->mode == 2)
          s->begin_authorize();
        else
          s->set(SocialState::signed_out);
      }
    }
    wipe(a);
    wipe(r);
  }
  // Unlink: Discord forgets the grant. Nothing waits on the answer.
  static void revoked(Discord_ClientResult *result, void *) noexcept { adopt(result); }
  static void updated(Discord_ClientResult *result, void *data) noexcept {
    const bool ok = adopt(result);
    if (auto s = current(data)) {
      if (ok) {
        s->set(SocialState::connecting);
        api().Client_Connect(s->client);
      } else
        s->set(SocialState::failed);
    }
  }
  static void status(Discord_Client_Status value, Discord_Client_Error, int32_t,
                     void *data) noexcept {
    auto s = current(data, true);
    if (!s || s->state == SocialState::signed_out || s->state == SocialState::signing_in)
      return;
    try {
      if (value == Discord_Client_Status_Ready) {
        if (s->state == SocialState::ready)
          return;
        Discord_UserHandle me{};
        api().Client_GetCurrentUser(s->client, &me);
        if (me.opaque) {
          s->self = api().UserHandle_Id(&me);
          Discord_String name{};
          api().UserHandle_DisplayName(&me, &name);
          s->self_name = own(name);
          api().UserHandle_Drop(&me);
        }
        s->set(SocialState::ready);
        s->rescan();
      } else if (value == Discord_Client_Status_Disconnected) {
        if (s->state == SocialState::ready || s->state == SocialState::connecting)
          s->set(SocialState::failed);
      } else if (s->state == SocialState::ready)
        s->set(SocialState::connecting); // Reconnecting
    } catch (...) {
    }
  }
  // Every relationship is described again; loading until the list is out.
  void rescan() {
    Discord_RelationshipHandleSpan all{};
    api().Client_GetRelationships(client, &all);
    for (size_t i = 0; i < all.size; ++i) {
      dirty.insert(api().RelationshipHandle_Id(&all.ptr[i]));
      api().RelationshipHandle_Drop(&all.ptr[i]);
    }
    api().Free(all.ptr);
    loading = true;
  }
  static void related(uint64_t user, bool, void *data) noexcept {
    if (auto s = current(data, true); s && user)
      try {
        s->dirty.insert(user);
      } catch (...) {
      }
  }
  static void user_updated(uint64_t user, void *data) noexcept {
    if (auto s = current(data, true); s && (s->known.count(user) || s->relation_ids.count(user)))
      try {
        s->dirty.insert(user);
      } catch (...) {
      }
  }
  static void handle_message(uint64_t id, bool updated, void *data) noexcept {
    auto s = current(data, true);
    if (!s || s->state != SocialState::ready)
      return;
    try {
      Discord_MessageHandle m{};
      if (!api().Client_GetMessageHandle(s->client, id, &m) || !m.opaque)
        return;
      Dm dm;
      dm.id = id;
      dm.author = api().MessageHandle_AuthorId(&m);
      const auto recipient = api().MessageHandle_RecipientId(&m);
      dm.sent = api().MessageHandle_SentTimestamp(&m);
      Discord_String content{};
      api().MessageHandle_Content(&m, &content);
      dm.text = own(content);
      std::map<std::string, std::string> mod;
      if (discord_api()->moderation_complete()) {
        Discord_Properties props{};
        api().MessageHandle_ModerationMetadata(&m, &props);
        mod = own_properties(props);
      }
      api().MessageHandle_Drop(&m);
      if (recipient == 0 || dm.author == 0)
        return; // A lobby message, not a DM
      dm.outgoing = dm.author == s->self;
      dm.other = dm.outgoing ? recipient : dm.author;
      auto action_it = mod.find("action");
      const std::string action = action_it != mod.end() ? action_it->second : std::string();
      if (action == "hide") {
        dm.action = ModerationAction::hide;
        dm.text.clear();
      } else if (action == "blur") {
        dm.action = ModerationAction::blur;
        dm.text.clear();
      } else if (action == "replace") {
        dm.action = ModerationAction::replace;
        auto rep = mod.find("replacement");
        dm.text = (rep != mod.end() && !rep->second.empty()) ? rep->second : moderated_placeholder;
      } else {
        // "show", empty (unmoderated/edited), or unknown action: render normally.
        dm.action = ModerationAction::show;
        if (dm.text.empty())
          dm.text = "[attachment]";
      }
      if (s->moderation_on) {
        s->push(dm_moderated_event(dm));
      } else if (!updated) {
        if (dm.action == ModerationAction::hide)
          return;
        if (dm.action == ModerationAction::blur)
          dm.text = moderated_placeholder;
        s->push(dm_event(dm));
      }
    } catch (...) {
    }
  }
  static void message(uint64_t id, void *data) noexcept { handle_message(id, false, data); }
  static void message_updated(uint64_t id, void *data) noexcept { handle_message(id, true, data); }
  static void sent(Discord_ClientResult *result, uint64_t, void *data) noexcept {
    const bool ok = adopt(result);
    auto &h = *static_cast<Hook *>(data);
    if (auto s = h.state.lock(); s && s->live && s->mode != 0)
      try {
        s->push(dm_result_event(h.request, ok));
      } catch (...) {
      }
  }
  void forget(std::map<uint64_t, Kept>::iterator at, bool report) {
    if (report)
      push(invite_removed_event(at->first));
    api().ActivityInvite_Drop(&at->second.handle);
    invites.erase(at);
  }
  void forget_all() noexcept {
    for (auto &[id, kept] : invites)
      api().ActivityInvite_Drop(&kept.handle);
    invites.clear();
    if (join)
      wipe(*join);
    join.reset();
  }
  // Adopts an invite handed over by the SDK: kept and forwarded, or dropped.
  // One invite per sender and kind: a newer one replaces the older.
  void adopt_invite(Discord_ActivityInvite owned, bool updated) {
    const auto sender = api().ActivityInvite_SenderId(&owned);
    const auto message = api().ActivityInvite_MessageId(&owned);
    const auto type = api().ActivityInvite_Type(&owned);
    const bool valid = api().ActivityInvite_IsValid(&owned);
    const auto kind = type == Discord_ActivityActionTypes_JoinRequest ? InviteKind::join_request
                                                                       : InviteKind::join;
    auto same = std::find_if(invites.begin(), invites.end(), [&](const auto &e) {
      return e.second.sender == sender && e.second.kind == kind;
    });
    if (updated && same != invites.end() && same->second.message == message) {
      if (valid) { // Still answerable: keep the newer handle, nothing to report.
        api().ActivityInvite_Drop(&same->second.handle);
        same->second.handle = owned;
      } else {
        forget(same, true);
        api().ActivityInvite_Drop(&owned);
      }
      return;
    }
    if (!valid || sender == 0 || state != SocialState::ready ||
        (type != Discord_ActivityActionTypes_Join && type != Discord_ActivityActionTypes_JoinRequest)) {
      api().ActivityInvite_Drop(&owned);
      return;
    }
    if (same != invites.end())
      forget(same, true);
    if (invites.size() >= max_invites)
      forget(invites.begin(), true); // The oldest
    Invite shown;
    shown.id = ++next_invite;
    shown.sender = sender;
    shown.kind = kind;
    Discord_String party{};
    api().ActivityInvite_PartyId(&owned, &party);
    shown.party = own(party);
    Discord_UserHandle u{};
    if (api().Client_GetUser(client, sender, &u) && u.opaque) {
      Discord_String name{};
      api().UserHandle_DisplayName(&u, &name);
      shown.name = own(name);
      api().UserHandle_Drop(&u);
    }
    invites[shown.id] = Kept{owned, sender, message, kind};
    push(invite_event(shown));
  }
  static void invite_arrived(Discord_ActivityInvite *invite, void *data, bool updated) noexcept {
    if (!invite)
      return;
    auto owned = *invite; // Ours to drop, as the wrapper adopts it as Owned.
    auto s = current(data, true);
    if (!s || !s->invites_on) {
      api().ActivityInvite_Drop(&owned);
      return;
    }
    try {
      s->adopt_invite(owned, updated);
    } catch (...) {
    }
  }
  static void invite_created(Discord_ActivityInvite *invite, void *data) noexcept {
    invite_arrived(invite, data, false);
  }
  static void invite_updated(Discord_ActivityInvite *invite, void *data) noexcept {
    invite_arrived(invite, data, true);
  }
  static void invite_sent(Discord_ClientResult *result, void *data) noexcept {
    const bool ok = adopt(result);
    auto &h = *static_cast<Hook *>(data);
    if (auto s = h.state.lock(); s && s->live && s->mode != 0)
      try {
        s->push(invite_result_event(h.request, ok ? InviteOutcome::done : InviteOutcome::failed));
      } catch (...) {
      }
  }
  // The join secret goes the same way as a Join clicked in Discord.
  static void invite_accepted(Discord_ClientResult *result, Discord_String secret, void *data) noexcept {
    const bool ok = adopt(result);
    std::string value;
    try {
      value = own(secret);
    } catch (...) {
    }
    auto &h = *static_cast<Hook *>(data);
    if (auto s = h.state.lock(); s && s->live && s->mode != 0)
      try {
        const bool joined = ok && valid_join_secret(value);
        if (joined)
          s->join = value;
        s->push(invite_result_event(h.request, joined ? InviteOutcome::done : InviteOutcome::failed));
      } catch (...) {
      }
    wipe(value);
  }
  // One friend's current line, or a removal when no longer a friend. With
  // relations on, also the user's relationship (requests and blocks), or its
  // removal when there is none any more.
  std::vector<SocialEvent> describe(uint64_t id) {
    Discord_UserHandle u{};
    std::optional<Friend> found;
    std::optional<Relation> relation;
    if (api().Client_GetUser(client, id, &u) && u.opaque) {
      Discord_RelationshipHandle r{};
      api().UserHandle_Relationship(&u, &r);
      Friend f;
      f.id = id;
      auto discord = RelationType::none, game = RelationType::none;
      if (r.opaque) {
        discord = relation_type(api().RelationshipHandle_DiscordRelationshipType(&r));
        game = relation_type(api().RelationshipHandle_GameRelationshipType(&r));
        if (discord == RelationType::friend_)
          f.flags |= 1;
        if (game == RelationType::friend_)
          f.flags |= 2;
        api().RelationshipHandle_Drop(&r);
      }
      const bool listed = relations_on && (discord != RelationType::none || game != RelationType::none);
      if (f.flags || listed) {
        if (api().UserHandle_IsProvisional(&u))
          f.flags |= 4;
        Discord_String name{};
        api().UserHandle_DisplayName(&u, &name);
        f.name = own(name);
        if (f.name.empty())
          f.name = std::to_string(id);
      }
      if (listed)
        relation = Relation{id, discord, game, (f.flags & 4) != 0, f.name};
      if (f.flags & 3) {
        auto st = api().UserHandle_Status(&u);
        f.status = st == Discord_StatusType_Blocked || st == Discord_StatusType_Invisible
                       ? uint8_t(Discord_StatusType_Offline)
                       : uint8_t(std::min<int>(int(st), 7));
        Discord_Activity a{};
        if (api().UserHandle_GameActivity(&u, &a) && a.opaque) {
          Discord_String line{};
          if (api().Activity_State(&a, &line))
            f.place = own(line);
          if (f.place.empty() && api().Activity_Details(&a, &line))
            f.place = own(line);
          if (f.place.empty()) {
            api().Activity_Name(&a, &line);
            f.place = own(line);
          }
          Discord_ActivityParty p{};
          if (api().Activity_Party(&a, &p) && p.opaque) {
            Discord_String party{};
            api().ActivityParty_Id(&p, &party);
            f.party = own(party);
            api().ActivityParty_Drop(&p);
          }
          api().Activity_Drop(&a);
        }
        found = std::move(f);
      }
      api().UserHandle_Drop(&u);
    }
    std::vector<SocialEvent> out;
    if (found) {
      known.insert(id);
      out.push_back(friend_event(*found));
    } else if (known.erase(id))
      out.push_back(friend_removed_event(id));
    if (relation) {
      relation_ids.insert(id);
      out.push_back(relation_event(*relation));
    } else if (relation_ids.erase(id)) {
      Relation gone;
      gone.id = id;
      out.push_back(relation_event(gone));
    }
    return out;
  }
  static void relation_done(Discord_ClientResult *result, void *data) noexcept {
    const bool ok = adopt(result);
    auto &h = *static_cast<Hook *>(data);
    if (auto s = h.state.lock(); s && s->live && s->mode != 0)
      try {
        s->push(relation_result_event(h.request, ok ? RelationOutcome::done : RelationOutcome::failed));
      } catch (...) {
      }
  }
};

DiscordSocial::DiscordSocial(Discord_Client *client, uint64_t application, TokenStore *store)
    : state_(std::make_shared<State>()) {
  state_->client = client;
  state_->application = application;
  state_->store = store;
  state_->weak = state_;
}
DiscordSocial::~DiscordSocial() { stop(); }

bool DiscordSocial::mode(uint8_t value) {
  auto &s = *state_;
  if (!s.live || value > 3 || !discord_api() || !discord_api()->social_complete())
    return false;
  if (!s.hooked) {
    s.hooked = true;
    api().Client_SetStatusChangedCallback(s.client, State::status, State::release, s.hook());
    api().Client_SetRelationshipCreatedCallback(s.client, State::related, State::release, s.hook());
    api().Client_SetRelationshipDeletedCallback(s.client, State::related, State::release, s.hook());
    api().Client_SetUserUpdatedCallback(s.client, State::user_updated, State::release, s.hook());
    api().Client_SetMessageCreatedCallback(s.client, State::message, State::release, s.hook());
    if (discord_api()->moderation_complete()) {
      api().Client_SetMessageUpdatedCallback(s.client, State::message_updated, State::release, s.hook());
    }
    if (discord_api()->invites_complete()) {
      api().Client_SetActivityInviteCreatedCallback(s.client, State::invite_created, State::release, s.hook());
      api().Client_SetActivityInviteUpdatedCallback(s.client, State::invite_updated, State::release, s.hook());
    }
  }
  if (value == 0 || value == 3) {
    const bool was = s.state == SocialState::ready || s.state == SocialState::connecting;
    ++s.generation; // Pending sign-in callbacks no longer act
    wipe(s.verifier);
    if (was)
      api().Client_Disconnect(s.client);
    if (value == 3 && s.store) {
      // Sign out unlinks: the saved grant is revoked at Discord, then forgotten here.
      if (auto saved = s.store->load(); saved && !saved->empty()) {
        api().Client_RevokeToken(s.client, s.application, view(*saved), State::revoked,
                                 State::release, s.hook());
        wipe(*saved);
      }
      s.store->erase();
    }
    s.dirty.clear();
    s.known.clear();
    s.relation_ids.clear();
    s.loading = false;
    s.events.clear();
    s.forget_all();
    s.mode = value == 3 ? 1 : 0; // Sign out still reports, then waits
    s.set(value == 3 ? SocialState::signed_out : SocialState::off);
    return true;
  }
  const auto before = s.mode;
  s.mode = value;
  if (s.state == SocialState::ready || s.state == SocialState::connecting ||
      (s.state == SocialState::signing_in && before != 0)) {
    s.set(s.state); // Already on its way: report where it is
    return true;
  }
  ++s.generation;
  auto saved = s.store ? s.store->load() : std::nullopt;
  if (saved && !saved->empty()) {
    s.set(SocialState::signing_in);
    api().Client_RefreshToken(s.client, s.application, view(*saved), State::exchanged,
                              State::release, s.hook());
    wipe(*saved);
  } else if (value == 2)
    s.begin_authorize();
  else
    s.set(SocialState::signed_out);
  return true;
}

bool DiscordSocial::send(uint64_t to, const std::string &text, uint64_t request) {
  auto &s = *state_;
  if (!s.live || s.mode == 0)
    return false;
  if (s.state != SocialState::ready) {
    s.push(dm_result_event(request, false));
    return true;
  }
  api().Client_SendUserMessage(s.client, to, view(text), State::sent, State::release,
                               s.hook(request));
  return true;
}

std::optional<SocialEvent> DiscordSocial::take() {
  auto &s = *state_;
  if (!s.live)
    return std::nullopt;
  if (!s.events.empty()) {
    auto e = std::move(s.events.front());
    s.events.pop_front();
    return e;
  }
  while (s.state == SocialState::ready && !s.dirty.empty()) {
    auto id = *s.dirty.begin();
    s.dirty.erase(s.dirty.begin());
    auto lines = s.describe(id);
    if (lines.empty())
      continue;
    for (size_t i = 1; i < lines.size(); ++i)
      s.push(std::move(lines[i])); // The queue is empty here: order is kept.
    return std::move(lines.front());
  }
  if (s.loading && s.state == SocialState::ready) {
    s.loading = false;
    if (s.relations_on)
      return relations_loaded_event();
  }
  return std::nullopt;
}

bool DiscordSocial::relations(bool on) {
  auto &s = *state_;
  if (!s.live || !discord_api() || !discord_api()->relations_complete()) {
    s.relations_on = false;
    return false;
  }
  const bool was = s.relations_on;
  s.relations_on = on;
  if (!on)
    s.relation_ids.clear();
  else if (!was && s.state == SocialState::ready)
    s.rescan(); // Turned on late: list everyone again with requests and blocks.
  return true;
}

bool DiscordSocial::moderation(bool on) {
  auto &s = *state_;
  if (!s.live || !discord_api() || !discord_api()->moderation_complete()) {
    s.moderation_on = false;
    return false;
  }
  s.moderation_on = on;
  return true;
}

bool DiscordSocial::relate(RelationAction action, uint64_t request, uint64_t target, const std::string &name) {
  auto &s = *state_;
  if (!s.live || s.mode == 0 || !s.relations_on)
    return false;
  if (s.state != SocialState::ready) {
    s.push(relation_result_event(request, RelationOutcome::signed_out));
    return true;
  }
  using ById = void (*)(Discord_Client *, uint64_t, Discord_Client_UpdateRelationshipCallback, Discord_FreeFn, void *);
  auto call = [&](ById fn) {
    fn(s.client, target, State::relation_done, State::release, s.hook(request));
    return true;
  };
  switch (action) {
  case RelationAction::add_game_friend:
    return call(api().Client_SendGameFriendRequestById);
  case RelationAction::add_discord_friend:
    return call(api().Client_SendDiscordFriendRequestById);
  case RelationAction::add_game_friend_by_name:
    api().Client_SendGameFriendRequest(s.client, view(name), State::relation_done, State::release, s.hook(request));
    return true;
  case RelationAction::add_discord_friend_by_name:
    api().Client_SendDiscordFriendRequest(s.client, view(name), State::relation_done, State::release, s.hook(request));
    return true;
  case RelationAction::block:
    return call(api().Client_BlockUser);
  case RelationAction::unblock:
    return call(api().Client_UnblockUser);
  default:
    break;
  }
  // The rest act on the relationship as it is now: the Discord one first.
  Discord_RelationshipHandle r{};
  api().Client_GetRelationshipHandle(s.client, target, &r);
  auto discord = RelationType::none, game = RelationType::none;
  if (r.opaque) {
    discord = relation_type(api().RelationshipHandle_DiscordRelationshipType(&r));
    game = relation_type(api().RelationshipHandle_GameRelationshipType(&r));
    api().RelationshipHandle_Drop(&r);
  }
  auto pick = [&](RelationType wanted, ById on_discord, ById on_game) {
    if (discord == wanted)
      return call(on_discord);
    if (game == wanted)
      return call(on_game);
    s.push(relation_result_event(request, RelationOutcome::gone));
    return true;
  };
  switch (action) {
  case RelationAction::accept:
    return pick(RelationType::pending_incoming, api().Client_AcceptDiscordFriendRequest, api().Client_AcceptGameFriendRequest);
  case RelationAction::decline:
    return pick(RelationType::pending_incoming, api().Client_RejectDiscordFriendRequest, api().Client_RejectGameFriendRequest);
  case RelationAction::cancel:
    return pick(RelationType::pending_outgoing, api().Client_CancelDiscordFriendRequest, api().Client_CancelGameFriendRequest);
  case RelationAction::remove:
    // Removing a Discord friend here removes the Civ13 friendship too.
    return pick(RelationType::friend_, api().Client_RemoveDiscordAndGameFriend, api().Client_RemoveGameFriend);
  default:
    return false;
  }
}

bool DiscordSocial::invites(bool on) {
  auto &s = *state_;
  if (!s.live || !discord_api() || !discord_api()->invites_complete()) {
    s.invites_on = false;
    return false;
  }
  s.invites_on = on;
  if (!on)
    s.forget_all();
  return true;
}

bool DiscordSocial::act(InviteAction action, uint64_t request, uint64_t target, const std::string &text) {
  auto &s = *state_;
  if (!s.live || s.mode == 0 || !s.invites_on)
    return false;
  if (s.state != SocialState::ready) {
    s.push(invite_result_event(request, InviteOutcome::signed_out));
    return true;
  }
  switch (action) {
  case InviteAction::accept: {
    auto at = s.invites.find(target);
    if (at == s.invites.end()) {
      s.push(invite_result_event(request, InviteOutcome::gone));
      return true;
    }
    // The SDK copies what it needs from the handle during the call.
    if (at->second.kind == InviteKind::join_request)
      api().Client_SendActivityJoinRequestReply(s.client, &at->second.handle, State::invite_sent,
                                                State::release, s.hook(request));
    else
      api().Client_AcceptActivityInvite(s.client, &at->second.handle, State::invite_accepted,
                                        State::release, s.hook(request));
    s.forget(at, false);
    return true;
  }
  case InviteAction::send_invite:
    api().Client_SendActivityInvite(s.client, target, view(text), State::invite_sent, State::release,
                                    s.hook(request));
    return true;
  case InviteAction::ask_to_join:
    api().Client_SendActivityJoinRequest(s.client, target, State::invite_sent, State::release,
                                         s.hook(request));
    return true;
  }
  return false;
}

std::optional<std::string> DiscordSocial::take_join() {
  auto &s = *state_;
  if (!s.live)
    return std::nullopt;
  auto join = std::move(s.join);
  s.join.reset();
  return join;
}

void DiscordSocial::stop() noexcept {
  auto &s = *state_;
  if (!s.live)
    return;
  if (s.mode != 0 && (s.state == SocialState::ready || s.state == SocialState::connecting))
    api().Client_Disconnect(s.client);
  s.live = false;
  s.mode = 0;
  s.invites_on = false;
  s.relations_on = false;
  s.moderation_on = false;
  wipe(s.verifier);
  s.events.clear();
  s.forget_all();
}
} // namespace civ13::social
