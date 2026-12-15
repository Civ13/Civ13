# Storey and renderer profile

Developer evidence, not a CI suite. Windows only: it connects a real Dream
Seeker client, because the storey sight filter and the line-of-sight
presenter only run for a mob with a client.

```powershell
py -3 tests/storey_profile/run.py --byond-bin "C:/Program Files (x86)/BYOND/bin" --save D:/Civ13Regions/earth/gaia/map_saves --output <fresh folder>
```

The runner copies the given `map_saves` into the fresh folder (the source is
only read), adds the versioned sample config with `ALLOWED_GAMEMODES
PERSISTENCE`, `DAYNIGHT_CLIENT_TINT` and `SKIP_PERSISTENCE_SAVING` (no tokens,
no webhooks), builds `civ13.dme` with `probe.dm` appended and starts the daemon
on a free loopback port. A Gaia save takes about ten minutes to load.

The probe then finds the 16x16 patch with the most storey floor, stands the
client's body there and runs five 20-second stages: ground still, ground walk,
storey still, storey walk and storey change (up and down a stacked tile once a
second). Each stage writes `profile_<stage>.json` (procs) and
`sendmaps_<stage>.json` (map sending; that profiler does not clear between
stages, so subtract the previous stage). `summary.json` has CPU, map CPU, the
peak client image count and the top procs of each stage.

## 2026-12-15 Gaia run (densest patch 209,275, storey 2)

| Stage | Presenter refresh before | after | Masks per refresh before | after | Client images before | after |
| --- | --- | --- | --- | --- | --- | --- |
| ground walk | 53.5 ms | 38.1 ms | 3094 | 1237 | 4794 | 2607 |
| storey walk | 37.8 ms | 42.7 ms | 2558 | 1500 | 4974 | 3916 |
| storey change | 52.3 ms | 42.2 ms | 2858 | 1466 | 4930 | 3587 |

"After" is the presenter and the one-second audit leaving out atoms drawn
above the body's `see_invisible` (other storeys), which BYOND never sends to
that client. The storey walk path is random, so its refresh times vary run to
run. Map sending stayed near 0.5 ms per tick for the one client.

## 2026-12-15 turning in place

The `ground_turn` stage turns the body 90 degrees every 0.3 s with the facing
cone off (`DISABLE_FOV`, as on live); `ground_turn_fov` does the same with it
on, which is what every turn cost before facing left the policy key.

| Stage | Presenter refreshes in 72 turns | Audit records | Average CPU |
| --- | --- | --- | --- |
| ground_turn | 4 (other scene changes) | 4 | 9.9% (same as standing still) |
| ground_turn_fov | 72 at 34.7 ms | 72 at 20.4 ms | 23.7% |
