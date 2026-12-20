# Vehicle part groups, lever board and seat buttons

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/vehicle_part_groups/probe.dm
```

Runs `code/modules/1713/machinery/modular_vehicles/vehicle_part_groups.dm` in the shared resource-extraction fixture:

- **Parts:** a frame offers its door and headlight separately, a bare frame nothing, and anything a cord works (a bell) joins a group too; the vehicle lists every workable part aboard.
- **Groups:** membership is per part and function; the vehicle lists its group names; working a group opens every door, then shuts them; locked doors stay shut; the lamps switch keeps a headlight dark with the engine running and lights it again; a bell has no on or off.
- **Lever board:** one aboard is the vehicle's control panel; one off a vehicle stands on none.
- **Seat buttons:** up to six per seat, picking one again takes it away; sitting down grants a button per lever and standing up removes them; a seat off a vehicle gives none.

Not covered: the picker windows, the crew check for strangers (`vehicle_fitting_refusal`, tested with the vehicle papers) and the buttons in a client.
