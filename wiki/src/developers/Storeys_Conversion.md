# Converting z-level maps to storeys

Civ13 builds upper floors as **storeys** of the ground level: loft floors, loft
walls, loft stairs and ladders that stand on the same tiles as the rooms under
them. Nothing is allocated above the map, and climbing a stair is a step across
the screen rather than a jump to another z-level. The Nomads lands and the
tutorial already build houses this way, and a whole upper z-level costs a full
map grid even when it only holds one attic.

You do not have to place storey pieces by hand. Keep drawing your buildings the
way you always have, with each upper floor on its own z-level in StrongDMM or
the Dream Maker map editor, and run the **storeys converter** from
[byond-devtools](https://github.com/Civ13/byond-devtools) when the layout is
ready. It folds every upper level into storeys of the surface, writes the change
as a reviewable patch, and then drops the empty levels from the map.

![Waco before and after conversion: the surface, the upper floor on its own z-level, and the single converted level with the upper floor drawn as storey 1](../images/developers_storeys_waco.png)

*The Waco barracks converted with the steps below. With hidden storeys shown, the
upper floor's rooms, beds and furniture sit on the surface level as storey 1.*

## The workflow in short

1. Draw the map with z-levels: underground levels at the bottom, then the
   surface, then one z-level per upper floor at the top.
2. Run `storeys` to plan the fold. Read its report and fix anything it flags in
   your z-level map, then plan again.
3. Preview the patch, apply it, and resize the map to drop the upper levels.
4. Lint and compile, then open the PR with the map renders.

When the layout changes later, you do not need a separate z-level copy: `levels`
turns the converted map back into z-levels for editing, and `storeys` converts it
again (see [Edit a converted map](#edit-a-converted-map)).

## What you need

- A Civ13 checkout and the pinned BYOND build (`tools/byond/version.json`). The
  converter reads the game's type tree with `DreamMaker -o`, so it needs your
  BYOND `bin` folder. It does not run the game.
- [Node.js](https://nodejs.org/) 22 or later.
- A clone of [byond-devtools](https://github.com/Civ13/byond-devtools) on its `main`
  branch, next to your Civ13 checkout. `storeys` is newer than the last tagged
  release, and there is nothing to install: the CLI runs as `node src/cli.js`.

```sh
git clone https://github.com/Civ13/byond-devtools.git
```

The examples below run from the Civ13 checkout with byond-devtools beside it.
On Windows the BYOND folder is usually `"C:\Program Files (x86)\BYOND\bin"`; on
Linux it is the `bin` folder of your BYOND install, after
`source <byond>/bin/byondsetup`.

## Draw the z-level map so it converts cleanly

The converter works from what the map file says, using the same rules as the
in-game migration that moved Gaia's upper levels to storeys
([`storey_upper_migration.dm`](https://github.com/Civ13/Civ13/blob/6670dcbee2fa99e61bb0411229dbd9a7a3fc407a/code/modules/multiz/storey_upper_migration.dm)).
Level `surface + 1` becomes storey 1, `surface + 2` becomes storey 2, and so on.

**Level order.** The upper levels must be the ones straight above the surface and
run to the top of the map, because BYOND can only remove levels from the top.
Put caves and other underground levels below the surface. At most five upper
levels can be folded.

**Floors.** Any floor turf or floor cover (`/obj/covers`) on an upper level
becomes a loft floor in the same look. Open air (`/turf/sky`, `/turf/open`) and
broken floor lay nothing. Whether a floor is indoors decides its kind:

| Upper-level floor tile | Becomes |
| --- | --- |
| Roofed over: a roof object on that level, a floor on the level above, or an indoor area | A loft floor (`/obj/structure/loft/built`). The room below sees it faintly overhead. |
| Open to the sky | A rooftop (`/obj/structure/loft/built/roof_top`), a storey people walk on as they walked on roofs before |

**Walls.** A dense turf or a wall cover becomes a loft wall standing on a floor of
that storey: wooden for wood walls, stone for everything else.

**Stairs and ladders.** Draw stairs as cover stairs on the lower floor, facing the
floor they climb to on the level above. They become loft stairs facing the same
way. A flight drawn on both levels counts once, from the lower end, and surface
stairs under open air become storey stairs too. For a ladder or stair pair
between levels (`/obj/structure/multiz`), the lower end becomes a ladder up to
the storey above and the upper end goes away. A stair that ends where the next
storey has no floor is listed in the report as `stairsToNothing`.

**Roofs.** Roof objects fold down: each surface tile keeps one roof, its own or the
highest one in its column.

**Furniture, machines and items.** Structures and machines on an upper level
become fittings of their storey, items lie on its floor, decals on its boards,
and landmarks (spawn points and other markers) come down to the surface tile
under them.

**What is not moved.** Mobs (people and animals), and structures that cannot be
fittings, are listed under `leftBehind` and are deleted with the upper levels.
Vehicles get no special handling (their parts would become fittings), so keep
them on the ground. The converter reads
type defaults and the overrides written in the map; anything a type changes in
`New()` or `Initialize()` is not seen, and vars it could not read are listed under
`unresolved`.

## Convert the map

Windows (Command Prompt, from the Civ13 checkout; replace the map path and
surface level with yours):

```bat
set BYOND="C:\Program Files (x86)\BYOND\bin"
set MAP=maps/1969/waco.dmm
node ..\byond-devtools\src\cli.js storeys --root . --map %MAP% --dme civ13.dme --byond %BYOND% --surface 2 --out storeys.json
node ..\byond-devtools\src\cli.js diff --root . --map %MAP% --patch storeys.json --dme civ13.dme --byond %BYOND% --out storeys-preview.png
node ..\byond-devtools\src\cli.js edit --root . --map %MAP% --patch storeys.json --apply --inverse-out storeys-undo.json
node ..\byond-devtools\src\cli.js resize --root . --map %MAP% --max-z 2 --apply
node ..\byond-devtools\src\cli.js lint --root . --map %MAP% --dme civ13.dme --byond %BYOND%
```

Linux or Git Bash:

```sh
BYOND=<byond>/bin
MAP=maps/1969/waco.dmm
node ../byond-devtools/src/cli.js storeys --root . --map "$MAP" --dme civ13.dme --byond "$BYOND" --surface 2 --out storeys.json
node ../byond-devtools/src/cli.js diff --root . --map "$MAP" --patch storeys.json --dme civ13.dme --byond "$BYOND" --out storeys-preview.png
node ../byond-devtools/src/cli.js edit --root . --map "$MAP" --patch storeys.json --apply --inverse-out storeys-undo.json
node ../byond-devtools/src/cli.js resize --root . --map "$MAP" --max-z 2 --apply
node ../byond-devtools/src/cli.js lint --root . --map "$MAP" --dme civ13.dme --byond "$BYOND"
```

What each step does:

1. **`storeys`** plans the fold and writes `storeys.json`, an ordinary edit patch
   for the surface level. It changes nothing in the map. `--surface` is the
   z-level of the ground; `--levels 3,4` limits the fold to named levels, which
   must still be the ones straight above the surface up to the top. It refuses to
   overwrite an existing `--out` file, so delete old plans first.
2. **Read the report** it prints (JSON). `floors`, `rooftops`, `walls`, `stairs`,
   `ladders`, `fittings` and `items` count what was laid. Before going on, check
   that `leftBehind`, `stairsToNothing` and `unresolved` are empty or expected.
   Fix the z-level map and plan again rather than patching the result by hand.
3. **`diff`** renders the surface before and after the patch with changed tiles
   outlined, without writing the map.
4. **`edit --apply`** writes the patch into the map. It checks that the map still
   matches the plan (a base hash and every tile's old contents), so a map changed
   since planning is refused. `--inverse-out` saves a patch that undoes it.
5. **`resize --max-z`** drops the upper levels, now empty of anything that
   converted. Use the surface level's number.
6. **`lint`** checks every type and var in the result against the game's type
   tree. Then compile the game as usual.

For the Waco map in the picture above, the plan reported 929 loft floors, 1,166
rooftop tiles, 327 walls, 8 stairs, 4 ladders, 493 fittings and 266 items, with
nothing left behind, and the converted map linted clean.

## Check the result

Storey pieces are hidden from people on the ground (they are drawn at a higher
`invisibility`), so a plain render of the converted map shows only the ground
floor. Add `--show-invisible` to see the storeys drawn over it:

```sh
node ../byond-devtools/src/cli.js render --root . --map "$MAP" --dme civ13.dme --byond "$BYOND" --z 2 --x1 30 --y1 37 --x2 89 --y2 83 --show-invisible --out storeys.png
```

Then check these before opening the PR:

- **Map settings.** On a map where players build, set `storeys_replace_levels = TRUE`
  on its map metadata so new roofs lay rooftops instead of making upper levels
  (Nomads maps inherit it). See
  [`storey_levels_retired.dm`](https://github.com/Civ13/Civ13/blob/6670dcbee2fa99e61bb0411229dbd9a7a3fc407a/code/modules/multiz/storey_levels_retired.dm).
- **Code that names a z-level.** Search the map's metadata and mode code for the
  numbers of the levels you dropped (capture areas, spawn rules, ladder IDs) and
  move them to the surface.
- **Ways up.** Walk every flight of stairs in a local test server: each loft stair
  should face a floor of the storey above.
- **Renders.** Map PRs need before and after renders; the
  [Mapping Guide](Mapping.md#9-submit-evidence-in-stages) lists what to submit.
  Do not commit `storeys.json`, `storeys-undo.json` or the preview PNGs.

To start over, restore the map from Git (`git checkout -- <map>`).

## Edit a converted map

To change a map that already has storeys, lift its storeys back onto z-levels,
edit them like any upper floors, and fold them down again. Each step is one
command; `--apply` writes the map in one go, and the report lists what moved.

```sh
node ../byond-devtools/src/cli.js levels --root . --map "$MAP" --dme civ13.dme --byond "$BYOND" --apply
# edit levels 3, 4, ... in StrongDMM or the Dream Maker map editor
node ../byond-devtools/src/cli.js storeys --root . --map "$MAP" --dme civ13.dme --byond "$BYOND" --surface 2 --apply
```

- `levels` puts storey 1 on the level above the ground, storey 2 above that, and so
  on, as the same loft floors, walls, stairs, furniture and items. Stairs and
  ladders up from the ground, roofs and spawn points stay on the ground level.
- The new levels are open sky in an outdoor area. Move, add or delete storey
  pieces there, or paint ordinary floor and wall turfs: `storeys` converts those
  by the rules above.
- Tiles you did not touch come back exactly as they were. Anything listed under
  `kept` in the `levels` report stayed on the ground level because converting it
  back would have changed it; edit those on the ground level.
- Never commit the map with the lifted levels: run `storeys` before you lint,
  render and open the PR.

## Saved worlds

The converter changes authored map files only. A world that is already running
from a save does not read the map again, so converting a map does not move what
players have built. Saved worlds are moved to storeys by the server operators
with the in-game migration described in
[`docs/storey-migration.md`](https://github.com/Civ13/Civ13/blob/6670dcbee2fa99e61bb0411229dbd9a7a3fc407a/docs/storey-migration.md).

## Troubleshooting

| Message or symptom | What to do |
| --- | --- |
| `Levels must run to the top of the map` | The upper floors are not the top z-levels. Move caves below the surface in the z-level map. |
| `Levels must be the ones straight above the surface` | `--levels` skips a level or starts above `surface + 1`. List every level from `surface + 1` to the top. |
| `At most 5 storeys` | Fold fewer levels, or move the extra floors into the levels you keep. |
| `Map has parser diagnostics` | The map file is malformed. Run `node ../byond-devtools/src/cli.js lint ...` and fix the reported lines. |
| `storeys.json exists` | Delete the old plan or pass a new `--out` name. |
| `edit` refuses the patch as stale | The map changed after planning. Plan again on the current file. |
| A mob or structure is in `leftBehind` | Move it to the surface in the z-level map, or accept that it is dropped. |
| A stair is in `stairsToNothing` | Turn it to face a floor tile on the level above, or add the floor it climbs to. |
| A room reads as a rooftop | Nothing roofed the floor over. Add a roof object or make its area an indoor one in the z-level map. |
| `unresolved` lists vars | The converter could not read those type defaults. Check the listed pieces by hand after converting. |
