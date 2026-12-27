# House plans

`code/game/objects/house_plan.dm` (the plan), `house_plan_checks.dm` (the
checks and part descriptions), `house_designer.dm` (the window). Defines in
`code/__defines/house_plans.dm`. Tests in `tests/house_plans`.

A ship's draught (1 wood, Papermaking) can carry a house plan as well as a
ship, submarine, vehicle, airship or space station. Holding a blank sheet and
a pen or pencil, **Draw a house on the sheet** opens the house designer. The
plan builds nothing and costs nothing: it is a drawing that tells a builder,
before any material is used, what the game will refuse and what they will
regret.

## The plan

- 20 by 20 tiles a storey, north to the top; 6 storeys.
- A tile of a storey holds one floor, one roofing, and either a piece or one
  piece of furniture.
- Pieces: timber wall, stone wall, concrete wall, door, timber window, stone
  window, roof support, stone pillar, concrete pillar, stairs, ladder, and the
  braces: buttress, flying buttress, stone corbel, wooden corbel.
- Floors: wood, stone, concrete. On the ground a stone or concrete floor is a
  foundation.
- Roofing: thatch, wood, clay tile, concrete, glass. A roof is the floor of the
  storey above, as in the game.
- Furniture (`house_plan_furniture()`): 19 kinds, from tables and beds to
  stoves, bloomeries, anvils and sinks. It holds nothing up. The plan counts its
  materials, pegs ask for it last, and tracing reads it back. A kind stands for
  its class (`accept`, less `not`): any table answers a table's peg. No facing
  is kept.
- Up to 12 notes of 80 plain characters, each pinned to a tile.
- A cellar (storey 0) under the ground floor: see below.

A piece stands for its class: "timber wall" is any wooden wall (timber
carries four storeys), "stone wall" any masonry wall (stone and brick carry
ten, clay brick six). A straw, bamboo, paper, cloth or earth wall is drawn as
a timber wall but carries only two. The numbers are in
`code/__defines/building_tiers.dm`. The bill of materials uses one
usual recipe for each (a log wall, a stone wall, a wooden door and so on) and
says so.

## The cellar

Storey 0 is a cellar dug out of the cave level under the house
(`underground-level.md`). Every drawn cellar tile is dug out: floor key `d`
("dug-out floor", no cost, cellar only) unless a floor is laid over it. The
rock overhead is the ceiling, so `set_cell()` refuses roofing and stairs
there. A ladder in the cellar is a shaft dug down (shovel, Tunnel) from the
ground-floor tile straight above it. `Y` is a wooden mine support (2 wood),
which holds no roof above ground.

A dug tile stays up when a mine support (wooden, or a stone or concrete
pillar, all `/obj/structure/mine_support`) stands within 2 tiles of it
(`mine_supported()`); the check runs 5 seconds after the dig, so a support set
on the tile at once counts. Undug rock beside a tile holds nothing
underground. `dig_order()` digs from the
shafts one orthogonal neighbour at a time, a support tile first, then any tile
a set support covers: what it cannot reach is a warning, what it reaches but
cannot dig safely is an error ("caves in as drawn"). Also warned: no ladder
down, and a shaft under a ground-floor piece.

Pegging out a fresh plan pegs its cellar too on the level below
(`house_peg_cellar_level()`): `dig` pegs on rock, `shaft` on the ground-floor
tile above each cellar ladder. Unformed rock is skipped; peg the cellar again
from inside it as you dig.

## Braces

Braces (`building_buttresses.dm`) hold nothing themselves; each serves one
wall. The plan reads them as `building_brace_best_dir()` does with no wanted
way: a brace serves the first wall it can, looking north, south, east and west
in that order, `distance` tiles out (1, or 2 for a flying buttress). A builder
who sets a brace facing another wall it can serve gets that wall in the game,
so the peg names the way to face (`brace_<key>` build-marker kinds, matched by
exact type).

| Brace | Distance | Wall carries | Wall reaches | Serves |
| --- | --- | --- | --- | --- |
| buttress | 1 | +1 storey | - | stone and concrete walls |
| flying buttress | 2 | +1 storey | 2 tiles | stone and concrete walls |
| stone corbel | 1 | - | 2 tiles | any wall |
| wooden corbel | 1 | - | 2 tiles | any wall |

`support_tier()` and `support_reach()` give a wall's figures with its braces;
every roof rule uses them. A brace that serves no wall is a warning. The probe
builds each brace against each wall and compares the figures with
`building_support_tier()` and `building_support_reach()`, and builds a stone
hall whose middle only a flying buttress reaches.

## Design code

`C13HOUSE/1/<name>/<storey,x,y,count,keys>;.../<storey,x,y,note>;...[/<loft storey>,...]`

The last field is optional: the storeys (2 to 6) laid as lofts, ascending.

Each run is `count` tiles eastwards holding the same three keys (floor, piece,
roof; `-` for none), with a fourth for furniture only where there is some, so a
plan without furniture has the code it always had. A note's spaces are underscores. Pasting works on any
ship's draught, like the other kinds (`draught_kinds`).

## Checks (kind `house_plan`)

Errors are what the roof builder refuses. The plan reads the same rules as
`building_slab_info()`, `building_support_base()`, `building_column_carries()`
and `building_design_error()` in `building_levels.dm`:

| Fault | Meaning |
| --- | --- |
| none | no wall or window within 1 tile, pillar within 2, roof support within 3 (a door holds its own tile) |
| soft | the storey is above the second and the ground-floor supports have no foundation |
| weak | the supports in reach, or the storeys under them, do not carry this storey (timber 2, stone 4, concrete 6) |
| air | the supports in reach stand on no roof tile of the storey below |
| column | an upstairs support has nothing as strong within a tile of it on the floor below |
| span | from the second storey up, one distant pillar: no support beside the tile or on a second side |

plus anything upstairs drawn over a tile with no roof below it, and a blank sheet.

Warnings are things the game allows: stairs or a ladder roofed over or coming
up beside no floor, a storey nothing leads up to or tiles cut off from its
stairs, ground-floor tiles walled in with no door, tiles inside the walls with
no roof over them on any storey, a plan with no roof at all, tiles that solid
furniture shuts off, furniture with no clear tile beside it to use it from.

Notes are advice: roofed tiles not closed in by walls, windows and doors;
stone walls on soft ground in a two-storey house (a third storey would need a
foundation laid first); upper-floor tiles at an open edge.

The plan cannot see the ground it will be built on, so it treats bare ground as
soft. Rock under the walls is a foundation in the game; a house planned without
a stone floor may therefore go higher on rock than its plan says.

When the game follows the first support it finds under an upstairs wall and
the plan accepts any, the two could differ for a wall with two candidate
supports beneath it of which only one is itself carried. The probe has no such
case and none has been seen.

## The window

One storey at a time, drawn with plan symbols on a canvas. The palette shows
one group at a time: walls, floors and roofs, or furniture. Small markers show
what matters about a part; the only kind so far is "blocks the way". They come
from `craft/design_marks.dm`, which other planner windows can use too. The storey buttons
show which storeys hold something and which have a fault. Upstairs the pieces
of the storey below show through faintly and the opening over stairs or a
ladder is marked. "Drag a box" draws a room's outline with walls and fills with
floors, roofing or the eraser. "Roof this storey" roofs everything inside the
walls, wall tiles included, and leaves the tile over stairs and ladders open.
"Copy the walls below" stands the walls, windows and pillars of the storey
below on this one; a door becomes a window. "Place pillars" stands as few
pillars as it can find under every roof drawn, on all storeys at once and with
what already stands there counted: roof supports, or the picked pillar. It
never takes a tile with furniture, a tile before a door, or one that would cut
off floor or furniture that can be reached. The search runs in the window
(`pillarsFor()`), and the server's checks still judge the result. Clicking a check rings its tiles
and steps to its storey.

## Ready rooms

"Plan a room" in the window (or "Plan a room on the sheet" on a blank sheet)
draws a furnished room or two-storey house from a few picks: what it is for,
its size, the way the door faces, timber or stone walls, and wooden furniture
only (a campfire for the stove, shelves for the racks; a smithy keeps its anvil,
and a stone one answers it). The room replaces the
drawing until "Cancel"; "Use this room" keeps it, as one step to undo.

`code/game/objects/room_plans.json` holds 208 drawings, 4 for each kind and
size, all with the door to the south. `room_plan()` in `room_plans.dm` turns,
mirrors and swaps parts to make the rest. The file is made by byond-devtools
(`node scripts/house-catalogue.js --out room_plans.json`); do not edit it by
hand. The probe reads every layout with this planner's checks and fails on any
error or warning, so run it after replacing the file.

## Talking to the server

Every change is sent to the server in parts, read as a design code and
answered with the figures and the checks, so the window never disagrees with
the sheet.

## Lofts

Val (2026-12-08): a storey from the second up may be laid as a loft
(`set_loft()`, the "Loft" box beside the designer's storey buttons): a
same-level storey (`code/modules/multiz/loft_storeys.dm`) over the storey under
it instead of a building level of its own. A run of lofts stacks on the storey
below (`stack_base()`, `stack_top()`), and `place(s, ground_z)` gives each plan
storey its level and loft storey; `storey_at()` maps back.

- The roofing drawn on a storey under a loft is the loft's floor
  ("loft floor" pegs); the real roof of the stack is the roofing on its top
  storey, built over the base room and checked against the base's supports
  (`roof_check_storey()`).
- Stairs drawn on a storey under a loft peg as "loft stairs".
- The `lofts` check: a loft under a roof, stairs or a ladder from a loft up to
  a building level, or concrete walls on a loft are errors.
- Pegging a loft storey: stand up on the loft and choose "Peg out the storey I
  stand on"; the pegs keep their storey (`build_marker/var/storey`) and only
  someone on that storey sees them struck off. A fresh peg-out cannot start
  from a loft.
- Tracing: "Trace the storey I stand on" from a loft redraws that plan storey,
  or adds a new loft storey over the top one traced.

## Pegging a plan out

Val (2026-11-23): a plan can be marked out on the ground as build markers.
`house_plan_pegs.dm` does it with builders' pegs (`docs/build-markers.md`).

- Use the house plan and choose "Peg it out on the ground". The tile the
  builder stands on takes the south-west corner of the drawing; north on the
  sheet is north on the ground. Every tile of the ground floor with something
  drawn on it gets a peg tagged with what to build there.
- The sheet remembers the site (`peg_set`, `peg_x`, `peg_y`, `peg_z`, saved
  with the sheet). For an upper storey the builder stands on that storey and
  chooses "Peg out the storey I stand on": the storey lands over the first.
  Tiles with no floor under them yet are skipped and counted, so the storey is
  pegged again as the roof below is laid.
- A peg asks only for what is not built: pegging a storey again after building
  some of it, or after redrawing it, pulls that level's old pegs and lays the
  rest. The sheet's menu says what the pegs still ask for.
- "Pull up the pegs and forget the site" removes them and lets the plan be
  pegged out somewhere else.
- A note pinned to a tile rides on that tile's peg and keeps the peg standing
  after the tile is built, until someone pulls it.

## Tracing a standing building

`house_plan_trace.dm`. A blank sheet (or a house plan with no site) offers
"Trace the building around me": after 5 seconds the 20 by 20 tiles round the
tracer, north to the top, are drawn as the ground floor, and the sheet keeps
the site in `peg_x`, `peg_y`, `peg_z` (with no pegs). "Trace the storey I stand
on" then redraws the storey or cellar the tracer stands in; "Forget the site"
clears it. A first trace must start on the ground floor.

Only what the tracer can walk to is drawn: the tiles reached from where they
stand without passing anything dense or a window frame (a shut door stops
them), and what stands beside those tiles. A locked house traced from outside
shows its outer walls and doors, not its rooms.

Each tile maps to the nearest part: a wall by the storeys it carries without
its braces (2 timber, 4 stone, 6 concrete), any window frame as a timber or
stone window, any roofing by kind (other roofs read as wood), a laid floor as
stone or concrete when it is a foundation and wood otherwise. The upper face of
a roof is not a floor. In the cellar every open tile of the cave level is dug
out. The probe builds the cabin and the two-storey house from their plans,
traces them and compares every tile, and traces a dug cellar.

## Assembly Core hooks

`code/modules/assembly/assembly_cross_domain.dm` puts a plan on the Assembly Core
(`docs/assembly-core-civ13.md`) without changing the `C13HOUSE/1` code or how
houses save.

- `plan.to_assembly_blueprint()` is the C13ASM/2 blueprint of the plan
  (`assembly_blueprint_from_house_plan()`).
- `plan.staged_piece_plan()` is the contractor `/datum/piece_plan`: floors, then
  walls and pieces, roofs and furnishings, each stage costed from the part
  tables above (`house_plan_pieces()`, `house_plan_floors()`, `house_plan_roofs()`,
  `house_plan_furniture()`), so there is no second price list. Costs are whole
  materials per part; the clay roof costs one clay a tile here, against half a
  clay in `materials()`.
- `plan.survey_code()` is the canonical C13ASM/2 survey of the plan. A house put
  up by a contractor in one go and one raised piece by piece give the same code
  once they draw the same plan; the probe fills the same plan in two orders.
- `house_plan_repair_outlines(built, expected)` lists what turns one plan into
  the other (`rebuild`, `clear`, `refit`, `build_edge`, `repair_edge`,
  `repair_roof`, `install_slot`, `remove_slot`), through `repair_outlines()` of
  the `civ13_static` body.
- `house_plan_world_repair_outlines(expected, storey, start, origin_x, origin_y)`
  traces the standing storey (`house_plan_trace()`) and compares it with the same
  storey of the design.

Nothing in the game calls the world version yet.
## Not done

- The window has not been opened in a BYOND client.
- Pegging a plan out has not been tried in a BYOND client.
- Tracing has not been tried in a BYOND client.
