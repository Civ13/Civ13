# Ecology-driven spawning

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/ecology_spawning/probe.dm
```

On Linux or in a cloud session (after `bash scripts/cloud_byond_setup.sh`):

```bash
python3 tests/ecology_spawning/run_linux.py . tests/ecology_spawning/probe.dm
python3 tests/ecology_spawning/run_linux.py . tests/ecology_spawning/freeze_probe.dm
python3 tests/ecology_spawning/run_linux.py . tests/ecology_spawning/on_demand_probe.dm
python3 tests/ecology_spawning/run_linux.py . tests/ecology_spawning/perf_probe.dm 900
```

Production sources run in the shared constructor fixture with ordinary game startup disabled. A probe deer subtype skips AI start-up but registers in the real `deer_count` and living lists. The probe calls `cycle()` directly instead of waiting on the 60-second loop.

`probe.dm` checks the habitat filter (biome, indoor, roofed, occupied, water), ground classes, 8x8 cells, the warm-up, herds up to the target and none above it, dead and tamed animals not counting, busy player cells receiving nothing, unknown heatmap coverage never counting as quiet, stop releasing the heatmap, runtime-only state, animals waiting while nobody is connected, the default species table and type matching, habitat-sized targets and the map cap, which map spawners ecology replaces, when distant animals rest, adult elk breeding, and juvenile elk and dik-diks being ineligible as either parent.

`freeze_probe.dm` runs real walkers across the unwatched-world freeze (#4197): a native `walk_rand` stops and cannot restart while nobody is connected, a subtile wild walk caught mid-pulse is cancelled, ends its pulse through its own transaction and stays still while `ai_step` refuses, and both walk again after a reconnect. It also checks that a hunter stops its active route after giving up on distant prey and keeps a replacement route to a different destination.

`on_demand_probe.dm` drives on-demand land wildlife (`land_wildlife.dm`) with stand-in visitor turfs: plain wild animals standing at start are adopted once (named or befriended ones are not), herds appear in the ring around each visitor up to the species ceiling, one herd of a kind per visitor, unwatched temporary animals leave while carcasses and animals with a stake (a friend, taming trust, a lead) stay for good, young of a temporary parent are temporary, and hunting marks an area (people only, temporary animals only, up to a 90% refusal, fading one kill per half hour) and empties trap lines there.

`perf_probe.dm` is not a pass/fail test; it prints the mob process cost per second for 100-900 animals with and without resting. Results are in `docs/ecology-spawning.md`.

Not established: real client visibility, the scheduler loop on a live server, or how quickly populations recover on a real map.
