# Gardens and topiary

Code: `code/modules/1713/garden_design.dm`. Home decoration plan, phase 4 (C8).

## Hedges and topiary

- A knife on a bush, on help intent, takes a **hedge cutting** (one cutting
  from a bush every ten minutes).
- Used on grass or earth with nothing dense on the tile, the cutting is
  planted as a shaggy **hedge** (3 seconds). Hedges block movement.
- A knife on a hedge clips it into a ball, cone, spiral, tiers or a bird
  (8 seconds). Examine shows who clipped it and how long the shape will last.
- A clipped hedge grows shaggy after **10 real days** unless clipped again.

## Flower beds

- **Flower bed:** 3 wood, basic agriculture (plant pots & decoration), one to
  a tile.
- Rose, sunflower, chamomile or dandelion seeds plant it, in a colour the
  flower can have: roses red, pink, white, yellow or orange; sunflowers yellow
  or orange; chamomile white; dandelions yellow.
- It blooms while watered: 10 units of water from any container. Dry for
  **3 real days**, it wilts until watered again. Rain waters a bed under open
  sky. A shovel digs the flowers out.

A kept topiary and a blooming bed count as art for mood and homes. Art by
Fable: `icons/obj/topiary.dmi` (`tests/sprites/create_topiary.py`).
