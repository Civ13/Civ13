# Inspect vehicle window

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/vehicle_inspection/probe.dm
```

Runs `code/modules/1713/machinery/modular_vehicles/vehicle_inspection.dm` in the shared resource-extraction fixture on a bare 2x2 car:

- **Naming:** corners and frames are named by where they sit; body rows by their place along each side.
- **Ready to drive:** a bare frame lists what it still needs (engine, seat, wheels).
- **Job ids:** they round trip, and forged kinds, frames or sides are refused.
- **Rows:** empty corners, the engine and seat, open sides and front headlights offer Fit; the window has one section per body side.
- **Finding things:** a missing part or tool is named; parts on the vehicle floor and loose spare wheels beside it are found; the usual part is picked for each side; replacing a wheel needs a spare in better shape, a jack and a wrench.
- **Everything I can:** only the jobs with tools and parts at hand are queued.

Not covered: a human walking the queue (routing, hands, timers), which the fixture cannot create, and the window in a client. The panel itself was rendered from this probe's data with the production tgui bundle.
