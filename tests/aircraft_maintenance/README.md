# Plane maintenance

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/aircraft_maintenance/probe.dm
```

Runs `code/modules/1713/machinery/modular_vehicles/aircraft/aircraft_maintenance.dm` in the shared resource-extraction fixture on the admin-spawned light plane and a Huey:

- **Sections:** fuselage, wings and tail; damage set on the total lands on the fuselage; worn wings lengthen the roll (8 to 10) and lower the ceiling, failing wings keep her below cruise, torn-through wings refuse a takeoff; welds mend the welded group first, then the worst; worn and torn looks are drawn.
- **Landing gear:** wear per runway and field landing; failing gear buckles off a runway, not on one.
- **Propeller:** wears in flight; worn blades slow the pace and climb; broken blades stop the engine, lose lift, refuse a takeoff and are drawn splintered; swap refusals (wrong kind, engine running, no better spare).
- **Canopy:** cracks only from cockpit hits, shatters at a later one, and the crack is drawn on the windscreen.
- **Window:** covers planes, ready to fly when whole, lists airframe, blades and canopy, Weld buttons on the ground and none in flight.
- **Huey:** one rotor on its mast, no wings, a broken rotor drawn broken and refusing a takeoff.
