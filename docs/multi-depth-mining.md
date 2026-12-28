# Deep mines as separate regions

Status: **phases 1 and 2 built (the shared slot pool, mine records and the
mine world); phase 3 partly built (the coordinator's mine service, mine heads,
trips, the entrance store, sleepers carried up and the timed and called collapse); mines stay off until the group switch
(`mines`) is turned on.** Revised 2026-11-29 at Val's direction:
small mines are their own regions (shards), and they **collapse and form
afresh** once nobody is inside, so they are a renewable source of ore that
leaves no saves behind. Nothing left lying in a mine is lost to a collapse:
it is gathered into the mine head's entrance store. They are separate regions instead of small rectangles packed onto shared levels of one world.
Reviewed against master `78f1272e`. The packed design and its Phase 1 registry
are retired (see [What happens to the Phase 1 code](#what-happens-to-the-phase-1-code)).

## Why separate regions

When this was planned, every land with an underground stacked four whole
levels of unformed rock under its surface, added on first dig and saved sparse.
Those cave levels have since been retired: a land's underground is rock storeys
([rock-storeys.md](rock-storeys.md)), and only mine worlds keep underground
levels ([underground-level.md](underground-level.md#deeper-levels)). The two
gaps the plan answered were:

- Nothing goes below the fourth level. A fifth level on a land costs a whole
  native plane on a world that is already near its level budget
  ([level budget](new-z-budget.md)).
- The Americas have no underground at all, because a cave plane would double
  their cells ([americas-regions.md](americas-regions.md)). Their mining is the
  surface [mountain seams](mountain-seams.md).

Packing many small mines onto shared levels of the land's own world (the
previous plan) would have had to clip sound, light, explosions, pathfinding,
pipes, power and fluids at every rectangle edge, and every mine would cost
memory for as long as its land is up, and every dug tunnel would stay in the
land's save for good. A mine in its own world gets all of that isolation for
free: it is a different process. It costs memory only while somebody is in it,
and once nobody is left inside it collapses: its world and save are deleted,
and the next descent forms it afresh. Its own world can have its own small
levels, so depth is ordinary z inside it.

The cost is a world start when a collapsed mine is entered (about a minute for
a tiny land; a mine is smaller still) and a region trip each way, with the
usual carry limits.

## What a player sees

1. **Open a mine.** A mine comes in one of the flavors below. Each is a long
   timed dig with a pickaxe or shovel and timber for the frame, like the
   excavation contract ([underground-excavation.md](underground-excavation.md)).
   The finished entrance is a fixed mine head: a framed pit or a shaft head with a winding cage.
2. **Go down.** Using the mine head offers **Go down the mine**. The trip is
   an ordinary region trip through `region_gate/travel()`: the traveller is
   held ([travel hold](travel-hold.md)) while the mine wakes, and arrives in
   the landing chamber inside the mine. A pulled hand cart or mine cart
   goes with them as on a land edge ([edge-crossings.md](edge-crossings.md)).
3. **Mine.** The mine's floors are unformed rock that forms as it is dug,
   exactly like a land's underground: shovel or ant Dig "Down" opens the next
   floor, down to the flavor's last one. Floors are small, inside a bedrock
   rim. Ore is richer the deeper the floor, by its true depth below the surface.
4. **Come up.** The way out at the landing chamber (a ladder, or the cage)
   always offers **Go up**, back to the mine head it came from, or the nearest safe floor within 7 tiles if
   something was built over it (the event-return rule,
   [event-regions.md](event-regions.md)). There is no other way out, and no way
   between two mines.
5. **Collect what was left.** When the mine collapses, everything left lying
   in it is gathered into the **entrance store** built into the mine head:
   anyone may take items out, nobody can put any in, and it only opens once
   the mine has collapsed. A deep shaft or drift cannot form a new mine until the
   store is empty, and a pit's head falls in with the last thing taken out, so gear dropped or forgotten (a lost connection, a full
   pack) is never lost.

Anyone can use any mine head (the persistent rules: shared property is fair
game). A faction can wall in or guard its mine head on the land like any other
structure.

## Mine flavors

Val (2026-11-29): mines come in several flavors, including surface entrances
and ones reached only from the lowest level. Every flavor is the same kind of
mine world; the flavor sets where the entrance may be dug, how many floors the
mine has, how big they are and which depths they count as.

| Flavor | Entrance dug on | Floors | Depths | Floor size | Dig |
| --- | --- | --- | --- | --- | --- |
| Pit mine | Open surface ground of any land, outside buildings and roads | 2 | 1 to 2 | 64 x 64 | Short; Stone Age tools and timber |
| Deep shaft | A gallery floor in the deepest rock storeys (storey -25 and deeper) | 4 | depths 5 to 8 | 96 x 96 | Long; a shaft head with a winding cage |
| Drift mine | Inside another mine only: dug sideways through the bedrock rim of one of its floors | 1 | the same depth as that floor | 128 x 128 | Medium; timber for the frame |

- **A pit mine** is the cheap, early flavor: it lets a group work
  its own ore near home without crowding the land's shared cave, and it
  gives lands without a cave (the Americas, and lands too big for one) shallow
  mining. Its depths are the shallow table, so copper, tin, iron, coal and
  flint, as in the land's own cave.
- **A deep shaft** is the late, rich flavor. It is sunk in the rock storeys
  (docs/rock-storeys.md, "Deep shaft") from a gallery at storey -25 or deeper,
  counts as depth 4 and gives depths 5 to 8; its head is a fitting of that
  storey, and miners come back up onto it. Before the cave levels were
  retired it was dug on a land's lowest underground level.
- **A drift mine** opens a side gallery from inside another mine (Val,
  2026-11-29): a mine floor's bedrock rim cannot be mined, so a drift dug
  through it leads to a new mine world at the same depth, with its own ore.
  Its mouth stands in rock nothing can remove. At most two drifts per floor,
  and a drift's own floor may take drifts too (the spacing rule below still
  applies). Its way back leads to the mine it was dug from.
- No flavor is dug sideways into a land's mountain. Players can mine the mountain
  around an adit away, which would leave its mouth standing in open ground
  with a mine "inside" rock that is no longer there. Entrances on a land
  go straight down, so nothing on the land can uncover what it leads to. Seam
  ground on the Americas takes a pit mine like any other open ground.
- More flavors (a flooded mine that needs pumping, a salt mine, a quarry) are
  later work; each is a row in this table and a mine-world profile.

## Depth and ore

A mine's floors count as true depths below the surface, set by its flavor
(above). A deep shaft's floors continue below the land's lowest level, so it never
duplicates depths the land already has; a pit mine is shallow by
design and sits beside the land's own cave.

Depths 1 to 4 use the existing table in `underground_ores.dm`. Depths 5 to 8
extend it the same way: copper, tin, iron and coal at factor 1, while silver,
gold, gems, diamond, uranium, cobalt, chromite, nickel, obsidian and cinnabar
keep rising (3 to 5 at depth 8), lead, saltpeter and sulphur keep their
depth 4 factor, and bauxite and flint stay at 0. The
factor still multiplies `continent_ore_factor` of the **origin land**, so its
continent rates and every era gate apply in the mine as on the land: depth
makes an ore richer where it is already found, never earlier. Hot rock and
lava follow the land's volcanoes as on its deeper levels. No new ore kind is
needed; any later deep-only find is a separate decision.

Ore never refills inside an open mine, but a mine is renewable: once it
collapses (below), its next opening forms new rock and new veins from a new
seed. A worked-out mine is left, allowed to collapse, and entered again. A pit
mine is the exception: it is worked once, and a new pit is dug instead.

### How the mine world is built (phase 2)

- **Map.** `tools/procedural_maps/mine.py` writes the slot's map: the first
  floor only, a bedrock rim around unformed rock with the 7 x 7 landing
  chamber and the way up in its middle, ringed by formed rock. The map
  metadata is `/obj/map_metadata/nomads/mine`, with the first floor as its
  compiled underground level, so its rock forms as it is dug and **Dig down**
  adds the next floor under it, down to the flavor's floor count
  (`dug_underground.dm`).
- **Rock and ore** (`code/modules/persistence/mine_world.dm`). Pockets and
  veins come from the generation's seed (`underground_seed`), so each opening
  forms new rock. A floor's ore factor uses its true depth (`top_depth` plus
  the floor) from the depth table; the origin land's continent rates apply at
  their settled values (`continent_map_id`, no phase-in), and the mine follows
  its origin land's era each time it polls it (`region_peer_epoch`). It starts
  in the Stone Age until the origin land first answers.
- **Empty and spill.** Every 30 seconds the world checks for a living
  character, online or asleep. After 10 minutes with none it gathers every
  item left in it (floors, crates, carts and the gear of the dead, as a trip
  records it) into `data/mine-spill.json` and reports `mine_empty` in its
  status. Anyone found inside again cancels the spill. A spill bigger than the
  store takes (20000 items) keeps the mine open and tells the admins; an item
  no trip can carry is buried with the mine and named in the log.
- **Carried up (phase 3, built).** A character asleep in the mine for 30
  minutes, or a body that arrived and was never taken, is carried up the
  shaft to the mine head through a hidden way up
  (`region_gate/mine_way_up/carried`), with everything it wears and carries;
  what no trip can carry stays on its tile for the entrance store. Such a body
  counts as somebody inside, so it is never spilled. If the origin land is
  down the carry is tried again every check (30 seconds), and the mine stays
  open meanwhile.
- **Falling in (phase 3, built).** A mine open 6 hours (from its generation's
  first start, kept in `data/mine-opened.json` through reloads) warns
  everyone inside 15, 5 and 1 minutes before, then falls in: everyone inside,
  awake or asleep, is carried up, and so is anyone who comes down after, and
  the world gathers its spill without the 10-minute wait. The last one
  climbing up may let it fall in behind them, which also skips that wait.

## Identity and records

The mine registry lives with the coordinator, beside the world chart and the
expedition slots, not in any game world:
`<root>/expeditions/mines/<id>.json`, one file per mine.

| Field | Meaning |
| --- | --- |
| `id` | Issued from a counter, never reused (`mine-12`). Never derived from a name, a z or a coordinate. |
| `origin` | Region id of the land the mine head stands in; for a drift, the land its parent mine hangs from. |
| `origin_map` | That land's map id (`NOMADS_GAIA`): the continent whose rates the mine mines at. A drift takes its parent's. |
| `parent` | For a drift, the mine id it was dug from (its head is a tile in that mine); empty otherwise. |
| `flavor` | `pit`, `deep` or `drift`: fixes floors, floor size and depths. |
| `head` | The mine head's tile on the origin land: x, y and its logical depth. |
| `top_depth` | True depth of the mine's first floor (from the flavor table). |
| `seed`, `generator` | The current generation's formation seed and generator version. |
| `generation` | How many times the mine has formed: 0 when issued, one more each opening after a collapse. Never goes back. |
| `created`, `last_visit` | Stamps. |
| `store` | The entrance store: empty (`null`), or the generation whose loose items it holds, how many, and since when. While it holds anything the mine cannot form again. |

What the store holds is `<root>/expeditions/mines/stores/<id>.json`, kept only
while it holds anything: each item is the game's own item record, which the
host keeps as it is.

The slot world's `config/mine.json` adds `placed`, the slot and placement
stamp its transfer agent adopts on a new tenant.

The origin land keeps only the mine head object, which saves its mine `id`
like any other object var. A mine head whose mine record is missing is
refused with a clear message, never given a fresh mine: a committed identity
with no record is corruption, not a request to generate (the rule Phase 1
established, kept). While a mine is open its saved world is its whole truth: a
restart or crash reloads that save, never a fresh formation, so nobody inside
is lost. Only a collapse ends a generation.

## Shared slot pool with lands

Mines and lands across the sea both need the same thing from the
host: a small world opened on demand, given generated content, started, put to
sleep when empty and given up again. The [expedition slots](expedition-slots.md)
already do that for lands. This plan makes the pool hold either
instead of building a second one:

| Slot content | Opened by | Saves | Leaves by |
| --- | --- | --- | --- |
| `land` (today) | a ship's course | yes, a persistent land | ship, abandonment |
| `mine` (this plan) | a mine head, on the first descent after a collapse | while open; deleted when it collapses | the way up |

Shared, written once: the slot record gains `content` (`land` or
`mine`) and a content id; `wanted/<slot>.json` names the content to open; the
`supervise` pass, `expedition-grow`, `freeze_cold` eviction, the placement stamp the transfer agent adopts on a new tenant
(`RegionStore.reconcile_load`) and `expedition-status`. Not shared: lands
alone are parked and restored. A mine uses the ordinary region trip, so a
character in a mine is an ordinary traveller in a world that saves while it is
open.

A mine world gets `config/mine.json` from the host, as a land gets
`config/expedition_land.json`: mine id, origin region, its continent and era
gates, top depth, seed, generator version and the floor size. The world reads
it through a proc on first use, never an eagerly initialised global
([global init limit](../.agents/skills/civ13-global-init-limit/SKILL.md)).

### Opening, sleeping and collapsing

- **Opening.** A collapsed mine (no slot holds it) is formed afresh when
  somebody uses its mine head: the host gives a free slot the mine's next
  generation, compiles and starts it. While its entrance store holds anything,
  the head says to empty it first and the host refuses to form the mine. The traveller waits in the travel hold;
  the hold outlasts a start.
- **While open it saves** like any land, at least every 4 hours and on every
  trip, so a restart or crash keeps everyone inside. An empty mine may sleep
  in memory or on disk (`freeze_cold`) as any slot does; while anybody's
  character is inside, it never collapses.
- **Collapsing.** The mine world reports `mine_empty` in its status once no
  living character, online or asleep, is inside. The host then stops the slot,
  deletes its world and save and frees the slot; the mine record stays with its
  generation count. A collapse needs that report: the host never collapses a
  mine on its own judgement, and a park or abandon wish for a mine slot is
  dropped. By hand, `mine-release` is refused until the world has said so.
- **When the world calls it empty:** after the last character has left and
  10 minutes pass with nobody coming back down, or at once after a timed or
  called collapse. Dead bodies, a guest's body (no account, so it cannot
  travel: its gear is gathered like the dead's) and loose items do not keep a
  mine open. A mine turns guests away when they connect, and the world gathers its spill only with nobody
  connected. Any admission voids a gathered spill before the newcomer can
  change anything, and a spill gathered while somebody came in is dropped.
- **Collapse while occupied.** A mine also collapses when it has been open 6
  hours, or when the last one climbing the way up lets it fall in behind
  them (only once they are up). The timed collapse warns everyone
  inside at 15, 5 and 1 minutes, then brings every living character up (below)
  before it reports empty.
- **A mine waits for its drifts.** A mine's world counts only those inside
  itself, not anyone down a drift dug from it. So the host never collapses a mine
  while a slot holds one of its drifts (`open_drifts` in `expedition_slots.py`),
  and shows it as not empty meanwhile, so travellers can still come through it.
  Once the drift collapses and frees its slot, the parent goes on its next pass.
- **Nothing loose is lost.** Before the world reports `mine_empty`, it
  gathers every item not worn or carried by a living character (on the
  floors, in crates, carts and other containers built inside, and the gear of
  any dead body) into its spill, `data/mine-spill.json`, after its last save.
  The collapse moves the spill into the mine's entrance store before it
  deletes anything; a world that saved but handed over no spill, or a spill
  for another mine or generation, keeps its save and is not collapsed. A
  spill moved twice (a collapse retried) is stored once.
- **The entrance store.** Built into the mine head on the origin land, not a
  separate object to place or break. It shows what it holds, lets anyone take
  items out, never takes items in, and opens only while the mine is collapsed
  (so it is always empty while the mine is open). The origin land reports
  when it is empty; only then may the mine form again. What a collapse does
  lose is the dug rock and tunnels.
- **No clutter.** Nothing of a collapsed mine is kept but its small record
  and, until players empty it, its entrance store: no parked folder, archive
  or save. Slots grow on demand and are never capped
  (Val, 2026-11-22); new slots never take the gateway's port, and the gateway
  on 1714, Gaia's lifecycle and its port are untouched. Gaia never sleeps; a
  mine head on Gaia only opens the mine.

### Characters, homes and death

- **Logging out in a mine.** The character sleeps there like on any land, and
  the mine stays open and saved while it does. A character still asleep inside
  after 30 minutes (placeholder) is brought up to the mine head as an offline
  character with everything it wears and carries, so the mine can collapse.
  Reconnecting before then wakes the mine and the relay sends the player down;
  afterwards they wake beside the mine head on the origin land.
- **Brought up, never removed.** Whenever a mine must empty (a timed collapse,
  a long sleeper), every living character inside goes up the ordinary way,
  online or not, with what they wear and carry. Nobody is ever left inside a
  mine that collapses: the persistent rule that no action may remove a player
  from the game. If the origin land is down, the mine waits open until it is
  back.
- **Death in a mine.** Body and gear stay in the mine while it is open (the
  gear goes to the entrance store when it collapses), and the home goes back
  to the origin land (the raid rule, `region_home_death`). The next character
  starts there under the usual bed rule.
- **The way up is the rescue route.** It cannot be destroyed or built over. If
  the origin mine head was destroyed or the tile is blocked, the trip up
  lands on the nearest safe floor within 7 tiles of it; if the origin land is
  down, the trip waits as any trip to a stopped region does.
- **Carrying ore up.** The ordinary trip limits apply (`REGION_TRAVEL_ITEMS_MAX`
  and the payload cap). A pulled hand cart or mine cart carries its load, so
  hauling is the way to bring a lot up; a cage that hoists a loaded cart alone
  is later work.

### Limits against mine spam

Slots are never capped, but opening a mine is deliberate work:

- the timed dig and its timber;
- at most one mine head within 30 tiles of another on the same level (pit
  mines, being small, within 15);
- one new mine per account every 3 hours, as for opening a new land
  (`OPEN_COOLDOWN_SECONDS`).

**A pit mine is worked once** (Val, 2026-12-28). A pit that has fallen in never
opens again. Its head stays while its entrance store (or that of a drift dug
from it) holds anything, and is removed with the last thing taken out, or on the
next touch when nothing was left. A pit whose world never came up has not fallen
in and can be asked for again. The head tells the two apart by `destination`,
which it sets once the mine's world was `READY`. The coordinator no longer keeps
new heads away from a fallen pit whose store is empty. Deep shafts and drifts
form afresh as before.

A mine head that is finished but never entered issues its mine id only at the
first descent, so an abandoned dig makes no record.

### Mine heads and trips (phase 3, built)

Nothing of this runs until the host turns on the group option `mines` (group
JSON, default off; `shard_region.json` carries it to every world as
`shard_group.mines`). `setup` writes it, and so does `config-apply`, which works
while the regions run; each world reads it when it next starts. Then (`code/modules/persistence/mine_heads.dm`):

- **Digging a head.** Dig > Tunnel with a shovel offers "Mine head" where a
  flavor allows: a pit mine on the open surface, a deep shaft on the land's
  lowest dug level (its floors must end by depth 8), and in a mine world a
  drift beside the bedrock rim of a floor. In the rock storeys a pickaxe in
  hand on a gallery floor at storey -25 or deeper offers a deep shaft instead
  of cutting steps (spacing there counts only heads of the same depth). Lands across the sea hold none. It
  takes 10 wood planks in hand and a minute's dig (strength and crafting
  shorten it), a clear diggable floor, and at least 30 tiles from any other
  head on the level (15 between pits). The head is a region gate that never
  burns or blows up, and keeps its flavor and mine through a save.
- **The first descent** asks the coordinator to dig the mine (op `dig`), after
  saying the mine is its own world that falls in (a pit for good, the others
  to form afresh), and the
  three-hour wait between new mines. The head keeps the mine id it is given.
  A later descent asks it to open the mine (op `open`) when the mine has no
  world or could not form. Each ask waits up to 40 seconds for its outcome and
  drops it once told.
- **Going down** is an ordinary region trip (travel hold, wake of a sleeping
  slot, everything worn and carried), allowed only once the coordinator says
  the mine is `READY`, to its slot. Until then the head says the mine is being
  opened, is falling in, or that its entrance store still holds something.
  The base trail refuses expedition slots unless the gate says
  `expedition_trip()` (a crossing ship, a mine head or a way up).
- **Arriving** in the mine world is at the way up, the only gate there.
- **The way up** (`mine_way_up`, now a region gate) leads to the origin land,
  or for a drift to the mine it was dug from while that mine is up. It takes
  hurt travellers too and cannot be destroyed. Coming up arrives at the mine's
  head, or the nearest safe floor within 7 tiles of it (of where the record
  says it stood, if the head is gone); a drift's travellers coming out on the
  land arrive at its parent's head.
- **Death in a mine** sends the home back to the land the mine hangs from, as
  the raid rule does (`region_home_death`).

Carts and pulled loads do not ride the shaft yet (a trip still refuses
pulling). The called collapse is made at the way up by the last one out,
rather than at the head, since only the mine's own world knows who is inside.

### The entrance store (phase 3, built)

A collapse moves what was left lying in the mine into its store record
(phase 1). The store is built into the land mine head the mine's chain hangs
from: a drift's store sits at the surface head, not the drift mouth inside
another mine, and that head lists each mine's store apart.

- **Delivery.** Each pass, the coordinator tells a land's agent which stores
  it keeps (`mine_stores_keep` on `/homes`) and reads which it holds whole
  (`mine_stores`, as `generation/items`). A store the agent lacks is sent with
  `/mine/store/put` in parts of at most 1,000 things or 600 KiB, so no request
  nears the agent's 1 MiB limit; one already held is never sent again. The
  agent drops a store the coordinator no longer keeps. A land's `/mines` shows
  every drift with a store under its heads, and the mines up to its head.
- **At the head.** Touching the head fetches a store of a generation it has
  not taken in (`/mine/store`) and saves it on the head (`store_json`), adding
  it to any leftovers of an earlier generation. While it holds anything the
  head offers it first: take one thing, take everything (laid at the head), or
  climb down when the mine is open. Players only take things out; nothing is
  put in from the world. A take is checked again after the menu, so two
  players never take the same thing.
- **Emptied.** Once a mine's store is taken out to the last thing the head
  asks `emptied` with that generation, and forgets the store only once the
  coordinator answers. Until then the coordinator keeps its copy, and the
  mine cannot form again, so a crash before the head saved gives the store
  back rather than losing it, and the agent drops it the same pass the
  coordinator forgets it. A thing that cannot be made any more (a removed
  type) is logged and dropped.

### How a land asks for a mine (phase 3, built)

The coordinator decides mines, as it decides the world chart's lands, in
`tools/transfer_storage/mine_service.py`. A world queues an ask with its
transfer agent (`/mine/request`) and reads the answer with `/mines` after the
next pass (`/mine/seen` drops an outcome it has told):

- `dig`: a new mine, at the first descent through a finished head. It names
  the flavor, the head (x, y and the depth of the level it stands on), the
  first floor's depth and the land's map id; a drift names the mine it is dug
  from instead of a map id, and only the world holding that mine may dig it.
  The coordinator checks the cooldown and the spacing against every mine of
  that land (or every drift of that mine) on the same level, issues the
  record (`mine_records.issue`, which keeps the flavor's depth rules) and
  opens it.
- `open`: a mine already dug, from the land its head stands on. A mine with
  a world already, or one forming, is left as it is. One whose entrance store
  holds anything is refused with how much is left in it.
- `emptied`: the origin land's entrance store was emptied of that
  generation's spill (`mine_records.store_emptied`).

Opening takes a free slot through the chart (`WorldChart.take_slot`), so lands
and mines share the pool: with none free it waits for a land being cleared or
parked, or asks the host for one more slot, and says to try again in a few
minutes. It writes `wanted/<slot>.json` naming the mine, and the host forms it
there (phase 1). Each outcome names the mine (a new mine's id) and, when
refused, why; the coordinator keeps it until the agent drops the ask, so a lost
answer is sent again and never decided twice.

Every world's `/mines` lists the mines whose heads stand in it (a land's own;
a mine world's own and its drifts) with flavor, head, floors, generation,
entrance store (generation and item count, or none) and trip. The trip is the
coordinator's word on the mine's world: `ASSIGNED` (forming), `READY` (its
slot is up: trips go there), `CLOSING` (nobody inside, the host is collapsing
it) or `REFUSED` (it could not form: why; kept 6 hours). A collapsed mine has
no trip. A failed wish naming a mine is the mine service's to read and clear;
the chart leaves it alone.

## Launcher and host tools

The launcher must stay in step with every server-management feature:

- **Host tab (built, 1.5.54):** a slot holding a mine says so, for example
  "mine-12, deep shaft, depths 5-8, under gaia", beside its state and player
  count like a land slot. Mines are not startable regions and have no Join
  link (`NoStartKinds`, `NoGateKinds` already cover `EXPEDITION`).
- **Host tool (built):** `shard_group.py mine-status` (every mine and the slot
  holding it, or collapsed), `mine-issue`, `mine-give` and `mine-release`, and
  `content` and the mine in `expedition-status`.
- **Later:** a mines list in the launcher, once mines open in game.

## What happens to the Phase 1 code

The packed registry (`code/modules/multiz/mine_floor_registry.dm`,
`code/__defines/mine_registry.dm`, `tests/mine_floor_registry/` and its CI
baseline entry) described physical rectangles and placements on shared planes.
None of that exists in this design, and nothing ever called it, so phase 1
removed it. What carries over is the rules, now enforced by the
coordinator's mine records in Python: ids never reused, bounded integers and
record counts checked before use, unknown fields refused, a missing record for
an issued id is corruption, never a regeneration.

## Build phases

Each phase is its own PR, merged on local compile, tests and preflight.

| Phase | Delivers | Evidence |
| --- | --- | --- |
| 1. Shared pool (built) | Slot state `MINE` and content, `wanted` naming a mine, mine records with generations, `mine-status`, give and collapse (release) by mine id, the collapse only on the world's `mine_empty` report, the entrance store record (a collapse moves the world's spill into it; a mine with a full store never forms), launcher rows. Removes the Phase 1 DM registry. No in-game entrance yet. | `tests/gaia_host/test_mine_slots.py` beside `test_expedition_slots.py`: issue, never reuse, flavors, new seed per generation, collapse deletes the save, no collapse without the report, a saved world with no spill keeps its save, the store blocks the next generation until emptied, land slots unchanged. Launcher tests. |
| 2. Mine world (built) | The mine map (landing chamber, way out, bedrock rim, unformed rock floors per flavor profile), `config/mine.json` with the flavor and generation, depth 5 to 8 ore factors, origin continent and era rates, `mine_empty` in the world status, gathering the spill before it. | Native probe: floors form from the seed, a new seed forms different veins, ore follows the true depth and origin rates, save and reload round trip while open, every loose item (floor, crate, cart, dead body) in the spill. Measured memory and start time of an idle mine world on the pinned BYOND. |
| 3. Entrances, trips and collapse | The coordinator's mine service (built: dig and open asks, slots shared with lands, trips and the `/mines` list). Mine heads, descent and the way up, death and the group switch (built). The entrance store at the head (built). Sleepers carried up, the timed collapse with warnings and the called collapse (built). Pit, deep-shaft and drift digs with their placement rules, spacing and cooldown, descend and climb through `region_gate/travel()` with carts, wake hold, death and disconnect rules, blocked-head return, the timed and called collapse with warnings, the entrance store at the head (take out only, open only while collapsed, reports when empty), bringing every character up (online, asleep, long sleepers). | Two-world native fixture: down and up with gear and a loaded cart, death in the mine, reconnect inside, a sleeper brought up offline, a timed collapse with three players inside (all arrive with their gear), destroyed head, refused spacing and cooldown, a reopened mine with new rock, items left on a floor taken from the entrance store, a head refusing a new mine until its store is empty. |
| 4. Rollout | Enabled by a group config switch, default off, then on for the Persistence group. Wiki guide after merge. | Measured with players; Val turns it on. |

Treasure maps once led to ruin worlds in this pool. They now lead to
[buried sites](buried-sites.md) in the land's own rock, which need no slot.

## Decisions for Val

Recommended answers are in bold; the plan above assumes them.

- The flavors: **pit mine, deep shaft and drift as in the table**, or different
  floor counts and sizes.
- Whether pit mines need any era or tool beyond a shovel and timber: **no**.
- When an open mine collapses: **when empty for 10 minutes, after 6 hours
  open (everyone brought up), or when called at the head with nobody inside**,
  or other times.
- A sleeper inside: **brought up after 30 minutes asleep**, or a different wait.
- Who may enter: **anyone**, or only the faction that dug it.
- A dead body when its mine collapses: **its gear goes to the entrance store
  and the body is buried with the mine** (the character's home is already back
  on the origin land), or the body is laid out at the mine head.
- A drift mine's entrance store: **at the land mine head its chain hangs from,
  one compartment per mine**, since a drift's own head is inside another mine.

## Not in this plan

Diving and underwater mines, mine-to-mine tunnels, ore refill inside an open mine,
automatic ore hoists, and any change to the land's own four underground
levels. No live-server action, deployment or feature activation is part of the
design PR.
