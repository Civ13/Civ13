# Vehicle part condition

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/vehicle_wear/probe.dm
```

Runs `code/modules/1713/machinery/modular_vehicles/vehicle_wear.dm` in the shared resource-extraction fixture (10x10, one level):

- **Ground:** firm ground wears running gear at 1x, dirt and sand at 2x, mud at 3x.
- **Wheels:** wear by tile, the worn/failing bands, giving out at 0, mending back to full, and a hit-broken wheel counting as 0.
- **Speed:** the worst wheel sets the step delay factor (1, 1.05, 1.15).
- **Fuel tanks:** a sound tank never leaks; holes (at most three) let out half a unit each per tile driven.
- **Walls and glass:** the full health each wall type had when first drawn, damage never lowering it, steel for walls and glass for windows, 30 a piece capped at full, and a welded breach mended back to the wall's full health.
- **Movement:** a refused reverse step while towing leaves the wheels and fuel unchanged. A successful step still wears the wheels and drains a holed tank.

Not covered: a full human using the tools through `parts_attackby()` (timers, held items), and the art.
