# Field kitchen

Code: `code/modules/1713/field_kitchen.dm` (a wheeled cooking pot with its own
firebox), hooked into `pot.dm` and `cooked_meals.dm` through `ingredient_cap`
and `meal_batch()`.

    python3 -m pytest tests/field_kitchen
    python3 tests/ecology_spawning/run_linux.py . tests/field_kitchen/probe.dm 300

Sprites: `tests/sprites/create_field_kitchen.py` (`icons/obj/structures/field_kitchen.dmi`), by Fable.
