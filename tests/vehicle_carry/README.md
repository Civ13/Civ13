# Carrying vehicles on vehicles

`probe.dm` is a native probe for wave 4 of the Space Engineers-style vehicle
plan: a premade car parked on a built hull's deck. It checks that the car rides
a step and a turn of the ship whole (every part where it was against its axis,
facing the axis's way, its fuel kept) and still drives on the deck afterwards.
Then `code/modules/craft/vehicle_lashing.dm`: a loose car slides and scrapes its
wheels when the ship comes about; a stopped car wholly on her deck can be
lashed, then cannot drive and rides out a turn unscraped; casting off drops the
straps; a car on the sand has nothing to lash to.

    pwsh -NoProfile -File tests/resource_extraction/run.ps1 -ByondBin <bin> -Probe tests/vehicle_carry/probe.dm

It expects `"failures": 0`. Sea crossings already carry garage-sized vehicles
(`ship_crossing_cargo.dm`, covered by the ferry and frame ship crossing probes).
