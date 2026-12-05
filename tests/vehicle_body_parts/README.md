# Doors, glass and panels as parts

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/vehicle_body_parts/probe.dm
```

Runs `code/modules/1713/machinery/modular_vehicles/vehicle_body_parts.dm` in the shared resource-extraction fixture:

- **Kinds:** car doors, glazed doors, windshields, windows and plain walls come off as their parts; armour, a model's own hull sections and wrecked walls do not.
- **Sides:** a side facing another frame of the same vehicle is inside and takes no part; a bare frame offers its open outer sides.
- **Doors and locks:** a frame with no door has nothing to lock; a fitted door opens and carries the lock; taking it off leaves no lock.
- **Round trip:** a damaged door comes off with its health and what it held new, shut, and goes back the same, mendable to full.

Not covered: a human using `body_parts_attackby()` (wrench in the other hand, the locked-from-outside refusal, timers), and the art in a client.
