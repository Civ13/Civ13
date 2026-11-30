# Radar station

From 1943 (Powered Flight), a radar station can be built from 25 steel. It is a lattice mast with a turning dipole array and an operator's cabinet (`code/modules/1713/radar_station.dm`, art `icons/obj/structures/radar_station.dmi`).

- **Power:** wire it to a powered cable. While it runs it draws 40 power. If the grid fails it switches itself off.
- **Switching on and off:** use the station to switch it on. Use it again to read the scope or switch it off. Wrench it to bolt it down or unbolt it while it is off.
- **Scope:** shows every aircraft in the air within 60 tiles of the mast. Each contact gives its name (marked as ours when it is registered to the reader's party), distance, bearing, heading, and whether it flies high or low.
- **Early warning:** the array sweeps every 5 seconds. An aircraft that was not on the last sweep pings the station and tells everyone within sight of it. The red lamp blinks for two sweeps.
- **Saving:** only whether it is on is saved. The sweep starts again after a load.

Tests: `tests/aircraft/radar.dm` in the aircraft probe.
