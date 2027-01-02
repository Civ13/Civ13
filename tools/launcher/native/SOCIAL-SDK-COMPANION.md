# Optional companion transport - source contracts

`CompanionPresenceTransport` implements the existing `IDiscordPresenceTransport`
over an injected nonblocking channel. The launcher wires it only through
`Social/SdkPresence.cs`, when `discord.json` has `"sdk_presence": true` and the
companion is installed (see the launcher README); otherwise nothing here runs.
No network listener, credentials or authentication are involved. The
[native companion core](companion/README.md) now implements the peer protocol and
an SDK C-ABI backend, compiled/tested using original fake SDK functions.
`PumpedSocialClient` retains generation/revision, expiry, callback deadline and
quarantine ownership; this transport adds bounded framing and peer lifecycle.

`CompanionProfile` requires an existing validated `GameTarget` and an explicit
canonical decimal uint64 application ID **as a string**. There is no default ID
or provider inheritance. The owner-confirmed `1562126764849897544` belongs to
VZGCivilizationbot for ValZarGaming servers. Independent Civ13 hosts need their
own explicit configuration. A profile is display context, never game admission.

## Version-one wire contract

A future x64 C++20 companion can consume these original application messages
through private inherited pipes, with one fresh channel per transport lifetime.
Do not expose a listener or reuse an old channel for a new peer. Writes admit a
complete frame atomically or admit zero bytes, with a bounded queue and prompt
return. Reads can fragment; zero means no bytes currently available.
EOF/failure sets `IsOpen=false`. No OS stream or peer authentication is supplied.

Every frame is at most 276 bytes. Its 20-byte header is:

| Offset | Bytes | Meaning |
| --- | --- | --- |
| 0 | 4 | ASCII `C13S` |
| 4 | 1 | Version `1` |
| 5 | 1 | Operation, below |
| 6 | 2 | Reserved, must be zero |
| 8 | 8 | Nonzero uint64 request ID, little endian |
| 16 | 4 | Payload byte count, little endian, at most 256 |

IDs increase without wrapping on the launcher side. Replies echo the operation
they complete. They cannot authorize game actions. The parser owns one fixed
276-byte buffer; each pump admits at most 16 reads. Invalid version, header,
length, reply schema or profile echo closes the channel without reconnecting.
Older completed result IDs are ignored; future IDs are rejected.

| Value | Operation | Direction and payload |
| --- | --- | --- |
| 1 | Hello | Launcher: port uint16 LE, provider byte length, ID byte length, provider ASCII, application ID ASCII |
| 2 | Ready | Peer: exact Hello ID and payload echo after accepting that profile |
| 3 | Publish | Launcher: Details byte length, State byte length, then their UTF-8 bytes |
| 4 | Result | Peer: exact Publish ID; one byte, 0=accepted, 1=unavailable, 2=failed |
| 5 | Clear | Launcher: empty payload; request only, no remote acknowledgement |
| 6 | Pulse | Launcher: empty payload; refresh peer lease |
| 7 | Stop | Launcher: empty payload; peer performs terminal cleanup |
| 8 | PublishJoin | Launcher: version byte 1, Details, State, party id and join secret byte lengths, party size and max (uint16 LE), then the four strings |
| 9 | Join | Peer: version byte 1, then the join secret Discord delivered; the peer's own increasing IDs |

PublishJoin and Join extend version one for the always-on SDK session
(`Social/SdkPresence.cs`, opt-in with `"sdk_presence": true`). PublishJoin is
answered by Result like Publish. The party id is 1-32 and the join secret 1-64
printable ASCII bytes, the party size is at least 1 and below the max (at most
1000), and the whole payload still fits 256 bytes. A Join frame is accepted only
after Ready, with a strictly increasing ID and a valid secret; the launcher keeps
the latest one and parses it as a `JoinIntent`, so it can only name a catalog
server. The peer drops a malformed secret from Discord rather than closing. An
older peer closes on op 8, so the launcher sends it only to the companion it
ships with.

### Social extension 1: friends and direct messages

| Op | Name | Direction and payload (every payload starts with version byte 1) |
| ---: | --- | --- |
| 10 | Social | Launcher: mode byte, 0=off, 1=saved sign-in only, 2=may ask the player, 3=sign out |
| 11 | SocialStatus | Peer: state (0 off, 1 unsupported, 2 signed out, 3 signing in, 4 connecting, 5 ready, 6 failed), own user id (uint64 LE, 0 unless ready), name length, name |
| 12 | FriendUpdate | Peer: flags (1 Discord friend, 2 game friend, 4 provisional), status (Discord StatusType; invisible shows offline), user id, name/place/party lengths, then the three strings |
| 13 | FriendRemoved | Peer: user id |
| 14 | SendDm | Launcher: recipient id, the launcher's request id, then 1-200 UTF-8 bytes of text |
| 15 | DmResult | Peer: 1=sent or 0=failed, request id |
| 16 | Dm | Peer: flags (1 outgoing, 2 shortened to 200 bytes), author id, other party's id, sent time (Unix ms), text |
| 17 | Invites | Launcher: 1=forward invites, 0=off |
| 18 | Invite | Peer: kind (0 invite to join the sender, 1 the sender asks to join), local invite id, sender id, name/party lengths, name, party id |
| 19 | InviteRemoved | Peer: local invite id (no longer valid, or replaced by a newer one from the same sender) |
| 20 | InviteAction | Launcher: action (1 accept, 2 send invite, 3 ask to join), the launcher's request id, target (local invite id for accept, otherwise a user id), then 0-100 UTF-8 bytes of invite text (send invite only) |
| 21 | InviteResult | Peer: outcome (0 done, 1 failed, 2 invite gone, 3 not signed in), request id |
| 22 | Relations | Launcher: 1=report friend requests and blocks, 0=off |
| 23 | Relation | Peer: Discord type, game type (0 none, 1 friend, 2 blocked, 3 pending incoming, 4 pending outgoing), flags (1 provisional), user id, name length, name; both types 0 means the relationship went away |
| 24 | RelationAction | Launcher: action (1 add Civ13 friend, 2 add Civ13 friend by username, 3 add Discord friend, 4 add Discord friend by username, 5 accept, 6 decline, 7 cancel, 8 remove, 9 block, 10 unblock), the launcher's request id, user id (0 for the by-username actions), then the username (by-username actions only: 2-32 printable ASCII, no spaces) |
| 25 | RelationResult | Peer: outcome (0 done, 1 failed, 2 nothing to act on, 3 not signed in), request id |
| 26 | RelationsLoaded | Peer: no fields; sent once after each Ready, when the whole list is out |
| 27 | Moderation | Launcher: 1=report server-side moderated DM updates by message id, 0=off |
| 28 | DmModerated | Peer: flags (1 own, 2 shortened), action (0 show, 1 hide, 2 blur, 3 replace), message id, author id, other user id, sent ms, text (empty for hide/blur) |

The launcher sends Social only to a companion whose `social\civ13-social.json`
declares `"social": 1` (Build-Companion writes it), and the peer sends social
frames only after Social; a 2.5.0 companion or launcher never sees them. Peer
social frames share Join's increasing peer IDs. Names are at most 64 bytes,
places 96 and party ids 32; the peer shortens names, places and messages on a
UTF-8 boundary and replaces control characters. A companion without the SDK's
social entry points answers SocialStatus unsupported. The launcher asks for mode
1 by itself and mode 2 only when the player presses Sign in.

Ops 17-21 are the invites extension. The launcher sends Invites only to a
companion that declares `"social": 2`, and only after Social. The peer sends
invite frames only after Invites, and they share the peer IDs above. Accepting
an invite hands its join secret over as an ordinary Join frame; an accepted
join request is answered with `SendActivityJoinRequestReply`. Declining is the
launcher's own and sends nothing. A companion without the SDK's invite entry
points forwards no invites.

Ops 22-26 are the relations extension. The launcher sends Relations only to a
companion that declares `"social": 3` (Build-Companion writes 3 since 2.18.0),
and only after Social. The peer sends relation frames only after Relations,
sharing the peer IDs above; FriendUpdate and FriendRemoved stay as they are, so
an older launcher sees the same friends list. Accept, decline, cancel and remove
act on the user's current relationship, the Discord one first
(`AcceptDiscordFriendRequest` or `AcceptGameFriendRequest`, and so on; remove
on a Discord friend is `RemoveDiscordAndGameFriend`). Add by username uses
`SendDiscordFriendRequest` / `SendGameFriendRequest`, add by id the `ById`
calls, and block and unblock `BlockUser` / `UnblockUser`. Implicit and
suggested relationships are not sent. A companion without the SDK's relation
entry points sends no relation frames, and the launcher shows no requests. The
Social SDK has no ignore: Ignore is the launcher's own (README, "Friends and
messages").

Ops 27-28 are the moderation extension (following Discord's Social SDK
[Integrate Moderation](https://docs.discord.com/developers/discord-social-sdk/how-to/integrate-moderation)
guide). The launcher sends Moderation only to a companion that declares
`"social": 4`, and only after Social. The companion binds
`Client::SetMessageUpdatedCallback` and `MessageHandle::ModerationMetadata`
(optional on top of social functions) and translates backend `moderation_metadata`
actions (`show`, `hide`, `blur`, `replace`; unknown actions fall back to `show`)
into `DmModerated` frames keyed by Discord message ID. Hidden and blurred frames
never send raw message text over the pipe; content edits clear `moderation_metadata`
and fire `SetMessageUpdatedCallback` so the launcher updates the message in place.
Older launchers without `"social": 4` still suppress hidden messages on creation
and substitute `replacement` or a moderation placeholder. The voice/team-chat app
(`civ13-voice.exe`) applies the same `SetMessageUpdatedCallback` and
`MessageHandle::ModerationMetadata` flow to lobby messages (`C13V <v> mod ...`)
and exposes `Client::StartCallWithAudioCallbacks` for voice audio moderation.
Backend moderation subscribes to `GAME_DIRECT_MESSAGE_CREATE/UPDATE` and
`LOBBY_MESSAGE_CREATE/UPDATE` webhooks and writes decisions via
`PUT /partner-sdk/dms/{user_id_1}/{user_id_2}/messages/{message_id}/moderation-metadata`
and `PUT /lobbies/{lobby_id}/messages/{message_id}/moderation-metadata`.

Sign-in happens inside the companion with the SDK's public-client OAuth flow
(PKCE, `Client::Authorize`, then `GetToken`/`RefreshToken`); the launcher never
sees a token. Only the refresh token is kept, encrypted with DPAPI for the
current Windows user in `%LOCALAPPDATA%\Civ13\discord-social\discord-signin.bin`;
Sign out deletes it. A refused refresh deletes it too. The application must
allow public clients in the Discord Developer Portal for this to work.

Providers/ports are exactly the existing catalog candidates. Provider and ID
lengths must consume all Hello bytes. The peer must validate the canonical ID
and catalog target before creating its SDK client; it must never fetch an ID,
infer a bot identity, switch hosts, or accept a second Hello. Publish strings
are nonempty strict UTF-8 without controls, each at most 96 bytes. Their lengths
consume the complete payload. All fields are data, never commands or credentials.

The first Publish sends only Hello. No Publish crosses the channel before Ready
matches the entire profile. Ready at/after the three-second monotonic deadline
is rejected. Only one publication callback is retained, with no transport queue.
The outer adapter supplies publication deadlines and generation fences. A
successful Result means a local SDK callback, not Discord UI evidence.

The public transport fences Clear itself: during negotiation it synchronously
discards the queued activity and settles its callback as unavailable. Late Ready
can complete negotiation, but cannot publish that discarded activity; a later
explicit Publish is fresh work. During an outstanding physical Publish, Clear
closes the session with Clear/Stop and settles unavailable. Late Result/Ready
cannot revive it; another transport needs a fresh channel. After a settled
publication, Clear keeps the negotiated channel available for explicit new work.

Golden empty Stop frame, request ID 1:
`4331335301070000010000000000000000000000`

## Peer lifetime and native boundary

The peer independently pumps the SDK outside console/game simulation work.
After Hello, a fixed five-second monotonic lease applies. The launcher sends
Pulse at one-second pump intervals after negotiation. EOF, Stop, protocol error
or lease expiry must invalidate pending callbacks, issue best-effort clear,
release callback userdata according to the SDK free-callback contract and
destroy its one client. Cleanup must be idempotent; late native results must
not be written into a closed/new session. Do not retain game/server state.

Dispose attempts Clear once and Stop, closes the injected channel and settles
the retained callback. Backpressure or exceptions close without retry/reconnect.
Clear/Stop writes and local close cannot prove native/remote cleanup occurred;
keep `ClearIssued` semantics. The peer lease covers launcher crash/lost pumping.
The managed tests use a fake peer; the native core tests exercise the peer and
real binding with fake SDK functions. No production worker/process host exists.
The [private hosting contracts](SOCIAL-SDK-HOSTING.md) additionally supply a
bounded injected-stream channel, managed lease owner and native I/O loop; they
do not create OS processes/pipes or connect production startup.
The concrete [Windows parent provider](SOCIAL-SDK-WINDOWS-PROVIDER.md) is supplied
behind fixed-off source gates and exercised only through an injected fake platform.

The inspected SDK 1.10.19337 supplies C/C++ headers and x64 libraries, not a
standalone managed binding. The original C++20 backend now maps Publish to
Activity Details/State and `UpdateRichPresence`, pump `RunCallbacks`, translate
the result and use `ClearRichPresence`/client destruction during cleanup. One
owner must manage the global callback pump and userdata lifetimes. The x86
DreamDaemon must not load the x64 library. No SDK code is vendored here.

License/linking/distribution review, actual pipe/process implementation, vendor
binary ABI/runtime acceptance and separately authorized live presence remain
future work. Compilation against the real header with fake C functions verifies
binding declarations and ownership logic, not vendor binary/runtime behavior.
Account/friends/invites/voice are separate scopes. Ordinary BYOND/DreamSeeker
access and server verification remain independent of this profile and Discord.

## Offline evidence

SocialContracts drives the real transport over in-memory fragmented channels,
fixed clocks and a synthetic peer. It checks negotiation before publication,
profile precision/scope, golden bytes, invalid/oversized frames, callback mapping,
duplicate/stale replies, bounded work, timeout/clock reversal, backpressure/EOF,
no reconnect, owner thread, stop/lease cleanup and existing session integration.
Mock cleanup is not SDK/native acceptance. No process, socket, pipe or SDK opens.
