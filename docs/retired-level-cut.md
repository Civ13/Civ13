# Cutting a retired level from a map file

Gaia was compiled with two levels: z 1, the old sea and cave level, and z 2,
the surface. Phase 6 of the underground storeys work (docs/rock-storeys.md)
retired z 1: unformed rock that nothing reaches. On 2026-12-13 that level was
cut from `maps/nomads/nomads_gaia.dmm`. Gaia's surface is now z 1, and the
world has one compiled level plus any building levels it adds.

Mars and the Moon followed on 2026-12-14: `maps/space/barren.dmm` and
`maps/space/moon.dmm` are generated with the surface alone at z 1
(`surface_only` in `tools/procedural_maps/playable.py`; the elevation rows
name z 1), `/obj/map_metadata/nomads/barren` sets `cut_retired_levels = 1`,
`edge_crossing_z = 1` and `season_dry_min_z = 1`, and the colony edge check
reads z 1 (`tools/space_bodies/colonies.py`). The live Mars save needs
`cut-retired-level.bat barren`; the Moon has no save yet.

The rail yard followed the same day. Version 1 of `tools/rail_yard` laid
151x227 of indestructible bedrock under the yard, with only the map object on
it. Version 2 writes the yard alone at z 1, and the map object carries
`{cut_retired_levels = 1; season_dry_min_z = 1}`. Regenerated with the same
berths and columns, the yard is identical tile for tile to the old z 2. The
live map lives outside the repository (the `RAILYARD` region's `map`), so it is
regenerated in place before `cut-retired-level.bat railyard`. Regenerate it
before railyard is staged or updated at this revision: the host keys a staged
build on the revision, not on the external map, so a build staged earlier keeps
the old two-level yard and the dry cut refuses it (`cut_retired_levels = 0`).

Desert and Jungle still have their retired cave at z 1 under a z 2 surface
(`retired_cave_z = 1`). No region runs them. They can follow the same way: set
`cut_retired_levels`, cut the level from the file, move every z 2 setting to
z 1, and run `cut-retired-level` on each region that runs them.

## What changed in the code

- The map file holds the surface alone, at (1,1,1). The map object stands on
  the surface's south west corner.
- `nomads_gaia.dm`: `cut_retired_levels = 1` in place of `retired_cave_z = 1`.
  New players start on z 1 (`new_player_start_z`), edge crossings use z 1
  (`edge_crossing_z`), the grove sites are on z 1, and the dry season dries
  z 1 (`season_dry_min_z = 1`; other maps keep the old rule of levels above
  1).
- The height, flood, flow and province files of Gaia say `z 1`.
- `saved_dimension_target` refuses a save that has exactly
  `cut_retired_levels` more levels than the map, unless the world was started
  for the cut. Without that, the old surface would load as a building level.

## The cut (`code/modules/multiz/retired_level_cut.dm`)

`shard_group.py cut-retired-level --region ID` (`cut-retired-level.bat ID
[dry]` on the Windows host) works like the other one-off migrations
(scripts/shard-group/underground_migration.py):

1. the region must be stopped, idle, built on the new map and have a
   completed save;
2. the save is backed up under the region's
   `data/shard-host/retired-level-cut/<time>`;
3. a copy boots with `-params cut_retired_level=1`. The restore adds the
   saved z 2 over the one compiled level, then the cut:
   - refuses unless the old z 1 holds only rock, and the world has no
     underground levels;
   - moves the surface down onto z 1, cell by cell, with everything on it
     (`storey_level_drop_apply`, as in the upper level removal), and lowers
     the level count; building levels above move down one too;
   - moves the records that keep a spot as text or numbers: spawn points,
     land plots, province sieges, fishing grounds, ships and helms, altar and
     repository spots, the last spot of bodies, finds and remembered places,
     faith tiles, offering graves, named room exits and the graves of the
     dead;
   - renames the zones made from the map file (`map:` + type + first cell)
     to the names the cut file gives them, one level of cells lower
     (`retired_level_cut_zone_ids`, `result.zone_ids_moved` in the report).
     Without it every later boot retires the map file's areas and uses
     restored copies;
   - saves one level, removes `2.sav` and writes `retired_level_cut.json`;
4. the same copy boots with `-params validate_save=1`;
5. only when both pass is the new save swapped in.

`dry` does it all in memory on a private copy and prints the report.

A roof that falls or goes up moves its cell between areas with
`area_take_turf` (`code/game/area/areas.dm`), never `new type(turf)`: BYOND's
`new` puts the cell in the first area of that type, even one a restore has
retired, and a save then refuses with "Retired zone cannot be captured". The
first live cut on 2026-12-13 failed on that.

## Records kept outside the land's save

- **Characters away in other lands.** Each character notes the lands whose
  cut its spots already follow (`levels_cut_lands`, carried by travel). The
  cut notes every character in the land's save. A character that arrives in
  Gaia without the note has its Gaia finds, remembered places, faith tiles
  and set-aside altars moved down one level on arrival.
- **The group's faith houses and god trials.** The land's first ordinary
  boot after the cut moves its houses and trial places in the shared files,
  once, and notes it in `levels_cut.json` in the shared accounts folder. The
  cut and the validation boots leave the shared files alone.

## Running it on a live host

1. Save and stop the region. Run `update.bat` so the region is built on the
   new map. The region will not boot its old save until the cut runs.
2. `cut-retired-level.bat gaia dry`, and read the report: `ok`, nothing left on
   the retired level, and the counts under `result.records`.
3. `cut-retired-level.bat gaia`. Check `ok`, `validation.ok` and
   `validation.full`, and the backup path.
4. Start the region.
