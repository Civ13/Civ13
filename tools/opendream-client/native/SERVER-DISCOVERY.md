# Direct BYOND server status (unreleased)

## Scope and configured targets

The two menu groups query these explicit candidates, inherited from the previous
native catalog, without assuming a game mode or online state from a port:

| Menu | Host | Candidate TCP game ports |
| --- | --- | --- |
| Civ13.com | civ13.com | 1714, 1715 |
| ValZarGaming | play.valzargaming.com | 1714 (gate), 1715 |

`ServerCatalog.Candidates` owns this finite configuration. No port ranges,
third-party hosts, server-supplied endpoints, automatic port scans or public
`--server-port` override are accepted. An unused candidate simply fails status.
Adding/changing ports requires a reviewed catalog update. This discovers which
known endpoints answer; it cannot discover arbitrary hosts or unknown ports.

`ServerCatalog.GatePort` names a provider's gate world (ValZarGaming: 1714).
Worlds the host's doorman marks `routed` are never listed. When the doorman
does not answer, a provider with a gate lists only the gate, so a routed world
such as Rail Yard is not offered while the gate is down.

There is no HTTP/HTTPS server-list request in discovery or joining. The earlier
PR design's civ13.com well-known directory and companion Civilizationbot PR #20
are unnecessary for this launcher path. Neither that backend nor the prepared
operator package should be deployed for this revision. Existing HTTPS client,
launcher update and prerequisite downloads keep their normal trust checks.

## Status and availability

`ServerDiscovery` queries only the selected provider's two candidates concurrently
(maximum two active sockets). `ByondStatus` resolves the approved hostname's A
records anew for each candidate, validates every answer before opening a socket,
and tries deduplicated public IPv4 literals sequentially. DNS/connect/write
share one three-second deadline per eligible candidate. Once the Topic is written,
the reply may take up to 12 seconds (`ByondStatus.ReplyTimeout`): a host that
freezes its idle server (`scripts/gaia-host` `watch`) accepts the connection at
once but answers only after thawing it, and failing that one check would spend
the 130-second spacing below. A responsive pair of candidates still settles in
roughly three seconds plus local scheduling/parsing overhead. Each remaining
address receives a fair share of the remaining time; sockets close before the
next attempt. No application DNS cache, startup IP pin or unchecked second DNS
lookup is used. Back/Refresh are offered after the bounded sweep settles.
Connection failure before a Topic write can try the next address. Once a Topic
has been reserved/written, a failed or invalid response cannot cause another
immediate Topic write to an alternative address.

## Sleeping servers and Wake and join

A host that freezes idle servers can run one doorman per host
(`scripts/gaia-host/gaia_host.py serve`) on TCP 1713 of the same approved
hostname. It speaks the same BYOND Topic framing and answers two queries:
`?host_status=1` (schema 1: each instance's port, `state` of awake, asleep,
waking or stopped, `wake_estimate` and the last cached players, map and mode
with `cached_age`) and `?wake=1&port=N`. `HostStatus` asks it first, under its
own two-second deadline, before the direct sweep. The port is fixed in source
like the game candidates, and the doorman supplies no address: entries whose
port is not a configured candidate are ignored, and the answer is display data
and a wake target only. When the doorman request fails (including a rejected
malformed reply), a provider with a gate checks only the gate directly and a
provider without one checks every candidate. With no doorman configured, every
candidate is checked directly.

An entry marked `"routed": true` sits behind the host's routing relay
(`scripts/gaia-host/relay.py`): its port is closed to players, who join the
group's gate world and are sent on from there. Such a candidate is neither listed
nor queried directly.

Candidates the doorman reports asleep or waking are not queried directly, so
browsing never wakes a frozen world or spends its Topic spacing. They appear as
`DormantServer` rows ("Asleep; wakes on join") instead of `GameServer`, which
still comes only from a direct response. Choosing one runs Wake and join:
`?wake=1&port=N`, then the doorman is polled every two seconds for up to 60
seconds until it reports awake (stopped or the time limit ends it with a
message; a host low on free memory refuses the wake and the player is told so), then one ordinary direct status query verifies the game port and its
answer is joined exactly like a refreshed server. A host that lost power since
the freeze starts the world from its last save instead; it reports a longer
`wake_estimate`, and the launcher waits up to that estimate plus 60 seconds
(at most 11 minutes, since the estimate is capped at 600). The doorman never proxies game
traffic, so the player's own address still reaches the world for bans and logs.

## Shared request spacing and responsive waiting

On the Windows Play tab, **Check Gateway** asks the same read-only host status service
for the configured Gateway's reported state. It is available during a pending direct
Join recheck and leaves that wait intact. One request can run at a time. The launcher
accepts another click after two seconds, or five seconds after an unavailable reply.
There is no automatic retry. This status does not verify the game endpoint or wake it.

Real network probes use `TopicPacer.Shared` at the fixed per-account directory
`%LOCALAPPDATA%/Civ13/status-requests`, independent of installation root or
`--root`. It is a cooperative limiter for this launcher's Windows account, not
a security boundary against users editing their own files or other programs.
Other computers behind shared NAT and unrelated monitoring cannot be coordinated
by these local files.

An exclusive local file lock protects at most four candidate records and their
validated public IPv4 aliases. Canonical target and overlapping addresses on the
same configured port share eligibility. Addresses are bookkeeping only; they
never supply a connection destination or permanent IP pin. Before writing any
Topic bytes, the request durably reserves 137 seconds: 130 seconds of spacing,
the three-second IO window and the full four-second swing of permitted clock
slew. Schema 2 also persists the system-wide `Environment.TickCount64` value
at reservation time. New processes keep only the true remaining interval; fresh
or expired anchored history adds no startup wait. A positive uptime difference
remains conservative across reboot because the new uptime alone exceeds that
difference. If uptime is lower than the saved anchor, eligibility requires the
first 133 seconds of the new boot, without restarting that wait on each launch.
See [Microsoft's TickCount64 contract](https://learn.microsoft.com/en-us/dotnet/api/system.environment.tickcount64?view=net-8.0).
The launcher remains pinned to .NET 8; changing clock semantics in a future
runtime requires rechecking this persisted timing contract.

Schema 1 (1.0.5) has only wall timestamps and no result cache. For those matching
endpoints only, retain the existing 133-second process-monotonic migration guard
and any longer valid wall reservation; a new request replaces that entry with
schema 2. Do not invent cached responses or clear old history. Older 1.0.5
instances fail closed when they encounter schema 2 instead of ignoring it.
Wall-clock steps outside the two-second monotonic comparison tolerance still
pause checks within a process. This fixed anchor cannot absorb gradual clock
drift through repeated early checks. Waiting cannot establish server game-time
advancement or clear a ban.

Validated success/failure results are written under the same lock/state, tied to
the reservation's unique request ID. Late completion cannot replace a newer
reservation or result. Success caches store only bounded validated metadata and
the original check timestamp; they never hold an IP destination or verified
launch token. Failure caches report an unsuccessful last check, not current
offline status. Persisted unknown/pending results do not invent metadata; the live
process can retain its actual response proof when display-cache writing contends.
Cache display is limited to ten minutes and labeled with age. Without a recent
in-process proof, joining requires an eligible status request. Cache-write
contention cannot replace an established
verification failure with a waiting selection. Successful-response cache lock
contention can omit display caching while preserving the freshly verified result;
invalid storage still pauses checks. Persisted display data never grants join
authority. No join skips safe DNS,
selected identity comparison or original status/endpoint freshness checks.

State is bounded to 32 KiB, schema checked, flushed and replaced atomically in the
same directory. Missing/inconsistent, corrupt, locked, inaccessible or linked
state never resets the allowance. Contention returns a short local deferral;
invalid storage pauses checks and is distinguished from remote unreachability.
No ACL, account, credentials, firewall, DNS or server setting is changed.

Spacing is checked before DNS and again immediately before a wire write to
account for newly resolved aliases. A deferral exits and disposes the attempt;
it never sleeps inside the three-second IO budget. Discovery reports waiting
candidates separately.

After a successful reservation, a malformed response, identity mismatch, read
failure or cancellation ends verification immediately without dialing another
address. The failed request retains its reservation and is reported as failed
verification, rather than disguising the failure as a wait on the next address.
If a selected join is deferred, the menu retains only
the selected identity for comparison, prints remaining seconds, and accepts J
to explicitly recheck or B to cancel. No background timer or delayed send exists.
An early J does not send another Topic. An eligible J obtains fresh DNS and
performs a status request when no recent proof is usable, and returns directly to a new literal token for dispatch. Old snapshots
or expired 15-second tokens never become permission to join.

These conservative wall-time margins cannot prove 120 game seconds elapsed if
the server pauses or lags. The checked-in game gate can retain an already banned
raw address for the world instance. Pacing cannot clear that ban, and changing
source ports/egress or deleting local timing state is not a recovery procedure.
The matching Europe diary records bans, including the Desktop public source,
without timestamps; exact launcher-event correlation and loaded-build provenance
remain unverified. Do not query that source again until the runtime owner
coordinates normal eligibility. Live prejoin and genuine join acceptance remain
blocked; all pacing validation here is offline.

The fixed read-only BYOND TCP Topic query is `?status=1&format=json`. A reachable
TCP port alone is insufficient. The response must be a bounded BYOND string frame
and UTF-8 JSON object with an integer `players` in 0..10000. Zero is a valid online
empty world. Missing player count, malformed service response and unreachable
endpoint are unverified, never displayed as an empty online server.

Map, mode, epoch, round ID and elapsed round time are optional. Missing/blank
text displays as unavailable. Present malformed fields reject the response;
no string/boolean/null conversion invents metadata. Round IDs/epochs may be
bounded strings or signed 64-bit integers; elapsed ticks must be finite,
nonnegative and at most int.MaxValue. Display text is byte-bounded strict UTF-8
with control/format/surrogate/line-separator characters rejected. Duplicate JSON
properties are rejected recursively. Packet size is at most 65,536 bytes and
JSON depth at most 16. Raw status, player identities and address details from
status are not projected into the menu.

## Joining and identity limits

Selecting a displayed service validates fresh DNS for the same catalog candidate.
A recent in-process response proof can avoid a duplicate status query; otherwise
one eligible direct status request is required. Previously observed nonempty map,
mode and round ID cannot disappear. The recent proof must match all three fields.
A fresh reply can report a new mode label if it still has the same established map
and the same Civ13 round ID (`XXX-XXXX`, with letters or digits). Player counts,
elapsed time and epoch may change naturally. If identity changes, refresh once
the next status request is eligible and select again.
When optional identity was absent, it cannot authenticate a round; BYOND status
is a consistency/availability check, not cryptographic server authentication.
If a prejoin check or client start fails, the menu invalidates that selection and
waits for explicit Refresh/Back. It never automatically repeats the discovery
sweep after that failure. This avoids an unintended burst of Topic requests;
it does not bypass server query limits or guarantee a temporarily refused query
will recover. The checked-in game source has a non-whitelisted Topic cooldown,
but the running server's configuration and any live ban must be verified separately.

In the window, a dormant server is woken before acquiring the optional
Discord join ticket. The ticket is requested before the game verification,
so even a slow sign-in does not age the 15-second endpoint proof.

The successful result binds status, public literal and configured port together.
Dispatch verifies catalog membership, original UTC and process-monotonic status
age <=60 seconds when a recent proof is present, and the DNS literal lifetime <=15 seconds and the required verified BYOND client, then passes
one argument `byond://<verified-IP>:<configured-port>` to DreamSeeker. No DNS lookup
occurs in the client URL. Civ13.exe has no OpenDream path;
this JSON status contract is BYOND-specific.

The conservative IPv4 exclusions follow the IANA special-purpose registries:
https://www.iana.org/assignments/iana-ipv4-special-registry/iana-ipv4-special-registry.xhtml
https://www.iana.org/assignments/multicast-addresses/multicast-addresses.xhtml

## Verification and release

Offline production-code tests cover configured scope, framing, strict metadata,
empty/offline distinction, DNS safety/failover/deadlines, prejoin identity and
literal/port retention, menu choices, update and actual executable replacement.
Run `dotnet run --project tests/Launcher.Tests.csproj -- --discovery-only` for
focused injected controls. `--probe-public` explicitly performs only the four
configured eligible read-only status queries and prints safe projected metadata; it never
installs or launches a client. No live query runs in normal offline CI tests.
The diagnostic does not perform an immediate prejoin recheck. Do not run it from
a known blocked source. Pacing tests use injected clocks/transports, separate
local processes, real lock/state files and supported symlink negative controls;
unsupported link creation is reported as skipped without changing permissions.

Build with the existing `Build.ps1` and run the complete tests against its EXE.
Require exact-head Windows CI, independent review, current public status and a
genuine join using the existing authorized client before publishing a separately
versioned immutable release through the existing workflow. Queries and process
construction alone do not prove gameplay. Stable release/feed remain 1.0.4 until
that acceptance and official release pipeline succeed. No game/bot restart or
additional game installation is required for status verification.

## Joining without a duplicate status request

A successful direct status response retains a bounded process-local proof for at
most four targets: original status/CheckedAt, actual responding literal, reservation
ID and monotonic response tick. It is captured before result-cache persistence.
This proof is never written to disk. A new process or reboot cannot inherit it.

During an active request cooldown, prejoin can reuse this response for at most
60 seconds in both UTC and the original monotonic clock. It resolves the whole
approved A-answer set again within the normal three-second deadline, rejects any
unsafe member, and requires the same responding literal to remain present. It
never picks the first DNS result or sends another Topic request just to join.
The reservation/cache timestamps and IDs are unchanged by reuse.

After DNS, reread the locked state and require the same proof, reservation and
respondent with a pending result or exactly matching successful metadata. Failed,
changed or corrupt state refuses reuse. The new DNS endpoint retains its 15-second
lifetime; NativeStart also rechecks the ORIGINAL UTC and monotonic status age.
A status at age 59 seconds cannot gain another 15 seconds through fresh DNS.
The selected nonempty map/mode/round identity must match the response proof.
A new status query applies the same-round mode exception described above.
Bounded reuse cannot observe a round change during the 60-second window.

Older, missing-proof or restarted metadata-only caches retain ordinary pacing.
One eligible J status request then returns directly to launch; Refresh is not
required after that success. Failed checks never auto-retry. No public port,
DNS, whitelist, ban, account, firewall or server setting is changed.
