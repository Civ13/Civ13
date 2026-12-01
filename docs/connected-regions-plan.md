# Connected regions plan

Val's goal (2026-11-06): procedurally generated regions that players can travel
between by train, foot path or other means, such as several Moon colonies that
are separate maps but one connected place. This page plans that work. The first
step, the Moon as its own world, is built
([space settlement roadmap](space-settlement-roadmap.md), `code/modules/space/moon_world.dm`).

## What exists

- **Regions** are separate DreamDaemon worlds in one shard group
  (`scripts/shard-group/shard_group.py`, at most 16), each with its own map,
  save and port. The mainland (Gaia) is where new characters start; every
  other region follows its epoch.
- **Travel** moves a character, what they wear and carry, through the transfer
  agent ([region travel](../tools/transfer_storage/README.md)). Gates are
  admin-placed; trail markers are player-built and open once an admin approves
  them; launch pads are trail markers limited to surveyed worlds.
- **Generated maps** come from `tools/procedural_maps`: a seed and preset give a
  verified bundle, `playable --skin <skin>` turns it into a region map, and
  `survey` gives the coarse map a probe flies over.
- **Party trains** run between a land's station and the shared rail yard world.

## Design

### Bodies and colonies

A *body* is a family of regions that share ground, climate and rules: Earth,
the Moon, Mars. A *colony* is one region of a body, with its own generated map
and region id. The Moon's regions are `moon`, `moon2`, `moon3` and so on; every
id starting `moon` is lunar (`survey_region_lunar`), so Moon rules (no dust, its
cold, terrain names, the 1969 epoch gate) apply to each colony without new code.
Each colony is generated from its own seed with `playable --skin moon` and gets
its own survey map, so a probe can scout it and a lander can set down on it.

Colonies are only as many as the host can keep: about 250 MB of RAM each while
awake, nothing while asleep. They sleep when empty and wake when someone
travels there, as regions already do.

### Links between regions

A link joins an edge or a point of one region to another. Three kinds, all on
the existing travel path so goods and characters move exactly as now:

1. **Foot paths (edge exits).** Walking off a marked map edge travels to the
   matching edge of the neighbouring colony. The generator reserves an exit
   strip on each linked side (no ridges, no ice) and records it in the bundle,
   and the region config lists `links` as `{"side": "E", "to": "moon2"}`. A
   generated map knows its neighbours at build time, so no admin approval is
   needed for these; they are part of the world.
2. **Rail links.** See the [physical inter-region train plan](interregion-trains-plan.md)
   for Val's 2026-11-10 direction: explore by path, establish an outpost and
   station, then move physical consists through registered map-edge routes
   via the train-only Rail Yard. The existing stationary party-train interior
   is not this transport. Group custody, save recovery and complete arrival
   clearance are prerequisites, not a destination-menu-only change.
3. **Player-built links** stay as they are: trail markers and launch pads need
   an admin's approval.

On an airless body, walking a foot path needs a sealed suit, and arriving
players appear at the far edge in the open, so links between Moon colonies are
crossed in a suit or a rover (rovers travel with their crew in a later step).

### Generation

A *body plan* file (`config/space/bodies/moon.json`) lists the colonies, their
seeds, sizes and links. One command generates every colony from it: the bundle,
the region map, the survey map and a group snippet with ports and links. Links
must be symmetric and each linked edge must have open ground; the generator
refuses a plan that breaks either rule. Because maps are seeded, regenerating a
plan reproduces the same colonies.

### Epochs and home

Colonies keep Val's rules: the Moon opens in 1969 and Mars in 2026; one home
world per account (a claimed bed keeps it, otherwise home reverts to the
mainland); and every region follows the mainland's epoch.

## Steps

1. **Done:** the Moon as its own world (`moon`), probes and landers choosing
   the Moon or Mars, epoch gates, one survey record per world in each console.
2. **Done:** the body plan, `config/space/bodies/moon.json`, and
   `python3 -m tools.space_bodies colonies --plan <plan> --out <new folder>`
   (`tools/space_bodies/colonies.py`). It generates every colony not marked
   `existing` from its seed (barren preset with its sea on the side the plan
   names, `playable --skin moon`, `survey`), writes `maps/`, `survey/`,
   `links.json` and a `group.json` of region entries (no ports), and checks
   the links on the real maps: each linked stretch needs open ground on both
   sides (at least 8 tiles and half the stretch). Links are written once and
   hold both ways, so they are always symmetric; a colony's sea may not face a
   link, and links on one edge may not overlap. `--check-only` checks the plan
   and the maps that already exist. The Moon plan joins `moon` (east) to
   `moon2`, "Mare Serenitatis", seed `moon2-1`, 200 x 200.
3. **Done:** edge exits. `code/modules/space/space_body_links.dm` reads the
   plans once and `region_edge_links()` falls back to them after
   `world_links`, so walkers, mounts, carts, bicycles, carriages and trains
   cross between colonies over linked edges as between the lands of the earth
   group. A link counts only while the colony beyond is a region of the same
   shard group, so the planned `moon2` opens nothing until it runs. Barren and
   Moon maps walk their surface, z 2 (`edge_crossing_z`).
4. **Done, by the general railway:** colony stations. Trains cross linked
   edges whole ([train edge crossing](train-edge-crossing.md)) and station
   boards plan journeys over them ([interregion trains](interregion-trains-plan.md)),
   so no colony-only party train is needed.
5. **Done:** vehicles over edge exits. Cars, trucks, tanks and rovers driven
   off a linked edge cross whole with their crew and cargo
   ([edge crossings, Vehicles](edge-crossings.md#vehicles)).
6. A second Moon colony on the live group, after Val agrees to the RAM and
   ports: run the colonies command, commit `maps/space/moon2.dmm` and
   `config/space/survey/moon2.json` with map renders, and add the `group.json`
   entry to the group.

Adding any region to the live group, or starting a new world on the host,
needs Val's approval.

Checks: `space_bodies` offline suite (`tests/space_bodies/test_colonies.py`,
which also generates two small linked colonies) and the native probe
`python3 tests/ecology_spawning/run_linux.py . tests/space_bodies/links_probe.dm`.
