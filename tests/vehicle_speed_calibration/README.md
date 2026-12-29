# Vehicle Speed Calibration & High-Fidelity Mechanics Verification

Black-box acceptance and regression suite for Civ13 vehicle speed calibration (R4) and high-fidelity water, air, weather, crewing, and persistence mechanics across small boats, built hulls, carriers, frame ships, submarines, submersibles, aircraft, helicopters, gliders, airships, amphibious APCs, land vehicles, and trains.

## Running

### Offline source & contract suite
```powershell
py -3 -B -m unittest discover -s tests\vehicle_speed_calibration -v
```

### Native headless runtime probe (Windows, pinned BYOND 516.1694)
```powershell
.\tests\resource_extraction\run.ps1 -ByondBin "C:\Program Files (x86)\BYOND\bin" -Probe tests/vehicle_speed_calibration/probe.dm
```

### Native headless runtime probe (Linux / WSL2)
```bash
python3 tests/ecology_spawning/run_linux.py . tests/vehicle_speed_calibration/probe.dm 300
```

## Coverage

- **Real `world.time` / tick-quantized speed benchmarks (`world.tick_lag = 0.4` ds):** compares actual multi-tile transit times against human walking (`2.85 ds/tile` = `3.51 tiles/s`) for dugouts (solo/2-crew), outriggers (paddle/400cc), unpowered and powered `/boat`, `/boat/rhib`, `/boat/sailboat`, built sea hulls (`/datum/craft/water`), turf carriers (`/datum/vessel/carrier`), open-ocean cruise (`< 3 min` per 900 tiles) and storm scaling, `/datum/craft/air`, `axis/ship` / `axis/ship/heavy`, `axis/ship/submarine`, `/obj/structure/submersible`, `pedal_airship`, and `aircraft/glider`.
- **Small craft, crewing & disconnect cutoff:** engineless `/boat` paddle control via `wheel/attack_self`, RHIB 4-gear preservation on `check_enginepower(400)`, sailboat glide/swamp/canal compliance, immediate driver disconnect/incapacitation cutoff, fuel/stamina time-distance normalization, `vehicle_offset` ocean chunking stability, and `sail_pace()` non-mutation of `speedlist`.
- **Amphibious APCs & black ice:** `mtlb`, `m113`, `bmd1`, `bmd2`, `btr80` shore-to-deep-water entry, straddling, `do_matrix()` water turns, breakers/canal refusal, no grass-to-dirt track ripping on water, open-door/breach flooding, negative control `/car` rejection; `weather_glazed_at()` traction/coast/bounded-skid vs tracked `t34`.
- **Air & submarine edge cases:** inflight headwind/tailwind speed delta, safe obstacle/edge-checked crosswind drift, freezing-rain `icing_level` drag and warm-air melt, thick-fog landing warnings, airborne lightning targeting `air_hull` gas cells, glider thermal lift, and submarine `emergency_blow()` surface-obstacle and lock-out safety.
- **Persistence regression:** `before_save()` / `after_load()` and `datum/extraction_vehicle_codec` round-trips verifying `bilge_water`, `amphibious`, `persistence_runtime_var()` exclusions for `tmp` weather/drift vars, and restored mobility.
