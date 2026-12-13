# Linked building levels

Run with pinned BYOND 516.1681:

```
<verified-python> tests/building_levels/run.py --byond-bin <bin> --output <empty-directory>
<verified-python> tests/building_levels/run.py --byond-bin <bin> --negative-control pair --output <empty-directory>
<verified-python> tests/building_levels/run.py --byond-bin <bin> --negative-control support --output <empty-directory>
```

The offline native world runs production slab allocation, roof/covers constructors,
support resolution, paired removal, wall/door support removal, save-overlap
collapse retry, and per-level disk entry saves/restores.
Normal map/controller startup is disabled. The probes close the native port in
world.New(); this does not provide OS network isolation or prevent the native
listener before world.New(). The probe is not a connected-player test,
full-map performance benchmark, or fresh-process expanded
world restoration test. The latter depends on the saved-dimension bootstrap work.
Do not enable this feature on a persistent public host before that dependency is
merged and its full restart contract passes.

A roof builder adds a linked floor on the level above. Floor covers placed over
open air add the matching roof below. Ground-level floor finishes retain their
existing behavior. Existing mapped roofs and tent canopies are not converted.
Grounded supports permit the storeys of their material (`code/__defines/building_tiers.dm`):
light walls two, timber four, clay brick six, stone and brick ten, concrete walls and pillars
twenty, and steel thirty-six; all supporting levels must have sufficient strength. Soft ground
carries two storeys: taller buildings need their ground-floor supports on rock,
mapped masonry or a stone, brick, concrete or metal floor. New roofs from the
second storey up also need a support within one tile or two supports on
different sides, and each upper support needs a support of the same strength
within a tile of it on the floor below. Standing roofs keep the plain support
rule, so these design rules never bring down an existing building. Nothing is
saved for any of this: storeys and strength are worked out from what stands. Wall reach is
one tile, stone pillar/wall turf two, timber roof pillars three, and doors support
their own tile. Removing a support schedules the normal roof collapse check;
removing either slab face removes its partner and exposes the floor opening.

New levels are open air, with no broken-floor render registry. Expansion is
bounded by the shared total-cell budget, default 1,400,000 cells and six roof-added
planes (a map opts in with `building_levels`), with lower-only host settings. Existing structural ceilings remain;
see `docs/new-z-budget.md`. Native BYOND allocates the default turf synchronously;
replacement is budgeted across ticks. These bounds do not establish low latency
or sufficient heap/save/player headroom. The support-tier fixture uses seven
compiled levels; first-roof allocation has separate budget/lighting probes.

The focused lighting-gravity mode uses actual lighting startup, native turf
replacement, and production forceMove/Entered. It records the replacement
callback separately from the explicit entry challenge. An ordinary anchored
item and an ordinary mob must still fall. The mutation removes only the renderer
exemption; it must fail on renderer entry, with the physical payload checks intact.

```
<verified-python> tests/building_levels/run.py --source-check --lighting-gravity
<verified-python> tests/building_levels/run.py --lighting-gravity --byond-bin <bin> --output <empty-directory>
<verified-python> tests/building_levels/run.py --lighting-gravity --negative-control lighting-gravity --byond-bin <bin> --output <different-empty-directory>
```

This mode does not establish first-roof allocation timing, missing-corner repair,
duplicate-overlay cleanup, torch behavior, or client rendering. A passing explicit
entry check must not be described as proof of the incident's natural trigger.

The separate first-roof probe starts at z1, calls production lighting startup,
constructs the actual supported roof to allocate z2, checks every ground tile
for one overlay, then switches an actual torch on/off through update_icon and
drains the production light queues. It records upper renderer/corner state
without claiming the gravity fix supplies missing upper corners.

```
<verified-python> tests/building_levels/run.py --lighting-roof --byond-bin <bin> --output <empty-directory>
<verified-python> tests/building_levels/run.py --lighting-roof --allocation-interleave --byond-bin <bin> --output <different-empty-directory>
```

The roof-path lighting-gravity control is retired from CI. Since #3898 the
first roof allocates the plane as lazy open air: no lighting renderer is built
on it during allocation, so removing the renderer guard no longer changes the
roof probe's result (it passed on master 243a3c0 with the guard removed). The
guard itself stays covered by the `--lighting-gravity` probe and its control.

The explicit allocation-interleave adapter pauses for six ticks immediately
after native maxz expansion so real delayed lighting can run before replacement.
This proves or rejects that scheduling path; it is not evidence that a tiny
unadapted allocation naturally yields for that duration. The controls neither
inject a black renderer nor replace Entered or the turf.New content loop.

The existing linked-building CI step runs the lighting profiles when this
suite is selected. New executable tests select the suite on pull requests;
existing-suite reruns also remain available through the existing regression inputs.

New native growth is refused in production while memory admission is UNMEASURED.
The accepted-growth lighting probe explicitly instantiates the tests-only
`fixture_admission` subclass; it is not a validated memory profile. The ordinary
support fixture uses compiled planes. Production default rejection, paid-item
preservation and existing-plane reuse are checked by `tests/new_z_budget`.

## Standing building level

A map with `building_level_standing` (Gaia) adds its building level at round
start instead of with the first roof, once the startup import has settled
(`code/modules/multiz/standing_building_level.dm`). A pending or failed import
is never followed by growth, so an older save with fewer levels still loads.

```
<verified-python> tests/building_levels/run.py --standing --byond-bin <bin> --output <empty-directory>
<verified-python> tests/building_levels/run.py --standing --negative-control standing-import --byond-bin <bin> --output <different-empty-directory>
```

## Underground floors beside building levels

Lands have no dug cave level any more: their underground is rock storeys, and
the compiled cave of Gaia, Desert, Jungle and Mars is retired. Both modes first
check that a land with a retired cave keeps it out of the level column, so the
Tunnel and ant digs find no level under the surface and nothing digs a new one.
They then run a map with a compiled first floor under its ground (as a mine's
first floor is compiled) that also sets `building_levels`, so its added floors
and its open-air levels lie in whatever order they were added. `--cave` adds
the standing level and then digs the second floor, so that floor lies between
the first and second storey; `--cave-first` digs first. Both check the up/down
links, the roof count, the save kind of each level and the production
admission rules. `cave-retired-column` puts the retired cave back in the
column and must fail.

```
<verified-python> tests/building_levels/run.py --cave --byond-bin <bin> --output <empty-directory>
<verified-python> tests/building_levels/run.py --cave-first --byond-bin <bin> --output <different-empty-directory>
<verified-python> tests/building_levels/run.py --cave --negative-control cave-step-over --byond-bin <bin> --output <different-empty-directory>
<verified-python> tests/building_levels/run.py --cave --negative-control cave-roof-count --byond-bin <bin> --output <different-empty-directory>
<verified-python> tests/building_levels/run.py --cave --negative-control cave-retired-column --byond-bin <bin> --output <different-empty-directory>
```
