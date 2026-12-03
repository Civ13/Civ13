# Lobby Join verification

The typed `Join` command is owned by the client in the Lobby verb category.
Enter `Join` in the BYOND command bar or select **File > Join round** from the
native client menu. Both routes invoke exactly the same server verb.
The client verb explicitly sets `invisibility = 0` and forwards only when its
current mob is the invoking actor, has this same client and is a lobby mob.
The mob-owned Join verb is removed so the native command has one owner. The
forwarder calls the same native request helper and canonical admission handler;
it never invokes Topic or spawning directly. Lobby invisibility and player
vision remain unchanged. This is a candidate routing correction following two
observed menu no-ops, not a confirmed explanation for those failures.
The native fixture also includes the unmodified production Join verb and reads
its compiled invisibility metadata, with an invisible-verb negative control.
Metadata accessibility is separate from real client command dispatch.
Native BYOND 516.1681 reports explicit `set invisibility = 0` as numeric `-1`
through the verb metadata getter; an omitted setting reads numeric `0`.
The fixture calibrates explicit zero, explicit one and omission separately,
then compares production Join with explicit zero. Copies of the production verb
with the override omitted or changed to 101 must remain distinguishable.
Direct-spawn modes use their usual join handler. Both the lobby button and Join command use the same modern role picker for modes with role lists. If the modern picker cannot start, its native list remains available. Cancelling either picker keeps the player in the lobby.

Both the lobby button and typed command share the existing join/admission and
SelectedJob bodies. The picker rebuilds the same filtered role list after its wait. Role IDs come from the server-owned picker and old role links cannot submit a selection. A request retains its own client, map identity and game ID, rejects
concurrent requests, and clears transient state after completion or exceptions.
Role confirmations refresh eligibility before campaign quota changes. Existing
admin respawn bypasses still require an explicit confirmation and current admin
rights. Existing campaign faction matching is shared with eligibility refresh.

The original delayed-role replacement/refund path is preserved. The inherited
scheduled delayed-spawn callback is not redesigned here; these source checks do
not prove its completion, disconnect, hold or cancellation behavior.

## Offline checks

The private existing lifecycle snapshot includes `native_join_entry` for the
authenticated Host's own current client. Its saturating attempts, tick and fixed
reason distinguish no observed client-verb entry from `not_current_lobby` or
`forwarded`; this small client cache survives a mob transfer and cannot be saved.
A `lobby_join` row is present only for that client's current lobby mob.
Its `native_attempts` count marks the guarded native helper entry; phase records
ordinary lobby-button requests. Last phase/reason/tick and handler result are
cached without prompt text, roles, account data or history and excluded from
custom saves. A handler result is the existing handler's return value, not proof
of a human spawn. Nomads admission and initial spawn guards have fixed reason
codes; other modes may only identify the last entered stage. Snapshot reads do
not invoke admission, ban checks, prompts or spawning. A successful transfer
replaces the lobby mob, so its trace is then unavailable.

The actual 331117df connected-client File-menu attempt left the client in the
lobby despite correct compiled visibility metadata. Command dispatch was not
established. The revised client-owned route still requires connected-client
verification; the diagnostics do not bypass admission.

Run with a verified Python interpreter:

```text
<python> -m unittest discover -s tests/lobby_join -p 'test_*.py'
```

Source checks verify the File menu command, preserve the admission body and the four role filters at master `70f058c37f`, and check stale-role-link refusal, shared routing, request cleanup, and admission re-entry.


## Bounded native control fixture

`run.py --byond-bin <pinned-bin>` prepares and runs the control fixture in
temporary storage, preserving logs on failure, with a 45-second timeout per
compiler/runtime process. The focused CI guard selects this suite when first
introduced on this PR or when extensive regressions are explicitly requested.
Local native investigations can use the reviewed retained-handle Job wrapper
for additional process, memory and socket observations.

`prepare.py --output <new-evidence-directory>` stages sources and a SHA-256
manifest only. It launches no processes. Compile its generated `control.dme`
with the BYOND version in `tools/byond/version.json`, then run `control.dmb` from that isolated directory
with a relative log path and finite process/resource limits. Require compiler
zero errors/warnings, runtime exit zero, no native diagnostics, `result.json`
with `pass: true`, all named assertions and a closed native port. Preserve
failure output and do not retry automatically under a larger memory limit.

The fixture extracts production request ownership, identity checks, mode routing,
prompt wrappers, fresh-menu validation and picker dispatch. It injects actor/client references, prompt responses and small map/job collaborators.
It exercises cancellation, duplicate re-entry, exceptions, actor/map/round
changes, holds, ban and trait changes, role removal, stale and unoffered role IDs, rights revocation and campaign policy or membership changes. Generated unsafe identity and role-confirmation
controls must demonstrate acceptance of stale responses. It does not execute
the full production admission/SelectedJob bodies or real delayed-spawn callbacks.
Those limits cannot be replaced by the fixture passing.

## Required remaining verification

Compile the complete changed checkout with the pinned BYOND compiler and zero warnings.
Use isolated temporary state and a reviewed bounded fixture for mode routing,
ordinary and native selection, cancellation, duplicate requests, exception
cleanup, disconnect/client transfer, map/game-ID changes during prompts, restart
holds, revoked admin rights, changed campaign policy, changed job/faction bans
and quotas. Check ordinary button role switching and delayed reservation refunds.
Use a genuine connected client to verify the command/prompt when uncertainty
remains. No running recovery server or original save is a test fixture.

Changelog: Added a lobby Join command with native role prompts and shared admission checks.
