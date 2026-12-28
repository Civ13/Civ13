# Builders' pegs (build markers)

Val (2026-11-23): a house plan can be pegged out on the ground, "and the same
for rails after". The pegs are their own small system so that any plan can use
them: `code/game/objects/build_markers.dm`, defines in
`code/__defines/build_markers.dm`, art in `icons/obj/build_markers.dmi`.

## What a peg is

`/obj/effect/build_marker` stands on a tile with string round it and a tag
showing what to build there. It builds nothing and stops nothing:

- it is not solid and hides nothing, and lies on the floor under whatever is
  built on the tile;
- a plain click on it goes to its tile, so building, digging and fighting on a
  pegged tile work as if it were not there; shift-click examines it and
  alt-click pulls it (one peg, or every peg of its plan);
- it goes by itself when everything it asks for stands on its tile
  (`look()`, run for every peg each `BUILD_MARKER_SWEEP`, and whenever one is
  examined), unless a note is pinned to it;
- it goes when the floor under it does.

A peg holds only text, so it saves and loads as it is (`map_storage_saved_vars`):

| field | meaning |
| --- | --- |
| `wants` | `kind=label;kind=label`: what is still to build, the first shown on the tag |
| `set_id` | shared by the pegs of one marking-out |
| `set_name` | the plan's name, shown on examine |
| `note` | a note pinned to the tile |
| `storey` | the loft storey the peg stands on (0 the room); its tag rides higher |

## Who sees a peg

Val (2026-11-28): plans on the ground are seen only by whoever placed them,
and one player's pegs must not limit anyone else.

- The peg object is invisible (`invisibility = 101`, `mouse_opacity = 0`):
  other clients are sent nothing, so pegs cannot clutter the world or its
  rendering for them. Clicks go to the tile.
- Its tag is `tag_image`, an image on the tile shown to the `owner` (the
  `build_marker_key()` in the set_id, saved with the peg: a ckey, or the owner
  key of someone who plays from Discord with no client) and, when shared, to living members of
  `share_civ`. The sheet's menu offers **Show the pegs to my faction** /
  **Hide the pegs from my faction** to the owner (`peg_share_toggle`).
- Shared pegs on the ground storey are also work for the faction's away workers
  (`faction_away_building.dm`), who read `wants` and `share_civ`.
- A plan posted on the faction's work board shares its pegs itself, and they
  can't be pulled or hidden until it is taken down or finished
  ([faction-plans.md](faction-plans.md)).
- `build_markers_refresh()` runs with each sweep and shows or hides each
  marking-out for whoever logged in, logged out, joined or left the faction.
- Each player may have `BUILD_MARKER_PLAYER_MAX` pegs standing
  (`build_markers_full(owner)`); there is no world-wide limit.
- Pegs cannot be examined or pulled up one by one any more; the owner pulls a
  plan's pegs from its sheet.

- A wall, door, window or pillar still to build shows its own art under the
  string, at `BUILD_MARKER_PICTURE_ALPHA` (`build_marker_picture()`).
- Pointing at the tile (`hover_name.dm`), examining it, and the hover name on the
  Discord page all give `build_marker_label()`: the piece and its next step, such
  as "timber wall: craft a log wall (1 log)". `build_marker_next_step()` follows a
  half-built wall through its stages.
- The Discord page has no client to hang images on, so `look()` in
  `agent_discord_watch.dm` adds the tags of the pegs that
  `build_marker_shown_to()` allows.

## Marks without a sheet

Val (2026-12-28): walls can be marked straight on the ground, but Civ13 "tends
to favor modular building and deconstructing", so a mark only guides. Nothing is
built by clicking it: each piece is crafted and raised by hand in its usual
stages. `code/game/objects/wall_marks.dm`:

- **IC > Mark Out Walls** picks a piece and starts marking. `/datum/wall_marking`
  holds the piece and the first corner, keyed by owner in `wall_markings()` and
  never on the mob, so it is not saved. It ends on a click on yourself, or after
  `WALL_MARK_IDLE`.
- `wall_marking_click()` takes clicks before the usual click code in `ClickOn()`,
  and `wall_marking_drag()` takes drags in `/atom/MouseDrop()`. Clicks on people
  and on carried things pass through.
- Two tiles in a row make a wall, two opposite corners a room's outline. Doors and
  windows take one click each and replace the wall mark there.
- The marks are ordinary pegs of one set per player (`marks-<owner>-...`), so
  sharing, away workers, saving and clearing work as for a plan. They can't be
  posted on the work board, which takes sheets.

## Using it from a plan

```
build_marker_place(turf, list("wall=timber wall", "roof=thatch roof"), set_id, set_name, note)
build_markers_of(set_id)        // the pegs still standing
build_markers_left(set_id)      // label = how many are still asked for
build_markers_pull(set_id, z)   // pull them, on one level when z is given
```

`build_marker_place()` leaves out whatever already stands on the tile and
replaces a peg of the same set, so marking the same ground twice is safe. It
returns null when nothing is left to ask for.

## Adding a kind of work

1. A row in `build_marker_kinds()`: `"rail" = list("name" = "track", "state" = "rail")`.
   The `rail` tag is already drawn in the icon file.
2. A line in `build_marker_built()` saying when the work stands on a tile, for
   track `locate(/obj/structure/rails) in T` (finished track only: unfinished
   sleepers are `/obj/structure/rail_bed`).
3. The planner calls `build_marker_place()` for each tile of its plan, as
   `house_plan_peg_out()` does for a house.

Rails are the second kind: `rail_plan_peg_out()` in
`code/modules/1713/rail_plan.dm` pegs a rail plan out (docs/trains.md "Rail plans").

## Tests

`tests/house_plans/probe.dm` pegs a two-storey house out in the real game,
builds it as its pegs ask and checks each peg's tag and that every peg goes;
`tests/house_plans/test_sources.py` checks the tables, the art and the
includes. `tests/house_plans/wall_marks_probe.dm` marks walls by click and drag in
the real game, checks each piece's picture and next step and what the Discord page
shows, and has an away worker build to shared marks.

## Not done

- No peg has been seen in a BYOND client, and the click passing through to the
  tile is untested there.
- Pegs cost nothing but the time to lay them.
