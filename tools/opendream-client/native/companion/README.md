# Native companion core and SDK adapter

This slice implements a C++20 peer for the existing version-one managed wire
contract and a concrete Discord Social SDK C-ABI backend. It is a library/core
plus an inactive child endpoint, not a production companion. No vendor DLL
loader, application discovery, GUI or launcher startup composition is supplied.
The launcher remains optional and normal BYOND/DreamSeeker joining is unchanged.
The [private hosting contracts](../SOCIAL-SDK-HOSTING.md) add an injected native
pipe loop and managed startup/channel ownership. The
[Windows parent provider](../SOCIAL-SDK-WINDOWS-PROVIDER.md) adds fixed-off OS
source. The child endpoint adapter and executable entry point now exist (see
[Child endpoint](#child-endpoint)); production activation stays off.
The companion itself has no game/server changes, authentication, tokens,
provisional accounts, invites, voice, microphone calls, new OAuth scopes or
application-setting changes. The separate Phase 2
[push-to-talk prototype](voice/README.md) is a standalone tool and is not
linked into the companion.

## Native boundary

`Peer` requires an independently configured expected profile. Never derive that
profile from untrusted Hello bytes. It validates the same two catalog providers
and ports 1714/1715, a canonical nonzero uint64 application string, and an exact
Hello payload match before creating any SDK client. There is no default app ID;
each host must provide its own identity. It then echoes Ready. Publish is refused
until the host acknowledges delivery of Ready. All fields remain display data.

The parser retains one fixed 276-byte buffer and accepts at most 276 bytes per
feed, with a maximum 256-byte payload and strict role, version, reserved-byte,
length and increasing-ID checks. Details and State are each 1-96 bytes, strict
UTF-8, without C0/C1 controls. There is one pending SDK publication and one bounded
outgoing frame. The future host must copy/send that whole frame or close, then
acknowledge it exactly once. It must not retain output references across calls.
No unbounded receive/write queue, reconnect or partial-frame replay is provided.

The owner injects nonnegative monotonic milliseconds. Initial negotiation expires
at three seconds; after Hello, Pulse refreshes a five-second lease. Clock reversal,
EOF (host calls close), malformed input, output backpressure, Stop and lease expiry
terminate the session and discard output. Clear during an SDK publication or an
undelivered Result also terminates it, invalidating late results. A prepublication
Clear can retain negotiation without publishing discarded managed activity.

`DiscordBackend` calls only Client Init/SetApplicationId, Activity Init/SetType/
SetDetails/SetState, UpdateRichPresence, global RunCallbacks, ClearRichPresence
and the matching Drop functions. It does not call Connect or authorize. Activity
and callback-result ownership follow the supplied SDK's generated C++ wrapper.
SDK-owned callback userdata is deleted only by its free callback, never by Clear,
an ordinary completion or managed cancellation. A weak session/epoch fence drops
late results; callback state is mutex-protected, including off-owner free calls.
One shared runtime lease survives teardown until deferred userdata is freed, so
another native SDK client cannot claim the global pump early. There is no global
ResetCallbacks call and no automatic retry. Freed-without-result maps unavailable.

All API operations and Peer methods belong to the construction thread. Wrong
thread feed/tick/publish/pump throws before SDK work. Wrong-thread terminal cleanup
is a fail-fast programming error; the future host must destroy both objects on
their owner. Declare the backend before its Peer so it outlives Peer teardown.
Clear is best effort; neither its void SDK call nor Result success proves remote
Discord UI state. The host's pump must remain independent of console/game input.

## Child endpoint

`main.cpp` is the executable the parent provider launches:
`civ13-social-companion.exe --social-peer-v1 provider port application`, with
the private pipe pair on stdin/stdout and NUL on stderr.

- `parse_arguments` (endpoint.cpp) accepts exactly that layout. The port must be
  the literal `1714` or `1715`, each value at most 32 bytes, and the result must
  pass `valid_profile`. Anything else exits with code 2 before touching a handle.
- `WindowsPipeIo` (windows_pipe_io.cpp) adopts stdin/stdout only when both are
  distinct pipes opened for overlapped I/O (a synchronous handle could block the
  lease clock, so it is refused with exit code 3). The client-end and byte-mode
  checks use `GetNamedPipeInfo`, which needs `FILE_READ_ATTRIBUTES`; if the
  write-only stdout end lacks that right, those two checks are skipped for that
  handle only (stdin must always pass them; the policy is the portable
  `pipe_info_acceptable`, covered by the endpoint tests)
  and the parent provider's own pipe ownership verification remains the guard. It detaches
  them from the standard slots, keeps one pending read and one pending write
  with private 276-byte buffers, maps broken pipe/EOF to `eof`, and on close
  cancels only its own operations and waits for them before freeing buffers.
- `run_endpoint` owns one `Host` on the main thread and steps it every 10ms
  until the peer closes: Stop, parent EOF, lease expiry (3s before Hello, 5s
  after the last Pulse), malformed input, clock reversal, I/O failure or a
  console cancel event. A throwing clock exits with code 4. Every close path
  closes the pipes exactly once and stops the backend.
- The process sets `SetDefaultDllDirectories(System32 | application dir)` and
  disables error dialogs before anything else.

The default build links `UnavailableBackend`, which refuses `start`, so Hello
closes the session and the child exits without Ready.
`CIV13_COMPANION_LOOPBACK_BACKEND` builds a vendor-free test child that accepts,
reports `accepted` and echoes a joinable activity's secret back as a Join frame;
it is used only by `tests/child_tests.cpp`. `Build-Companion.ps1` builds the
real child with `CIV13_COMPANION_DISCORD_BACKEND` (`DiscordBackend`) into
`build\social`. It needs no SDK headers or import library: `discord_abi.hpp`
declares the few C entry points used, and `discord_loader.cpp` loads
`discord_partner_sdk.dll` from the child's own folder only (never the current
directory or PATH) and resolves them at start. Without the DLL, or with any entry
point missing, the child refuses Hello like the default build, so the launcher
falls back to its RPC presence. `-SdkRoot <SDK>` or `-SdkRuntime <folder>` adds
the SDK runtime DLL and its license notices and packs `build\civ13-social.zip`.
The launcher starts it only with `"sdk_presence": true` in `discord.json`.

### Release zip

`Stage-Release.ps1` builds `civ13-social.zip` for a launcher release. The SDK
runtime comes from `sdk-runtime.json`: a `.zip` release asset of this repository
(`url`) holding `discord_partner_sdk.dll` and `License-Notices.txt`, each pinned
by SHA256. A file that does not match fails the run. With an empty `url` it
builds nothing, and the release ships without the companion. The
`social-companion-release.yml` workflow runs it on every published `launcher-v*`
release (or, dispatched from main, for an earlier tag with main's companion) and attaches `civ13-social.zip` once,
never overwriting it.

`DiscordBackend` also registers `SetActivityJoinCallback` at start (its userdata
is freed by the SDK on client drop) and, for PublishJoin, sets the activity's
party (id, size, max), join secret and Desktop platform. A delivered secret is
copied, released with `Discord_Free` as the generated wrapper does, and held (the
latest one only) until `take_join`.

## Bounded offline build

Use already installed x64 MSVC tools and PowerShell. Nothing is installed or
downloaded; the owned compile step has a 150-second limit and each test process
a 45-second limit.

```powershell
./Build-Offline.ps1
```

It compiles/runs the original parser/lifecycle tests with a fake
Backend and requires no vendor files. It also builds the production and loopback
child executables, runs the portable endpoint tests (arguments, full session,
lease expiry, EOF, I/O failure, cancellation, fragmented input, clock reversal
and faults with an injected clock), and runs `child-tests.exe`, which creates
real current-user overlapped pipe pairs, launches the child with exactly three
inherited handles and checks the exchange, parent EOF, lease expiry, malformed
and mismatched Hello, refused production start, invalid arguments and a
non-pipe stdin against the real Windows kernel, and the same refusal from the
real-backend build when no SDK DLL is beside it. It also compiles the real
`discord_backend.cpp` with `sdk_tests.cpp`, which hands it a table of **original
fake C functions**, including missing and incomplete tables. It never links an
SDK import library or loads the vendor DLL. It exercises the actual adapter's activity/result/userdata
ownership, duplicate/late completion, deferred free, single-runtime lease,
unavailable/failure mapping, cancellation and failure paths. Generated files stay
under ignored build/. CI runs it and retains logs, not executables.
(`-SdkInclude` is still accepted and ignored.)

The inspected input is official SDK 1.10.19337, whose release is still listed in
the [official release notes](https://discord.com/developers/docs/social-sdk/release_notes.html).
The supplied archive SHA256 is
`d784097504685953849cc2842561d8a8013326fe0b8df65a1de63ddefde62045`;
the cdiscord.h SHA256 is
`86ef9280ab8432493952bb974bd18c5a25d7725011393b5dba05162bcfdb3371`.
No SDK files are vendored here; `discord_abi.hpp` is our own declaration of
the entry points used. Release zips carry only the runtime DLL and its license
notices, pinned in `sdk-runtime.json`.

## Remaining gates

This is tested native source, not live Social SDK acceptance. Production linking,
DLL provenance/loading, real callback/free timing, process containment, private
inherited-pipe ownership and the managed channel/process adapter need review and
implementation before startup can be connected. A crashed/unavailable companion
must degrade only social features and must never prevent ordinary gameplay.

The ZIP's License-Notices.txt contains third-party notices, not a standalone
Discord license grant. The [Social SDK terms](https://support-dev.discord.com/hc/en-us/articles/30225844245271-Discord-Social-SDK-Terms)
govern SDK use/distribution. Existing owner acceptance, integration/distribution
rights and compatibility with this repository's license must be resolved before
shipping SDK-linked artifacts. No agreement was accepted by this source change;
no SDK binaries are copied, linked, uploaded or released by its build/CI. A later
live RPC check requires separate authorization even though this backend uses no
OAuth flow. Communications eligibility does not follow from presence capability.
