# Repeat-click payment checks

The main suite checks offline source order; native probes are separate.

A lagged second click is handled while the first click's prompt or build wait
sleeps. These checks keep each listed path re-checking its material, target
and reach after the sleep, and paying with `use()` in the same step, so two
answers cannot both build or both pay. Run:

```
python3 -m unittest tests.repeat_click_payment.test_source
```

The mould pour also has native cases in `tests/stone_molds/casting.dm`. The
plastic plant prompt also has a native probe for both pot sizes, covering
an unanswered prompt, cancellation and an accepted design:

```
python3 tests/ecology_spawning/run_linux.py . tests/repeat_click_payment/plastic_plant_probe.dm
```

Neither probe uses Dream Seeker or a live world.
