# Treasure maps and leased dungeons

**Built (2026-11-30), off until the host turns on the group option `ruins`.**
See [As built](#as-built) for what the game does and where it differs from the
draft contract below, which is kept as the design record.

The draft covered the on-foot route only.
The dungeon is a separately leased Expedition region, never a new Gaia
z-level. See the [four seeded layouts with furnished rooms](FURNISHED.md)
and the [latest matching floor families](COHESIVE_FLOORS.md). The earlier
[five-style pattern study](FLOOR_PATTERNS.md) remains available for comparison.
The [threshold follow-up](THRESHOLDS_AND_CRAFTING.md) applies the approved
palette to arrivals and reviews which finishes players can actually build.
The latest [corridor pass](CORRIDORS_AND_DOORS.md) adds continuous paving,
open landings, and optional stock doors. The [epoch loot proposal](LOOT_BY_EPOCH.md)
uses one capped, immutable profile per expedition without granting research.
The [three difficulty tiers](EXPEDITION_TIERS.md) scale route choices, time and reward
independently of the epoch.
Diving, underwater sites, and live activation are out of scope.

## Find and follow the map

1. A found map uses the normal [cartography paper and canvas](../../code/game/objects/items/cartography.dm).
   It doesn't need a special interface. The clue is a conventional mark in an
   approximate search area; players can still draw or take notes as usual.
2. The world issues an original only when a discovery tile and exact
   excavation tile are on-foot reachable from established public terrain in
   the origin region. The two sites need separate path/claim/coverage checks.
   No ocean requirement, unsupported crossings, locked passage, roofs,
   constructed floors, buildings, or enclosed house sites. The route and both
   tiles are checked against the authoritative world, not the paper's pixels.
3. The original has a private server-minted item identity and one-use key.
   The authoritative immutable blueprint is separate from the chart: schema,
   key/original binding, origin region, world lineage and terrain version,
   surface level, discovery and exact dig cells, bounded search rectangle,
   generator release/profile/config digest, seed, loot-table revision/digest
   and budget. Generator retries, if supported, have a pinned bounded
   algorithm and the resolved seed/attempt/hash is fixed before spending.
4. A [normal copy](../../code/game/objects/items/cartography_notes.dm)
   can reproduce every visible clue but never the original's identity, key,
   or blueprint. Drawing over a mark cannot move the site, change loot, or
   reroll generation. Copy machines, handwritten copies, inspect data,
   transfers, and persisted wrappers must preserve that boundary. The
   player-facing chart never serializes hidden coordinates, seeds, loot or
   the key as UI data.

## Commit the stair, or keep the original

- The original must be personally held at a reachable, supported exact
  surface coordinate matching the same origin and terrain version. Resolve
  the actor, real original and site server-side. Separate non-authority player
  reports (wrong place/blocked) from private journal diagnostics.
- Confirm plan availability and a provisional dungeon lease, then use a
  stationary timed dig with the ordinary [excavation](../underground-excavation.md)
  interruption contract. A provisional lease may prepare a verified map
  without exposing an entrance or any usable copy. No slot, generator failure,
  incompatible pin, movement, blocked terrain, or map/item change means no
  visible committed mouth and no key expenditure. Cancel a reservation or
  return the unused slot without changing seed or budget.
- Just before commit, re-resolve the same origin and item and revalidate
  location, path/ownership, blocking terrain, safe entrance clearance,
  generation receipt and live lease. Never trust a stale preview or old
  caller-supplied truth flags. If an area changed, keep the item and refuse;
  do not pick another tile or ledger key.
- Atomic durable commit records one unique spend, one mouth identity and one
  lease binding together. A journal may reserve beforehand but spending is
  not successful until the stair is durable. After commit, the original is
  retired; replay after a response loss consults the same committed receipt,
  never creates a second stair or consumes a replacement item. After a crash
  after durable commit but before paper removal, the spent record fences that
  paper on restore before any new dig admission. Uncertain writes stay fenced
  until reconciled, not falsely presented as a cancel.
- Use [Expedition slot](../expedition-slots.md) allocation and generation
  placement/lineage patterns, not temporary cells on the origin region.
  Dungeon leases are bounded and separate from ordinary lands; no eviction,
  chart unlock, home move, or route interference as a side effect.

## Embark, recover and return

| State | Custody and player consequence |
| --- | --- |
| Stair committed | Host lease identifies run and exact world. Entrance awaits a solo invite or fixed party. No run timer yet. |
| Ready | Lock one roster; recheck all members alive, present, willing and personally carrying supported gear. Separation or any failure aborts the group admission. No pulling, vehicle inventory, companions, depots, or unsupported graphs. |
| Admitting | Every traveler gets an original authoritative snapshot and a one-owner custody journal. Fence origin before destination activation. Admit everyone together or recover everyone; no partially activated party. Start a bounded deadline only on durable group admission. |
| Active | Walk away through the entrance to end your participation early. Dungeon loot comes from the pinned table under the pinned budget; local finds are run-scoped and not interchangeable with original gear. |
| Success | Restore the original character/gear snapshot to a validated mouth return tile. Carry out eligible dungeon loot and send any explicit extraction-chest loot to a single origin-mouth container, linked to idempotent per-item award receipts, never re-create the original kit from destination state. |
| Defeat | Intercept lethal outcome before ordinary death/loot/ghost hooks; fence destination custody, return that traveler immediately via the durable origin snapshot and original kit, award no dungeon loot, and never spawn a duplicate origin corpse or new body. If origin is unavailable recover when it is safe; the traveler is parked, not killed or allowed to resume both copies. |
| Timeout / restart | The deadline is durable and is not reset by reconnect, host restart, or slot reuse. Reconcile journal and receipts before admitting a body or reopening the exit. Unsettled participants/loot are quarantined and recovered per documented outcome. Release/archive the lease only after current custody and awards are terminal. |

Group admission and transition identifiers must include both world lineages,
lease generation, run, roster/member, and source/destination generations.
Capture original items including nested supported contents; temporary native
refs or copied atoms are not identity. Pin a reviewed allowlist and stage
return before marking it terminal. Surviving state follows the original-snapshot
policy, not an incomplete home-moving codec. Base the durable invariants on
[transfer bridge](../../code/modules/persistence/transfer_bridge.dm),
[declared transfers](../save-declared-transfers.md), and
[one-owner custody guidance](../extraction-custody-fence-audit.md).
Reusing the incomplete home route or an unchecked character/item graph is
explicitly out of scope; missing compatible codec means fail closed.

## Implementation and verification order

| Slice | Delivery | Evidence needed before claiming it works |
| --- | --- | --- |
| 1. Immutable issue and spend foundation | Server-owned blueprint and identity contract, issuance/dig guards, provisional and commit receipts. No gameplay flag, lease activation, or account changes in the initial offline model. | Exact/mismatched original, copy/ink/reroll rejection, path/roof/floor/house variants, stopped dig, unsupported versions, two simultaneous commits, replay/crash after durable spend, invalid lease preserves the map. |
| 2. Bounded producer | Versioned seed/profile/config to validated layout, private loot socket metadata and stable output hash; publish four distinct map previews for review. | Repeatability, connected entrances/rooms, no accidental padding route, seed/profile differences, valid tile/art/type constraints, bounded dimensions and reachability. A preview is not a compiled region or BYOND gameplay. |
| 3. Origin + lease adapter | Render original as ordinary chart; connect real discovery and dig authorization, one durable mouth and no-effect feature-default. | Existing copy/UI compatibility, same-site revalidation, all resource returns on precommit failure, suspended/recovered actual interrupted slot, no changes to Gaia z. |
| 4. Cross-world custody | Solo/party ready lock, atomic admission, deadline, early exit, death interception, idempotent original restore and capped loot receipts. | Fault injection at every journal phase; crash, restart, duplicate requests, wrong lease, disconnected/not-ready member, terminal outcomes, exactly-one body/equipment and exactly-once awards. |
| 5. Acceptance | Native isolated verification and later real-client QA; explicit rollout decision separate from merge. | Exercise normal cartography, route/dig, solo and multi-person flow, timed return and recovery. Record what was and wasn't actually tested. No live testing, merge, deployment or feature activation from this draft. |

Implementation and test artifacts must never include a live save, player
identity, logs, credentials, lease key, or production map origin.

## As built

**Since 2026-12-22 a map found in play leads to a [buried site](../buried-sites.md)
instead:** a place laid in the land's own rock under the X, with no slot, no
countdown and no world of its own. The ruin worlds below are only reached by a
map made with a tier (`ruin_map_issue(loc, tier)`), and go once the buried sites
replace them.

Buried Ruins ride the [deep mines](../multi-depth-mining.md) slots instead of a
lease system of their own: a ruin is a mine record of flavor `ruin_survey`,
`ruin_expedition` or `ruin_deep` (`scripts/shard-group/mine_records.py`), held
by an expedition slot while it is open, with the mine's trip down and up, its
sleepers carried up, its spill and the store at its head.

| Piece | Where | What it does |
| --- | --- | --- |
| Treasure map | `code/modules/persistence/ruin_maps.dm` | A land's kind of the sea's [treasure map](../../code/modules/naval/treasure.dm). Found now and then (0.5%) in plain stone hand-mined on a land, at most 3 a day per land. Fixed when found: its land, its X on open ground (outdoors, nothing standing on it, 15 tiles from the edges), its tier (60% Survey, 30% Expedition, 10% Deep Reliquary) and the land's epoch. Read from afar it gives a rough bearing from the land's middle; within 20 tiles, the paces to the X. It keeps all of it through a save. |
| The dig | `ruin_map_dig` | Standing on the X with the map and a shovel in the other hand: a 30-second dig, checked again after the wait. It leaves a ruined stair at the X and uses the map up. |
| The stair | `/obj/structure/region_gate/mine_head/ruin_stair` | A mine head. The first one down is asked to confirm (tier, minutes, explored once) and asks the coordinator for the ruin (op `dig`, with the map's epoch). Later descents go down while the coordinator says the ruin is `READY`. |
| The coordinator | `tools/transfer_storage/mine_service.py` | Issues the ruin record without the wait between new mines or head spacing (the map was the scarce thing). One ruin of a land is open at a time. An explored (spent) ruin is refused for good. |
| The ruin's map | `tools/procedural_maps/ruin.py` | 40, 52 or 66 tiles across. Rooms in a grid joined by three-tile passages along a spanning tree with 0-1, 1-2 or 2-3 loops, and 1-2 narrow side doors. Survey 5-7 rooms, Expedition 8-11, Deep 12-16. Each room is shaped and dressed for a purpose from stock types (generator 2): the stair's landing, pillared hall, rotunda, storeroom, crypt with burial niches, shrine with an idol in its apse, library, collapsed hall, overgrown room, antechamber; lit sconces on the walls, patterned floors, cobwebs and fallen stone. Vault in the room furthest along the wide passages, its chest in a recess at the far end. A supply cache midway, a hidden cache in an off-route room, and in a Deep Reliquary a guarded premium cache. Skeletons guard the last 1, 2 or 3 rooms on the way to the vault (and the premium cache); a few snakes in quiet rooms. Built from the ruin's seed alone, checked before use: every room and cache reachable with every side door shut, and the way back the way in. The seed never changes, so a ruin that had to form twice is the same ruin. |
| The ruin world | `code/modules/persistence/ruin_world.dm` | A mine world (`/obj/map_metadata/nomads/mine/ruin`) with no rock to dig. Caches are sealed until first opened, then filled once from the [epoch tables](LOOT_BY_EPOCH.md) and [tier caps](EXPEDITION_TIERS.md): the draw comes from the ruin's seed and the cache's slot, never `rand`. Survey always draws the vault's ordinary prize, Expedition 60/40, Deep the featured one plus one unit of the epoch's first supply, and one more supply unit. A cache never opened gives nothing. |
| The deadline | `mine_world.dm` | 12, 20 or 30 minutes from the first character arriving, not from the world starting. Warned at 5 and 1 minutes; then the ruin falls in like a mine's timed collapse and everyone still inside is hurried up the stair with what they carry. The last one up may let it fall in at once. |
| After | `expedition_slots.py release_mine` | What was left lying in the ruin (opened caches' contents, the gear of the dead) goes to the store at the stair, take-out only. A ruin whose world ran to the end is spent: it never forms again. Once its store is empty, the stair crumbles. |
| Host | `shard_group.py` | Group option `ruins` (needs `mines`), carried to every world like `mines`. The launcher's slot row says "mine-9, buried ruin (deep reliquary), under gaia". |

Where it differs from the draft contract, for simplicity and to reuse what the
mines already do:

- No separate lease, roster lock, snapshot custody or death interception. Going
  down is an ordinary region trip, anyone may follow while the ruin is open,
  and dying there is the raid rule: the home goes back to the land and the
  gear goes to the store at the stair when the ruin falls in. Nothing is
  lost, but nothing is restored either.
- Opened, not extracted: a cache's contents are the party's once it is
  opened. Whatever is carried up stays; whatever is left comes up to the store.
- Maps are an ordinary item (not a cartography chart), and a map carried to
  another land shows none of its marks there.
- Encounters are skeleton guardians and snakes placed by the generator, not
  reviewed encounter templates.

Evidence: `tests/ruin_maps/` (generator for every tier over many seeds, the
game's loot tables against `loot-tables.json`, caps and deadlines against
`tier-profiles.json`), `tests/gaia_host/test_ruin_slots.py`,
`tests/transfer_storage/test_ruin_service.py`, and the two-world native run
`tests/ruin_trip/native_ruin.py` (see its README).
