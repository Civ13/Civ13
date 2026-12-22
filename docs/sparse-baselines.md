# Sparse baselines

A saved level keeps only the cells that differ from what an untouched cell of
that level is. A *baseline* says what an untouched cell is. This page is about
the baselines; the save format around them is described in
`code/modules/persistence/functions.dm` ("Sparse levels").

## Naming a level's baselines

A map answers `sparse_baselines(z)` with a list of `/datum/sparse_baseline`
types, in the order a cell is checked against them, or null for the usual ones
(ground on mapped levels, open air on added ones):

```dm
/obj/map_metadata/my_map/sparse_baselines(z)
	return z == 1 ? list(/datum/sparse_baseline/authored, /datum/sparse_baseline/orbit) : null
```

- A cell the **first** baseline calls untouched is left out of the file.
- A cell a **later** one knows costs one number in the level's grid of plain
  cells. Above: a wall taken down to open space is written as "space", not as a
  cell.
- Every other cell is written: in full, or as a template when it is an empty
  tile whose changed fields are plain numbers and texts.

| Baseline | An untouched cell is | Used by |
| --- | --- | --- |
| `ground` | the most common unchanged tile of the level (rock, sea) | mapped ground levels |
| `building` | open air | added levels |
| `orbit` | bare vacuum | the orbit region |
| `generated` | what a generator lays there, from the coordinates and a seed | maps with generated terrain (subtype it) |
| `authored` | what the shipped map has there | the persistent station |
| `fixture` | a turf type a test names | tests |

The first three and `fixture` write the same bytes they did before baselines
had datums, and older saves of them load.

## Making one

Subtype `/datum/sparse_baseline` with its own `kind` (it is written in the
save: never change it later) and answer what differs:

- `find_turf()`: the turf type every untouched cell has, or null when the level
  has none (it is then saved in full).
- `cell_type(x, y)` and `cell_fields(x, y)` with `per_cell = TRUE`: for a level
  whose untouched cells are not all alike. `/datum/sparse_baseline/generated`
  does this; its answers may depend on nothing but `x`, `y`, `z` and `seed`. The
  seed is in the save, and a level saved with another seed is refused instead
  of being laid wrong.
- `untouched(T)`: only when the usual rule does not do: right type, right area,
  every saved field as laid and nothing to save on it. When in doubt say FALSE:
  a cell written needlessly costs a few bytes, one left out wrongly is lost.

## The shipped map (`authored`)

`code/modules/persistence/authored_baseline.dm`. For a fixed map that players
change little by little.

- **At start** every cell gets a *print*: a digest of everything the save would
  write for it, its containers' contents included. It is taken after the map
  settled and before a round can start (about 20 s for the 144x100 station).
- **At save** the print is taken again. The cell is left out only when it is
  the same, so any field the save writes counts as a change, new fields
  included. A cell is also written when something saved elsewhere is linked to a
  thing on it, or when something moved over it while the save ran.
- **At load** the server has just built the same map. Untouched cells stay as
  they are; only saved cells are cleared and rebuilt.

What follows from that:

- **The map may change between versions.** Untouched cells take the new map,
  cells players changed keep what players made of them. The size of the map may
  not change: such a save is refused, as on every map.
- **A load needs a server that just started.** On one that people have played
  on, the untouched cells are no longer as shipped. The load is refused before
  anything is cleared, with "Restart the server to load this save."
- **Random map contents are drawn again** at each start in the cells nobody
  touched.
- A field the running map works out by itself (which cables a cable joins) is
  no change. Its type says so in `persistence_map_rebuilt_var(key)`, and
  `sparse_level_loaded(z)` lets the map join kept and loaded things again.

## Checks

`tests/sparse_baselines/run.py` saves and loads each kind in separate
processes, loads saves older builds wrote (`old-saves/`), and with
`--against REF` compares this build's files with those of the revision REF byte
for byte.
