# Wall layers: linings and plaster

Code: `code/modules/1713/wall_layers.dm`, with the lining list in
`code/game/objects/building_insulation.dm`. Native probe:
`python3 tests/ecology_spawning/run_linux.py . tests/wall_layers/probe.dm 300`.

A built wall can take a lining, then plaster, then a coat of paint
(`docs/home-finishes.md`).

| Lining (2 of the stack) | Insulation | Research |
| --- | --- | --- |
| Leaf matting (leaves) | +0.10 | - |
| Straw, cloth | +0.15 | - |
| Fur (pelts) | +0.20 | - |
| Wool | +0.25 | - |
| Mineral wool (fibreglass) | +0.35 | Modern Construction |
| Foam board (plastic) | +0.40 | Synthetic Fabrics |

Mineral wool and foam board count half until plastered over.

| Plaster | Cost | Insulation | Research |
| --- | --- | --- | --- |
| Clay daub | 2 clay | +0.05 | - |
| Lime plaster | 1 quicklime | +0.10 | Stone Masonry |
| Wallboard | 1 particle board | +0.10 | Modern Construction |

- Plaster goes on with the stack, not on harm intent. A plastered wall can't be
  relined: a crowbar (not on harm intent) strips the plaster and the paint over it.
- Any plaster closes the gaps of an unchinked log wall (counts as chinked).
- Lime plaster keeps rain off cob and adobe like a coat of limewash does
  (`earth_building.dm`).
- With no paint, a plastered wall shows its plaster tone through the existing
  finish wash (`finish_overlay`). No new sprites.
- `wall_plaster` saves with the cover.
