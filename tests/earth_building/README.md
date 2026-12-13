# Cob and adobe walls

Code: `code/modules/1713/earth_building.dm` (materials, walls, drying) and the
thermal mass part of `code/game/objects/building_insulation.dm`.

Offline checks:

    python3 tests/earth_building/test_earth_building.py

Native probe (material trade-offs, a cob, timber and adobe room through a
summer day, Judge This Room wording, bare vs limewashed weathering, brick
drying, sprite states):

    python3 tests/ecology_spawning/run_linux.py . tests/earth_building/probe.dm 300

Sprites: `tests/sprites/create_earth_building.py` writes
`icons/obj/earth_building.dmi` (`--check` verifies it reproduces).
