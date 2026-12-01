# Steam fire engine and fire hydrants

Code: `code/modules/1713/fire_engine.dm`, hooks in
`code/modules/1713/firefighting_pump.dm`. Tests: `tests/fire_engine/` (native
probe and source checks, CI suite `fire_engine`).

## Steam fire engine

25 iron, Steam Power research. A `/obj/structure/fire_pump` subtype, so the
nozzle, hose tether and jets work as on the hand pump fire engine.

- Stoke the firebox with coal, charcoal or wood (the stationary steam
  engine's fuel rates). A full firebox holds 20 minutes of steam, burned by
  the clock (`fuel` saved, `last_burn` runtime-only). With the firebox cold it
  does not pump.
- Jets land up to 8 tiles away (hand pump 5) from a 6-tile hose (hand pump
  3). Tub of 800 units, filled by bucket.
- Draws on an open fire hydrant beside it before its own tub.

## Fire hydrant

8 iron, Steam Power research. An iron standpipe; an empty hand opens or shuts
the valve, a wrench frees it to move.

- Set beside running water (river, wet aqueduct, tap, fountain or sink:
  `running_water_feed()`), an open hydrant never runs dry.
- Otherwise it holds up to 600 units that pumped pipes fill
  (`water_capacity`, station_water.dm).
- Any steam fire engine or fire hose reel beside an open hydrant draws on it.

Hooks added to the hand pump: `jet_reach()` and `jet_refusal()` on
`/obj/structure/fire_pump`, called by the nozzle's `spray()`.
