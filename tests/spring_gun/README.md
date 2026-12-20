# Gun rests and unattended fire

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/spring_gun/probe.dm
```

Runs `code/modules/1713/spring_gun.dm` and `code/modules/projectiles/unattended_fire.dm` in the shared resource-extraction fixture:

- **Gun rest:** a cord can be tied to it; empty it fires nothing; a cord pull fires one round, the bullet leaves the rest's tile with no firer and flies down its line; the gun's next-shot time holds; a lever thrown back fires nothing; turned, it fires the new way; on a vehicle it is a part a lever can work.
- **Protected ground:** barracks ground refuses, and a rest there never fires.
- **Empty:** a gun with no live rounds fires nothing.
- **Turret:** with no gun it offers nothing to a group; with one it fires along its bearing and range with nobody seated; a group set off fires nothing.

Not covered: the bullet's flight and hits (the probe runs no projectile process), the picker of a turret's weapons and the grace period on round maps.
