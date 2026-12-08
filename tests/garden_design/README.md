# Gardens and topiary

Hedges grown from cuttings and clipped into shapes, and flower beds that bloom
while watered (`code/modules/1713/garden_design.dm`, docs/garden-design.md).

- `test_garden_design.py`: offline contracts: recipe, research, the mood
  hook, the art states and the saved time stamps. CI suite `garden_design`.
- `probe.dm`: native probe of clipping, unseen hedge regrowth after loading
  and reclipping, blooming, wilting, rain and the art rule:

```
python3 tests/ecology_spawning/run_linux.py . tests/garden_design/probe.dm 300
```
