# Clothing salvage

With the current pinned Linux BYOND, run the isolated secondary-action probe:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/dismantle_refunds/clothing_rags_probe.dm
```

It tears a suit through the real action timer, verifies the rag stack replaces
it in the same hand without affecting ground rags, and exercises off-hand and
floor fallbacks and cancellation on changing hands. No live server is used.

## Wall dismantling

```sh
python3 tests/ecology_spawning/run_linux.py . tests/dismantle_refunds/wall_probe.dm 180
```

Use a hammer off harm intent to dismantle a completed wall that holds nothing
up. A completed action returns the recorded construction materials, including
the exact secondary material used where a recipe accepts alternatives.
Dismantling an older or map-placed wall with no construction record uses its
existing salvage limit, capped at the cheapest unambiguous recipe. Walls
without either source of material information yield no refund.

The probe uses the crafting and hammer handlers, checks the surrounding joins
and corner, and exercises cancellation, competing dismantles, damage, staged
cement building and a production save-entry round trip for a straw wall.

## Roman door salvage

```sh
python3 tests/ecology_spawning/run_linux.py . tests/dismantle_refunds/roman_probe.dm 220
```

The probe builds Roman doors from the configured stone and marble recipes
and then saves, reloads and dismantles them with the ordinary hammer action.
It checks matching stack types and quantities, partial-health salvage,
cancellation, legacy doors and rubble from damage.
