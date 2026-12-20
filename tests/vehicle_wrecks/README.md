# Vehicle wrecks

`probe.dm` is a native probe for wave 5 of the Space Engineers-style vehicle
plan (`vehicle_wrecks.dm`). It builds hand-assembled cars, destroys frames
outright and checks that a car cut in two keeps the half on its axis, that the
cut-off half becomes a wreck (its own vehicle when it still fills a 2 by 2 or
larger rectangle, loose frames when not), that wheels and riders stay with
their half, that the car's corners and layout no longer hold the wreck, and that a wreck
left a week off any registered land plot falls to scrap (whole, for a wrecked
vehicle) while one on a plot, or a working vehicle's frame, never does.

Run it with:

```
pwsh -NoProfile -File tests/resource_extraction/run.ps1 -ByondBin <byond bin> -Probe tests/vehicle_wrecks/probe.dm
```
