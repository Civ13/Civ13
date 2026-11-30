# Synthetic fuel

On Linux, load the pinned BYOND libraries first:

```bash
source '<pinned BYOND bin directory>/byondsetup'
```

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/synthetic_fuel/probe.dm
```

The probe runs `code/modules/1713/coal_liquefaction.dm` in the shared resource-extraction fixture. It stands in for the cable grid's power and calls the plant's batch proc directly instead of waiting on its timer.

It checks that an empty plant will not start; coal tips into the hopper and water pours in; it will not start without a barrel, with a barrel holding something else, or without power; with coal, water, a barrel and power it starts; a batch turns two coal and ten water into ten petroleum; it shuts down when the coal runs short; a power failure shuts it down without a batch; and taking the plant down leaves the barrel.
