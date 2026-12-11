# Petroleum lifecycle regression

Run with the BYOND pin in `tools/byond/version.json`:

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<BYOND bin directory>' -Probe tests/petroleum_lifecycle/probe.dm
```

The shared launcher compiles production sources with ordinary game startup disabled and uses temporary output and save storage. The fixture closes its listening port. It checks repeated barrel restart requests, a bounded ten-unit extraction batch, full/deleted barrels, null-safe unload/save, barrel return on destruction, removed springs, callback settlement, and single-chain spring refill. Real disk-backed entry and populated-turf round trips check well identity, both connected/spare barrels, petroleum, relinking and a fresh extraction deadline. Empty saved wells must never claim unrelated floor barrels.

Click an empty wooden well to connect a nearby non-full barrel. Saving stops extraction while retaining the barrel in native contents; unloading or destroying the well returns the live barrel to the turf.

Off the continents the wooden well keeps its endless spring. This test does not establish full-world save compatibility, graphical gameplay acceptance, production memory stability, or finite hydraulic fracking. Extended CI runs this probe alongside the resource extraction fixture.

## Orphan barrel recovery

`python3 -m unittest discover -s tests/petroleum_lifecycle -p 'test_*.py' -v`
executes the complete production ownership helpers with fake engine boundaries,
including controls that restore the old full-barrel filter and single-barrel
destruction. The registered `oilwell_barrels` suite is offline evidence only.

The native probe also saves and reloads a turf containing a well with four
unlinked barrels (two full, one empty and one part-filled with water), plus an
unrelated floor barrel. It verifies exact counts and reagent totals, original
object identity during manual/automated removal, pipe output, refusal of another
insert, and destruction both with and without a runtime link. The shared
chemistry probe adds automatic acceptance/offer/take checks for a full orphan.

A well recovers one contained barrel at a time, regardless of capacity. Repeated
manual removals or automation requests expose the remaining barrels; destruction
returns every contained barrel to the turf. No replacement barrel or reagent is
created. An unrelated floor barrel is only selected by explicit floor loading.
These entry/turf fixtures do not establish full-world or live-save acceptance.

## Offshore drilling rigs

`tests/petroleum_lifecycle/offshore_probe.dm` runs through the same launcher
(`-Probe tests/petroleum_lifecycle/offshore_probe.dm`; on Linux
`python3 tests/ecology_spawning/run_linux.py . tests/petroleum_lifecycle/offshore_probe.dm`).
It pins the 8-tile field model, checks that old rigs still relink their barrels,
and verifies production, shared stock, depletion, support loss and a disk
round trip at zero reserve. A new rig will not pump without a power source and
cannot substitute an ordinary bridge after its fixed support is destroyed.
The fixture does not establish player-facing placement or cargo acceptance.

## Land oil fields

`tests/petroleum_lifecycle/land_probe.dm` runs through the same launcher
(`python3 tests/ecology_spawning/run_linux.py . tests/petroleum_lifecycle/land_probe.dm`).
On an all-desert world it checks the field layout, the shared cell reserve,
spending, migration of a new field 4 to 12 cells away, recovery after the wait,
the one-time spring claim and the saved record fields. It compares prospecting reach
on open surface ground and on the loft directly above it. It does not exercise a
continent map, provinces or a disk round trip.
