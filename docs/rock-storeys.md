# Rock storeys

Rock storeys are the rock under a land, dug storey by storey with no z-level
(`code/modules/multiz/storey_rock.dm`). They are phase 1 of the plan to replace
the cave levels with underground storeys. Until the later phases are built and
the caves are migrated, the cave z-levels and their tunnels stay as they are.

## Depth

| Storeys | What is there | Ores as on |
| --- | --- | --- |
| -1, -2 | Earth: cellars, dug with a shovel (`storey_cellars.dm`) | - |
| -3 to -8 | Rock | underground depth 1 |
| -9 to -16 | Rock | depth 2 |
| -17 to -24 | Rock | depth 3 |
| -25 and deeper | Rock | depth 4 |

The deepest storey is the last one `storey_hide_level` can draw (33 down).
`ROCK_STOREY_TOP` (`code/__defines/turfs.dm`) is the first rock storey.

## Rock only where it is needed

Undug rock has no object. A rock face (`/obj/structure/rock_face`) is made on an
undug tile beside a dug one, on that storey, when the dug tile opens. What the
face holds is rolled then from the land's underground seed for its tile and
storey (`rock_face_vein_at`), against the same chances a pickaxe finds in cave
rock (`mining_proc`), with era gates, continent rates and the depth's ore
factors. The same rock always holds the same vein, and a dug tile never fills
in again. A face at the map's edge is bedrock.

A face is a fitting of its storey (`storey_fittings.dm`): drawn and solid only
there and never opaque. Someone on a rock storey sees their gallery and its
faces; every tile past them is blanked for them alone
(`loft_walls_hidden_turfs`).

## Digging

- **Steps into the rock:** from a cellar floor at -2, or any gallery floor, use
  a pickaxe in hand and pick Cut. The steps go toward the way you face and open
  the rock one storey down. A shovel's cellar steps stop at the rock.
- **Breaking a face:** hit it with a pickaxe. It gives stone, its ore if it has
  a vein (which counts as mining field work), becomes gallery floor, and new
  faces appear past it.
- Rock is dug under anything except water or lava on the surface tile, a tunnel
  shaft to the levels below, a ship, or the map's edge.

## Cost

Rock floors never move, so they are filed by 16x16 map cell
(`rock_floor_cells`) rather than on the world's list of loft pieces. One
marker datum stands for all of them on that list, so checks that ask whether
the world has storeys still see them. Route planning looks them up by cell
(`rock_floor_near`).

## Dark and light

A rock storey shares its tiles' lighting with the land over it. Someone on one
gets their own dark instead (`code/modules/multiz/storey_rock_sight.dm`): a
black picture on every tile of their view, only for their client, drawn over
the land's roofs.

- Rock (not dug, not a face, not their own tile) is solid black.
- The gallery and its faces are lit only by lights on that storey: a lamp on
  its floor, a fitting built there, a torch carried by someone there. A light
  does not shine through rock, and nothing on the land or in a cellar lights
  the rock. With no light a gallery is near black; one's own tile stays just
  visible.
- Roofs over the gallery and the weather are hidden from them, and come back
  when they climb out.
- A lamp in the rock lights at its full range (a lamp in a cellar or
  crawlspace is still cut down, as before).

## Not built yet

Cave climate, natural caverns, water, gas, animals, the
benchmark against cave levels, and the migration of existing caves (Gaia
first, with every build and sleeping character carried over).

Test: `python3 tests/storey_rock/run.py --byond-bin <BYOND bin>`.
