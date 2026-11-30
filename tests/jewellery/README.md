# Jewellery

Rings, brooches, pendants and circlets in copper, bronze, brass, silver or
gold, with a set stone and an engraving (`code/modules/1713/jewellery.dm`,
docs/jewellery.md).

- `test_jewellery.py`: offline contracts: recipes, research, the worn-circlet
  hook, prompts and the art states. CI suite `jewellery`.
- `probe.dm`: native probe of metals, value, the gem and engraving overlays,
  the worn overlays and engraving cleaning:

```
python3 tests/ecology_spawning/run_linux.py . tests/jewellery/probe.dm 300
```
