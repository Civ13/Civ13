// Original in-memory C ABI stand-in, handed to the backend as its function
// table. No vendor header, implementation or DLL is used.
#include "../discord_backend.hpp"
#include <algorithm>
#include <iostream>
#include <map>
#include <set>
#include <tuple>
#include <source_location>
#include <stdexcept>
using namespace civ13::social;
namespace {
int assertions = 0, clients = 0, activities = 0, results = 0, clears = 0,
    pumps = 0, frees = 0;
uint64_t app = 0;
std::string details, state;
bool successful = true, deliver = false, release = false;
bool fail_client = false, fail_activity = false;
Discord_Client_UpdateRichPresenceCallback callback = nullptr;
Discord_FreeFn free_data = nullptr;
void *data = nullptr;
// Join callback registration, owned by the client until it is dropped.
Discord_Client_ActivityJoinCallback join_cb = nullptr;
Discord_FreeFn join_free = nullptr;
void *join_data = nullptr;
int parties = 0, secrets_live = 0, join_frees = 0, discord_frees = 0;
std::string party_id, join_secret;
int32_t party_size = 0, party_max = 0;
bool party_set = false, secrets_set = false, desktop = false;
void deliver_join(const std::string &value) {
  auto *bytes = new uint8_t[value.size() + 1];
  std::copy(value.begin(), value.end(), bytes);
  join_cb({bytes, value.size()}, join_data);
}
void check(bool value,
           std::source_location at = std::source_location::current()) {
  ++assertions;
  if (!value)
    throw std::runtime_error("SDK ABI assertion " + std::to_string(assertions) +
                             " at line " + std::to_string(at.line()));
}
void complete() {
  Discord_ClientResult result{new bool(successful)};
  ++results;
  callback(&result, data);
}
void free_context() {
  auto f = free_data;
  auto d = data;
  data = nullptr;
  callback = nullptr;
  free_data = nullptr;
  f(d);
  ++frees;
}
// Social fakes: one signed-in player (id 1000) and a few users. Callbacks are
// held and delivered by the test, never synchronously from a call.
struct Hold {
  void *cb = nullptr;
  Discord_FreeFn free = nullptr;
  void *data = nullptr;
  void set(void *c, Discord_FreeFn f, void *d) {
    check(cb == nullptr);
    cb = c;
    free = f;
    data = d;
  }
  void drop() {
    if (free) {
      auto f = free;
      auto d = data;
      *this = {};
      f(d);
    }
    *this = {};
  }
};
struct FakeUser {
  std::string name;
  int status = 0, discord = 0, game = 0;
  bool provisional = false, active = false;
  std::string state, details, game_name, party;
};
std::map<uint64_t, FakeUser> users;
std::map<uint64_t, std::tuple<uint64_t, uint64_t, std::string>> messages; // author, recipient, text
std::map<uint64_t, std::map<std::string, std::string>> message_moderation;
std::set<void *> outstanding;
int handles = 0, connects = 0, disconnects = 0;
Hold authorize_hold, token_hold, update_hold, revoke_hold, send_hold, status_hook, created_hook,
    deleted_hook, updated_hook, message_hook, message_updated_hook, invite_created_hook,
    invite_updated_hook, accept_hold, invite_send_hold, relation_hold;
// Invites: each fake invite handle is a heap FakeInvite until ActivityInvite_Drop.
struct FakeInvite {
  uint64_t sender = 0, message = 0;
  Discord_ActivityActionTypes type = Discord_ActivityActionTypes_Join;
  bool valid = true;
  std::string party;
};
int live_invites = 0, launch_registrations = 0;
uint64_t call_sender = 0, call_target = 0, launch_app = 0;
std::string last_call, call_text, launch_registered;
std::string auth_scopes, auth_challenge, verifier_given, token_code, token_verifier,
    token_redirect, refresh_used, update_token, revoked_token, sent_text;
uint64_t auth_client = 0, sent_to = 0;
bool token_from_refresh = false, have_challenge = false;
Discord_String give(const std::string &value) {
  auto *bytes = new uint8_t[value.size() + 1];
  std::copy(value.begin(), value.end(), bytes);
  outstanding.insert(bytes);
  return {bytes, value.size()};
}
std::string read(Discord_String value) {
  return std::string(reinterpret_cast<char *>(value.ptr), value.size);
}
Discord_ClientResult outcome(bool ok) {
  ++results;
  return {new bool(ok)};
}
void drop_social_hooks() {
  for (auto *h : {&status_hook, &created_hook, &deleted_hook, &updated_hook, &message_hook,
                  &message_updated_hook, &authorize_hold, &token_hold, &update_hold, &revoke_hold,
                  &send_hold, &invite_created_hook, &invite_updated_hook, &accept_hold,
                  &invite_send_hold, &relation_hold})
    h->drop();
}
// Hands the companion a new invite handle, as the SDK does: the callee owns it.
void fire_invite(bool updated, const FakeInvite &value) {
  auto &h = updated ? invite_updated_hook : invite_created_hook;
  Discord_ActivityInvite invite{new FakeInvite(value)};
  ++live_invites;
  reinterpret_cast<Discord_Client_ActivityInviteCallback>(h.cb)(&invite, h.data);
}
void fire_accept(bool ok, const std::string &secret) {
  auto h = accept_hold;
  accept_hold = {};
  auto r = outcome(ok);
  reinterpret_cast<Discord_Client_AcceptActivityInviteCallback>(h.cb)(&r, give(secret), h.data);
  h.drop();
}
void fire_invite_sent(bool ok) {
  auto h = invite_send_hold;
  invite_send_hold = {};
  auto r = outcome(ok);
  reinterpret_cast<Discord_Client_SendActivityInviteCallback>(h.cb)(&r, h.data);
  h.drop();
}
void fire_relation(bool ok) {
  auto h = relation_hold;
  relation_hold = {};
  auto r = outcome(ok);
  reinterpret_cast<Discord_Client_UpdateRelationshipCallback>(h.cb)(&r, h.data);
  h.drop();
}
void fire_authorize(bool ok, const std::string &code) {
  auto h = authorize_hold;
  authorize_hold = {};
  auto r = outcome(ok);
  reinterpret_cast<Discord_Client_AuthorizationCallback>(h.cb)(&r, give(code), give("http://127.0.0.1/cb"), h.data);
  h.drop();
}
void fire_token(bool ok, const std::string &access, const std::string &refresh) {
  auto h = token_hold;
  token_hold = {};
  auto r = outcome(ok);
  reinterpret_cast<Discord_Client_TokenExchangeCallback>(h.cb)(
      &r, give(access), give(refresh), Discord_AuthorizationTokenType_Bearer, 3600, give("sdk.social_layer"), h.data);
  h.drop();
}
void fire_update(bool ok) {
  auto h = update_hold;
  update_hold = {};
  auto r = outcome(ok);
  reinterpret_cast<Discord_Client_UpdateTokenCallback>(h.cb)(&r, h.data);
  h.drop();
}
void fire_revoke(bool ok) {
  auto h = revoke_hold;
  revoke_hold = {};
  auto r = outcome(ok);
  reinterpret_cast<Discord_Client_RevokeTokenCallback>(h.cb)(&r, h.data);
  h.drop();
}
void fire_sent(bool ok) {
  auto h = send_hold;
  send_hold = {};
  auto r = outcome(ok);
  reinterpret_cast<Discord_Client_SendUserMessageCallback>(h.cb)(&r, 77, h.data);
  h.drop();
}
void fire_status(Discord_Client_Status value) {
  reinterpret_cast<Discord_Client_OnStatusChanged>(status_hook.cb)(value, Discord_Client_Error_None, 0, status_hook.data);
}
void fire_relationship(uint64_t id, bool deleted) {
  auto &h = deleted ? deleted_hook : created_hook;
  reinterpret_cast<Discord_Client_RelationshipCreatedCallback>(h.cb)(id, true, h.data);
}
void fire_user(uint64_t id) {
  reinterpret_cast<Discord_Client_UserUpdatedCallback>(updated_hook.cb)(id, updated_hook.data);
}
void fire_message(uint64_t id) {
  reinterpret_cast<Discord_Client_MessageCreatedCallback>(message_hook.cb)(id, message_hook.data);
}
void fire_message_updated(uint64_t id) {
  reinterpret_cast<Discord_Client_MessageUpdatedCallback>(message_updated_hook.cb)(id, message_updated_hook.data);
}
struct MemoryStore final : TokenStore {
  std::optional<std::string> value;
  int saves = 0, erases = 0;
  std::optional<std::string> load() override { return value; }
  bool save(const std::string &v) override {
    value = v;
    ++saves;
    return true;
  }
  void erase() noexcept override {
    value.reset();
    ++erases;
  }
};
} // namespace
extern "C" {
void Discord_Client_Init(Discord_Client *self) {
  if (fail_client) {
    self->opaque = nullptr;
    return;
  }
  self->opaque = new int(1);
  ++clients;
}
void Discord_Client_Drop(Discord_Client *self) {
  drop_social_hooks();
  if (join_free) {
    auto f = join_free;
    join_free = nullptr;
    join_cb = nullptr;
    f(join_data);
    join_data = nullptr;
    ++join_frees;
  }
  delete static_cast<int *>(self->opaque);
  self->opaque = nullptr;
  --clients;
}
void Discord_Client_SetApplicationId(Discord_Client *, uint64_t id) {
  app = id;
}
void Discord_Client_ClearRichPresence(Discord_Client *) { ++clears; }
void Discord_Client_SetActivityJoinCallback(Discord_Client *,
                                            Discord_Client_ActivityJoinCallback cb,
                                            Discord_FreeFn f, void *d) {
  check(join_cb == nullptr);
  join_cb = cb;
  join_free = f;
  join_data = d;
}
void Discord_Free(void *ptr) {
  outstanding.erase(ptr);
  delete[] static_cast<uint8_t *>(ptr);
  ++discord_frees;
}
void Discord_FreeProperties(Discord_Properties p) {
  for (size_t i = 0; i < p.size; ++i) {
    Discord_Free(p.keys[i].ptr);
    Discord_Free(p.values[i].ptr);
  }
  outstanding.erase(p.keys);
  outstanding.erase(p.values);
  delete[] p.keys;
  delete[] p.values;
}
void Discord_ActivityParty_Init(Discord_ActivityParty *self) {
  self->opaque = new int(1);
  ++parties;
}
void Discord_ActivityParty_Drop(Discord_ActivityParty *self) {
  delete static_cast<int *>(self->opaque);
  self->opaque = nullptr;
  --parties;
}
void Discord_ActivityParty_SetId(Discord_ActivityParty *, Discord_String value) {
  party_id.assign(reinterpret_cast<char *>(value.ptr), value.size);
}
void Discord_ActivityParty_SetCurrentSize(Discord_ActivityParty *, int32_t v) {
  party_size = v;
}
void Discord_ActivityParty_SetMaxSize(Discord_ActivityParty *, int32_t v) {
  party_max = v;
}
void Discord_ActivitySecrets_Init(Discord_ActivitySecrets *self) {
  self->opaque = new int(1);
  ++secrets_live;
}
void Discord_ActivitySecrets_Drop(Discord_ActivitySecrets *self) {
  delete static_cast<int *>(self->opaque);
  self->opaque = nullptr;
  --secrets_live;
}
void Discord_ActivitySecrets_SetJoin(Discord_ActivitySecrets *, Discord_String value) {
  join_secret.assign(reinterpret_cast<char *>(value.ptr), value.size);
}
void Discord_Activity_SetParty(Discord_Activity *, Discord_ActivityParty *value) {
  check(value && value->opaque);
  party_set = true;
}
void Discord_Activity_SetSecrets(Discord_Activity *, Discord_ActivitySecrets *value) {
  check(value && value->opaque);
  secrets_set = true;
}
void Discord_Activity_SetSupportedPlatforms(Discord_Activity *,
                                            Discord_ActivityGamePlatforms value) {
  desktop = value == Discord_ActivityGamePlatforms_Desktop;
}
void Discord_Activity_Init(Discord_Activity *self) {
  if (fail_activity) {
    self->opaque = nullptr;
    return;
  }
  self->opaque = new int(1);
  ++activities;
}
void Discord_Activity_Drop(Discord_Activity *self) {
  delete static_cast<int *>(self->opaque);
  --activities;
}
void Discord_Activity_SetType(Discord_Activity *, Discord_ActivityTypes type) {
  check(type == Discord_ActivityTypes_Playing);
}
void Discord_Activity_SetDetails(Discord_Activity *, Discord_String *value) {
  details.assign(reinterpret_cast<char *>(value->ptr), value->size);
}
void Discord_Activity_SetState(Discord_Activity *, Discord_String *value) {
  state.assign(reinterpret_cast<char *>(value->ptr), value->size);
}
bool Discord_ClientResult_Successful(Discord_ClientResult *self) {
  return *static_cast<bool *>(self->opaque);
}
void Discord_ClientResult_Drop(Discord_ClientResult *self) {
  delete static_cast<bool *>(self->opaque);
  self->opaque = nullptr;
  --results;
}
void Discord_Client_UpdateRichPresence(
    Discord_Client *, Discord_Activity *,
    Discord_Client_UpdateRichPresenceCallback cb, Discord_FreeFn f, void *d) {
  check(data == nullptr);
  callback = cb;
  free_data = f;
  data = d;
}
void Discord_RunCallbacks() {
  ++pumps;
  if (deliver && data) {
    deliver = false;
    complete();
  }
  if (release && data) {
    release = false;
    free_context();
  }
}
// Social extension fakes.
void Discord_Client_GetDefaultCommunicationScopes(Discord_String *out) { *out = give("openid sdk.social_layer"); }
void Discord_Client_CreateAuthorizationCodeVerifier(Discord_Client *, Discord_AuthorizationCodeVerifier *out) {
  out->opaque = new int(1);
  ++handles;
}
void Discord_AuthorizationCodeVerifier_Drop(Discord_AuthorizationCodeVerifier *self) {
  delete static_cast<int *>(self->opaque);
  --handles;
}
void Discord_AuthorizationCodeVerifier_Challenge(Discord_AuthorizationCodeVerifier *, Discord_AuthorizationCodeChallenge *out) {
  out->opaque = new int(2);
  ++handles;
}
void Discord_AuthorizationCodeVerifier_Verifier(Discord_AuthorizationCodeVerifier *, Discord_String *out) {
  verifier_given = "verifier-xyz";
  *out = give(verifier_given);
}
void Discord_AuthorizationCodeChallenge_Drop(Discord_AuthorizationCodeChallenge *self) {
  delete static_cast<int *>(self->opaque);
  --handles;
}
void Discord_AuthorizationArgs_Init(Discord_AuthorizationArgs *self) {
  self->opaque = new int(3);
  ++handles;
}
void Discord_AuthorizationArgs_Drop(Discord_AuthorizationArgs *self) {
  delete static_cast<int *>(self->opaque);
  --handles;
}
void Discord_AuthorizationArgs_SetClientId(Discord_AuthorizationArgs *, uint64_t id) { auth_client = id; }
void Discord_AuthorizationArgs_SetScopes(Discord_AuthorizationArgs *, Discord_String v) { auth_scopes = read(v); }
void Discord_AuthorizationArgs_SetCodeChallenge(Discord_AuthorizationArgs *, Discord_AuthorizationCodeChallenge *c) {
  have_challenge = c && c->opaque;
}
void Discord_Client_Authorize(Discord_Client *, Discord_AuthorizationArgs *, Discord_Client_AuthorizationCallback cb,
                              Discord_FreeFn f, void *d) {
  authorize_hold.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_Client_GetToken(Discord_Client *, uint64_t, Discord_String code, Discord_String verifier,
                             Discord_String redirect, Discord_Client_TokenExchangeCallback cb, Discord_FreeFn f, void *d) {
  token_code = read(code);
  token_verifier = read(verifier);
  token_redirect = read(redirect);
  token_from_refresh = false;
  token_hold.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_Client_RefreshToken(Discord_Client *, uint64_t, Discord_String refresh,
                                 Discord_Client_TokenExchangeCallback cb, Discord_FreeFn f, void *d) {
  refresh_used = read(refresh);
  token_from_refresh = true;
  token_hold.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_Client_UpdateToken(Discord_Client *, Discord_AuthorizationTokenType type, Discord_String token,
                                Discord_Client_UpdateTokenCallback cb, Discord_FreeFn f, void *d) {
  check(type == Discord_AuthorizationTokenType_Bearer);
  update_token = read(token);
  update_hold.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_Client_RevokeToken(Discord_Client *, uint64_t, Discord_String token,
                                Discord_Client_RevokeTokenCallback cb, Discord_FreeFn f, void *d) {
  revoked_token = read(token);
  revoke_hold.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_Client_Connect(Discord_Client *) { ++connects; }
void Discord_Client_Disconnect(Discord_Client *) { ++disconnects; }
void Discord_Client_SetStatusChangedCallback(Discord_Client *, Discord_Client_OnStatusChanged cb, Discord_FreeFn f, void *d) {
  status_hook.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_Client_GetCurrentUser(Discord_Client *, Discord_UserHandle *out) {
  out->opaque = new uint64_t(1000);
  ++handles;
}
void Discord_Client_GetRelationships(Discord_Client *, Discord_RelationshipHandleSpan *out) {
  auto *all = new uint8_t[sizeof(Discord_RelationshipHandle) * (users.size() + 1)];
  outstanding.insert(all);
  auto *span = reinterpret_cast<Discord_RelationshipHandle *>(all);
  size_t n = 0;
  for (auto &[id, user] : users) {
    span[n++].opaque = new uint64_t(id);
    ++handles;
  }
  *out = {span, n};
}
void Discord_Client_SetRelationshipCreatedCallback(Discord_Client *, Discord_Client_RelationshipCreatedCallback cb,
                                                   Discord_FreeFn f, void *d) {
  created_hook.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_Client_SetRelationshipDeletedCallback(Discord_Client *, Discord_Client_RelationshipDeletedCallback cb,
                                                   Discord_FreeFn f, void *d) {
  deleted_hook.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_Client_SetUserUpdatedCallback(Discord_Client *, Discord_Client_UserUpdatedCallback cb, Discord_FreeFn f,
                                           void *d) {
  updated_hook.set(reinterpret_cast<void *>(cb), f, d);
}
bool Discord_Client_GetUser(Discord_Client *, uint64_t id, Discord_UserHandle *out) {
  if (!users.count(id))
    return false;
  out->opaque = new uint64_t(id);
  ++handles;
  return true;
}
void Discord_Client_SendUserMessage(Discord_Client *, uint64_t to, Discord_String text,
                                    Discord_Client_SendUserMessageCallback cb, Discord_FreeFn f, void *d) {
  sent_to = to;
  sent_text = read(text);
  send_hold.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_Client_SetMessageCreatedCallback(Discord_Client *, Discord_Client_MessageCreatedCallback cb,
                                              Discord_FreeFn f, void *d) {
  message_hook.set(reinterpret_cast<void *>(cb), f, d);
}
bool Discord_Client_GetMessageHandle(Discord_Client *, uint64_t id, Discord_MessageHandle *out) {
  if (!messages.count(id))
    return false;
  out->opaque = new uint64_t(id);
  ++handles;
  return true;
}
uint64_t id_of(void *opaque) { return *static_cast<uint64_t *>(opaque); }
void drop_handle(void *&opaque) {
  delete static_cast<uint64_t *>(opaque);
  opaque = nullptr;
  --handles;
}
uint64_t activity_of(Discord_Activity *a) { return uint64_t(*static_cast<int *>(a->opaque)); }
void Discord_RelationshipHandle_Drop(Discord_RelationshipHandle *self) { drop_handle(self->opaque); }
uint64_t Discord_RelationshipHandle_Id(Discord_RelationshipHandle *self) { return id_of(self->opaque); }
Discord_RelationshipType Discord_RelationshipHandle_DiscordRelationshipType(Discord_RelationshipHandle *self) {
  return Discord_RelationshipType(users[id_of(self->opaque)].discord);
}
Discord_RelationshipType Discord_RelationshipHandle_GameRelationshipType(Discord_RelationshipHandle *self) {
  return Discord_RelationshipType(users[id_of(self->opaque)].game);
}
void Discord_UserHandle_Drop(Discord_UserHandle *self) { drop_handle(self->opaque); }
uint64_t Discord_UserHandle_Id(Discord_UserHandle *self) { return id_of(self->opaque); }
void Discord_UserHandle_DisplayName(Discord_UserHandle *self, Discord_String *out) {
  auto id = id_of(self->opaque);
  *out = give(id == 1000 ? std::string("Me") : users[id].name);
}
Discord_StatusType Discord_UserHandle_Status(Discord_UserHandle *self) {
  return Discord_StatusType(users[id_of(self->opaque)].status);
}
bool Discord_UserHandle_IsProvisional(Discord_UserHandle *self) { return users[id_of(self->opaque)].provisional; }
bool Discord_UserHandle_GameActivity(Discord_UserHandle *self, Discord_Activity *out) {
  if (!users[id_of(self->opaque)].active)
    return false;
  out->opaque = new int(int(id_of(self->opaque)));
  ++activities; // Discord_Activity_Drop decrements it
  return true;
}
void Discord_UserHandle_Relationship(Discord_UserHandle *self, Discord_RelationshipHandle *out) {
  out->opaque = new uint64_t(id_of(self->opaque));
  ++handles;
}
void Discord_MessageHandle_Drop(Discord_MessageHandle *self) { drop_handle(self->opaque); }
uint64_t Discord_MessageHandle_AuthorId(Discord_MessageHandle *self) { return std::get<0>(messages[id_of(self->opaque)]); }
uint64_t Discord_MessageHandle_RecipientId(Discord_MessageHandle *self) { return std::get<1>(messages[id_of(self->opaque)]); }
void Discord_MessageHandle_Content(Discord_MessageHandle *self, Discord_String *out) {
  *out = give(std::get<2>(messages[id_of(self->opaque)]));
}
void Discord_MessageHandle_ModerationMetadata(Discord_MessageHandle *self, Discord_Properties *out) {
  const auto &m = message_moderation[id_of(self->opaque)];
  auto *keys = new Discord_String[m.size() ? m.size() : 1];
  auto *vals = new Discord_String[m.size() ? m.size() : 1];
  outstanding.insert(keys);
  outstanding.insert(vals);
  size_t i = 0;
  for (const auto &[k, v] : m) {
    keys[i] = give(k);
    vals[i] = give(v);
    ++i;
  }
  *out = {m.size(), keys, vals};
}
void Discord_Client_SetMessageUpdatedCallback(Discord_Client *, Discord_Client_MessageUpdatedCallback cb,
                                              Discord_FreeFn f, void *d) {
  message_updated_hook.set(reinterpret_cast<void *>(cb), f, d);
}
uint64_t Discord_MessageHandle_SentTimestamp(Discord_MessageHandle *self) { return 5000 + id_of(self->opaque); }
bool Discord_Activity_Details(Discord_Activity *self, Discord_String *out) {
  auto &u = users[activity_of(self)];
  if (u.details.empty())
    return false;
  *out = give(u.details);
  return true;
}
bool Discord_Activity_State(Discord_Activity *self, Discord_String *out) {
  auto &u = users[activity_of(self)];
  if (u.state.empty())
    return false;
  *out = give(u.state);
  return true;
}
void Discord_Activity_Name(Discord_Activity *self, Discord_String *out) { *out = give(users[activity_of(self)].game_name); }
bool Discord_Activity_Party(Discord_Activity *self, Discord_ActivityParty *out) {
  auto &u = users[activity_of(self)];
  if (u.party.empty())
    return false;
  out->opaque = new int(1);
  ++parties;
  party_id = u.party; // Read back by ActivityParty_Id
  return true;
}
void Discord_ActivityParty_Id(Discord_ActivityParty *, Discord_String *out) { *out = give(party_id); }
// Invite fakes.
FakeInvite &invite_of(Discord_ActivityInvite *self) {
  check(self && self->opaque);
  return *static_cast<FakeInvite *>(self->opaque);
}
void Discord_Client_SetActivityInviteCreatedCallback(Discord_Client *, Discord_Client_ActivityInviteCallback cb,
                                                     Discord_FreeFn f, void *d) {
  invite_created_hook.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_Client_SetActivityInviteUpdatedCallback(Discord_Client *, Discord_Client_ActivityInviteCallback cb,
                                                     Discord_FreeFn f, void *d) {
  invite_updated_hook.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_Client_AcceptActivityInvite(Discord_Client *, Discord_ActivityInvite *invite,
                                         Discord_Client_AcceptActivityInviteCallback cb, Discord_FreeFn f, void *d) {
  last_call = "accept";
  call_sender = invite_of(invite).sender;
  accept_hold.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_Client_SendActivityInvite(Discord_Client *, uint64_t to, Discord_String content,
                                       Discord_Client_SendActivityInviteCallback cb, Discord_FreeFn f, void *d) {
  last_call = "invite";
  call_target = to;
  call_text = read(content);
  invite_send_hold.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_Client_SendActivityJoinRequest(Discord_Client *, uint64_t to, Discord_Client_SendActivityInviteCallback cb,
                                            Discord_FreeFn f, void *d) {
  last_call = "ask";
  call_target = to;
  invite_send_hold.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_Client_SendActivityJoinRequestReply(Discord_Client *, Discord_ActivityInvite *invite,
                                                 Discord_Client_SendActivityInviteCallback cb, Discord_FreeFn f, void *d) {
  last_call = "reply";
  call_sender = invite_of(invite).sender;
  invite_send_hold.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_ActivityInvite_Drop(Discord_ActivityInvite *self) {
  delete static_cast<FakeInvite *>(self->opaque);
  self->opaque = nullptr;
  --live_invites;
}
uint64_t Discord_ActivityInvite_SenderId(Discord_ActivityInvite *self) { return invite_of(self).sender; }
uint64_t Discord_ActivityInvite_MessageId(Discord_ActivityInvite *self) { return invite_of(self).message; }
Discord_ActivityActionTypes Discord_ActivityInvite_Type(Discord_ActivityInvite *self) { return invite_of(self).type; }
bool Discord_ActivityInvite_IsValid(Discord_ActivityInvite *self) { return invite_of(self).valid; }
void Discord_ActivityInvite_PartyId(Discord_ActivityInvite *self, Discord_String *out) { *out = give(invite_of(self).party); }
// Relation fakes: each call records its name and target, and holds the callback.
void Discord_Client_GetRelationshipHandle(Discord_Client *, uint64_t id, Discord_RelationshipHandle *out) {
  out->opaque = new uint64_t(id);
  ++handles;
}
void relation_call(const char *name, uint64_t to, Discord_Client_UpdateRelationshipCallback cb, Discord_FreeFn f, void *d) {
  last_call = name;
  call_target = to;
  call_text.clear();
  relation_hold.set(reinterpret_cast<void *>(cb), f, d);
}
void Discord_Client_SendGameFriendRequest(Discord_Client *, Discord_String name, Discord_Client_SendFriendRequestCallback cb,
                                          Discord_FreeFn f, void *d) {
  relation_call("game_request_name", 0, cb, f, d);
  call_text = read(name);
}
void Discord_Client_SendDiscordFriendRequest(Discord_Client *, Discord_String name, Discord_Client_SendFriendRequestCallback cb,
                                             Discord_FreeFn f, void *d) {
  relation_call("discord_request_name", 0, cb, f, d);
  call_text = read(name);
}
#define CIV13_FAKE_RELATION(name, label)                                                   \
  void Discord_##name(Discord_Client *, uint64_t to, Discord_Client_UpdateRelationshipCallback cb, \
                      Discord_FreeFn f, void *d) {                                          \
    relation_call(label, to, cb, f, d);                                                     \
  }
CIV13_FAKE_RELATION(Client_SendGameFriendRequestById, "game_request_id")
CIV13_FAKE_RELATION(Client_SendDiscordFriendRequestById, "discord_request_id")
CIV13_FAKE_RELATION(Client_AcceptGameFriendRequest, "accept_game")
CIV13_FAKE_RELATION(Client_AcceptDiscordFriendRequest, "accept_discord")
CIV13_FAKE_RELATION(Client_RejectGameFriendRequest, "reject_game")
CIV13_FAKE_RELATION(Client_RejectDiscordFriendRequest, "reject_discord")
CIV13_FAKE_RELATION(Client_CancelGameFriendRequest, "cancel_game")
CIV13_FAKE_RELATION(Client_CancelDiscordFriendRequest, "cancel_discord")
CIV13_FAKE_RELATION(Client_RemoveGameFriend, "remove_game")
CIV13_FAKE_RELATION(Client_RemoveDiscordAndGameFriend, "remove_both")
CIV13_FAKE_RELATION(Client_BlockUser, "block")
CIV13_FAKE_RELATION(Client_UnblockUser, "unblock")
#undef CIV13_FAKE_RELATION
bool Discord_Client_RegisterLaunchCommand(Discord_Client *, uint64_t application, Discord_String command) {
  ++launch_registrations;
  launch_app = application;
  launch_registered = read(command);
  return true;
}
}
const DiscordApi fakes = [] {
  DiscordApi table;
#define CIV13_FAKE(name, ret, params) table.name = &Discord_##name;
  CIV13_DISCORD_FUNCTIONS(CIV13_FAKE)
#undef CIV13_FAKE
  return table;
}();
int main() {
  try {
    {
      // No table (the SDK DLL was not found) or an incomplete one: start fails
      // and touches nothing, so the launcher falls back to its RPC presence.
      check(discord_api() == nullptr);
      DiscordBackend missing;
      check(!missing.start(42));
      DiscordApi partial = fakes;
      partial.ActivitySecrets_SetJoin = nullptr;
      check(!partial.complete() && fakes.complete());
      set_discord_api(&partial);
      check(!missing.start(42));
      check(clients == 0);
      set_discord_api(&fakes);
      check(discord_api() == &fakes);
    }
    {
      DiscordBackend sdk;
      check(clients == 0);
      check(!sdk.start(0));
      check(sdk.start(UINT64_MAX));
      check(app == UINT64_MAX);
      DiscordBackend other;
      check(!other.start(42));
      check(sdk.publish({"\xc3\xa9", "playing"}));
      check(activities == 0);
      check(details == "\xc3\xa9");
      check(state == "playing");
      check(!sdk.publish({"another", "pending"}));
      deliver = true;
      check(sdk.pump() == Result::accepted);
      check(results == 0);
      check(!sdk.publish({"held", "free callback"}));
      complete();
      check(!sdk.pump());
      check(results == 0);
      release = true;
      check(!sdk.pump());
      check(frees == 1);
      check(sdk.publish({"new", "S"}));
      successful = false;
      deliver = release = true;
      check(sdk.pump() == Result::failed);
      sdk.clear();
      check(clears == 1);
      sdk.stop();
      check(clients == 0);
      sdk.stop();
      check(clears == 2);
    }
    {
      DiscordBackend sdk;
      check(sdk.start(42));
      check(sdk.publish({"late", "result"}));
      sdk.stop();
      DiscordBackend next;
      check(!next.start(43));
      complete();
      check(!sdk.pump());
      free_context();
      check(results == 0);
      check(next.start(43));
    }
    {
      auto sdk = std::make_unique<DiscordBackend>();
      check(sdk->start(42));
      check(sdk->publish({"destroyed", "owner"}));
      sdk.reset();
      complete();
      free_context();
      check(clients == 0);
      check(results == 0);
      check(activities == 0);
      check(data == nullptr);
    }
    {
      DiscordBackend sdk;
      check(sdk.start(42));
      check(!sdk.publish({"bad\ntext", "S"}));
      bool rejected = false;
      std::thread t([&] {
        try {
          sdk.pump();
        } catch (const std::logic_error &) {
          rejected = true;
        }
      });
      t.join();
      check(rejected);
    }
    {
      DiscordBackend sdk;
      check(sdk.start(42));
      check(sdk.publish({"cancelled", "first"}));
      sdk.clear();
      complete();
      check(!sdk.pump());
      check(!sdk.publish({"held", "userdata"}));
      free_context();
      check(sdk.publish({"fresh", "second"}));
      deliver = release = true;
      check(sdk.pump() == Result::failed);
      sdk.stop();
      check(!sdk.start(42));
      check(data == nullptr);
    }
    {
      DiscordBackend sdk;
      fail_client = true;
      check(!sdk.start(42));
      check(clients == 0);
      fail_client = false;
      check(sdk.start(42));
      fail_activity = true;
      check(!sdk.publish({"missing", "activity"}));
      check(data == nullptr);
      fail_activity = false;
      check(sdk.publish({"cancelled", "without result"}));
      release = true;
      check(sdk.pump() == Result::unavailable);
      check(data == nullptr);
      check(sdk.publish({"background", "callback"}));
      std::thread callback_thread([] { complete(); });
      callback_thread.join();
      sdk.clear();
      check(!sdk.pump());
      std::thread free_thread([] { free_context(); });
      free_thread.join();
      check(sdk.publish({"fresh", "after cleanup"}));
      deliver = release = true;
      check(sdk.pump() == Result::failed);
    }
    check(clients == 0);
    check(activities == 0);
    check(results == 0);
    check(data == nullptr);
    {
      // Join: party and secret reach the activity; a delivered secret is held
      // once, freed with Discord_Free, and the callback userdata dies with the
      // client.
      DiscordBackend sdk;
      const int frees_before = join_frees;
      check(sdk.start(42));
      check(join_cb != nullptr);
      check(!sdk.take_join());
      Activity a{"Playing Civ13", "NOMADS_GAIA on civ13.com"};
      a.party = "civ13-official-1714";
      a.join = "{\"v\":1,\"target\":\"official-1714\"}";
      a.party_size = 3;
      a.party_max = 4;
      party_set = secrets_set = desktop = false;
      successful = true;
      check(sdk.publish(a));
      check(party_set && secrets_set && desktop);
      check(party_id == a.party && join_secret == a.join);
      check(party_size == 3 && party_max == 4);
      check(parties == 0 && secrets_live == 0);
      deliver = release = true;
      check(sdk.pump() == Result::accepted);
      party_set = false;
      check(sdk.publish({"plain", "activity"}));
      check(!party_set);
      deliver = release = true;
      check(sdk.pump() == Result::accepted);
      const int freed = discord_frees;
      deliver_join("first");
      deliver_join("latest");
      check(discord_frees == freed + 2);
      check(sdk.take_join() == std::optional<std::string>("latest"));
      check(!sdk.take_join());
      deliver_join("dropped on stop");
      sdk.stop();
      check(join_frees == frees_before + 1);
      check(join_cb == nullptr);
      check(!sdk.take_join());
    }
    check(clients == 0);
    {
      DiscordBackend sdk;
      Profile profile{"Civ13.com", "42", 1714};
      Peer peer(profile, sdk, 0);
      auto wrong = profile_bytes(profile);
      wrong.back() = '3';
      auto bytes = encode({Op::hello, 1, wrong});
      peer.feed(bytes, 0);
      check(peer.closed());
      check(clients == 0);
    }
    {
      DiscordBackend sdk;
      Profile profile{"Civ13.com", "42", 1714};
      Peer peer(profile, sdk, 0);
      auto bytes = encode({Op::hello, 1, profile_bytes(profile)});
      peer.feed(bytes, 0);
      check(clients == 1);
      check(app == 42);
      check(peer.output()->op == Op::ready);
      peer.acknowledge_output();
      bytes = encode({Op::publish, 2, {1, 1, 'D', 'S'}});
      peer.feed(bytes, 0);
      check(details == "D");
      check(state == "S");
      successful = true;
      deliver = release = true;
      peer.tick(1);
      check(peer.output()->op == Op::result);
      check(peer.output()->id == 2);
      check(peer.output()->payload == std::vector<uint8_t>{0});
      peer.acknowledge_output();
      bytes = encode({Op::publish, 3, {1, 1, 'N', 'S'}});
      peer.feed(bytes, 1);
      bytes = encode({Op::clear, 4, {}});
      peer.feed(bytes, 1);
      check(peer.closed());
      check(clients == 0);
      complete();
      free_context();
      check(!peer.output());
      check(results == 0);
      check(data == nullptr);
    }
    {
      // RegisterLaunchCommand: the launcher beside social\, quoted, with the
      // flag that tells it Discord started it.
      check(launch_command("C:\\Games\\Civ 13\\social\\civ13-social-companion.exe") ==
            "\"C:\\Games\\Civ 13\\Civ13.exe\" --from-discord");
      check(launch_command("D:/Civ13/SOCIAL/civ13-social-companion.exe") == "\"D:/Civ13/Civ13.exe\" --from-discord");
      check(launch_command("C:\\Games\\civ13-social-companion.exe").empty());
      check(launch_command("C:\\Games\\other\\civ13-social-companion.exe").empty());
      check(launch_command("C:\\Bad\"Path\\social\\civ13-social-companion.exe").empty());
      check(launch_command("civ13-social-companion.exe").empty() && launch_command("").empty());
      const std::string command = "\"C:\\Games\\Civ 13\\Civ13.exe\" --from-discord";
      {
        DiscordBackend sdk(nullptr, command);
        check(sdk.start(42));
        check(launch_registrations == 1 && launch_app == 42 && launch_registered == command);
        sdk.stop();
      }
      {
        DiscordBackend sdk; // No command: nothing registered.
        check(sdk.start(42));
        check(launch_registrations == 1);
        sdk.stop();
      }
      {
        // An SDK without the entry point still starts presence.
        DiscordApi no_launch = fakes;
        no_launch.Client_RegisterLaunchCommand = nullptr;
        set_discord_api(&no_launch);
        DiscordBackend sdk(nullptr, command);
        check(sdk.start(42));
        check(launch_registrations == 1);
        sdk.stop();
        set_discord_api(&fakes);
      }
      check(clients == 0);
    }
    // Social extension: friends, presence and DMs through the real adapter.
    {
      auto u64 = [](const std::vector<uint8_t> &p, size_t at) {
        uint64_t n = 0;
        for (size_t i = 0; i < 8; ++i)
          n |= uint64_t(p[at + i]) << (8 * i);
        return n;
      };
      auto state_of = [](const SocialEvent &e) { return SocialState(e.payload[1]); };
      // A table without the social entry points: the peer reports unsupported.
      {
        DiscordApi presence_only = fakes;
        presence_only.Client_Connect = nullptr;
        check(presence_only.complete() && !presence_only.social_complete());
        set_discord_api(&presence_only);
        DiscordBackend sdk;
        Profile profile{"Civ13.com", "42", 1714};
        Peer peer(profile, sdk, 0);
        peer.feed(encode({Op::hello, 1, profile_bytes(profile)}), 0);
        peer.acknowledge_output();
        peer.feed(encode({Op::social, 2, {social_version, 1}}), 0);
        check(!peer.closed());
        peer.tick(1);
        check(peer.output() && peer.output()->op == Op::social_status);
        check(peer.output()->payload[1] == uint8_t(SocialState::unsupported));
        peer.acknowledge_output();
        // A DM before the social session is on is a protocol error.
        std::vector<uint8_t> dm{social_version};
        for (int i = 0; i < 16; ++i)
          dm.push_back(i < 8 ? 2 : 9);
        dm.push_back('x');
        peer.feed(encode({Op::send_dm, 3, dm}), 1);
        check(peer.closed());
        set_discord_api(&fakes);
      }
      check(clients == 0 && handles == 0);
      users[2] = {"Ada", 0, 1, 0, false, true, "Civ13.com 1714 - 12 players", "Playing Civ13", "Civ13", "civ13-official-1714"};
      users[3] = {"Bo", 1, 0, 1, true, false, "", "", "", ""};
      users[4] = {"Stranger", 0, 0, 0, false, false, "", "", "", ""};
      users[5] = {"Hidden", 5, 1, 0, false, false, "", "", "", ""};
      MemoryStore store;
      {
        DiscordBackend sdk(&store);
        check(sdk.start(42));
        // No saved sign-in and no permission to ask: signed out, nothing sent.
        check(sdk.social(1));
        auto e = sdk.take_social();
        check(e && e->op == Op::social_status && state_of(*e) == SocialState::signed_out);
        check(!authorize_hold.cb && !token_hold.cb);
        // Mode 2 asks the player in Discord (PKCE for a public client).
        check(sdk.social(2));
        check(authorize_hold.cb && auth_client == 42 && have_challenge);
        check(auth_scopes == "openid sdk.social_layer");
        e = sdk.take_social();
        check(e && state_of(*e) == SocialState::signing_in);
        fire_authorize(true, "the-code");
        check(token_code == "the-code" && token_verifier == "verifier-xyz" && !token_from_refresh);
        check(token_redirect == "http://127.0.0.1/cb");
        fire_token(true, "access-1", "refresh-1");
        check(store.value == std::string("refresh-1") && store.saves == 1);
        check(update_token == "access-1");
        fire_update(true);
        check(connects == 1);
        e = sdk.take_social();
        check(e && state_of(*e) == SocialState::connecting);
        fire_status(Discord_Client_Status_Ready);
        e = sdk.take_social();
        check(e && state_of(*e) == SocialState::ready);
        check(u64(e->payload, 2) == 1000 && e->payload[10] == 2 && e->payload[11] == 'M');
        // Friends: Ada (Discord friend, in Civ13, joinable party), Bo (game
        // friend, provisional, offline) and Hidden (invisible shows offline).
        // The stranger is not listed.
        std::map<uint64_t, SocialEvent> seen;
        while (auto f = sdk.take_social()) {
          check(f->op == Op::friend_update);
          seen.emplace(u64(f->payload, 3), *f);
        }
        check(seen.size() == 3 && seen.count(2) && seen.count(3) && seen.count(5));
        auto &ada = seen.at(2).payload;
        check(ada[1] == 1 && ada[2] == 0);
        size_t n = ada[11], p = ada[12], q = ada[13];
        check(std::string(ada.begin() + 14, ada.begin() + 14 + n) == "Ada");
        check(std::string(ada.begin() + 14 + n, ada.begin() + 14 + n + p) == "Civ13.com 1714 - 12 players");
        check(std::string(ada.begin() + 14 + n + p, ada.begin() + 14 + n + p + q) == "civ13-official-1714");
        check(seen.at(3).payload[1] == (2 | 4) && seen.at(3).payload[2] == 1);
        check(seen.at(5).payload[2] == 1);
        // Updates: a status change, an unfriend and an unknown user.
        users[3].status = 0;
        fire_user(3);
        fire_user(99);
        e = sdk.take_social();
        check(e && e->op == Op::friend_update && u64(e->payload, 3) == 3 && e->payload[2] == 0);
        check(!sdk.take_social());
        users[2].discord = 0;
        fire_relationship(2, true);
        e = sdk.take_social();
        check(e && e->op == Op::friend_removed && u64(e->payload, 1) == 2);
        users[2].discord = 1;
        fire_relationship(2, false);
        e = sdk.take_social();
        check(e && e->op == Op::friend_update && u64(e->payload, 3) == 2);
        // DMs: incoming, outgoing, a lobby message (ignored) and a long one.
        messages[1] = {2, 1000, "hello there"};
        messages[2] = {1000, 3, "on my way"};
        messages[3] = {2, 0, "lobby line"};
        messages[4] = {3, 1000, std::string(300, 'a')};
        for (uint64_t id = 1; id <= 4; ++id)
          fire_message(id);
        fire_message(55); // Unknown id
        e = sdk.take_social();
        check(e && e->op == Op::dm && e->payload[1] == 0 && u64(e->payload, 2) == 2 &&
              u64(e->payload, 10) == 2 && u64(e->payload, 18) == 5001);
        check(std::string(e->payload.begin() + 26, e->payload.end()) == "hello there");
        e = sdk.take_social();
        check(e && e->payload[1] == 1 && u64(e->payload, 2) == 1000 && u64(e->payload, 10) == 3);
        e = sdk.take_social();
        check(e && e->payload[1] == 2 && e->payload.size() == 26 + max_dm);
        check(!sdk.take_social());
        // Sending goes through the peer op and comes back as a result.
        check(sdk.send_dm(2, "see you", 9));
        check(sent_to == 2 && sent_text == "see you");
        fire_sent(true);
        e = sdk.take_social();
        check(e && e->op == Op::dm_result && e->payload[1] == 1 && u64(e->payload, 2) == 9);
        check(sdk.send_dm(2, "again", 10));
        fire_sent(false);
        e = sdk.take_social();
        check(e && e->payload[1] == 0 && u64(e->payload, 2) == 10);
        // Off, then on again: already signed in, the saved refresh is used.
        check(sdk.social(0) && disconnects == 1);
        e = sdk.take_social();
        check(e && state_of(*e) == SocialState::off);
        sdk.stop();
        check(clients == 0);
      }
      check(handles == 0 && results == 0 && outstanding.empty());
      check(!status_hook.cb && !message_hook.cb && !token_hold.cb);
      {
        // Next session: the saved refresh token signs in without asking.
        DiscordBackend sdk(&store);
        check(sdk.start(42));
        check(sdk.social(1));
        check(token_hold.cb && token_from_refresh && refresh_used == "refresh-1" && !authorize_hold.cb);
        fire_token(true, "access-2", "refresh-2");
        check(store.value == std::string("refresh-2") && update_token == "access-2");
        fire_update(true);
        fire_status(Discord_Client_Status_Ready);
        // Sign out revokes the saved grant at Discord, forgets it and disconnects.
        check(sdk.social(3));
        check(!store.value && store.erases == 1 && disconnects == 2);
        check(revoked_token == "refresh-2" && revoke_hold.cb);
        fire_revoke(true);
        auto last = SocialState::off;
        while (auto e = sdk.take_social())
          last = state_of(*e);
        check(last == SocialState::signed_out);
        // A DM while signed out fails cleanly.
        check(sdk.send_dm(2, "hi", 11));
        auto e = sdk.take_social();
        check(e && e->op == Op::dm_result && e->payload[1] == 0);
      }
      {
        // A refused refresh forgets the saved sign-in.
        store.value = "stale";
        DiscordBackend sdk(&store);
        check(sdk.start(42));
        check(sdk.social(1));
        fire_token(false, "", "");
        check(!store.value && !update_hold.cb);
        auto last = SocialState::off;
        while (auto e = sdk.take_social())
          last = state_of(*e);
        check(last == SocialState::signed_out);
        // Declining in Discord leaves it signed out, not failed.
        check(sdk.social(2));
        fire_authorize(false, "");
        check(!token_hold.cb);
        while (auto e = sdk.take_social())
          last = state_of(*e);
        check(last == SocialState::signed_out);
      }
      check(handles == 0 && results == 0 && outstanding.empty() && clients == 0);
      {
        // Invites and Ask to Join through the real adapter. Signed in from a
        // saved refresh token first.
        store.value = "refresh-i";
        DiscordBackend sdk(&store);
        check(sdk.start(42));
        check(sdk.social(1));
        fire_token(true, "access-i", "refresh-i2");
        fire_update(true);
        fire_status(Discord_Client_Status_Ready);
        while (sdk.take_social()) {
        }
        auto take_invite = [&](Op op) {
          auto e = sdk.take_social();
          check(e && e->op == op && e->payload[0] == invite_version);
          return e->payload;
        };
        // Off until the launcher asks: an invite is dropped, not forwarded.
        fire_invite(false, {2, 500, Discord_ActivityActionTypes_Join, true, "civ13-official-1714"});
        check(live_invites == 0 && !sdk.take_social());
        check(sdk.invites(true));
        fire_invite(false, {2, 501, Discord_ActivityActionTypes_Join, true, "civ13-official-1714"});
        auto p = take_invite(Op::invite);
        const auto invite_id = u64(p, 2);
        check(p[1] == uint8_t(InviteKind::join) && invite_id != 0 && u64(p, 10) == 2);
        size_t n = p[18], q = p[19];
        check(p.size() == 20 + n + q && std::string(p.begin() + 20, p.begin() + 20 + n) == "Ada");
        check(std::string(p.begin() + 20 + n, p.end()) == "civ13-official-1714");
        check(live_invites == 1);
        // A friend asks to join this player.
        fire_invite(false, {3, 502, Discord_ActivityActionTypes_JoinRequest, true, ""});
        p = take_invite(Op::invite);
        const auto request_id = u64(p, 2);
        check(p[1] == uint8_t(InviteKind::join_request) && u64(p, 10) == 3 && request_id != invite_id);
        check(p[18] == 2 && p[19] == 0 && std::string(p.begin() + 20, p.end()) == "Bo");
        // Invalid when created, or another action type: dropped at once.
        fire_invite(false, {3, 503, Discord_ActivityActionTypes_Invalid, true, ""});
        fire_invite(false, {4, 504, Discord_ActivityActionTypes_Join, false, ""});
        check(!sdk.take_social() && live_invites == 2);
        // Updated but still valid: the newer handle is kept quietly.
        fire_invite(true, {3, 502, Discord_ActivityActionTypes_JoinRequest, true, ""});
        check(!sdk.take_social() && live_invites == 2);
        // Accept on a join request answers with SendActivityJoinRequestReply.
        check(sdk.invite_action(InviteAction::accept, 21, request_id, ""));
        check(last_call == "reply" && call_sender == 3 && live_invites == 1);
        fire_invite_sent(true);
        p = take_invite(Op::invite_result);
        check(p[1] == uint8_t(InviteOutcome::done) && u64(p, 2) == 21);
        // The same invite again is gone.
        check(sdk.invite_action(InviteAction::accept, 22, request_id, ""));
        p = take_invite(Op::invite_result);
        check(p[1] == uint8_t(InviteOutcome::gone) && u64(p, 2) == 22);
        // Accept on an invite: AcceptActivityInvite, whose secret then joins
        // exactly like a Join clicked in Discord.
        check(sdk.invite_action(InviteAction::accept, 23, invite_id, ""));
        check(last_call == "accept" && call_sender == 2 && live_invites == 0);
        const std::string secret = "{\"v\":1,\"target\":\"official-1714\"}";
        fire_accept(true, secret);
        p = take_invite(Op::invite_result);
        check(p[1] == uint8_t(InviteOutcome::done) && u64(p, 2) == 23);
        check(sdk.take_join() == std::optional<std::string>(secret));
        check(!sdk.take_join());
        // A refused accept gives no secret.
        fire_invite(false, {2, 505, Discord_ActivityActionTypes_Join, true, ""});
        p = take_invite(Op::invite);
        check(sdk.invite_action(InviteAction::accept, 24, u64(p, 2), ""));
        fire_accept(false, "");
        p = take_invite(Op::invite_result);
        check(p[1] == uint8_t(InviteOutcome::failed) && !sdk.take_join());
        // An invite that stops being valid (the sender left) is removed.
        fire_invite(false, {2, 506, Discord_ActivityActionTypes_Join, true, ""});
        const auto expiring = u64(take_invite(Op::invite), 2);
        fire_invite(true, {2, 506, Discord_ActivityActionTypes_Join, false, ""});
        p = take_invite(Op::invite_removed);
        check(u64(p, 1) == expiring && live_invites == 0 && p.size() == 9);
        // A newer invite from the same sender replaces the older one.
        fire_invite(false, {2, 507, Discord_ActivityActionTypes_Join, true, ""});
        const auto older = u64(take_invite(Op::invite), 2);
        fire_invite(false, {2, 508, Discord_ActivityActionTypes_Join, true, ""});
        check(u64(take_invite(Op::invite_removed), 1) == older);
        check(u64(take_invite(Op::invite), 2) > older && live_invites == 1);
        // Outgoing: an invite with a short message, and an ask to join.
        check(sdk.invite_action(InviteAction::send_invite, 25, 2, "Come play Civ13 with me"));
        check(last_call == "invite" && call_target == 2 && call_text == "Come play Civ13 with me");
        fire_invite_sent(true);
        p = take_invite(Op::invite_result);
        check(p[1] == uint8_t(InviteOutcome::done) && u64(p, 2) == 25);
        check(sdk.invite_action(InviteAction::ask_to_join, 26, 3, ""));
        check(last_call == "ask" && call_target == 3);
        fire_invite_sent(false);
        p = take_invite(Op::invite_result);
        check(p[1] == uint8_t(InviteOutcome::failed) && u64(p, 2) == 26);
        // Turning invites off forgets the kept handles; actions then refuse.
        check(sdk.invites(false) && live_invites == 0);
        check(!sdk.invite_action(InviteAction::ask_to_join, 27, 3, ""));
        // Reconnecting: an action answers signed out, and sign-out forgets.
        check(sdk.invites(true));
        fire_invite(false, {3, 509, Discord_ActivityActionTypes_JoinRequest, true, ""});
        take_invite(Op::invite);
        fire_status(Discord_Client_Status(2));
        while (sdk.take_social()) {
        }
        check(sdk.invite_action(InviteAction::ask_to_join, 28, 3, ""));
        p = take_invite(Op::invite_result);
        check(p[1] == uint8_t(InviteOutcome::signed_out) && u64(p, 2) == 28);
        check(sdk.social(0) && live_invites == 0);
        sdk.stop();
      }
      check(live_invites == 0 && handles == 0 && results == 0 && outstanding.empty() && clients == 0);
      {
        // A table without the invite entry points: no invites, social still works.
        DiscordApi no_invites = fakes;
        no_invites.Client_SendActivityJoinRequest = nullptr;
        check(no_invites.social_complete() && !no_invites.invites_complete());
        set_discord_api(&no_invites);
        DiscordBackend sdk(&store);
        check(sdk.start(42));
        check(sdk.social(1));
        check(!sdk.invites(true) && !invite_created_hook.cb);
        sdk.stop();
        set_discord_api(&fakes);
      }
      {
        // Through the peer: nothing about invites crosses until the launcher
        // turns them on, and an action before that is a protocol error.
        store.value = "refresh-p";
        DiscordBackend sdk(&store);
        Profile profile{"Civ13.com", "42", 1714};
        Peer peer(profile, sdk, 0);
        uint64_t id = 0;
        auto send = [&](Op op, std::vector<uint8_t> payload) { peer.feed(encode({op, ++id, std::move(payload)}), 1); };
        send(Op::hello, profile_bytes(profile));
        peer.acknowledge_output();
        send(Op::social, {social_version, 1});
        fire_token(true, "access-p", "refresh-p2");
        fire_update(true);
        fire_status(Discord_Client_Status_Ready);
        for (int i = 0; i < 20 && !peer.closed(); ++i) {
          peer.tick(1);
          peer.acknowledge_output();
        }
        fire_invite(false, {2, 600, Discord_ActivityActionTypes_JoinRequest, true, ""});
        peer.tick(1);
        check(!peer.output() && live_invites == 0);
        std::vector<uint8_t> action{invite_version, uint8_t(InviteAction::ask_to_join)};
        for (uint64_t v : {uint64_t(31), uint64_t(3)})
          for (int i = 0; i < 8; ++i)
            action.push_back(uint8_t(v >> (8 * i)));
        send(Op::invites, {invite_version, 1});
        check(!peer.closed());
        fire_invite(false, {2, 601, Discord_ActivityActionTypes_JoinRequest, true, ""});
        peer.tick(1);
        check(peer.output() && peer.output()->op == Op::invite && peer.output()->payload[1] == 1);
        peer.acknowledge_output();
        send(Op::invite_action, action);
        check(!peer.closed() && last_call == "ask" && call_target == 3);
        fire_invite_sent(true);
        peer.tick(1);
        check(peer.output() && peer.output()->op == Op::invite_result && peer.output()->payload[1] == 0);
        peer.acknowledge_output();
        // Text only on send_invite, within 100 bytes.
        auto with_text = action;
        with_text.push_back('x');
        send(Op::invite_action, with_text);
        check(peer.closed());
      }
      {
        DiscordBackend sdk(&store);
        Profile profile{"Civ13.com", "42", 1714};
        Peer peer(profile, sdk, 0);
        peer.feed(encode({Op::hello, 1, profile_bytes(profile)}), 0);
        peer.acknowledge_output();
        std::vector<uint8_t> action{invite_version, 2};
        action.resize(18, 1);
        peer.feed(encode({Op::invite_action, 2, action}), 0);
        check(peer.closed());
      }
      check(live_invites == 0 && handles == 0 && results == 0 && outstanding.empty() && clients == 0);
      // Relations extension: friend requests, blocks, remove and the loaded
      // marker through the real adapter.
      users[6] = {"Cy", 0, 3, 0, false, false, "", "", "", ""};  // asks to be a Discord friend
      users[7] = {"Dee", 1, 0, 4, true, false, "", "", "", ""};  // provisional; Civ13 request sent
      users[8] = {"Eve", 2, 2, 0, false, false, "", "", "", ""}; // blocked
      auto relation_of = [&](const SocialEvent &e) {
        check(e.op == Op::relation && e.payload[0] == relation_version && e.payload.size() == 13u + e.payload[12]);
        return std::tuple{u64(e.payload, 4), RelationType(e.payload[1]), RelationType(e.payload[2]), e.payload[3] == 1,
                          std::string(e.payload.begin() + 13, e.payload.end())};
      };
      {
        store.value = "refresh-r";
        DiscordBackend sdk(&store);
        check(sdk.start(42));
        check(sdk.social(1));
        check(sdk.relations(true));
        fire_token(true, "access-r", "refresh-r2");
        fire_update(true);
        fire_status(Discord_Client_Status_Ready);
        std::set<uint64_t> friends;
        std::map<uint64_t, std::tuple<RelationType, RelationType, bool, std::string>> relations;
        int loaded = 0;
        bool after_loaded = false;
        while (auto e = sdk.take_social()) {
          after_loaded = after_loaded || loaded > 0;
          if (e->op == Op::friend_update)
            friends.insert(u64(e->payload, 3));
          else if (e->op == Op::relation) {
            auto [id, d, g, provisional, name] = relation_of(*e);
            relations[id] = {d, g, provisional, name};
          } else if (e->op == Op::relations_loaded) {
            check(e->payload == std::vector<uint8_t>{relation_version});
            ++loaded;
          }
        }
        // Friends as before; requests and blocks only as relations; the
        // marker once, after everything else.
        check(friends == std::set<uint64_t>{2, 3, 5} && loaded == 1 && !after_loaded);
        check(relations.size() == 6 && !relations.count(4));
        check(relations.at(2) == std::tuple{RelationType::friend_, RelationType::none, false, std::string("Ada")});
        check(relations.at(3) == std::tuple{RelationType::none, RelationType::friend_, true, std::string("Bo")});
        check(relations.at(6) == std::tuple{RelationType::pending_incoming, RelationType::none, false, std::string("Cy")});
        check(relations.at(7) == std::tuple{RelationType::none, RelationType::pending_outgoing, true, std::string("Dee")});
        check(relations.at(8) == std::tuple{RelationType::blocked, RelationType::none, false, std::string("Eve")});
        auto result_of = [&](uint64_t request) {
          auto e = sdk.take_social();
          check(e && e->op == Op::relation_result && e->payload.size() == 10 && u64(e->payload, 2) == request);
          return RelationOutcome(e->payload[1]);
        };
        // Accept picks the pending Discord request; the answer is the callback's.
        check(sdk.relation_action(RelationAction::accept, 40, 6, ""));
        check(last_call == "accept_discord" && call_target == 6 && handles == 0);
        fire_relation(true);
        check(result_of(40) == RelationOutcome::done);
        users[6].discord = 1;
        fire_relationship(6, false);
        auto e = sdk.take_social();
        check(e && e->op == Op::friend_update && u64(e->payload, 3) == 6);
        e = sdk.take_social();
        check(e && std::get<1>(relation_of(*e)) == RelationType::friend_);
        check(!sdk.take_social());
        // Nothing pending from Ada: decline is gone at once, without a call.
        last_call.clear();
        check(sdk.relation_action(RelationAction::decline, 41, 2, ""));
        check(last_call.empty() && result_of(41) == RelationOutcome::gone);
        // A pending incoming game request is declined on the game side.
        users[4].game = 3;
        check(sdk.relation_action(RelationAction::decline, 42, 4, ""));
        check(last_call == "reject_game" && call_target == 4);
        fire_relation(false);
        check(result_of(42) == RelationOutcome::failed);
        users[4].game = 0;
        users[4].discord = 3;
        check(sdk.relation_action(RelationAction::decline, 43, 4, ""));
        check(last_call == "reject_discord");
        fire_relation(true);
        result_of(43);
        users[4].discord = 0;
        // Cancel an outgoing request; remove a Discord or a Civ13-only friend.
        check(sdk.relation_action(RelationAction::cancel, 44, 7, ""));
        check(last_call == "cancel_game" && call_target == 7);
        fire_relation(true);
        result_of(44);
        users[3].discord = 4;
        check(sdk.relation_action(RelationAction::cancel, 45, 3, ""));
        check(last_call == "cancel_discord");
        fire_relation(true);
        result_of(45);
        users[3].discord = 0;
        check(sdk.relation_action(RelationAction::remove, 46, 2, ""));
        check(last_call == "remove_both" && call_target == 2);
        fire_relation(true);
        result_of(46);
        check(sdk.relation_action(RelationAction::remove, 47, 3, ""));
        check(last_call == "remove_game" && call_target == 3);
        fire_relation(true);
        result_of(47);
        check(sdk.relation_action(RelationAction::remove, 48, 7, ""));
        check(result_of(48) == RelationOutcome::gone);
        // Block and unblock; requests by id and by username.
        check(sdk.relation_action(RelationAction::block, 49, 4, ""));
        check(last_call == "block" && call_target == 4);
        fire_relation(true);
        result_of(49);
        check(sdk.relation_action(RelationAction::unblock, 50, 8, ""));
        check(last_call == "unblock" && call_target == 8);
        fire_relation(true);
        result_of(50);
        check(sdk.relation_action(RelationAction::add_game_friend, 51, 2, ""));
        check(last_call == "game_request_id" && call_target == 2);
        fire_relation(true);
        result_of(51);
        check(sdk.relation_action(RelationAction::add_discord_friend, 52, 3, ""));
        check(last_call == "discord_request_id" && call_target == 3);
        fire_relation(true);
        result_of(52);
        check(sdk.relation_action(RelationAction::add_game_friend_by_name, 53, 0, "river.stone"));
        check(last_call == "game_request_name" && call_text == "river.stone");
        fire_relation(false);
        check(result_of(53) == RelationOutcome::failed);
        check(sdk.relation_action(RelationAction::add_discord_friend_by_name, 54, 0, "river.stone"));
        check(last_call == "discord_request_name" && call_text == "river.stone");
        fire_relation(true);
        result_of(54);
        // A relationship that goes away is reported with both types none.
        users[7].game = 0;
        fire_relationship(7, true);
        e = sdk.take_social();
        check(e && relation_of(*e) == std::tuple{uint64_t(7), RelationType::none, RelationType::none, false, std::string("7")});
        // A blocked user's profile change is followed, as for friends.
        fire_user(8);
        e = sdk.take_social();
        check(e && std::get<0>(relation_of(*e)) == 8 && std::get<1>(relation_of(*e)) == RelationType::blocked);
        // Reconnecting: an action answers signed out, and the next Ready
        // sends the whole list and the marker again.
        fire_status(Discord_Client_Status(2));
        while (sdk.take_social()) {
        }
        check(sdk.relation_action(RelationAction::block, 55, 4, ""));
        check(result_of(55) == RelationOutcome::signed_out);
        fire_status(Discord_Client_Status_Ready);
        loaded = 0;
        while (auto next = sdk.take_social())
          loaded += next->op == Op::relations_loaded;
        check(loaded == 1);
        // Off: actions refuse, and no relation frames follow.
        check(sdk.relations(false));
        check(!sdk.relation_action(RelationAction::block, 56, 4, ""));
        fire_relationship(8, false);
        e = sdk.take_social();
        check(!e);
        sdk.stop();
      }
      check(handles == 0 && results == 0 && outstanding.empty() && clients == 0 && !relation_hold.cb);
      {
        // A launcher that never turns relations on (2.20 and older): friends
        // only, no requests or blocks and no marker.
        store.value = "refresh-o";
        DiscordBackend sdk(&store);
        check(sdk.start(42));
        check(sdk.social(1));
        fire_token(true, "access-o", "refresh-o2");
        fire_update(true);
        fire_status(Discord_Client_Status_Ready);
        while (auto e = sdk.take_social())
          check(e->op == Op::social_status || e->op == Op::friend_update);
        check(!sdk.relation_action(RelationAction::block, 1, 4, ""));
        // Turned on late: the list is sent again with requests and blocks.
        check(sdk.relations(true));
        int relation_frames = 0, loaded = 0;
        while (auto e = sdk.take_social()) {
          relation_frames += e->op == Op::relation;
          loaded += e->op == Op::relations_loaded;
        }
        check(relation_frames == 5 && loaded == 1);
        sdk.stop();
      }
      {
        // A table without the relation entry points: no relations, the rest works.
        DiscordApi no_relations = fakes;
        no_relations.Client_UnblockUser = nullptr;
        check(no_relations.invites_complete() && !no_relations.relations_complete());
        set_discord_api(&no_relations);
        DiscordBackend sdk(&store);
        check(sdk.start(42));
        check(sdk.social(1));
        check(!sdk.relations(true) && !sdk.relation_action(RelationAction::block, 1, 4, ""));
        sdk.stop();
        set_discord_api(&fakes);
      }
      check(handles == 0 && results == 0 && outstanding.empty() && clients == 0);
      {
        // Through the peer: relation frames cross only after Relations, and a
        // malformed action closes the session.
        store.value = "refresh-q";
        auto action = [](RelationAction kind, uint64_t request, uint64_t target, const std::string &name) {
          std::vector<uint8_t> p{relation_version, uint8_t(kind)};
          for (uint64_t v : {request, target})
            for (int i = 0; i < 8; ++i)
              p.push_back(uint8_t(v >> (8 * i)));
          p.insert(p.end(), name.begin(), name.end());
          return p;
        };
        auto session = [&](auto body) {
          DiscordBackend sdk(&store);
          Profile profile{"Civ13.com", "42", 1714};
          Peer peer(profile, sdk, 0);
          uint64_t id = 0;
          auto send = [&](Op op, std::vector<uint8_t> payload) { peer.feed(encode({op, ++id, std::move(payload)}), 1); };
          send(Op::hello, profile_bytes(profile));
          peer.acknowledge_output();
          body(sdk, peer, send);
        };
        session([&](DiscordBackend &, Peer &peer, auto &send) {
          send(Op::social, {social_version, 1});
          fire_token(true, "access-q", "refresh-q2");
          fire_update(true);
          fire_status(Discord_Client_Status_Ready);
          std::vector<Op> seen;
          for (int i = 0; i < 30 && !peer.closed(); ++i) {
            peer.tick(1);
            if (peer.output())
              seen.push_back(peer.output()->op);
            peer.acknowledge_output();
          }
          check(std::find(seen.begin(), seen.end(), Op::relation) == seen.end() &&
                std::find(seen.begin(), seen.end(), Op::relations_loaded) == seen.end());
          send(Op::relation_action, action(RelationAction::block, 1, 4, ""));
          check(peer.closed());
        });
        session([&](DiscordBackend &, Peer &peer, auto &send) {
          send(Op::social, {social_version, 1});
          send(Op::relations, {relation_version, 1});
          check(!peer.closed());
          fire_token(true, "access-q", "refresh-q3");
          fire_update(true);
          fire_status(Discord_Client_Status_Ready);
          std::vector<Op> seen;
          for (int i = 0; i < 40 && !peer.closed(); ++i) {
            peer.tick(1);
            if (peer.output())
              seen.push_back(peer.output()->op);
            peer.acknowledge_output();
          }
          check(std::count(seen.begin(), seen.end(), Op::relation) == 5 && !seen.empty() && seen.back() == Op::relations_loaded);
          send(Op::relation_action, action(RelationAction::add_discord_friend_by_name, 2, 0, "river.stone"));
          check(!peer.closed() && last_call == "discord_request_name" && call_text == "river.stone");
          fire_relation(true);
          peer.tick(1);
          check(peer.output() && peer.output()->op == Op::relation_result && peer.output()->payload[1] == 0);
          peer.acknowledge_output();
          send(Op::relation_action, action(RelationAction::block, 3, 8, ""));
          check(!peer.closed() && last_call == "block" && call_target == 8);
          fire_relation(true);
        });
        for (auto bad : {action(RelationAction::add_game_friend_by_name, 1, 5, "river.stone"),
                         action(RelationAction::add_game_friend_by_name, 1, 0, "x"),
                         action(RelationAction::add_game_friend_by_name, 1, 0, "has space"),
                         action(RelationAction::add_game_friend_by_name, 1, 0, std::string(33, 'a')),
                         action(RelationAction::block, 1, 4, "text"), action(RelationAction::block, 1, 0, ""),
                         action(RelationAction::block, 0, 4, ""), action(RelationAction(11), 1, 4, ""),
                         action(RelationAction(0), 1, 4, "")}) {
          session([&](DiscordBackend &, Peer &peer, auto &send) {
            send(Op::social, {social_version, 1});
            send(Op::relations, {relation_version, 1});
            send(Op::relation_action, bad);
            check(peer.closed());
          });
          token_hold.drop();
        }
        session([&](DiscordBackend &, Peer &peer, auto &send) {
          send(Op::relations, {relation_version, 2});
          check(peer.closed());
        });
        token_hold.drop();
      }
      check(handles == 0 && results == 0 && outstanding.empty() && clients == 0 && !relation_hold.cb);
      check(valid_username("river.stone") && valid_username("ab") && !valid_username("a") &&
            !valid_username(std::string(33, 'a')) && !valid_username("a b") && !valid_username("caf\xc3\xa9"));
      // Encoders make text fit.
      bool cut = false;
      check(fit_text("a\x01" "b\xff", 10, &cut) == "a?b?" && !cut);
      check(fit_text("\xc3\xa9\xc3\xa9", 3, &cut) == "\xc3\xa9" && cut);
      check(valid_dm_text("hi") && !valid_dm_text("") && !valid_dm_text(std::string(201, 'x')));

      // Server-side DM moderation (social extension 4).
      {
        message_moderation.clear();
        messages[601] = {4, 1000, "hello friend"};
        messages[602] = {4, 1000, "toxic message"};
        message_moderation[602] = {{"action", "hide"}, {"reason", "toxicity"}};
        store.value = "refresh-mod";
        DiscordBackend sdk(&store);
        check(sdk.start(42) && sdk.social(1) && sdk.moderation(true));
        fire_token(true, "access-mod", "refresh-mod2");
        fire_update(true);
        fire_status(Discord_Client_Status_Ready);
        while (sdk.take_social()) {}

        // Created clean message -> dm_moderated with action=show.
        fire_message(601);
        auto ev = sdk.take_social();
        check(ev && ev->op == Op::dm_moderated && ev->payload.size() == 35 + 12 &&
              ev->payload[0] == moderation_version && ev->payload[2] == uint8_t(ModerationAction::show));

        // Update with action=replace -> dm_moderated with action=replace and replacement text.
        message_moderation[601] = {{"action", "replace"}, {"replacement", "Be kind!"}};
        fire_message_updated(601);
        ev = sdk.take_social();
        check(ev && ev->op == Op::dm_moderated && ev->payload[2] == uint8_t(ModerationAction::replace) &&
              std::string(ev->payload.begin() + 35, ev->payload.end()) == "Be kind!");

        // Update with action=blur -> dm_moderated with action=blur and empty text.
        message_moderation[601] = {{"action", "blur"}};
        fire_message_updated(601);
        ev = sdk.take_social();
        check(ev && ev->op == Op::dm_moderated && ev->payload[2] == uint8_t(ModerationAction::blur) &&
              ev->payload.size() == 35);

        // Content edit clears moderation metadata -> dm_moderated with action=show and new content.
        messages[601] = {4, 1000, "edited clean"};
        message_moderation[601].clear();
        fire_message_updated(601);
        ev = sdk.take_social();
        check(ev && ev->op == Op::dm_moderated && ev->payload[2] == uint8_t(ModerationAction::show) &&
              std::string(ev->payload.begin() + 35, ev->payload.end()) == "edited clean");

        // Created hidden message -> dm_moderated with action=hide and empty text.
        fire_message(602);
        ev = sdk.take_social();
        check(ev && ev->op == Op::dm_moderated && ev->payload[2] == uint8_t(ModerationAction::hide) &&
              ev->payload.size() == 35);

        // Older launcher (moderation off): hidden create is suppressed, updates do not emit.
        check(sdk.moderation(false));
        fire_message(602);
        check(!sdk.take_social());
        fire_message_updated(601);
        check(!sdk.take_social());
        sdk.stop();
        message_moderation.clear();
      }
      check(handles == 0 && results == 0 && outstanding.empty() && clients == 0 && !message_updated_hook.cb);
    }
    std::cout
        << "PASS " << assertions
        << " real-adapter/fake-C-ABI assertions; no vendor DLL or network\n";
    return 0;
  } catch (const std::exception &e) {
    std::cerr << e.what() << '\n';
    return 1;
  }
}
