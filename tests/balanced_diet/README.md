# Raw animal fat

Run this isolated regression with the current pinned Linux BYOND:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/balanced_diet/animal_fat_probe.dm
```

It takes a bite from a real raw animal-fat item and metabolizes it, verifying
that Examine and the resulting reserve report fat, not carbohydrate, protein,
or vitamins. Uneaten lard gives no credit.
