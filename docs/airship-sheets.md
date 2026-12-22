# Airship sheets

A ship's draught (`/obj/item/ship_draught`) can carry a crewed airship
(`code/modules/naval/air_hull.dm`): kind `AIR` in `draught_kinds`
(`code/modules/naval/draught_kinds.dm`), datum `/datum/air_draught` in
`code/modules/naval/air_draught.dm`.

## The sheet

- Size: 2 to 12 tiles each way (`AIR_DRAUGHT_MIN`/`MAX`), with at most 60 deck
  tiles (`AIR_DRAUGHT_MAX_DECK`, the helm's survey limit).
- Engine: one of the engine maker's kinds (`vehicle_draught_engines`) and a
  size in cc; every engine drawn on her is that engine.
- Crew: how many people she is drawn to carry, 0 to 60. Each weighs 1.
- Tiles `"col,row"` (column 1 her port side, row 1 her bow): a deck (`p`
  airship planks, `a` aluminium frame, `s` steel frame), a gas cell over it
  (`c` cloth, `r` rubberised, `k` goldbeater's skin) and one part on it (`W`
  helm, `E` engine, `Y M T X` fuel tanks, `B` bomb hatch). A tile with no deck
  is open air.
- Weight is the decks' `air_weight` plus the crew; lift is the cells'
  `max_lift` full of hydrogen. Tables are procs (`air_draught_decks()` and
  so on), not global lists: the world's global initialiser is at BYOND's size
  limit for one procedure.

Design code: `C13AIR/1/<name>/<engine>/<cc>/<crew>/<width>/<length>/<col,row,deck,cell,part>;...`
with only deck tiles written and `-` for no cell or part (`DESIGN_CODE_AIR_MAX`).

## Figures

`code/modules/naval/air_figures.dm`: `figures()` returns rows of label, value
and hint that the window's Figures panel lists and `summary_text()` prints.

- Best speed: the best telegraph step the engines with tanks make
  (`best_step()`, as `max_speed()` finds it: `CRAFT_THRUST_HALF` of push a
  tile of deck for half ahead, `CRAFT_THRUST_FULL` for full) and the way it
  gives, `VESSEL_TILES_PER_STEP` tiles every `VESSEL_HOP_INTERVAL` for each
  step.
- Fuel tank: each engine draws from its own tank, so the figures reckon on
  the smallest. Starting: `engine_start_fuel()`.
- Engine burns, full tank lasts and range at each step up to her best: an
  engine burns its idle share every second it runs
  (`engine_fuel_per_second()`) and pays `engine_craft_fuel()` for each half
  minute under way by the telegraph step, the proc `craft_burn()` spends.
  An engine burns in proportion to its size, so one bigger than full ahead
  needs only shortens her range; the ready-made sheets are sized that way.
- Lifting gas to fill her cells, and her bomb hatches.

## Checks

Kind `air_sheet` (`air_draught_checks.dm`, framework in
[design-checks.md](design-checks.md)): errors for no deck, too many deck tiles,
a deck in pieces, no helm, no gas cells, a deck too heavy to lift and a crew
too heavy to lift; warnings for extra helms, a thin lift margin, engines
without tanks, tanks without engines, engines too weak for half ahead, a full tank
that lasts under five minutes at her best speed and an engine whose start
needs over half its tank (an error when it needs more than the tank holds);
notes for empty cells, slow ahead only, full ahead, fuel, how long and how
far a full tank takes her, wooden decks under engines and bomb hatches. The part book covers every deck, cell, part and
engine key plus the eraser.

## The airship yard

`code/modules/naval/airship_yard.dm`: `/obj/structure/car_workshop/airship_yard`
(Lighter-than-Air Flight, 40 wood, production). Its stock also takes plastic
or rubber sheets (`plastic`) and sausage casings (`casings`). Using an airship
sheet on it refuses a sheet whose checks fail, research it lacks (Powered
Flight for metal decks and bomb hatches, the Combustion Engine for engines and
tanks), ground that is not clear and level under every deck tile northeast of
the yard, and missing stock. Otherwise, after the usual assembly time and 20
power, it lays her bow to the north (sheet tile `(col, row)` on
`(x + col, y + length - row + 1)`), hangs her cells empty, sets up the first
helm facing north, makes each engine at the sheet's size and connects it to
the nearest unused tank, commissions her under the sheet's name and holds her
in place. When the sheet is posted on a faction's work board, she counts for that
plan and is listed under Faction Vehicles.

## Drawing her lines

"Draw her lines" at a commissioned airship's helm, with a blank sheet of paper
in hand, draws her on a new sheet bow to the helm's facing
(`air_draught_survey()`).

## The window

`code/modules/naval/air_designer.dm`: "Draw an airship on the sheet" on a blank
draught, or "Draw on the sheet" on an airship sheet. Every change is answered
with `airStats`, `airFigures`, `airChecks` and `airStatus`.

Tests: `tests/airship_sheets/probe.dm`, `tests/ship_draught/test_design_checks.py`.
