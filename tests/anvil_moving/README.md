# Moving and breaking up anvils

Run the native probe with the pinned BYOND version.

```sh
python3 tests/ecology_spawning/run_linux.py . tests/anvil_moving/probe.dm 120
```

It checks that bare hands can pull an anvil that nobody bolted down, that a wrench bolts and frees it, that the
bolts are saved, and that a wooden hammer with harm intent breaks up a stone anvil for 12 stone. An iron anvil,
help intent, and an anvil somebody is working at are the refused cases.
