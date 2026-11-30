# Landing craft

`test_lever.py` checks the map landing craft's transport lever.

`ramp_probe.dm` runs the bow ramp frame (`code/modules/1713/machinery/modular_vehicles/ships/landing_ramp.dm`) in the shared resource-extraction fixture. On Linux, load the pinned BYOND libraries first (`source '<pinned BYOND bin directory>/byondsetup'`), then run:

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/landing_craft/ramp_probe.dm
```

It checks that:
- a new ramp is up and walls the bow, while the open side stays open;
- the ramp lowers, and people then walk off the bow;
- lowering it twice does nothing;
- it winches back up and walls the bow again;
- a shot-through ramp jams;
- only a boat with a bow ramp runs her bow row up onto sand, only going ahead, and once beached she goes no further.
