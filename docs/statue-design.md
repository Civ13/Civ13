# Designed statues and figurines

Code: `code/modules/1713/statue_design.dm`. Home decoration plan, phase 4 (C2).

## Statues

A statue recipe (stone, marble, sandstone, bronze, brass, silver, gold, steel)
asks for a name and a description as before, then:

1. **Pose:** standing, seated on a block, standing with one arm raised,
   kneeling, or on horseback (from the Bronze Age).
2. **Standing** keeps the old figure with its era clothing and held objects
   (`icons/obj/statue.dmi`). The other poses draw from
   `icons/obj/statue_poses.dmi` (`pose_<pose>`) and may be carved in a robe
   (`pose_<pose>_drape`).
3. **Inscription:** one line of at most 80 letters cut into the base, shown on
   examine with the carver's name.

All statues are tinted by their material. The old "semioval shield" choice
now gives the semioval shield (it used to match "oval shield" first).

## Figurines

`/obj/item/statue_figurine`: wood, stone, marble, sandstone, bronze, silver
and gold recipes (no research). Each asks for a pose, an optional name and an
inscription, and is tinted by its material (`figurine_<pose>`). A figurine
standing loose on a tile (a table, a shelf, the floor) counts as art for mood
and for the home score (`mood_is_art`); one carried or packed away does not.

## Art and checks

Fable 5.2 drew the poses, robes and figurines: `tests/sprites/create_statue_poses.py`
(regenerate, never hand-edit). Tests: `tests/statue_design` (offline suite
`statue_design`, native probe).
