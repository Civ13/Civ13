# Calories

Calories, the stomach, malnourishment, digestion waste, kidney load and toilet
grace (`code/modules/diet/calories.dm`, defines in `code/__defines/calories.dm`,
design in `docs/calories.md`).

```sh
python3 -B -m unittest discover -s tests/calories -v
python3 tests/ecology_spawning/run_linux.py . tests/calories/probe.dm 300
```

The offline suite (`calories`) checks the source contracts: sleep burns no
calories, an empty stomach never damages, food no longer heals wounds, water
past full fills the bladder, salt loads the kidneys, warnings never raise the
urge and the old hunger slowdown is gone. The native probe runs the production
procs headless: burning and absorbing, the set point and lean
waste, food groups at plenty passing to the bowels, protein loading the
kidneys, calorie-based hunger warnings versus stomach fullness, starvation
only at an empty store, the stuffed stomach,
malnourishment rising and recovering, toilet grace and the Body Status data.
Calories, malnourishment and the diet reserves travelling between regions are
in `tests/travel_condition/probe.dm`.
