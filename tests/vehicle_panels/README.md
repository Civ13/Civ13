# Clockwork cam board and relay panel

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/vehicle_panels/probe.dm
```

Runs `code/modules/1713/machinery/modular_vehicles/vehicle_panels.dm` (with `vehicle_group_set()` in `vehicle_part_groups.dm`) in the shared resource-extraction fixture:

- **Groups:** a group can be set on or off, and setting it again moves nothing.
- **Cam board:** it is the vehicle's control panel; an unpegged drum does not start; steps need on, off or work; a step with no gap plays at once, later steps play in order and the drum stops after the last; a turning drum does not restart; eight pegs at most; a lever can start the drum. The probe runs no timer subsystem, so it plays queued steps by hand.
- **Relay panel:** only known sensors can be wired; a flat battery leaves it dead; a person beside a door trips "someone at a door" and "someone near"; each relay acts once each time its sensor comes on; a parked vehicle reads stopped; no tank never reads fuel low.

Not covered: the picker windows, the timer between steps and between sensor checks, and "moving" while driving.
