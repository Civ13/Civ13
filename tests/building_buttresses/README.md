# Buttress probe

Native probe for buttresses, flying buttresses and corbels
(`code/game/objects/building_buttresses.dm`).

    python3 tests/ecology_spawning/run_linux.py . tests/building_buttresses/probe.dm 300

It checks the storey bonus on stone and mapped walls (none for plank walls),
the wider span from flying buttresses and corbels, a brace turning to face its
wall, the doubled resistance to a blow that pushes the wall onto its buttress,
and that a broken buttress stops helping.

## Cave support and dismantling

    python3 tests/ecology_spawning/run_linux.py . tests/building_buttresses/mine_probe.dm 240

This probe pays for and builds a buttress through the configured stone recipe.
It exercises Examine and the timed pickaxe action, checks the two-tile reach
on the same level, and verifies that only an intact brace of a finished wall
carries the cave roof. A well-placed support can prevent collapse while it is
intact. Examine reflects current support, which can change before mining ends.
The hammer checks cover interruption, wrong tool, one-unit recipe salvage, and
refusal when a brace is holding up a constructed roof.
