# Diving bells, air pumps and air hoses

Code: `code/modules/1713/diving_bell.dm`; hooks in
`code/modules/1713/machinery/modular_vehicles/ships/free_diving.dm` (`free_dive_zone_limit()`,
`free_dive_tick()`). Tests: `python3 tests/diving_bell/test_source.py`; native probe
`python3 tests/ecology_spawning/run_linux.py . tests/diving_bell/probe.dm`. Sprites
`icons/obj/diving_bell.dmi` from `tests/sprites/create_diving_bell.py` (Fable).

From the 1713-1899 gap audit: before Submarines (1903) the only diving was one held breath.

## Diving bell (20 bronze, Wagons & Ships, 1713)

- Click it while it floats on the open sea over a seabed with nothing on it to lower it (5 s). The
  seabed must be the shelf or open water. Swimmers on its tile ride it down as free divers.
- On the seabed it holds 10 minutes of one diver's breathing. A free diver standing in it breathes
  its air instead of their held breath. Anyone within 3 tiles of a bell with air may work as deep as
  the bell lies (open water), whatever their swimming skill.
- A diver beside it hauls it back up when the water above is clear; at the surface it fills again.
  A cranked air pump within reach tops it up where it lies.

## Air pump and air hose (Naval Mines, 1873)

- The diving dress and diving helmet move from Submarines to Naval Mines; the diving air bottle stays
  at Submarines.
- **Air hose** (6 leather): worn on the back in place of a bottle. Use it on a **diving air pump**
  (10 wood) to couple it. It holds 2 minutes of air at most and is fed only by its pump: habitat and
  submarine stations do not fill it.
- Someone cranks the pump (click it; 2 s a stroke, until they stop). Each stroke adds 30 seconds of
  air to every coupled hose within 10 tiles across, on the pump's level or the one below, and to any
  bell on the seabed in that reach. A hose further away pulls taut and gets nothing.
- Couplings are not saved: couple the hose again after a restart.

On lands with no sea layer the bell goes down the water storeys to the bottom storey of its tile instead (see `docs/rock-storeys.md`).
