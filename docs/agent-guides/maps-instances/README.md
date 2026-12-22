# Maps instances: scoped agent notes

Read only the entries relevant to the paths or behavior being changed.
Code paths and commands below are relative to the repository root unless
shown as Markdown links. These dated notes preserve subsystem contracts
and historical evidence; they are not a task-wide completion checklist.
Use the [PR completion skill](../../../.agents/skills/civ13-pr-completion/SKILL.md) for the finish line.

Explicit restrictions on live actions, held runners, credentials and feature
activation still apply to those actions. Missing native, graphical or
save/load evidence belongs in the report and never blocks a source fix.
Do not turn an evidence limitation into a new approval requirement.

<!-- Offline procedural geography -->
`tools/procedural_maps` generates new offline IR/DMM/sidecar bundles only.
Run `python3 -I -B tests/procedural_maps/run.py --historical-catalog-root <v1-checkout> --intermediate-catalog-root <v2-checkout> --v3-catalog-root <v3-checkout>`
with a verified interpreter. Current export uses declaration-only catalog /4;
keep the whole-file pins of /1-/3 for their bundles. Keep source pins, versioned configs, graph/raster invariants and old golden hashes.
OCEANIC schema 3 has separate island/lake/sea and ship-clearance rules; preserve
its per-island starts and bounded fresh/coast routes. Do not silently substitute
surface edge-inlet rivers for deferred island river endpoints or cavern generation.
Abstract supplies and the frozen resource proposal are not native playability;
no live map, saved world or native engine is read/applied/launched by this tool.

<!-- Finite authored indoor preparation -->
`tools/liminal_maps` assembles/validates original indoor topology and exports
static or escape-bound DMMs; run the explicit `tests/liminal_maps/run.py` offline
suite and the `tests/liminal_mode/probe.dm` native probe. Preserve catalog/helper
pins, typed sockets, clearance/progression guards and design docs. The Liminal
Facility round (MAP_LIMINAL_FACILITY, _2 and _3; maps in `maps/liminal`, written by
`python3 -m tools.liminal_maps ready`) is reachable only with one of them as the
selected map; no vote or map list offers them. Do not reuse the Lights
Out constructor or its poll-count timer. Slice 5 (lights, one echofiend threat,
indoor sound) was booted natively without a client; attacks, what clients see
and hear, and group play are unproven (slice 6). To boot an export, swap the
selected map like `tests/liminal_maps/native_compile.py` and drive it with
agent control (`character_spawn` with job "Facility Surveyor"). Keep
third-party asset ports separately reviewed.

<!-- 2026-10-27: liminal static visual proposal -->
Version-1 docs/liminal/ROOM-PREVIEWS.md images are rejected historical evidence,
not accepted layouts. RENDERER-FIDELITY-STUDY.md separates source-backed wall
junction/door state and semantic furnishing audits from catalog redesign. Do not
stretch a single-tile door across a three-cell socket or treat every dense prop
as a partition/machine. Generic computer ibm_off and officechair_dark_over are
absent in their DMIs at the audited source; do not invent their pixels.

<!-- 2026-10-27: disabled Backrooms expedition foundation -->
`docs/backrooms-expedition` separates powered colonization from finite escape.
`gateway_core.dm` contains uninstantiated finite-charge/lifecycle/identity datums,
not a teleporter or world-save adapter. Template hashes never replace mutable
instance identity. `tests/backrooms_gateway` projects pure source guards offline
and prepares native savefile/lifecycle assertions without launching. Native runs
require the bounded plan review; compilation does not prove movement or rescue.
Use the console `dm.exe`, not the GUI `dreammaker.exe`, for Windows compilation.


## Map review on pull requests

The `Map review` workflow runs `scripts/map_review.py` on pull requests that
change a `.dmm`. It installs the pinned compiler only to read the type tree
(`DreamMaker -o`; no game code runs) and uses byond-devtools (pinned in the
workflow) to list changed tiles per level, draw a before | after | changed
tiles picture for each changed level (at most 64x64 tiles around the changes)
and list unknown types and undefined vars the change adds. The list goes to the
job summary and the pictures to the `map-review` artifact. It fails only when a
map at head cannot be read. Locally, with head checked out:
`python3 scripts/map_review.py --base origin/master --devtools <byond-devtools checkout> --byond <BYOND bin> --out map-review`.

`tests/map_review/test_map_review.py` runs both reviews on a tiny git repository
and checks the git and summary logic offline. `tests/map_review/devtools_review.py`
runs the same repository through the real tools; it needs `node` and
`BYOND_DEVTOOLS`, plus `BYOND_BIN` for map pictures and lint. The map-review and
sprite-review workflows run it before reviewing a pull request:
`BYOND_DEVTOOLS=<checkout> BYOND_BIN=<BYOND bin> python3 -B -m unittest tests/map_review/devtools_review.py`.

## Maps

<!-- 2026-11-05: map merge drivers, UpdatePaths and maplint -->
`python3 scripts/maplint.py --changed origin/master` lints edited maps (parse,
conflict markers, turf/area order); the `map_tools` offline suite lints every
map whenever one changes. Rename types across maps with
`tools/UpdatePaths/Update_Paths.sh <rules.txt>`; it rewrites only maps that use
the old path. The `.dmm`/`.dmi` merge drivers and pre-commit hook are opt-in
(`tools/hooks/install.sh` or `Install.bat`, packages in
`tools/hooks/requirements.txt`) and keep each map's DMM or TGM format.
Generated maps with their own validators (Dagger, Liminal, safehouse) still
run those validators; maplint is the shared floor, not a replacement.

<!-- 2026-10-18: centralized level admission -->
Dynamic z growth must reserve its complete target through world_z_budget before
the first native resize. The uncalibrated hard ceiling is 1,400,000 total grid cells,
with at most four roof-added planes (a map opts in with `building_levels`) and lower-only host settings. Production additionally
refuses new growth as UNMEASURED until a calibrated memory/headroom profile is
reviewed; configuration cannot bypass this. Isolated tests select a tests-only
subclass, never a production opt-out. This is not an OOM guarantee. Overcap saved expansion holds before mutation and blocks
later save overwrite. See docs/new-z-budget.md and tests/new_z_budget/prepare.py;
source preparation does not establish native acceptance.

- Maps use lowercase names with `_` for spaces.
- WIP maps go in `maps/WIP/`.
- No second z-levels unless same size as main level.
- Map backups should use Git, not saved copies in the repo.

### DMM format rules

<!-- 2026-10-16: standalone map constants -->
- Emit literal DMM overrides such as `locked = 1`, not DM macros such as `TRUE`.
  MapDiffBot's standalone map reader rejects unresolved variables in map values.

- All tile keys within a map **must be the same length** (all 2-char or all 1-char). Mixing breaks BYOND's parser.
- Every grid row must have exactly `world.maxx` tile keys. Different row widths cause load failures.
- Grid rows in the file are ordered top-to-bottom (Y=maxy first, Y=1 last).
- `(1,1,1)` is the bottom-left tile of the map.
- Tile definitions can layer multiple atoms: `(/obj/foo, /turf/floor/bar, /area/baz)`. Objects are listed before the turf, turf before area. The first element is rendered on top.
- Vars on objects use `{var = value}` syntax within tile defs: `(/obj/foo{tube_id = 3}, ...)`. Multiple vars separated by `;`.
- Object placement: to put an object on a floor tile, define a new tile key that includes the object + the floor turf + the area, then use that key in the grid at the desired position.

### Map metadata

<!-- 2026-10-27: coded minimap grid boundaries -->
get_coded_loc uses one-based tiles with fixed 22x22 default, 15x10 campaign and
40x40 Falcon cells. CAMPAIGN_MAP_LIST_MAPID_OR starts with a bare map constant;
its comparison-prefix callers differ from standalone Boolean callers. Keep the
grid's explicit ID selection local rather than globally changing that macro.
tests/aotd_map/test_coded_loc.py projects the helper offline; it is not native
HUD acceptance. Campaign DMM extents exceed the legacy ten-row/column frame;
this correction preserves those cell sizes rather than rescaling their maps.

<!-- 2026-10-24: optional geographic elevation -->
Elevation is a bounded coordinate profile on map metadata, independent of native
areas/turf identity and climate. `get_elevation(atom)` defaults to 0 metres; it
does not alter temperature or precipitation. The optional round.json snapshot
is validated before mutation and installed before replacement constructors;
missing legacy snapshots restore flat zero, overriding newer author defaults.
See docs/elevation.md and tests/elevation. Native fixture preparation does not
establish native acceptance; run only under the repository's normal
authorization/admission rules.

<!-- 2026-10-24: save-to-map design boundary -->
`tools/save_to_map` is a synthetic static-source validator/writer/reporting proof,
not a native save converter. Its exact-type policy must not imply broad coverage.
`docs/save-to-map-export.md` describes the broader design and remaining limits.
Saves lack a complete area membership grid and startup landmarks can self-delete;
require pinned source topology/spawn provenance rather than guessing from saves.
DMM Suite comments describe writing, but this checkout includes only its reader
and utilities. Never export changed vars wholesale or reconstruct a game to
extract map source. The accompanying examples are synthetic, not native evidence.

- Each map has a `/obj/map_metadata` subtype that handles game mode logic.
- The metadata object is placed in the DMM at a consistent position (conventionally `(1,1,1)`) on any turf.
- `New()` on the base `/obj/map_metadata` sets `map = src`, clears icon, copies faction lists, and starts background timers.
- Subtypes override `New()` to call `..()` then do map-specific init (spawning datums, registering turfs, etc.).
- `update_win_condition()` drives round-end logic (checked every tick).
- Map IDs are defined as `#define MAP_XXX "XXX"` in `code/__defines/maps.dm`.
- The metadata `.dm` file must be `#include`d in `civ13.dme` **after** any defines it references.
- Win conditions: call `world << "<font>..."` for announcements, set `game_over = TRUE` and `ticker.finished = TRUE` to end the round.

### Player spawning

<!-- 2026-10-17: lobby dispatch diagnosis -->
The private own-Host snapshot reports bounded own-client and current-lobby Join entry/phase
codes. Compiled verb visibility and a successful client menu action do not prove
server dispatch; require the entry counter or a real human spawn. The cache is
excluded from custom saves. Lobby phase disappears on mob replacement; the small
client entry cache survives that transfer. The client-owned Join command forwards
only its own invoking current lobby mob into the existing admission handler.

<!-- 2026-10-17: invisible lobby verb accessibility -->
Lobby mobs have invisibility 101. Native lobby verbs must explicitly use
`set invisibility = 0`: BYOND otherwise inherits source invisibility for command
accessibility, even when a native menu item is visible. Preserve mob invisibility
and player vision; verify actual connected-client invocation.

<!-- 2026-10-16: restored occupation capacity -->
Active saved-round restoration skips fresh setup/autobalance. Initialize job
position limits separately via `job_master.initialize_position_limits()` in
current and owned-legacy restores; do not rerun faction/squad/map setup or reset
current occupancy. The world-save round-state fixture extracts the actual
fresh-join availability/assignment gates; its `jobs` omission control must fail.

- Jobs define `spawn_location = "JoinLateXXX"` (a string key).
- Maps place `/obj/effect/landmark{name = "JoinLateXXX"}` objects in the DMM at spawn turfs.
- At load time, `/obj/effect/landmark/New()` stores the turf in `latejoin_turfs[name]` (global assoc list), then `qdel(self)`.
- `job_controller.relocate()` picks a random turf from `latejoin_turfs[spawn_location]` and sets `H.loc = spawnpoint`.
- A mob-level `job_spawn_location` var overrides the job-level value if set.
- Fallback if no landmark found: `locate(48,50,1)` (hardcoded).

### Map object placement (codebase-specific)

- Existing maps place objects directly in DMM tile definitions (not spawned in code).
- `/obj/effect/landmark` tiles get `qdel(self)` after registering - they're invisible after load.
- Object tiles stack: `(/obj/chair, /turf/floor, /area/room)` puts a chair on the floor.
- Console/machinery objects use `density = TRUE` and `anchored = TRUE` - they block movement.
- For maps with many objects, define tile keys systematically (e.g., "oa", "ob", "oc"...) to keep things manageable.

<!-- 2026-10-20: extraction instance collateral -->
The historical extraction instance fixture at b717ad2a6 shared registry state
across assertions. Its overlap/generation mutants caused downstream failures as well as
their named targets. Run 39140469088 preserves complete native results; keep its
failed verdict intact. Explaining collateral is not approval to weaken the
single-target oracle. See docs/extraction-instance-contract.md.

<!-- 2026-11-05: inactive Extraction party safehouse template -->
`maps/WIP/extraction_safehouse.*` is the standalone `safehouse` instance template
(two decks, no berths), generated by `tests/safehouse_map/build_map.py`; change
the generator and regenerate. Its account markers sit beyond the production
four-tile binding radius on purpose; activation needs instance-identity binding.
The `safehouse_map` offline suite is registered in ci_baseline/select-ci; the
compile harness swaps the marked `BEGIN_SELECTED_MAP` block, not a single
include. See docs/extraction-safehouse-map.md.

<!-- 2026-11-05: Hauler raid target train and compile harness -->
`maps/WIP/dagger_raid_train.*` is the Dagger's raid target (one 24 x 200 train,
six tiered sections, breach doors only, two Dagger berths), generated by
`tests/dagger_map/build_raid_train.py`; see docs/dagger-raid-train.md. The
compile harness swaps the marked `BEGIN_SELECTED_MAP` block (the DME has three
map includes) and reads the pinned compiler version; `--map home|raid` selects
the draft. The static workflow and the `dagger_map_compile` step cover both.

<!-- 2026-10-19: inactive Dagger compilation -->
`tests/dagger_map/compile_map.py` compiles the inactive DMM with production types
in a disposable root-local DME, plus a missing-type diagnostic control. CI's
`dagger_map_compile` opt-in retains exact-head logs. No game starts; successful
compilation is not controller, instancing, protection or gameplay acceptance.


<!-- 2026-11-04: Crossroads Mall raid and loot test range -->
`maps/EFT/crossroads_mall.dmm` is generated by `tests/crossroads_mall/build.py`
(EFT Factory mode, one 160x150 level, never in a vote rotation). Its locked north
range holds one `/obj/effect/crossroads_loot_pad` per concrete `/obj/random` and
lootdrop table; the offline suite fails when a table has no pad. Change the
generator and regenerate rather than editing the DMM. See docs/crossroads-mall.md.

## Mall-specific extraction source notes

<!-- 2026-10-12: extraction map parser compatibility -->
- Emit numeric `0`/`1` for DMM boolean assignments. BYOND accepts `FALSE`/`TRUE`
  in maps, but MapDiffBot2 rejects variable references in tile definitions.
- Extraction container keys explicitly inherit `/obj/item`, despite their path
  beneath `/obj/item/weapon/key`, to exclude generic keyslot and closet re-keying.

<!-- 2026-10-12: fixed extraction scenery -->
Native furniture can yield materials through damage and direct deconstruction
callbacks even when generic disassembly is disabled. Mall raid placements use
map-only variants in `extraction/mall.dm`; the generator preserves native atoms
on protected home/hub floors. Keep the offline fixture catalog and compiled
`mall_fixture_dressing_probe()` aligned when adding furnishings. A compiled
probe is not evidence that its native tool/damage checks have executed.

## Train Raid

[Train Raid](../../train-raid-mode.md) is the playable round mode built from
the two Dagger map studies. `tests/train_raid/build.py` composes the Hauler
station with a shuttle docked in each berth; regenerate after any change to
either study's generator. The `train_raid` offline suite checks the map, and
`tests/train_raid/native_probe.py` runs the round flow headless.

## Americas regions

[The Americas regions](../../americas-regions.md) are the two large generated
Nomads continents (`northamerica`, `southamerica`). Players walk between them
over the shared map edge at the isthmus (`edge_crossings`,
`code/modules/persistence/region_edge.dm`); nothing stands on the map for it.
Europe-Asia and the legacy Desert-Jungle seam use the same edge crossings, with
several stretches per edge and a surface level per map ([edge-crossings.md](../../edge-crossings.md)).
`tests/americas_maps/build.py` writes both maps from `continents.py` together
with their height, current and flood files. The
`americas_maps` offline suite checks the maps, and a map may not grow past the
measured cell count without a new memory benchmark.

## Earth continents and drafts

[The Earth continents](../../earth-continents.md): Europe, Asia, Africa, Oceania,
Greenland and Antarctica are generated regions (`maps/nomads/nomads_earth_<land>.dmm`, types
`/obj/map_metadata/nomads/earth_<land>`). Europe and Asia keep their region
ids; Africa (`africa`) takes the place of the Desert and Jungle
regions, and Asia's west edge leads into it and into Europe. A design that names `metadata`
and `heights` in `tests/earth_maps/` is playable: `generate.py` writes its
height, current and flood files and their digests into `drafts.json`.
Oceania, Greenland and Antarctica are reached only by sea and air.
[The draft notes](../../earth-drafts.md) describe how the lands started; the
`earth_maps` offline suite checks every land and fails if any build or region
list names a draft.
