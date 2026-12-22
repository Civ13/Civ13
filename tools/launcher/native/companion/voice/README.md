# Launcher voice (issue #5122)

## Region voice (Phase 3): `civ13-voice.exe`

The launcher starts this beside Dream Seeker when it finds
`voice\civ13-voice.exe` next to `Civ13.exe` (`VoiceChat.cs`). Without it the
launcher joins exactly as before. Each join gets a fresh random voice key: it
goes to the game in the join link (`civ13_voice=`) and to this app on stdin,
never on its command line.

- Every 100 ms it asks the game (world/Topic, `civ13_voice_state=` the sha1
  poll id) who this character can see and how loud, and whether the talk or
  team-radio keybinding is held. Those keys are ordinary game keybindings
  (OOC > Keybindings, F5 and F6 by default). This app reads no keyboard.
- Once the game names the bot's token address, it posts the sha256 token id,
  opens the sealed answer with HKDF-SHA256 + AES-256-GCM (`win_crypto.hpp`,
  Windows CNG) and signs in to Discord with that provisional-account token. No
  Discord login is needed. Tokens cannot be refreshed, so it asks again
  halfway through their lifetime.
- It joins the two lobby calls the bot made for this world (`civ13_kind`
  region) and team (`civ13_kind` team, `civ13_team`), both in push-to-talk.
  Region participants not in sight are muted locally; the rest play at the
  game's volume. Losing or switching teams immediately silences the old radio,
  even before the next lobby-list refresh leaves its call. New calls receive
  fresh settings rather than reusing a previous call's mute or volume cache.
- With no fresh game answer for three seconds both microphones close and the
  region call goes quiet. It exits when Dream Seeker exits or the game stops
  knowing its key.

Volume is presentation, not privacy: a modified client could play the whole
region call. The rules live in `region_voice.hpp` and are checked by
`tests/region_voice_tests.cpp` (the CNG checks open a seal made by
Civilizationbot's `VoiceLobbies::seal`).

### Team chat (`--chat 1`)

A launcher that finds `civ13-voice.json` beside the app with
`"team_chat": 1` or more starts it with `--chat 1`. Build-Voice writes
that file. With the flag, the app keeps reading stdin after the key line for
`send <request> <base64 text>`. It writes `C13V 1 ...` lines to stdout:
- `hello` when it starts;
- `team <name>|-` when it joins or leaves the team lobby;
- `line` for each message created in that team lobby, with its author name,
  time and flags (own, from the game, shortened);
- `sent` with Discord's answer to each send.
Text is base64 of UTF-8, at most 1024 characters, with control characters
flattened. Region lobby text and DMs are never passed on. Sends are refused
without a team lobby, beyond four waiting at once or five in ten seconds. The
rules live in `team_chat.hpp`, and `tests/team_chat_tests.cpp` checks them with
a fake lobby sender. Chat text never reaches a status line or a log. Older
launchers never pass `--chat`, and an older app without the file is started
without it.

### Voice controls (`--chat 2`)

`civ13-voice.json` now says `{"schema":1,"team_chat":2}`. A launcher that reads
`2` starts the app with `--chat 2`; older launchers still pass `--chat 1` and
get exactly the version 1 lines above. With `--chat 2` every line starts
`C13V 2`, the team chat lines are unchanged, and the app also:
- takes `mute 0|1`, `deafen 0|1`, `volume <0-200>`, `leave` and `retry` on
  stdin. Mute, deafen and volume use the SDK's client-wide
  `Client::SetSelfMuteAll`, `SetSelfDeafAll` and `SetOutputVolume`, applied
  again to each new call. Lifting deafen gives the team call back its own
  deaf state (the game decides when the radio is heard). `leave` ends both
  calls, disconnects and exits with code 0 after `voice left`. `retry` asks
  the voice service for a token at once;
- writes `voice waiting|connecting|connected|disconnected|left`,
  `settings <mute> <deafen> <volume>` after each control,
  `speaking <id> <r|t> <0|1> <name>` and `error <code> <text>`. Speaking ids
  are 0 for the player and 1, 2, ... per run for others, never Discord IDs.
  Speaking lines come from `Call::SetSpeakingStatusChangedCallback` and only
  for players this player can hear (`CallMixState::hears`): a region player
  who leaves sight while talking goes quiet at once. Error codes:
  `token_unreachable` (no HTTP answer) and `token_refused` (another HTTP
  status or an unreadable answer), each once per streak of three failures;
  `signin` (Discord refused the token) and `discord` (disconnected with an
  error).

Exit codes: 0 closed (the game closed or Leave voice), 2 bad arguments or no
key, 7 the game stopped knowing the key, 8 `discord_partner_sdk.dll` missing or
incomplete. The rules live in `voice_controls.hpp`, and
`tests/voice_controls_tests.cpp` checks them with a fake client and call.

### Build and release

`civ13-voice.exe` builds with no Discord SDK files. The SDK entry points it
uses are declared in `voice_sdk.hpp`, and `voice_sdk_loader.cpp` loads
`discord_partner_sdk.dll` from the app's own folder at run time. Without the
DLL, the app exits with code 8. `tests/voice_sdk_tests.cpp` checks the binding
against an in-memory stand-in: every string, span, property list and handle
the SDK hands over is freed or dropped once. `Build-Offline.ps1` also compiles
the release app in CI.

`Build-Voice.ps1 [-SdkRoot <SDK> | -SdkRuntime <folder>]` builds
`build\civ13-voice.zip`. It holds:
- `civ13-voice.exe`;
- `civ13-voice.json`;
- the SDK runtime DLL and its license notices.

On every published `launcher-v*` release, the `Attach Social SDK companion to
launcher release` workflow does the following, through `Stage-Release.ps1
-VoiceResult`:
1. Verifies the runtime pinned in `sdk-runtime.json`.
2. Builds the zip.
3. Attaches it beside `civ13-social.zip`. It never overwrites an asset that
   is already attached.

The launcher's **Voice chat** box installs the zip into `voice\` and keeps it
up to date (`VoiceInstaller.cs`). The SDK's Krisp noise suppression files are
not part of the pinned runtime, so the released app runs without them.

# Push-to-talk prototype (Phase 2)

`civ13-voice-proto.exe` is a standalone Windows console tool that puts two
players in one Discord Social SDK voice call with push-to-talk. It is separate
from the launcher, the companion child and the game, so it cannot affect
joining a server. It exists to prove the real SDK voice path on two PCs before
any of it moves into the companion.

## What it does

1. Asks Discord for the communication scopes
   (`Client::GetDefaultCommunicationScopes`) with a fresh PKCE verifier. The
   launcher's identify-only login is not reused. Closing or refusing the
   prompt exits with code 3.
2. Exchanges the code with `Client::GetToken` (public client), connects, and
   joins the lobby named by the shared secret with `CreateOrJoinLobby`, then
   `StartCall`.
3. Sets the call to push-to-talk mode with a 20ms release delay. The
   microphone opens only while SPACE is held **in this console window**. A key
   press that the console did not deliver never counts, and focus loss or a
   missed key-up (no repeat event for 1.2 seconds) closes it again
   (`voice_control.hpp`, `PushToTalk`). It never reads global keyboard state,
   which antivirus flags as keylogging.
4. M mutes, D deafens, I lists microphones and switches to the next one,
   P lists participants, 1-9 mutes a participant for you only
   (`Call::SetLocalMute`), Q ends the call, leaves the lobby and quits.
   Ctrl+C or closing the window does the same.
5. Refreshes the access token when the SDK reports expiry, or five minutes
   before the reported lifetime ends. A failed refresh keeps the call.
6. Prints Discord and call status changes, joins/leaves, talking indicators and
   device changes. Tokens and the lobby secret are never printed. Nothing is
   recorded or written to disk.

Exit codes: 0 closed, 2 bad arguments, 3 consent refused, 4 token failure,
5 lobby or call failure, 6 connection lost.

## Discord application settings (one time, application owner)

The prototype exchanges the code on the player's PC, so it needs the
application's OAuth2 page to have:

- **Public Client** turned on.
- Redirect `http://127.0.0.1/callback` added.

Discord recommends against shipping with Public Client on. The released path
(Phase 5) moves the code exchange to the server side through DiscordPHP, and
Public Client goes back off then. Development voice is rate limited (about 100
lobby joins per two hours); production Comms Access is a separate application.

## Build (Windows, MSVC, external SDK)

```powershell
.\Build-VoiceProto.ps1 -SdkRoot D:\GitHub\discord-social-sdk-1.10.19337
```

Output: `build\voice\civ13-voice-proto.exe` with the SDK runtime DLLs beside
it, and `build\civ13-voice.zip` with the same files for the second
tester. The SDK is never committed; `build/` is ignored.

## Two-PC test

Both testers pick the same secret, for example `civ13-voice-test-01`, then:

```powershell
cd build\voice
.\civ13-voice-proto.exe 1562126764849897544 civ13-voice-test-01
```

Check, and note any that fail:

1. Refusing the Discord prompt exits with code 3; running again and approving
   reaches "In the call".
2. Each tester sees the other join.
3. Nobody is heard until SPACE is held; "[mic ON]" appears only while held.
4. Holding SPACE then clicking another window stops transmission.
5. M and D work and show on the other side.
6. 1 or 2 mutes the other tester for you only; they can still hear you.
7. Unplugging or switching a headset prints a device change; I switches mic.
8. Turning Wi-Fi off for a few seconds shows Reconnecting, then the call
   resumes.
9. Q leaves cleanly and exits with code 0.

The portable rules (arguments, push-to-talk tracking, transmit gate, session
flow, refresh timing) run in CI as `voice-tests` through `Build-Offline.ps1`.
