# Radar station

From 1943 (Powered Flight), a radar station can be built from 25 steel. It is a lattice mast with a turning dipole array and an operator's cabinet (`code/modules/1713/radar_station.dm`, art `icons/obj/structures/radar_station.dmi`).

- **Power:** wire it to a powered cable. While it runs it draws 40 power. If the grid fails it switches itself off.
- **Switching on and off:** use the station to switch it on. Use it again to read the scope or switch it off. Wrench it to bolt it down or unbolt it while it is off.
- **Scope:** shows every aircraft in the air within 60 tiles of the mast. Each contact gives its name (marked as ours when it is registered to the reader's party), distance, bearing, heading, and whether it flies high or low.
- **Scope picture:** reading the scope also opens a window (`code/modules/1713/radar_scope.dm`) that draws the square the array covers as a dark map, north up: water, rock and roads (buildings are not drawn), every runway with its numbers, the beam of each powered ILS localizer, and each aircraft as a blip with a name tag, heading, high or low, and the track it has flown over the last two minutes. Aircraft registered to the reader's party are green, the rest amber. The picture changes once a sweep and closes when the reader steps away or the station goes off. The ground is sampled when a scope is opened and kept for ten minutes.
- **Early warning:** the array sweeps every 5 seconds. An aircraft that was not on the last sweep pings the station and tells everyone within sight of it. The red lamp blinks for two sweeps.
- **Saving:** only whether it is on is saved. The sweep starts again after a load.

![The radar scope with three aircraft, two runways and an ILS beam](assets/radar-scope.png)

The picture above is the scope page the game built for the staged scene in `tests/aircraft/radar_scope_scene.dm`, drawn by Chromium rather than Dream Seeker.

Tests: `tests/aircraft/radar.dm` in the aircraft probe. `tests/aircraft/radar_scope_scene.dm` stages a small land and writes the scope page the game builds for it (see `tests/aircraft/README.md`).
