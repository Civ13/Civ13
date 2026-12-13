# Wall and floor finishes

Code: `code/modules/1713/home_finishes.dm`. Native probe:
`python3 tests/ecology_spawning/run_linux.py . tests/home_finishes/probe.dm`.

- **Limewash.** Using a lump of quicklime (lime kiln) on an open container holding
  at least 20 water turns 20 water into limewash: the `paint` reagent in lime
  white `#efe9da`.
- **Tint.** Using a painting pigment on a container with paint tints all of it
  to the pigment's colour (one pigment use; a box of oil paints asks which colour).
- **Coat.** Using a container with at least 5 paint on a built wall or a laid
  floor coats it in 3 seconds. Roads, bridges, carpets, thatch and mats take no
  coat. Walls and stone floors show a wash, wooden floors a stain.
- **Fading.** A coat lasts two weeks of real time (`finish_applied` is
  `world.realtime`), then shows worn patches and no longer counts as finished
  walls for home comfort (`docs/home-comfort.md`). A fresh coat renews it.
- **Era paints** (`code/modules/1713/era_paints.dm`). Limewash mixed in an open
  container becomes distemper with milk (2 paint + 1 milk, Stone Masonry), oil
  paint with linseed oil (2 + 1, Fine Arts) or emulsion paint with latex and
  water (2 + 1 + 1, Industrial Plastics). They are `/datum/reagent/paint`
  subtypes, so pigments tint them and paint buckets mix too. Tint after mixing:
  the mix comes out white. A coat records `finish_kind`; limewash and distemper
  last two weeks, oil paint six weeks and emulsion thirteen weeks. Coating with an
  era paint needs its research node.
- **Saved.** `finish_color`, `finish_kind` and `finish_applied` save with the cover;
  `after_load` redraws it.

The look is `finish_overlay()`, designed by Fable: one colour matrix on an image
of the cover's own icon state at `layer + 0.005`, under cracks and mold, plus
worn patches from existing effect states when faded. No new sprites.

## Dyed furniture fabric

Code: `code/modules/1713/furniture_fabric_dye.dm`. Native curtain regression:
`python3 tests/ecology_spawning/run_linux.py . tests/furniture_joinery/curtain_dye_probe.dm`.

- Padding a bed, chair, sofa or stool with cloth asks for a dye; leather padding
  keeps its own colour. Using another cloth sheet on cloth padding re-covers it
  in a new dye for that sheet.
- Using a cloth sheet on a cloth curtain re-dyes it for that sheet. Plastic
  medical curtains do not take cloth dye.
- The dyes are the tailoring dyes the person knows (`tailoring_known_dyes()`):
  natural dyes with weaving, more with classical dress and fine garments, any
  colour with textile mills.
- `padding_color` saves with the furniture and clears with the padding; the
  existing `_padding` overlay states are tinted, so no new sprites.

## Custom terracotta floor patterns

Lay a plain terracotta floor from kiln-fired tiles. Bring painting pigments,
stand on or next to the floor, and choose **Design Floor Tile**. The same
brush, fill, undo and Design Code tools as canvas painting work on a 16×16
grid. The base colour leaves the clay showing; finishing spends pigment and
sets the pattern. It does not change the floor's structure or salvage.

Choose **Copy Floor Design** to reuse a finished pattern. On another plain
terracotta floor, open the editor and use **Import**. You still need the
pigments. The artist or an admin can **Strip Floor Design** without removing
the tile. Pre-made border, corner and inset variants keep their original art.
