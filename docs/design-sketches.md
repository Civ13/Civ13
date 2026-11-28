# Design sketches

Val (2026-11-28): players should be able to plan constructions on the fly,
with import and export, without a sheet, pen or research.

Code: `code/modules/naval/design_sketches.dm`. Test:
`tests/ship_draught/test_sketches.py` (offline, suite `ship_draught`).

- The IC verb **Sketch a design** opens the player's notes: up to 12 sketches,
  each any kind of plan a design sheet holds (`draught_kinds.dm`). New sketch,
  import a design code, open, tear out, and copy the sheet in hand into the
  notes.
- A sketch is an `/obj/item/ship_draught/sketch` kept out of the world with an
  `owner_ckey`. Designers and menus ask the sheet `sketch_for(H)`,
  `in_reach(H)` and `in_hand(H)` instead of checking a hand, so every designer
  takes a sketch with no pen (`ship_designer_can_draw`).
- A sketch never reaches the ground: the peg-out menus (house, rail,
  waterworks) call `sketch_refused(H)` first, and slipways, works and yards
  take only a sheet used on them. To build, **Copy it onto the design sheet
  in my hand**.
- Notes belong to the account and are kept per world in
  `data/player_saves/<k>/<ckey>/sketches.sav` (key `codes`, a list of design
  codes). The book looks for changes every 5 seconds while its owner is
  online, because designer windows save to the sketch directly.

Not done: notes do not follow a player to another region (export a code to
carry one), and nothing has been seen in a BYOND client.
