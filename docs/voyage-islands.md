# Voyage islands

In the Voyage round (`code/game/objects/map_metadata/voyage.dm`) every island on
the captain's chart is one place, decided when the chart is drawn
(`chart_islands()` in `voyage_islands.dm`). Sail back to it and it is the same
island on the same side of the ship.

- **Hand-made places**: every chart has a pirate town and two of the native
  village, the dinosaur island, the plantation and the old temple
  (`maps/zones/voyage/north` and `south`). Forts and ships are maps too.
- **Generated islands**: the rest are built when the ship arrives, from a seed
  kept with the chart cell (`/datum/voyage_island`).

## A generated island

It fills a strip 75 tiles wide and 25 deep on the map's second level, beside the
ship. The chart mark gives its shape: one island (`island1`), three islets
(`island2`), a cove between two capes (`island3`), an island with two islets
(`island4`) or two islands (`island5`). Sandbars join the parts.

- **Kinds**: palm, jungle, scrub, marsh, crag and volcano, each with its own
  ground, plants and animals. Jungles and crags have a spring with a stream to
  the sea; palm and scrub islands have a pool.
- **Landing**: the three rows beside the hull are deep water, and a beach lies
  within 12 rows of the ship at the columns its grappling hooks reach.
- **Finds**: one or two of a castaway's camp, a pirate camp, a native camp, a
  shrine and a wreck, always on ground that can be walked to from the beach.
  People and treasure are there on the first visit only.

To add a hand-made place, put its map in `maps/zones/voyage/<side>/` and its name
and side in `chart_islands()`.

Tests: `python3 tests/voyage_islands/test_source.py`, and with the pinned BYOND
`python3 -B tests/ecology_spawning/run_linux.py . tests/voyage_islands/probe.dm 300`,
which generates 120 islands, checks the rules above and builds two.
