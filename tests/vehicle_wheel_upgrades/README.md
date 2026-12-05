# Wheel upgrades

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/vehicle_wheel_upgrades/probe.dm
```

Runs `code/modules/1713/machinery/modular_vehicles/vehicle_wheel_upgrades.dm` in the shared resource-extraction fixture:

- **Ground:** a plain wheel keeps the ground's factor; a mud tyre goes much better on sand and a little slower on a road; chains slow the wheel and double its wear on a road and do nothing for sand; grousers halve track wear off the road.
- **Run-flat:** the insert keeps a worn-out tyre turning once at failing condition, then the tyre breaks.
- **Fitting:** grousers refuse a wheel; a mud tyre needs a jacked corner and comes off only from one; chains go on and off without a jack; one upgrade per wheel; the wrench offers to take it off.
- **Inspect window:** the fitted upgrade is named on the wheel row; a missing upgrade is named, and one on the vehicle floor is found.

Not covered: snow cover under chains (the fixture has no weather), the `terrain_speed_factor()` average on a moving car, and the overlays in a client.
