# Physical trains between player-established regions

Status: built, as journeys over linked borders (2026-12-01). The Rail Yard hub
departures and grouped-custody ledger described further down are retired: they
were never enabled, and trains already cross between lands whole through
[trains over linked map edges](train-edge-crossing.md), which transfers the
train and everyone aboard as one party. What remained of Val's loop was
choosing a destination at a station and being told the way. That is built:

- `code/modules/persistence/train_journeys.dm`: at a named station board
  (`train_lineside/station`), with an empty hand, pick a named station on the
  same line or in any land the track reaches over linked borders. The engine
  standing by the board is set for it (`rail_journey`), and the driver is told
  which border to drive out over in each land on the way.
- Each land adds `rail_journeys` to its shard status: its named stations and,
  for each of its railheads, which stretch of joined track ("line") it is on.
  The planner goes breadth first from line to line over railheads that meet
  (the same matching as `train_edge_far_problem()`), at most 8 borders.
- The journey rides with the driver across each crossing (payload field
  `rail_journey`, only alongside the train record), comes back on the engine
  when the train is built on the far line, and ends when the train comes up to
  the destination's board.
- Nothing travels by menu: every tile is driven, every border is an ordinary
  edge crossing, and an unexplored land is reached only by laying track to it.
- The office's "Plan physical train route (preview)" option, the
  "Plan train route" verb and the refusing `train_transfer_departure_problem()`
  are removed. `train_routes.dm` keeps the hub draft's library for its tests.

Checks: `journey_*` in `tests/train_transfer_codec` (native: lines, planning
over lands given by hand, records, the end of a journey) and
`tests/train_edge/test_sources.py`. Not verified: a live multi-land journey.

The rest of this document is the earlier draft, kept for its acceptance
thinking.

## Player contract

Val's requested loop is exploration first, railway investment second:

1. Travel to an eligible region by a path and establish an outpost.
2. Build and register that party's railway station, with track to a valid map
   edge. An unexplored region is not unlocked by choosing its name in a menu.
3. Select an established destination at a station, board and drive the train.
4. At the registered departure edge, stop the entire train. Transfer its physical
   cars, people, NPCs and cargo as one custody unit, not independent teleports.
5. Reconstruct it on reserved rails at the destination edge, preserving consist
   order and occupants, then release it to continue toward the station.

The Rail Yard is a train-only hub. Paths must not grant access to it; normal
logins restoring a character already aboard/in the yard and operator recovery
are not new travel routes. Stations connect established outposts through the
Rail Yard. Direct region-to-region services may follow only where a registered
route permits them, not arbitrary destination selection.

Initial policy proposal: station construction by the party is the outpost
qualification, with the existing region/link permission checks retained. Route
management requires faction leader/delegated railway authority; riding uses the
party's existing boarding policy. Neither policy grants arbitrary remote shard
access or silently permits everyone to alter another party's destinations.

## What exists, and what does not

- `party_train.dm` and [party trains](party-train.md): a station transfers a
  character to a stationary, party-owned Rail Yard interior. Its berth returns
  the character home. This is not a moving physical train.
- `trains.dm`: `process_rail_movement()` currently stops when the next turf is
  absent. That boundary is an interception point, not a ready transfer hook.
- `train_platforms.dm`: `train_consist_list()` follows leader-to-follower links;
  it stops at 200 segments or a repeated node. A transfer must reject overflow,
  cycles and incomplete consists explicitly rather than accepting that prefix.
  Platform cars contain four segments with three-tile-wide decks. Local deck
  ownership planning prevents cargo moving twice on curves.
- [Transfer storage](../tools/transfer_storage/README.md): character payloads
  are bounded, allowlisted and journaled. Ordinary goods wait for committed save
  effects; they cannot use character-style fast replay without durable identity.
  Current HTTP request bodies are capped at 1 MiB.
- Landers use per-character messages and recreate a destination lander. Their
  special cargo list is not proof of atomic arbitrary-consist transport.

A station destination menu alone cannot deliver this feature. Do not convert
existing stationary interiors to moving cars or delete old berths automatically.
Migration must preserve existing party property and be separately specified.

## Design boundaries

### Routes and arrival geometry

Use stable station, party and train identifiers, qualified by group, region and
world generation. Faction display names are labels, not durable ownership keys.
A route names a source station/exit and destination station/entry, owner, allowed
train class, route revision and enabled state. Registration is persistent and
revalidated when scheduling and departing: station exists, ownership/access is
valid, destination is enrolled, epoch rules permit it, track reaches the edge.
Station removal, reset or generation change invalidates stale route snapshots.

For the first physical release require straight ingress track long enough for
the full manifest, with three-tile deck clearance and an entry buffer. Arrival
is stationary, facing inward; the whole consist must fit inside the map before
it becomes playable. Reserve exact rail/deck footprints, not just the leading
tile. Never truncate long trains, stack trains, push bystanders aside or spawn
on missing rails. If the strip is occupied or too short, wait/refuse while
source custody remains intact. Curved/switch arrival corridors are a later
phase with an explicit placement solver and their own tests.

Departures may approach through curves, but the initial boundary approach must
have a marked straight staging section. A bounded manifest records each
segment's order, orientation and attachments. A defined mapping preserves each
occupant's deck/seat-relative position when straightening the arrival consist.
If a layout cannot be represented without overlap, reject it before departure.
Unsupported corners, reversing across an exit or branching/multiple-powered
consists must receive explicit reasons until supported, not fall through to
ordinary null-turf movement.

### One manifest and one authority

Use a versioned allowlisted graph, not arbitrary DM vars or executable paths:
train/car/segment IDs; validated couplings; fuel, condition and doors; furnishings
and nested contents; ammo/reagent state; people, NPCs and animals; seat/buckle
links; container ownership and local coordinates. Rebuild derived train parts
through the existing restore lifecycle, not as duplicate serialized walls.
Exclude clients, runtime timers, external references and transient action state.

Declare supported types and serialized fields per phase. Refuse unknown cargo
or unresolved pointers without deleting, dropping or converting them. Validate
manifest byte, node, nesting and train-length limits before source removal.
Large manifests require a bounded staged-upload protocol or an explicit lower
limit; simply increasing the agent's request cap is not a transport design.

Reserve all bodies/accounts and train/cargo IDs together. A manifest may include
connected players, disconnected bodies, NPCs, animals and corpses, each exactly
once. Account home/custody updates must agree with the same transaction. Block
boarding, unloading, coupling, inventory mutations and train movement during
capture; settle/cancel ongoing actions. Revalidate after asynchronous calls.
This is a per-train freeze, not a server-wide save or movement freeze.

### Recoverable handoff

Proposed states (not existing API names):

`prepared -> destination_reserved -> source_escrowed -> destination_staged -> committed -> released`

A unique transfer ID, manifest hash and world generations bind every message.
Every transition is persisted, compare-and-set and idempotent. Prepare and
validate the full manifest and destination capacity before relinquishing source
custody. Destination staging is quarantined and not interactive. Only a durable
commit grants destination authority; source copies are removed/tombstoned and
never resume play. Release player connections only after the destination can
claim the committed bodies. A disconnected client can reconnect later.

Before commit, an authoritative abort restores/unfreezes the source and removes
quarantined destination objects/reservations. After commit, do not "rollback"
by recreating the source: finish destination recovery. An uncertain timeout must
query the journal or hold the train, never guess that the other world failed.
Reservations cannot expire into overlapping arrivals after commit. Operator
recovery reports the transaction and custody owner without requiring save edits.

Save/load reconciliation must remove stale pre-departure objects and reconstruct
committed arrivals absent from an older save, using stable IDs. Old backups,
world resets and mismatched generations fail closed pending reconciliation.
Ordinary save effects and fast replay must not produce two playable copies.
A coordinator restart cannot erase the authority decision or create a second
home world for an account.

## Phased work and exit criteria

1. **Route registry and station UX.** Durable station/party IDs, registered
   outpost routes, authoritative permissions, invalidation and destination menu.
   Label physical departures unavailable until later phases. Test persistence,
   ownership changes, unknown peers and Rail Yard path rejection.
2. **Manifest codec.** Encode/validate/restore bounded consists and supported
   load graphs in isolated fixtures. Add stable IDs and reference remapping.
   Prove lossless values and count conservation; no networking or live travel.
3. **Grouped transfer ledger.** Extend custody from individual characters to
   manifests with reservations and recoverable commit. Fault-inject every write
   and message boundary. No participant can become playable before commit.
4. **Destination staging and edge integration.** Connect movement/station route
   snapshots to the ledger; reserve straight entry corridors, stop/resume trains,
   redirect players and reconcile saves. Initially disabled pending acceptance.
5. **Two-region and client acceptance.** Exercise actual train movement, world
   saves, relaunches and connected/disconnected riders, then review whether a
   bounded pilot can be enabled. No live rollout is authorized by this plan.
6. **Broader layouts.** Curved arrivals, switches, reversing and extra vehicle
   types only after explicit geometry and recovery tests. Existing Rail Yard
   interior migration is its own preservation-aware task.

## Required acceptance matrix

For each test record exact revision, pinned BYOND version, fixture/map, manifest
hash and IDs, initial/final ledger, counts and field-value comparisons. Python
protocol models and static source checks are not native or graphical acceptance.

| Area | Cases and required oracle |
| --- | --- |
| Length | locomotive alone; single wagon; four-segment platform; mixed cars; longest supported consist; limit+1. Exact segment order or clean preflight rejection, never a partial train. |
| Coupling | detached cars, cycle, missing follower, two powered heads, reverse attempt, braced/wrecked car. Explicit rejection leaves source unchanged. |
| Geometry | all four edges, narrow strip, insufficient length, branch/switch/curve approach, foreign train/deck, missing rail, dense turf/object and bystander. No overlap, clipping or displacement; unsupported geometry refuses. |
| Passengers | driver, seated/buckled and standing riders, edge-of-deck rider, concurrent boarding/disembarking, disconnected/sleeping bodies, NPCs/animals/corpses. No loss, duplicate body or unowned client. |
| Cargo | nested crates, furnished cars, doors, fuel, damage, guns/ammo, reagent containers, unsupported types, unresolved references, oversize/deep payload. Exact supported state or refusal before removal. |
| Concurrency | two arrivals for one strip, opposing trips, repeated button presses, station deletion or route edits during transfer. One reservation and one effective transfer. |
| Failures | lost/duplicate/reordered messages, refused request, full disk, destination asleep/unavailable, source/destination/agent/coordinator crash at each state. Exactly one authority, deterministic recovery. |
| Saves | save during prepare/escrow/staging/commit; restart both sides from pre/post snapshots; repeated reconciliation; older backup/reset generation. No replay duplication or stale train resurrection. |
| Routes | unestablished region, unauthorized station/party, faction rename/disband, unknown peer, forbidden epoch, foot/lander access to Rail Yard. Server-side rejection, no menu-only enforcement. |
| End to end | establish outpost by path, build station/rails, choose destination, drive to boundary, transfer, reconnect, drive onward and return. Repeat for each supported layout with inventory and persistent identity conserved. |

A passing test must assert conservation of unique entities and relevant values,
not just that the destination reported success. Add negative controls which
omit a tombstone, double-apply a message, shorten a reservation or mutate a rider
mid-capture and confirm the test detects the resulting violation.

## Implemented draft scope and remaining gaps

The draft now contains executable route planning, station discovery and bounded
arrival geometry, a bounded consist codec, and transfer-agent admission/journal
support for a train envelope. The station menu calls the route option a preview.
`train_transfer_departure_problem()` deliberately refuses departure: no live
edge hook deletes or transfers a train yet. This is not the completed feature.

The codec rejects unsupported bodies and loads rather than silently dropping
them. NPCs, animals, corpses, injured/seated riders and arbitrary furnishings are
not supported. Existing character encoding also does not prove comprehensive
preservation of every healthy character state. Construction and replay helpers
are prepared code, not accepted native round trips.

Remaining dependencies before a playable departure:

- Immutable, persisted source escrow covering all passenger/cargo mutations
  during asynchronous requests, including unknown-response reconciliation.
- Atomic grouped account-home custody, not only region-local overlap checks.
- Real Rail Yard entry/exit endpoints (the existing yard uses stationary berths,
  not completed railway offices) and cross-region faction identity.
- Durable geometric reservation and runtime/save replay integration. Station
  advertisements and local edge connectivity are not proof of the continuous
  cross-region railway Val described on 2026-10-24. Full routes need topology
  revision checks at every intermediate region, stale/unavailable-region
  invalidation and revalidation before departure.
- Full body/state preservation and the native/multi-client acceptance matrix.

No deployment, live save change or automatic restart is part of this draft.
Verification results are recorded on the PR for each published revision.

### In-progress custody and acceptance phase

The next implementation layer separates an account prelease from the final
immutable manifest. The coordinator reserves the exact account set and journey
first; only after that grant may the source recapture changing body/cargo state.
A timeout is not a cancellation. Sealed leases require transfer recovery rather
than expiry. Lost coordinator history quarantines ordinary claims until all
regions reconcile, preventing a fresh directory from duplicating passengers.

Source station escrow and destination geometric reservation records cross a
world-save barrier before the corresponding network action. These helpers are
not a playable departure loop. In particular, removing the departure safety
gate without integrating real body restoration is not an acceptable shortcut.

The opt-in Rail Yard generator preserves existing homes and berths while adding
a full-width corridor. Existing assigned berths can serve as endpoints; this
does not allocate or relocate anyone's party home. Local topology revisions and
arrival clearance checks still do not prove arbitrary intermediate-region
railway continuity.

Faction membership currently resides on bodies, with leadership stored as a
body reference. A carried faction name is not remote authorization. Solo-party
routing is the initial safe authority scope; faction travel needs an origin-owned
durable membership/character identity registry with revocation and current scoped
authorization over the authenticated transfer channel.

Native tests distinguish crate/fitting round trips from full body preservation.
The full-body probe uses the production persistence exporter, but capture-only
success is not restoration evidence, and local round trips do not establish safe
remote deserialization. Unknown fields, external references and unsupported
constructors must fail closed rather than be omitted. Compile success alone
cannot establish injury, NPC, corpse, inventory or client identity conservation.
