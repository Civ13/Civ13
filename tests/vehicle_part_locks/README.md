# Locks on vehicle parts

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/vehicle_part_locks/probe.dm
```

Runs `code/modules/1713/machinery/modular_vehicles/vehicle_part_locks.dm` and the cargo hold in `code/modules/1713/factory_logistics.dm` in the shared resource-extraction fixture:

- **Cargo hold:** takes any fitted lock on its lid, one at a time, with its picture; feeder arms neither load nor unload it while it is locked; a locked lock does not come off.
- **Wheel padlock:** only a keyed or combination padlock, and only on a frame with a wheel; other objects still take no lock. Locked, the vehicle cannot drive and the wheel cannot be unbolted even from a jacked corner; unlocked, both work again.
- **Keys:** a key that does not fit the padlock is left to the vehicle's own locks, so ignition and door keys still work on the frame.

Not covered: `do_after` timers for fitting, picking and cutting with a real human, the verbs, and the art in a client.
