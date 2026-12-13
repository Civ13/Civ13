# Fire on storeys

Code: `code/modules/1713/fire_storeys.dm`, hooks in
`code/modules/1713/oil_fires.dm`, `code/game/objects/explosion.dm`
(`ignite_turf`), `code/game/objects/structures/fire_doors.dm` and
`code/modules/multiz/loft_storeys.dm` (`storey_of_own`). Tests:
`tests/storey_fire_burn/storeys_probe.dm` (native probe) and the
`FireOnStoreys` source checks in `tests/firefighting/test_firefighting.py`
(CI suite `firefighting`).

    python3 tests/ecology_spawning/run_linux.py . tests/storey_fire_burn/storeys_probe.dm

A tile fire (`/obj/effect/fire`) burns on one storey of its tile: the ground,
an upper floor, a cellar, a mine gallery, a crawlspace or a ship's deck below.
It is a fitting of that storey (`storey_fitting`), so `storey_of(fire)` answers
for it like for a table built up there.

- **Where it starts.** `new /obj/effect/fire(T, storey)`. With no storey given
  it takes the storey of `usr` when they stand within 7 tiles on a storey; a
  caller that knows its source passes `storey_of(source)`, and fire that
  spreads by itself always passes its own storey (`fire_spread_to(T, storey)`,
  ground by default). Past the edge of an upper floor the fire falls to the
  next floor down or the ground. In a wall of the storey, in open water or in
  solid earth it is deleted in `New`: check `QDELETED()` before using it.
- **What it burns.** `fire_reaches(A, F)`: the people, items and fittings of
  the fire's own storey. The roof burns from the top storey of its tile only.
  The floors and walls of a storey are never burnt away (no burning state).
  Stairs and scaffolds burn as they did on the ground.
- **Spread.** Each burning pass: 21% to each of the four tiles beside it whose
  floor on that storey is wooden (`wooden` and not `earth_bound`), and 8% up
  through wooden boards over it. A ground fire climbs the same way. A fire
  under a crawlspace's boards or a wooden deck comes up; a cellar or gallery
  fire stays down. Never downward. A wall of the storey, a stone, earth or
  metal floor and a shut rated fire door on that storey stop it. A rooftop
  (`roof_top`) carries fire only when the roof under it is `flammable`
  (`storey_fire_boards`).
- **Spent boards.** A floor tile that has burnt does not catch from a
  spreading fire for ten minutes (`storey_fire_spent`, not saved), so a fire
  sweeps a floor once. Lighting it by hand still works. This bounds how long a
  fire can hold back durable saves.
- **Weather and water.** `weather_at` and `flood_douses` already go by
  `storey_of`: rain does not reach a fire with a floor over it, and a flooded
  cellar douses a fire there.
- **Mine gas.** A fire in a gallery sets off firedamp on its storey
  (`mine_damp.dm` `flame_here`).
- **Firefighting.** Buckets, blankets and beaters work from the fire's own
  storey. Pump jets and extinguishers put out every fire on the tiles they
  reach, whatever the storey.

Not built: burning floors and walls (structural fire), smoke from a fire off
the ground storey (smoke is kept on the ground storey, `fire_smoke.dm`), and
sight of an upstairs fire from the street beyond its light.
