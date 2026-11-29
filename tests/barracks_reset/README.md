# Barracks reset

`code/modules/tdm_barracks/barracks_reset.dm` puts the TDM Barracks back as
mapped after it has stood empty for five minutes.

`probe.dm` lays the real Barracks map onto a blank probe world, dirties it
(dropped gear, a moved bench, a removed fountain, a stray mob, blood) and checks
that a reset brings back every mapped object exactly once, restores changed
turfs and leaves nothing extra:

```bash
bash scripts/cloud_byond_setup.sh   # once per container
CIV13_BARRACKS_MAP="$PWD/maps/special/tdm_barracks.dmm" \
    python3 tests/ecology_spawning/run_linux.py . tests/barracks_reset/probe.dm 600
```
