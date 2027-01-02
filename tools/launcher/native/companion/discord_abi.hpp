#pragma once
// The few Discord Social SDK C entry points the companion uses, declared by
// us so the companion builds without the vendor headers or import library.
// The SDK DLL (discord_partner_sdk.dll) is loaded at run time from the
// companion's own folder; tests hand in a table of in-memory stand-ins.
#include <cstddef>
#include <cstdint>

extern "C" {
struct Discord_Client { void *opaque; };
struct Discord_Activity { void *opaque; };
struct Discord_ActivityParty { void *opaque; };
struct Discord_ActivitySecrets { void *opaque; };
struct Discord_ClientResult { void *opaque; };
struct Discord_AuthorizationArgs { void *opaque; };
struct Discord_AuthorizationCodeVerifier { void *opaque; };
struct Discord_AuthorizationCodeChallenge { void *opaque; };
struct Discord_UserHandle { void *opaque; };
struct Discord_RelationshipHandle { void *opaque; };
struct Discord_MessageHandle { void *opaque; };
struct Discord_ActivityInvite { void *opaque; };
struct Discord_RelationshipHandleSpan {
  Discord_RelationshipHandle *ptr;
  size_t size;
};
struct Discord_String {
  uint8_t *ptr;
  size_t size;
};
struct Discord_Properties {
  size_t size;
  Discord_String *keys;
  Discord_String *values;
};
enum Discord_ActivityTypes { Discord_ActivityTypes_Playing = 0 };
enum Discord_ActivityActionTypes { Discord_ActivityActionTypes_Invalid = 0, Discord_ActivityActionTypes_Join = 1,
  Discord_ActivityActionTypes_JoinRequest = 5 };
enum Discord_ActivityGamePlatforms { Discord_ActivityGamePlatforms_Desktop = 1 };
enum Discord_StatusType { Discord_StatusType_Online = 0, Discord_StatusType_Offline = 1,
  Discord_StatusType_Blocked = 2, Discord_StatusType_Invisible = 5, Discord_StatusType_Unknown = 7 };
enum Discord_RelationshipType { Discord_RelationshipType_None = 0, Discord_RelationshipType_Friend = 1,
  Discord_RelationshipType_Blocked = 2, Discord_RelationshipType_PendingIncoming = 3,
  Discord_RelationshipType_PendingOutgoing = 4 };
enum Discord_AuthorizationTokenType { Discord_AuthorizationTokenType_Bearer = 1 };
enum Discord_Client_Status { Discord_Client_Status_Disconnected = 0, Discord_Client_Status_Ready = 3 };
enum Discord_Client_Error { Discord_Client_Error_None = 0 };
typedef void (*Discord_FreeFn)(void *ptr);
typedef void (*Discord_Client_ActivityJoinCallback)(Discord_String joinSecret, void *userData);
typedef void (*Discord_Client_UpdateRichPresenceCallback)(Discord_ClientResult *result,
                                                          void *userData);
typedef void (*Discord_Client_AuthorizationCallback)(Discord_ClientResult *result, Discord_String code,
                                                     Discord_String redirectUri, void *userData);
typedef void (*Discord_Client_TokenExchangeCallback)(Discord_ClientResult *result, Discord_String accessToken,
                                                     Discord_String refreshToken,
                                                     Discord_AuthorizationTokenType tokenType,
                                                     int32_t expiresIn, Discord_String scopes, void *userData);
typedef void (*Discord_Client_UpdateTokenCallback)(Discord_ClientResult *result, void *userData);
typedef void (*Discord_Client_RevokeTokenCallback)(Discord_ClientResult *result, void *userData);
typedef void (*Discord_Client_OnStatusChanged)(Discord_Client_Status status, Discord_Client_Error error,
                                               int32_t errorDetail, void *userData);
typedef void (*Discord_Client_RelationshipCreatedCallback)(uint64_t userId, bool isDiscordRelationshipUpdate,
                                                           void *userData);
typedef void (*Discord_Client_RelationshipDeletedCallback)(uint64_t userId, bool isDiscordRelationshipUpdate,
                                                           void *userData);
typedef void (*Discord_Client_UserUpdatedCallback)(uint64_t userId, void *userData);
typedef void (*Discord_Client_SendUserMessageCallback)(Discord_ClientResult *result, uint64_t messageId,
                                                       void *userData);
typedef void (*Discord_Client_MessageCreatedCallback)(uint64_t messageId, void *userData);
typedef void (*Discord_Client_MessageUpdatedCallback)(uint64_t messageId, void *userData);
typedef void (*Discord_Client_ActivityInviteCallback)(Discord_ActivityInvite *invite, void *userData);
typedef void (*Discord_Client_AcceptActivityInviteCallback)(Discord_ClientResult *result, Discord_String joinSecret,
                                                            void *userData);
typedef void (*Discord_Client_SendActivityInviteCallback)(Discord_ClientResult *result, void *userData);
typedef void (*Discord_Client_UpdateRelationshipCallback)(Discord_ClientResult *result, void *userData);
typedef void (*Discord_Client_SendFriendRequestCallback)(Discord_ClientResult *result, void *userData);
}

namespace civ13::social {
// X(name, return type, parameters): each entry is exported as Discord_<name>.
#define CIV13_DISCORD_FUNCTIONS(X)                                                        \
  CIV13_DISCORD_CORE_FUNCTIONS(X) CIV13_DISCORD_SOCIAL_FUNCTIONS(X)                       \
  CIV13_DISCORD_INVITE_FUNCTIONS(X) CIV13_DISCORD_LAUNCH_FUNCTIONS(X)                       \
  CIV13_DISCORD_RELATION_FUNCTIONS(X) CIV13_DISCORD_MODERATION_FUNCTIONS(X)

// Presence and Join: all of these must resolve for the backend to start.
#define CIV13_DISCORD_CORE_FUNCTIONS(X)                                                   \
  X(Free, void, (void *))                                                                 \
  X(RunCallbacks, void, ())                                                               \
  X(Client_Init, void, (Discord_Client *))                                                \
  X(Client_Drop, void, (Discord_Client *))                                                \
  X(Client_SetApplicationId, void, (Discord_Client *, uint64_t))                          \
  X(Client_SetActivityJoinCallback, void,                                                 \
    (Discord_Client *, Discord_Client_ActivityJoinCallback, Discord_FreeFn, void *))      \
  X(Client_UpdateRichPresence, void,                                                      \
    (Discord_Client *, Discord_Activity *, Discord_Client_UpdateRichPresenceCallback,     \
     Discord_FreeFn, void *))                                                             \
  X(Client_ClearRichPresence, void, (Discord_Client *))                                   \
  X(ClientResult_Successful, bool, (Discord_ClientResult *))                              \
  X(ClientResult_Drop, void, (Discord_ClientResult *))                                    \
  X(Activity_Init, void, (Discord_Activity *))                                            \
  X(Activity_Drop, void, (Discord_Activity *))                                            \
  X(Activity_SetType, void, (Discord_Activity *, Discord_ActivityTypes))                  \
  X(Activity_SetDetails, void, (Discord_Activity *, Discord_String *))                    \
  X(Activity_SetState, void, (Discord_Activity *, Discord_String *))                      \
  X(Activity_SetParty, void, (Discord_Activity *, Discord_ActivityParty *))               \
  X(Activity_SetSecrets, void, (Discord_Activity *, Discord_ActivitySecrets *))           \
  X(Activity_SetSupportedPlatforms, void, (Discord_Activity *, Discord_ActivityGamePlatforms)) \
  X(ActivityParty_Init, void, (Discord_ActivityParty *))                                  \
  X(ActivityParty_Drop, void, (Discord_ActivityParty *))                                  \
  X(ActivityParty_SetId, void, (Discord_ActivityParty *, Discord_String))                 \
  X(ActivityParty_SetCurrentSize, void, (Discord_ActivityParty *, int32_t))               \
  X(ActivityParty_SetMaxSize, void, (Discord_ActivityParty *, int32_t))                   \
  X(ActivitySecrets_Init, void, (Discord_ActivitySecrets *))                              \
  X(ActivitySecrets_Drop, void, (Discord_ActivitySecrets *))                              \
  X(ActivitySecrets_SetJoin, void, (Discord_ActivitySecrets *, Discord_String))

// Friends and direct messages (social extension 1): optional; without all of
// them the social session reports unsupported. Getters that fill a
// Discord_String or handle hand ownership to the caller.
#define CIV13_DISCORD_SOCIAL_FUNCTIONS(X)                                                 \
  X(Client_GetDefaultCommunicationScopes, void, (Discord_String *))                       \
  X(Client_CreateAuthorizationCodeVerifier, void,                                         \
    (Discord_Client *, Discord_AuthorizationCodeVerifier *))                              \
  X(AuthorizationCodeVerifier_Drop, void, (Discord_AuthorizationCodeVerifier *))          \
  X(AuthorizationCodeVerifier_Challenge, void,                                            \
    (Discord_AuthorizationCodeVerifier *, Discord_AuthorizationCodeChallenge *))          \
  X(AuthorizationCodeVerifier_Verifier, void, (Discord_AuthorizationCodeVerifier *, Discord_String *)) \
  X(AuthorizationCodeChallenge_Drop, void, (Discord_AuthorizationCodeChallenge *))        \
  X(AuthorizationArgs_Init, void, (Discord_AuthorizationArgs *))                          \
  X(AuthorizationArgs_Drop, void, (Discord_AuthorizationArgs *))                          \
  X(AuthorizationArgs_SetClientId, void, (Discord_AuthorizationArgs *, uint64_t))         \
  X(AuthorizationArgs_SetScopes, void, (Discord_AuthorizationArgs *, Discord_String))     \
  X(AuthorizationArgs_SetCodeChallenge, void,                                             \
    (Discord_AuthorizationArgs *, Discord_AuthorizationCodeChallenge *))                  \
  X(Client_Authorize, void,                                                               \
    (Discord_Client *, Discord_AuthorizationArgs *, Discord_Client_AuthorizationCallback, \
     Discord_FreeFn, void *))                                                             \
  X(Client_GetToken, void,                                                                \
    (Discord_Client *, uint64_t, Discord_String, Discord_String, Discord_String,          \
     Discord_Client_TokenExchangeCallback, Discord_FreeFn, void *))                       \
  X(Client_RefreshToken, void,                                                            \
    (Discord_Client *, uint64_t, Discord_String, Discord_Client_TokenExchangeCallback,    \
     Discord_FreeFn, void *))                                                             \
  X(Client_UpdateToken, void,                                                             \
    (Discord_Client *, Discord_AuthorizationTokenType, Discord_String,                    \
     Discord_Client_UpdateTokenCallback, Discord_FreeFn, void *))                         \
  X(Client_RevokeToken, void,                                                             \
    (Discord_Client *, uint64_t, Discord_String, Discord_Client_RevokeTokenCallback,      \
     Discord_FreeFn, void *))                                                             \
  X(Client_Connect, void, (Discord_Client *))                                             \
  X(Client_Disconnect, void, (Discord_Client *))                                          \
  X(Client_SetStatusChangedCallback, void,                                                \
    (Discord_Client *, Discord_Client_OnStatusChanged, Discord_FreeFn, void *))           \
  X(Client_GetCurrentUser, void, (Discord_Client *, Discord_UserHandle *))                \
  X(Client_GetRelationships, void, (Discord_Client *, Discord_RelationshipHandleSpan *))  \
  X(Client_SetRelationshipCreatedCallback, void,                                          \
    (Discord_Client *, Discord_Client_RelationshipCreatedCallback, Discord_FreeFn, void *)) \
  X(Client_SetRelationshipDeletedCallback, void,                                          \
    (Discord_Client *, Discord_Client_RelationshipDeletedCallback, Discord_FreeFn, void *)) \
  X(Client_SetUserUpdatedCallback, void,                                                  \
    (Discord_Client *, Discord_Client_UserUpdatedCallback, Discord_FreeFn, void *))       \
  X(Client_GetUser, bool, (Discord_Client *, uint64_t, Discord_UserHandle *))             \
  X(Client_SendUserMessage, void,                                                         \
    (Discord_Client *, uint64_t, Discord_String, Discord_Client_SendUserMessageCallback,  \
     Discord_FreeFn, void *))                                                             \
  X(Client_SetMessageCreatedCallback, void,                                               \
    (Discord_Client *, Discord_Client_MessageCreatedCallback, Discord_FreeFn, void *))    \
  X(Client_GetMessageHandle, bool, (Discord_Client *, uint64_t, Discord_MessageHandle *)) \
  X(RelationshipHandle_Drop, void, (Discord_RelationshipHandle *))                        \
  X(RelationshipHandle_Id, uint64_t, (Discord_RelationshipHandle *))                      \
  X(RelationshipHandle_DiscordRelationshipType, Discord_RelationshipType,                 \
    (Discord_RelationshipHandle *))                                                       \
  X(RelationshipHandle_GameRelationshipType, Discord_RelationshipType,                    \
    (Discord_RelationshipHandle *))                                                       \
  X(UserHandle_Drop, void, (Discord_UserHandle *))                                        \
  X(UserHandle_Id, uint64_t, (Discord_UserHandle *))                                      \
  X(UserHandle_DisplayName, void, (Discord_UserHandle *, Discord_String *))               \
  X(UserHandle_Status, Discord_StatusType, (Discord_UserHandle *))                        \
  X(UserHandle_IsProvisional, bool, (Discord_UserHandle *))                               \
  X(UserHandle_GameActivity, bool, (Discord_UserHandle *, Discord_Activity *))            \
  X(UserHandle_Relationship, void, (Discord_UserHandle *, Discord_RelationshipHandle *))  \
  X(MessageHandle_Drop, void, (Discord_MessageHandle *))                                  \
  X(MessageHandle_AuthorId, uint64_t, (Discord_MessageHandle *))                          \
  X(MessageHandle_RecipientId, uint64_t, (Discord_MessageHandle *))                       \
  X(MessageHandle_Content, void, (Discord_MessageHandle *, Discord_String *))             \
  X(MessageHandle_SentTimestamp, uint64_t, (Discord_MessageHandle *))                     \
  X(Activity_Details, bool, (Discord_Activity *, Discord_String *))                       \
  X(Activity_State, bool, (Discord_Activity *, Discord_String *))                         \
  X(Activity_Name, void, (Discord_Activity *, Discord_String *))                          \
  X(Activity_Party, bool, (Discord_Activity *, Discord_ActivityParty *))                  \
  X(ActivityParty_Id, void, (Discord_ActivityParty *, Discord_String *))

// Invites and Ask to Join (invites extension): optional on top of the social
// functions; without all of them the companion forwards no invites. An invite
// handed to the created/updated callback belongs to the callee (it is dropped
// with ActivityInvite_Drop), as the generated wrapper adopts it as Owned.
#define CIV13_DISCORD_INVITE_FUNCTIONS(X)                                                 \
  X(Client_SetActivityInviteCreatedCallback, void,                                        \
    (Discord_Client *, Discord_Client_ActivityInviteCallback, Discord_FreeFn, void *))    \
  X(Client_SetActivityInviteUpdatedCallback, void,                                        \
    (Discord_Client *, Discord_Client_ActivityInviteCallback, Discord_FreeFn, void *))    \
  X(Client_AcceptActivityInvite, void,                                                    \
    (Discord_Client *, Discord_ActivityInvite *, Discord_Client_AcceptActivityInviteCallback, \
     Discord_FreeFn, void *))                                                             \
  X(Client_SendActivityInvite, void,                                                      \
    (Discord_Client *, uint64_t, Discord_String, Discord_Client_SendActivityInviteCallback, \
     Discord_FreeFn, void *))                                                             \
  X(Client_SendActivityJoinRequest, void,                                                 \
    (Discord_Client *, uint64_t, Discord_Client_SendActivityInviteCallback, Discord_FreeFn, void *)) \
  X(Client_SendActivityJoinRequestReply, void,                                            \
    (Discord_Client *, Discord_ActivityInvite *, Discord_Client_SendActivityInviteCallback, \
     Discord_FreeFn, void *))                                                             \
  X(ActivityInvite_Drop, void, (Discord_ActivityInvite *))                                \
  X(ActivityInvite_SenderId, uint64_t, (Discord_ActivityInvite *))                        \
  X(ActivityInvite_MessageId, uint64_t, (Discord_ActivityInvite *))                       \
  X(ActivityInvite_Type, Discord_ActivityActionTypes, (Discord_ActivityInvite *))         \
  X(ActivityInvite_IsValid, bool, (Discord_ActivityInvite *))                             \
  X(ActivityInvite_PartyId, void, (Discord_ActivityInvite *, Discord_String *))

// Friend requests, removing and blocking (relations extension): optional on
// top of the social functions; without all of them the companion reports no
// pending requests or blocks and refuses relation actions.
#define CIV13_DISCORD_RELATION_ID_CALL(X, name)                                           \
  X(name, void, (Discord_Client *, uint64_t, Discord_Client_UpdateRelationshipCallback,   \
                 Discord_FreeFn, void *))
#define CIV13_DISCORD_RELATION_FUNCTIONS(X)                                               \
  X(Client_GetRelationshipHandle, void, (Discord_Client *, uint64_t, Discord_RelationshipHandle *)) \
  X(Client_SendGameFriendRequest, void,                                                   \
    (Discord_Client *, Discord_String, Discord_Client_SendFriendRequestCallback, Discord_FreeFn, void *)) \
  X(Client_SendDiscordFriendRequest, void,                                                \
    (Discord_Client *, Discord_String, Discord_Client_SendFriendRequestCallback, Discord_FreeFn, void *)) \
  CIV13_DISCORD_RELATION_ID_CALL(X, Client_SendGameFriendRequestById)                     \
  CIV13_DISCORD_RELATION_ID_CALL(X, Client_SendDiscordFriendRequestById)                  \
  CIV13_DISCORD_RELATION_ID_CALL(X, Client_AcceptGameFriendRequest)                       \
  CIV13_DISCORD_RELATION_ID_CALL(X, Client_AcceptDiscordFriendRequest)                    \
  CIV13_DISCORD_RELATION_ID_CALL(X, Client_RejectGameFriendRequest)                       \
  CIV13_DISCORD_RELATION_ID_CALL(X, Client_RejectDiscordFriendRequest)                    \
  CIV13_DISCORD_RELATION_ID_CALL(X, Client_CancelGameFriendRequest)                       \
  CIV13_DISCORD_RELATION_ID_CALL(X, Client_CancelDiscordFriendRequest)                    \
  CIV13_DISCORD_RELATION_ID_CALL(X, Client_RemoveGameFriend)                              \
  CIV13_DISCORD_RELATION_ID_CALL(X, Client_RemoveDiscordAndGameFriend)                    \
  CIV13_DISCORD_RELATION_ID_CALL(X, Client_BlockUser)                                     \
  CIV13_DISCORD_RELATION_ID_CALL(X, Client_UnblockUser)

// Server-side chat moderation metadata (moderation extension): optional on top
// of the social functions; without all of them the companion does not read
// moderation_metadata or subscribe to message updates.
#define CIV13_DISCORD_MODERATION_FUNCTIONS(X)                                             \
  X(FreeProperties, void, (Discord_Properties))                                           \
  X(Client_SetMessageUpdatedCallback, void,                                               \
    (Discord_Client *, Discord_Client_MessageUpdatedCallback, Discord_FreeFn, void *))    \
  X(MessageHandle_ModerationMetadata, void, (Discord_MessageHandle *, Discord_Properties *))

// Lets Discord start the launcher for a Join while it is closed. Optional.
#define CIV13_DISCORD_LAUNCH_FUNCTIONS(X)                                                 \
  X(Client_RegisterLaunchCommand, bool, (Discord_Client *, uint64_t, Discord_String))

struct DiscordApi {
#define CIV13_DISCORD_MEMBER(name, ret, params) ret(*name) params = nullptr;
  CIV13_DISCORD_FUNCTIONS(CIV13_DISCORD_MEMBER)
#undef CIV13_DISCORD_MEMBER
  bool complete() const noexcept {
    bool ok = true;
#define CIV13_DISCORD_PRESENT(name, ret, params) ok = ok && name != nullptr;
    CIV13_DISCORD_CORE_FUNCTIONS(CIV13_DISCORD_PRESENT)
    return ok;
  }
  bool social_complete() const noexcept {
    bool ok = complete();
    CIV13_DISCORD_SOCIAL_FUNCTIONS(CIV13_DISCORD_PRESENT)
    return ok;
  }
  bool invites_complete() const noexcept {
    bool ok = social_complete();
    CIV13_DISCORD_INVITE_FUNCTIONS(CIV13_DISCORD_PRESENT)
    return ok;
  }
  bool relations_complete() const noexcept {
    bool ok = social_complete();
    CIV13_DISCORD_RELATION_FUNCTIONS(CIV13_DISCORD_PRESENT)
    return ok;
  }
  bool moderation_complete() const noexcept {
    bool ok = social_complete();
    CIV13_DISCORD_MODERATION_FUNCTIONS(CIV13_DISCORD_PRESENT)
#undef CIV13_DISCORD_PRESENT
    return ok;
  }
};

// The table DiscordBackend calls. Set once, before any backend starts; the
// table must outlive every backend. Without a complete table start() fails.
void set_discord_api(const DiscordApi *api) noexcept;
const DiscordApi *discord_api() noexcept;

#ifdef _WIN32
// Loads discord_partner_sdk.dll from the companion executable's folder only
// (never the current directory or PATH) and resolves every entry above.
// Returns nullptr when the DLL or an entry point is missing.
const DiscordApi *load_discord_api() noexcept;
#endif
} // namespace civ13::social
