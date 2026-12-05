# Battery, hand crank, headlights and jacks

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/vehicle_electrics/probe.dm
```

Runs `code/modules/1713/machinery/modular_vehicles/vehicle_electrics.dm` in the shared resource-extraction fixture:

- **Kinds:** cars take a battery, headlights and jacks; planes do not. A vehicle comes with a full battery.
- **Starting:** a battery start draws its share; a flat battery with no one at the engine refuses and draws nothing; a start with no user is left to the caller.
- **Battery:** it comes out only at the engine's frame, keeps its charge, and a vehicle takes one.
- **Headlights:** only the front row takes one; they light with the engine running on charge and go dark on a flat battery; driving charges net of the lamps; a smashed one goes dark and clears as broken glass.
- **Jacks:** a jack goes only under a wheeled frame; a jacked vehicle cannot drive; a wheel comes off only from a jacked corner; the wrench offers the wheel, the jack and the battery; a hydraulic jack is faster.

Not covered: the hand crank's timer and chance with a real human, `electrics_attackby()` timers, and the art in a client.
