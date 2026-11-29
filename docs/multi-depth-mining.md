# Deep mines as separate regions

Status: **design only, nothing built.** Revised 2026-11-29 at Val's direction:
small mines are their own regions (shards), the way the
[treasure maps](treasure-maps/README.md) design leases a separate Buried Ruins
world, instead of small rectangles packed onto shared levels of one world.
Reviewed against master `78f1272e`. The packed design and its Phase 1 registry
are retired (see [What happens to the Phase 1 code](#what-happens-to-the-phase-1-code)).

## Why separate regions

Every map with an underground already stacks four whole levels of unformed rock
under its surface, added on first dig and saved sparse
([underground-level.md](underground-level.md#deeper-levels)). Two gaps remain:

- Nothing goes below the fourth level. A fifth level on a land costs a whole
  native plane on a world that is already near its level budget
  ([level budget](new-z-budget.md)).
- The Americas have no underground at all, because a cave plane would double
  their cells ([americas-regions.md](americas-regions.md)). Their mining is the
  surface [mountain seams](mountain-seams.md).

Packing many small mines onto shared levels of the land's own world (the
previous plan) would have had to clip sound, light, explosions, pathfinding,
pipes, power and fluids at every rectangle edge, and every mine would cost
memory for as long as its land is up. A mine in its own world gets all of that
isolation for free: it is a different process. It costs memory only while
somebody is in it, because an empty mine is shut down to its save
([sleeps on disk](expedition-slots.md#an-empty-land-sleeps-on-disk)). Its own
world can have its own small levels, so depth is ordinary z inside it.

The cost is a world start when a cold mine is entered (about a minute for a
tiny land; a mine is smaller still) and a region trip each way, with the usual
carry limits.

## What a player sees

1. **Sink a shaft.** A mine shaft is dug where the land itself can go no
   deeper: on the deepest underground level of a land (the fourth on Gaia and
   most maps), or on the surface of a land with no underground (the Americas,
   including seam ground). It is a long timed dig with a pickaxe or shovel and
   timber for the frame, like the excavation contract
   ([underground-excavation.md](underground-excavation.md)). The finished
   shaft is a fixed shaft head with a winding cage.
2. **Go down.** Using the shaft head offers **Go down the mine**. The trip is
   an ordinary region trip through `region_gate/travel()`: the traveller is
   held ([travel hold](travel-hold.md)) while the mine wakes, and arrives in
   the landing chamber at the foot of the shaft. A pulled hand cart or mine cart
   goes with them as on a land edge ([edge-crossings.md](edge-crossings.md)).
3. **Mine.** The mine is four floors of unformed rock that form as they are
   dug, exactly like a land's underground: shovel or ant Dig "Down" opens the
   next floor. Each floor is small (proposed 96 x 96 inside a bedrock rim).
   Ore is richer the deeper the floor, by its true depth below the surface.
4. **Come up.** The cage at the landing chamber always offers **Go up**, back
   to the shaft head it came from, or the nearest safe floor within 7 tiles if
   something was built over it (the event-return rule,
   [event-regions.md](event-regions.md)). There is no other way out, and no way
   between two mines.

Anyone can use any shaft (the persistent rules: shared property is fair game).
A faction can wall in or guard its shaft head on the land like any other
structure.

## Depth and ore

A mine's floors continue below the level its shaft was sunk from:

| Shaft sunk on | Mine floors are depths |
| --- | --- |
| Surface of a land with no underground (Americas) | 1 to 4 |
| Fourth underground level (Gaia, most lands) | 5 to 8 |
| A land with fewer added levels | the next four below its deepest |

So the Americas get the same four depths every other land has, and every other
land gets four more. A shaft cannot be sunk where the land still has a level
of its own below, so a mine never duplicates depths the land already has.

Depths 1 to 4 use the existing table in `underground_ores.dm`. Depths 5 to 8
extend it the same way: copper, tin, iron and coal at factor 1, while silver,
gold, gems, diamond, uranium, cobalt, chromite, nickel, obsidian and cinnabar
keep rising (proposed 3 to 5 at depth 8), and bauxite and flint stay at 0. The
factor still multiplies `continent_ore_factor` of the **origin land**, so its
continent rates and every era gate apply in the mine as on the land: depth
makes an ore richer where it is already found, never earlier. Hot rock and
lava follow the land's volcanoes as on its deeper levels. No new ore kind is
needed; any later deep-only find is a separate decision.

Ore never refills. A worked-out mine stays worked out; players sink another
shaft somewhere else.

## Identity and records

The mine registry lives with the coordinator, beside the world chart and the
expedition slots, not in any game world:
`<root>/expeditions/mines/<id>.json`, one file per mine.

| Field | Meaning |
| --- | --- |
| `id` | Issued from a counter, never reused (`mine-12`). Never derived from a name, a z or a coordinate. |
| `origin` | Region id of the land the shaft stands in. |
| `head` | The shaft head's tile on the origin land: x, y and its logical depth. |
| `top_depth` | True depth of the mine's first floor (1 or 5 in the table above). |
| `seed`, `generator` | Formation seed and generator version, fixed when issued. |
| `created`, `last_visit` | Stamps, for parking. |
| `placed` | Slot and placement stamp while the mine is in a slot; empty while parked. |

The origin land keeps only the shaft head object, which saves its mine `id`
like any other object var. A shaft head whose mine record is missing is
refused with a clear message, never given a fresh mine: a committed identity
with no record is corruption, not a request to generate (the rule Phase 1
established, kept). A mine's saved world is its whole truth; it is never
regenerated from its seed.

## Shared slot pool with treasure maps

Mines, Buried Ruins and lands across the sea all need the same thing from the
host: a small world opened on demand, given generated content, started, put to
sleep on disk when empty, parked when the pool is full and restored later. The
[expedition slots](expedition-slots.md) already do all of that for lands. This
plan makes the pool hold any of three contents instead of building a second
one:

| Slot content | Opened by | Saves | Leaves by |
| --- | --- | --- | --- |
| `land` (today) | a ship's course | yes, a persistent land | ship, abandonment |
| `mine` (this plan) | a shaft head, on first descent or wake | yes, a persistent mine | the cage up |
| `ruin` (treasure maps) | a committed stair | the lease run only | the run's return rules |

Shared, written once: the slot record gains `content` (`land`, `mine` or
`ruin`) and a content id; `wanted/<slot>.json` names the content to open; the
`supervise` pass, `expedition-grow`, `park`, `restore`, `freeze_cold` eviction,
the placement stamp the transfer agent adopts on a new tenant
(`RegionStore.reconcile_load`) and `expedition-status`. Not shared: a ruin's
lease, deadline and snapshot custody stay in the treasure-map design. A mine
uses the ordinary region trip, so a character in a mine is an ordinary
traveller in an ordinary persistent world.

A mine world gets `config/mine.json` from the host, as a land gets
`config/expedition_land.json`: mine id, origin region, its continent and era
gates, top depth, seed, generator version and the floor size. The world reads
it through a proc on first use, never an eagerly initialised global
([global init limit](../.agents/skills/civ13-global-init-limit/SKILL.md)).

### Waking, sleeping and parking

- **Waking.** A cold mine (asleep on disk) is started from its save when
  somebody uses its shaft head or reconnects inside it. The traveller waits in
  the travel hold; the hold outlasts a cold start.
- **Sleeping.** Every mine slot has `freeze_cold`: after the idle wait (15
  minutes) with nobody there and a save newer than the last player, it is
  frozen and shut down to its save. A mine nobody is in costs disk, not memory.
- **Parking.** When every slot is busy and the pool needs one, the mine empty
  longest is parked (save moved to `<root>/expeditions/parked/mine-<id>/`).
  The next descent restores it into a free slot.
- **Never deleted.** A mine is part of a persistent world: it is never
  archived or pruned for being idle. Its saves are sparse unformed rock and a
  few dug tunnels, so a parked mine is small. Only an admin removes one, by
  hand.
- **Slots grow, never capped** (Val, 2026-11-22): a new slot is added with
  free ports when the pool is full and nothing can be parked. New slots never
  take the gateway's port; the gateway on 1714 is untouched, as are Gaia's
  lifecycle and port. Gaia never sleeps; a shaft on Gaia only wakes the mine.

### Characters, homes and death

- **Logging out in a mine.** The character sleeps there like on any land; the
  mine saves and may go cold. Reconnecting wakes it and the relay sends the
  player down, as for any region the character is in.
- **Death in a mine.** Body and gear stay in the mine, and the home goes back
  to the origin land (the raid rule, `region_home_death`). The next character
  starts there under the usual bed rule.
- **The cage is the rescue route.** It cannot be destroyed or built over. If
  the origin shaft head was destroyed or the tile is blocked, the trip up
  lands on the nearest safe floor within 7 tiles of it; if the origin land is
  down, the trip waits as any trip to a stopped region does.
- **Carrying ore up.** The ordinary trip limits apply (`REGION_TRAVEL_ITEMS_MAX`
  and the payload cap). A pulled hand cart or mine cart carries its load, so
  hauling is the way to bring a lot up; a cage that hoists a loaded cart alone
  is later work.

### Limits against shaft spam

Slots are never capped, but sinking a shaft is deliberate work:

- the long dig and its timber;
- at most one shaft head within 30 tiles of another on the same level;
- one new shaft per account every 3 hours, as for opening a new land
  (`OPEN_COOLDOWN_SECONDS`).

A shaft head that is finished but never descended issues its mine id only at
the first descent, so an abandoned dig makes no record.

## Launcher and host tools

The launcher must stay in step with every server-management feature:

- **Host tab:** a slot holding a mine shows "Mine 12 under Gaia" (origin region
  and top depth), its state (awake, asleep on disk, parked) and player count,
  like a land slot. Mines are not startable regions and have no Join link
  (`NoStartKinds`, `NoGateKinds` already cover `EXPEDITION`).
- **Mines list:** every mine record with origin, last visit and where its save
  is (slot or parked), with **Park** and **Restore** for an admin.
- **Host tool:** `shard_group.py mine-status` (the same list), plus `content`
  in `expedition-status`. `expedition-park` and `restore` take a mine id.
- **Versioning:** a launcher release with the build that first opens a mine.

## What happens to the Phase 1 code

The packed registry (`code/modules/multiz/mine_floor_registry.dm`,
`code/__defines/mine_registry.dm`, `tests/mine_floor_registry/` and its CI
baseline entry) described physical rectangles and placements on shared planes.
None of that exists in this design, and nothing ever called it. The first
build PR **removes it**. What carries over is the rules, now enforced by the
coordinator's mine records in Python: ids never reused, bounded integers and
record counts checked before use, unknown fields refused, a missing record for
an issued id is corruption, never a regeneration.

## Build phases

Each phase is its own PR, merged on local compile, tests and preflight.

| Phase | Delivers | Evidence |
| --- | --- | --- |
| 1. Shared pool | Slot `content` field and content id, `wanted` naming the content, mine records and counter, `mine-status`, park and restore by mine id, launcher rows. Removes the Phase 1 DM registry. No in-game shaft yet. | Host tests beside `tests/gaia_host/test_expedition_slots.py`: issue, never reuse, park, restore, grow, missing-record refusal, land slots unchanged. Launcher tests. |
| 2. Mine world | The mine map (landing chamber, cage, bedrock rim, four floors of unformed rock), `config/mine.json`, depth 5 to 8 ore factors, origin continent and era rates. | Native probe: floors form from the seed, ore follows the true depth and origin rates, save and reload round trip, a cold start from save. Measured memory and start time of an idle mine world on the pinned BYOND. |
| 3. Shaft and trips | Shaft dig on the deepest level or a no-underground surface, spacing and cooldown, descend and climb through `region_gate/travel()` with carts, wake hold, death and disconnect rules, blocked-head return. | Two-world native fixture: down and up with gear and a loaded cart, cold wake, death in the mine, reconnect inside, destroyed head, refused spacing and cooldown. |
| 4. Rollout | Enabled by a group config switch, default off, then on for the Persistence group. Wiki guide after merge. | Measured with players; Val turns it on. |

Treasure maps' Buried Ruins then reuse Phase 1's pool with `content: ruin`.

## Decisions for Val

Recommended answers are in bold; the plan above assumes them.

- Where a shaft can be sunk: **only where the land can go no deeper** (its
  deepest level, or the Americas surface), or also on any underground level.
- Mine size: **four floors of 96 x 96**, or larger floors.
- An idle mine: **parked and kept forever**, or archived after some months.
- Who may enter: **anyone**, or only the shaft's faction.

## Not in this plan

Diving and underwater mines, mine-to-mine tunnels, offline ore refill,
automatic ore hoists, and any change to the land's own four underground
levels. No live-server action, deployment or feature activation is part of the
design PR.
