# Open space on round maps

`python3 tests/open_space/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a 12x4
vacuum world whose map settings are not the orbit world. It checks
`open_space_eva()` in `code/modules/space/orbit_eva.dm`:

- a map that answers TRUE from `/obj/map_metadata/proc/open_space_eva()` turns
  spacewalks on without being the orbit world;
- its vacuum is unbreathable and cold (the turf answers that on any map);
- a truss is a handhold and open space is not;
- pushing off drifts, steering is refused while drifting, and the drifter
  catches the next handhold;
- a map that answers FALSE keeps ordinary steps.

`--negative-control orbit-only` limits spacewalks to the orbit world and must
fail on the station map check. `--negative-control breathable-vacuum` makes
vacuum breathable and must fail on the vacuum check.
