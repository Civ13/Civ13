# Travel condition

A character's lasting body condition travels between regions
(`code/modules/persistence/region_travel_condition.dm`, the `condition` field of
the travel payload): the illness being fought, immunity, illness resistance,
poison tolerance, addiction, drug tolerance, mercury poisoning, hygiene, deeds
still to carve and carved, sea legs and scurvy, the calorie store, malnourishment and the four diet reserves, the most recent 500 studied paper sections. Unknown
entries are dropped and amounts clamped on both sides; a `condition` that is
not a list refuses the payload.

```sh
python3 -B -m unittest discover -s tests/travel_condition -v
python3 tests/ecology_spawning/run_linux.py . tests/travel_condition/probe.dm 300
```

The probe sends a body through `region_travel_payload`, `region_travel_decode`
and `region_travel_build` and checks every field arrives, including malaria, worms and zombie infection, as well as sea legs, scurvy and calories.
