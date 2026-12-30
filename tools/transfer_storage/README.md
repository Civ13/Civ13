# Transfer storage (phases 1 to 3)

`region.py` is the per-region SQLite store from
[TRANSFER-STORAGE-SQLITE.md](../server-management/TRANSFER-STORAGE-SQLITE.md).
It uses only the Python standard library and opens no network port itself.

- `RegionStore.enroll(peer, direction)`: the operator step that permits one
  direction with one peer.
- `begin_escrow`, `begin_import`, `begin_return`: record a tentative world
  effect. DM may change the world only after the call returns, and lists the
  returned effect ID in its next world save.
- `report_save` (after `save_complete.txt`) and `reconcile_load` (at world
  load): confirm the effects a committed save lists and void the rest. Loading
  a save older than the store's ledger puts the region on hold.
- `outbox()` and `receive(envelope)`: the messages between regions. A step's
  envelope enters the outbox only after its effects are confirmed.
  Retransmissions and stale steps change nothing.

`agent.py` serves one store over HTTP for DM (through `rustg_http_request_async`)
and the coordinator:

```
python3 tools/transfer_storage/agent.py --db transfers.sqlite --region gaia \
    --group pilot --port 47201 --token-file transfer-token.txt
```

It binds 127.0.0.1 only, refuses any other client address, requires the
token (at least 32 characters) in `X-Transfer-Token`, caps bodies at 1 MiB, and
handles one request at a time. Every route is a POST with a JSON body:
`/status`, `/outbox`, `/receive`, `/escrow`, `/import`, `/return`, `/abort`,
`/save` and `/load`. A refusal answers 409 with `ok: false` (and `held: true`
while the region is on hold).

`/ship/arrival-footprint` accepts one transfer ID and returns a pending committed
inbound ship's geometry and exact manifest hash, or a null footprint. The
authenticated local lookup issues no arrival credit and returns no character
identities, cargo, ship papers or wiring details. It does not reserve a berth
or accept a ship. Any future caller must validate the full transfer and prove
the destination footprint is still available before it records credit.

`coordinator.py` keeps the region directory in its own SQLite file and moves
outbox envelopes between agents (`relay_once`). It holds no custody, and for
the pilot it only enrolls loopback agents.

Opt-in cross-host relay (`relay_envelope_via_mesh`, or `relay_once(transport=...)`,
`configure_mesh()`, `--region-mesh`, `--transport`, `--mesh-state-dir`) supports
both R6 loopback HTTP tunnels (`127.0.0.1:<tunnel_port>`) and RM01 IPC
`op: "transfer.envelope"` (framed via `scripts/shard-group/remote_mesh.py` using
`ipc.json` + `ipc-token` on `127.0.0.1` only). It preserves coordinator
no-custody semantics, `save_complete.txt` confirmed-only emission, replay-fence
monotonicity, idempotent retransmissions, and hold-state propagation.


## DM bridge (off by default)

`code/modules/persistence/transfer_bridge.dm` connects a world to its agent.
It stays off unless `config/transfer_agent.json` exists with a `port`
(1024-65535) and a `token_file` holding the same token the agent uses:

```
{"port": 47201, "token_file": "config/transfer-token.txt"}
```

When on, a world save writes `round_state["transfer"]` (generation, the effect
IDs applied in memory, and the last acknowledged ledger sequence) and reports
it to `/save` after `save_complete.txt`. A world load reports the loaded
capture to `/load`, retrying every minute until the agent answers. No effect
can be applied before that reconcile succeeds, while a save is running, or
while the region is on hold.

## Trade post (admin-placed)

`code/modules/persistence/transfer_trade_post.dm` adds
`/obj/structure/transfer_trade_post`. It has no recipe; an admin spawns it.
It stays closed while the bridge is off or `peers` is empty in the config:

```
{"port": 47201, "token_file": "config/transfer-token.txt", "peers": ["beta"]}
```

- A player hands it a stack of an allowlisted material (wood, stone, clay,
  rope, cloth, leather, copper, tin, bronze, zinc, brass, iron, steel, silver or
  gold; exact types only, up to one full stack) and names the recipient's key. The post
  holds the stack while the agent records the escrow, then deletes it. If the
  agent refuses, or a save starts meanwhile, the stack is put back.
- Every second (or `poll_seconds`, 0.2-300 in `config/transfer_agent.json`) the
  world asks its agent for committed arrivals and
  refused shipments. It imports them into the first trade post, under the
  recipient's key (or the sender's for a return). If that post was deleted
  during the request, a new one is built on the same tile.
- A player uses the post empty-handed to collect what waits under their key.
  Holdings are saved with the post.

Only the kind and amount travel, never the object, so no other field of a stack
crosses regions.

## Region travel (characters)

`code/modules/persistence/region_travel.dm` moves a player's character
through the same agent. It uses the payload kind `"character"`: JSON with the
identity, looks, skills, hunger and thirst, and up to 40 items.

- Only items that can be rebuilt exactly may travel: allowlisted material
  and medical stacks and coins by kind and amount; empty clothing, untouched
  packaged food and drink, syringes and pills, basic tools and unloaded
  projectile guns by type; and magazines as `ammo:<type>` with a count of
  their own live rounds. A gun is rebuilt unloaded. The gate refuses until
  everything else is left behind.
- The body waits inside the gate while the escrow is recorded. Then the body
  and items are removed and the player is sent to the destination server.
- `status` reports `pending_kinds` for each pending transfer, so the world
  can route a character to a gate or late-join point, not to a trade post.
- The arrived body keeps `region_arrival_pending` and the owner's key. It is
  saved with the world and handed over when that key joins. A refused trip
  rebuilds the character at the source the same way.
- Character effects are journaled (`fast`): the agent confirms them at once
  and sends the next step, so a trip takes seconds, not two world saves. The
  journal keeps each effect's payloads until a world save lists it. `/load`
  returns `replay`, the journaled effects the loaded save lacks; the world
  removes the departed body again (one durable body per account) or rebuilds
  the arrival, then lists them in its next save. Goods cannot be journaled,
  because a stack cannot be found again by owner.

### Build order on managed regions

Character, vehicle and freight departures between managed regions are admitted
only when the destination build is the source commit or a Git descendant. Travel
to and from the Gateway is exempt because it is deliberately kept on its build.
The source agent rechecks its and the destination's stamped active builds at
escrow. A missing or divergent build record, or one changing during an update,
makes the trip wait; a checkout's HEAD and an uninstalled staged build do not
qualify. This neither starts an update nor overrides any payload compatibility
or arrival checks. Goods-only trade and settlement of already-recorded trips
are unchanged. Standalone agents without group configuration keep their
existing behavior.

## Home worlds (one land per player)

The coordinator also keeps the home ledger: the one region each account may
play in. `code/modules/persistence/region_home.dm` asks the region's agent
(`/account`) before an account starts a character, takes back a saved body or
claims a travelling one; anywhere else the player is told where their
character lives, with a join link.

- With `--mainland REGION` (the shard group always passes it), a new account
  starts only in the start region: `--start-region REGION`, the mainland when
  not given. Elsewhere it is told to start there. Each `/homes` pass sends the
  agents `start_region`, and `/lands` reports it to DM.
- A trip moves the home: the gate records `depart` (the source refuses a new
  character at once), and the arrival records `arrive`. A refused trip
  rebuilt at the source records `arrive` there, so the home comes back.
- A death records `release`, which sends the home back to the start region unless
  the account still has a living character in that region, or an assigned bed
  there (Sleep in a bed assigns it). With a bed, nothing is recorded: the home
  stays and the next character starts at that bed.
- Each coordinator pass (`homes_once`, after the relay) reads every agent's
  queued requests (`/accounts`), decides each region's requests in the order
  it made them, with new claims after everything else, and sends each agent the
  ledger rows it has not seen (`/homes`). An agent that misses a pass catches
  up on the next; a request decided but not acknowledged is never decided
  again.
- A managed away-land death may be published on the running source through
  `/save` after acknowledgment of the matching committed generation and
  sequence. A completed `/load` may also report restored deaths. Both send
  `managed_source_deaths` with the current directory epoch and revision. The source
  agent exposes a passive observation on `/accounts` for the confirmed save
  generation and the same fresh directory view, with clear custody in the
  start land. Before reviving that managed life, the world records a durable
  decision through the host's `managed_revival` operation on `/account`. The source
  store can reserve an exact committed observation in the same transaction
  lane and resume the same reservation receipt after a restart. The
  coordinator binds that receipt to the exact managed release, destination
  store, and home revision. The destination consumes it only on a committed
  save or load that contains the exact owner's successor body receipt.
- The coordinator also keeps each land's settlement stage (`land` table) and
  sends the full list with every `/homes` pass; admins queue changes through
  their agent's `/land/set`. See [land stages](../../docs/land-stages.md).
- Keep `coordinator.sqlite` and its durable peer roster backed up: losing it
  does **not** authorize a new home ledger. Restore the original database.
  An empty replacement stays unreconciled even if every currently enrolled
  peer replies: omitted/offline old peers might still hold bodies or trains.
- Only for a genuinely new group, the operator must explicitly supply
  `--bootstrap-new-group`. Every enrolled peer must answer without a previous
  epoch or train history. This is an assertion that no omitted previous peers
  exist, not a discovery guarantee. Never use it to recover a lost database.
- Established databases migrate their existing persisted directory. Adding or
  changing enrollment extends the durable roster and waits for reconciliation
  with every member; it never silently forgets an offline region. A directory
  that lost a roster member is quarantined; an enrolled region the roster lacks
  only extends the roster. A database that has decided homes lifts its hold
  (unreconciled or quarantined) by itself once the agents that answer prove it:
  each holds this database's epoch with no newer revision, or is a new region
  with no ledger or train history, and at least one holds the epoch. Stopped
  regions run no agent and need not answer; their homes stay in the ledger.
  Otherwise restore authority rather than deleting records to clear the hold.
- A relay failure (one agent's outbox down) no longer skips the home pass.
- A trip, departure or death note keeps retrying (backing off to every five
  minutes) until the agent has it.
- A world's agent unreachable means no character can start there (the player
  is asked to retry). Guests are not tracked; they cannot travel.

### Private gateway home lookup

In a Persistence group, the shard host enables an ephemeral lookup mailbox
only on the configured gateway's agent and names that agent to the
coordinator. The authenticated gateway derives the current character owner
key (including the slot) from the player session and POSTs it to
`/lobby/home` over the existing token-authenticated loopback agent. The
first request returns `PENDING`. The coordinator takes at most one request
per relay iteration and calls `lobby_home(owner)`. This is a read-only
directory lookup, not `/account op=claim`.

The coordinator returns `HOME` with the existing home, or `NO_HOME` with
the configured start region, only when its recovery state is ready, its
roster is complete, and each enrolled transfer agent confirms the exact
home epoch/revision and no outstanding custody barrier. A separately
verified parked land returns `PARKED` with its exact land ID for the existing
owner-checked summon action, never a playable region. Pending, travelling,
unavailable, and expired results provide no destination. The gateway agent
checks the result against its current home epoch/revision and local custody
barrier again at consumption. Each answer is consumed once; pending requests
expire after 15 seconds, answers after at most 5 seconds, and the mailbox
holds at most 32 requests. It is not saved or replayed after an agent restart.

The query does not establish custody, wake a world, mint a connection
credential, reveal network addresses, or grant a character switch. A
successful answer is a routing hint, not an admission lease; the destination
must still check current custody before attaching or creating a body. TDM
and agents outside the Persistence gateway do not expose this mailbox.
See the [Hub lobby design and migration plan](../../docs/persistence-hub-lobby.md).

## Trails

Lands are reached over the map edges (docs/ocean-regions.md), so players no
longer build trail markers and admins no longer place or approve trails. Old
markers and plain `/obj/structure/region_gate` posts left in a save become
signposts with their wood (`region_posts_retire.dm`). Players cannot dismantle
gates. An admin ghost clicking any gate can follow it, which sends their client
to that land's server with nothing carried. Every trip records the land it left
from (`from`), and an arriving traveller comes out at a gate leading back there
when one exists, before the usual arrival point.

A **launch pad** (`code/modules/space/lander.dm`) is a trail marker that can
only lead to a region with a survey map in `config/space/survey/`; players
set it themselves. Crew launch together from a crewed lander beside it; each
travels as an ordinary character payload with three extra fields (`lander`,
`landing` as a survey cell and the `surveyed`/`rough` flags), which the
decoder checks. The destination builds the landed lander for the first
arrival of a flight and puts the rest of the crew in it. A pad on a mapped
world may also lead home to the mainland: that flight carries only `lander`
and `"return": 1`, builds no lander and arrives like any traveller. The
first crew member to depart also carries the lander's hold as `cargo`, a list
of up to 20 `[kind, amount]` entries checked like carried items, unpacked in
a crate beside them on arrival.

Group setup, autosave timing and agent startup are in
[scripts/shard-group](../../scripts/shard-group/README.md#travel-between-regions).

## Pilot command lines

```
python3 tools/transfer_storage/agent.py --db alpha.sqlite --region alpha --group pilot \
    --port 47201 --token-file alpha-token.txt --enroll beta:out --enroll beta:in
python3 tools/transfer_storage/coordinator.py --db coordinator.sqlite --group pilot \
    --region alpha=http://127.0.0.1:47201=alpha-token.txt \
    --region beta=http://127.0.0.1:47202=beta-token.txt
```

The coordinator relays every five seconds (`--interval`). A pass that can't
reach an agent is reported on stderr, and that agent's outbox waits for the
next pass. The ledger, home and shared-record work still has one writer.
The radio and optional Gateway workers read committed authority from
separate read-only WAL connections. A busy or mismatched authority or a
missing peer can still make a Gateway lookup unavailable; the worker does
not route on partial evidence.

## Cross-region radio

The same agent carries radio between regions whose long-range relays share a
network key (`docs/cross-shard-radio.md`). `radio.py` keeps an in-memory ring
of 200 envelopes per direction, each deliverable for 30 seconds, and the relay
heartbeats of this region and its peers. The world posts `/radio/send` (or
`/radio/send_batch` with up to 50 envelopes, checked one by one) and
`/radio/heartbeat` and polls `/messages/inbox` and `/radio/status`; the
coordinator drains `/radio/outbox` and fans each envelope out to every other
region's `/radio/deliver` once a second (`--radio-interval`, never longer than
`--interval`) when agents answer promptly. Fetches and deliveries each run
in bounded parallel batches (at most 12 requests in flight per phase);
a slow wave can delay the next radio sweep but does not block Gateway or
ledger work. The outboxes are still best-effort and do not write the SQLite
ledger: a restart loses what was in flight. Duplicates, stale envelopes,
wrong-group envelopes and envelopes from unknown or self regions are dropped
and counted in `/radio/status`.

The game requests only due inboxes in a single `/messages/inbox` POST
(`channels`: radio, ooc, asay, or announce). Each stays distinct and keeps
any unread FIFO remainder within the existing ring size and expiry. A poll
takes up to 50 lines per channel (20 announcements) and at most 128 KiB of
encoded messages per channel. The world requests radio only with an operational
relay and falls back to individual inbox routes when an older agent returns
404. An ordinary timeout does not trigger fallback.

OOC chat is shared by every region of the group the same way, in its own ring
and without relay stations (`code/modules/persistence/region_ooc.dm`). The
world posts each OOC line said there to `/ooc/send` and requests the OOC inbox;
the coordinator's radio pass carries the lines in the `ooc` list of
`/radio/outbox` and `/radio/deliver`. Only the region a line was said in posts
it to Discord, so CivilizationBot sees it once; receiving regions show it
tagged with the source region, unless OOC is globally muted there or the
speaker holds an OOC ban in that region's ban list.

Admin chat (ASAY, `code/modules/persistence/region_asay.dm`) has its own ring
too: the world posts each line to `/asay/send` and polls `/asay/inbox`, and
the radio pass carries the lines in the `asay` list. It never uses the OOC
ring, so an agent or world without admin chat support drops the line instead
of showing it to players. Receiving worlds show it only to their admins; a
line from a region without a webhook is posted to the Discord admin channel
by the mainland.

Admin announcements (Announce (All Regions),
`code/modules/persistence/region_announce.dm`) have their own ring as well:
`/announce/send`, `/announce/inbox` and the `announce` list of the radio pass.
Receiving worlds show the announcement to all their players. Like radio, a
region that is down or asleep misses it; nothing is queued for it.

Orbital actions (`code/modules/space/orbit_artillery.dm`) have a separate,
durable `/orbit-actions/*` protocol. The battery reserves an action ID with
its local agent before spending shells, then commits the same ID. A failed
reservation does not launch or spend anything. The coordinator retries the
same action until the target returns a final state; the target agent stores
the receipt before permitting one world claim. The world confirms scheduling
or rejects a failed aim. Examining the battery shows the last action's status
and ID; scheduling does not confirm impact.

A world has 30 seconds to claim an action. It never wakes for an action.
If a world loses its reply or stops after claiming, the action is not played
back; it reports an uncertain outcome rather than risking duplicate effects.
Agents keep action receipts for up to seven days, with bounded queues. The
database receipt is not atomic with either game's world save: after a world
rollback, shell debits or world effects may also roll back. There is no
automatic refund after commit. During rolling updates, old agents do not
accept reservations, and old coordinators/worlds cannot claim the new
protocol; actions expire rather than falling back to best-effort dispatch.
The legacy ring remains only for worlds still on the previous protocol.

## Two-region pilot (phase 3)

`tests/transfer_storage/pilot/run.py` runs two DreamDaemon regions built from
the real `transfer_bridge.dm`, `transfer_trade_post.dm`, `http.dm` and the
transfer hooks in `functions.dm`, against two agents and a relay. Each region
keeps wood on a stock tile, ships stacks to the other region's player and
collects what arrives. Its save writes the world and `round_state["transfer"]`
and then a completion marker, as the world save does. The driver kills and
restarts the regions at random moments, drains every transfer, stops both
after a final save, and fails unless:

- the committed saves hold exactly the wood the run started with
- no transfer is in flight and no region is on hold
- no world logged a runtime error

```
python3 tests/transfer_storage/pilot/run.py --byond-bin ~/byond-516.1688/byond/bin \
    --rust-g librust_g.so --seconds 120 --seed 7
```

On Linux it needs the i686 `librust_g.so` from rust-g 7.1.0 (SHA-256 checked).
On Windows it uses the repository's `rust_g.dll`. The "Transfer storage"
workflow runs it when dispatched by hand. `--workdir` keeps the run directory.

`tests/transfer_storage/pilot/lost_reply.py` (same arguments) sends characters
from one region to the other while a proxy loses a share of the agents'
answers, and fails unless every character ends up in exactly one region. It
prints how long each departure took; `--source-root` runs another checkout of
the game for comparison.

Not here yet: envelope signing for agents on different hosts.

## Tests

```
python3 -I -B tests/transfer_storage/run.py
```

`tests/transfer_storage/sim.py` models two DM worlds around the store: an
in-memory item set, the last committed save, and crashes that reload that save.
The tests cover the failure cases listed in the design. `RandomFaults` adds 150
seeded runs of random transfers, saves, lost save reports, crashes, aborts, and
dropped or duplicated messages. After every step it checks that no item is live
in two worlds. At the end it checks that every item survives exactly once and
no transfer is stuck.

### Physical train payload budget

The remote v1 train manifest remains limited to 200,000 UTF-8 bytes for the
entire serialized envelope, including all escaped passenger payload strings.
The experimental local body graph's 600,000-character budget is not a remote
transport allowance. Its `train-body-1` schema is not accepted as a v1 character.
Future integration must version and validate that schema and measure the final
encoded whole manifest before source staging/removal. Oversized or unsupported
captures must leave source passengers and cargo intact, not truncate or split
custody. These limits have not been increased.

For a shard group run by `scripts/shard-group/shard_group.py` (the launcher),
`ensure_coordinator` adds `--bootstrap-new-group` only when `coordinator.sqlite`
does not exist: a brand-new group, or one a group Fresh world just cleared (it
moves every agent store and the coordinator database aside together). It also
adds it for a database that never accepted any group (empty roster, rev 0, no
homes, recovery never ready), which an unflagged start on a cleared group leaves
behind; without it every join waits on "Checking which land your character
belongs to". The
coordinator still refuses that bootstrap and quarantines if any agent reports a
previous epoch or train history, so a database lost while the agents kept their
state is held, never re-bootstrapped. Normal starts with the database omit the
flag. If a group is quarantined, stop and restore the original coordinator
database; do not clear agent state to force bootstrap. A database written before
recovery tracking adopts its enrolled directory even if it never decided a home.

## Shared player records

`records.py` keeps staff records about an account (admin notes, warnings,
bans, watch flags, memos, and later karma and lifetime points) the same on
every region. A world makes each record with its own 32-hex id and queues it
in its agent (`/record`); the coordinator collects `/records/outbox`, stores
the records in its `player_record` table, acknowledges them (`/records/ack`)
and writes read-only files beside the regions:

- `shared-records/index.json`: per-ckey counts, watch flag, active bans and
  playtime hours, the Discord account map (`d:<id>` to ckey), characters
  made in Discord that became a ckey's (`adopted`) or were given up (`retired`), and when each
  region's queue was last emptied (`pulled`).
- `shared-records/bans.json`: every active ban. A temporary ban drops out once
  its `until` time passes; no unban record is needed.
- `shared-records/players/<k>/<ckey>.json`: every record about one ckey,
  revoked ones marked `revoked`.

Only the coordinator writes the table and the files, each file through a
temporary name and a rename. Records are never edited: a `revoke` record names
the target id. A record sent twice, or copied on two regions with the same id,
is stored once. Other features may keep their own folders inside
`shared-records/` (the karma ledger uses `karma/`).

A coordinator whose table is empty (after a fresh world, or a lost store) first
takes the account's records back from `players/`, with their ids and times.
Records about characters of the old world are left out (`outlives_world`): a new
kind that should end with the world needs its prefix in `WORLD_KIND_PREFIXES`.

Playtime comes from the host's player activity database
(`player-activity.sqlite` beside the coordinator database, written by
`tools/player_activity/aggregate.py`): heartbeats where the player was
connected and the character alive and awake (`st` = `alive`). The daily
roll-up keeps a year, so hours cover the last 365 days.

The game side is `code/modules/admin/shared_player_records.dm`: it keeps its
own journal (`data/player_records.json`) so a record applies here at once,
sends it when the agent answers, and drops it once the coordinator's pull time
for this region is later than the send. Outside a shard group the journal is
the only store.

Read-only look: `python3 tools/transfer_storage/records.py --db coordinator.sqlite --ckey <ckey>`.

### Karma

`karma.py` reads three record kinds from the same table: `karma_rating`
(about the rated ckey; the giver's latest rating of each of its characters
stays in the giver's own list, the newest of them counts for staff, and staff
revoking that one leaves the pair with none), `karma_standing` (staff's -2..+2
standing, latest counts) and `karma_bar` (no giving while live). Each rating's
weight is the giver's standing factor x playtime factor (share of 100 hours,
at least 0.05) x age factor (0.5 after 90 days); a giver under an active game
ban counts for nothing until the ban ends. After each pass the coordinator
writes `shared-records/karma/<ckey>.json` for every ckey with karma (received,
given, standing or bar), only when its content changed: the game reads the
`given` list and the Discord bot's staff-only `karma` command reads the rest.
`code/modules/karma/karma_ledger.dm` computes the same weights live for the
staff dossier. Karma is never shown to players.

Read-only look: `python3 tools/transfer_storage/karma.py --db coordinator.sqlite --ckey <ckey>`.
