# Car to tank conversions

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/vehicle_conversions/probe.dm
```

Runs `code/modules/1713/machinery/modular_vehicles/vehicle_conversions.dm` in the shared resource-extraction fixture on a hand-assembled 2x2 car:

- **Armour plates:** a plate makes a tank wall; a car refuses it; a heavy vehicle takes it; a player's plate comes off as a plate; stock tank armour does not.
- **Axis swap:** no heavy axis beside it and no jack are each named; the swap moves every frame onto the heavy axis in the same facing, keeps the name and battery, leaves the old car axis loose where the heavy one stood, and keeps the jack; the old axis is then offered to swap back.
- **Turret:** no turret beside it is named; a loose built turret and gunner's seat beside it go on the vehicle and the seat is fitted; the window shows the axis and what the turret still lacks.

Not covered: a human doing the timed jobs, keys carried across (needs the key service), and a cannon fitted (the fixture has no cannon setup).
