# Gun rests and unattended fire

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/spring_gun/probe.dm
```

Runs `code/modules/1713/spring_gun.dm` `code/modules/projectiles/unattended_fire.dm` `code/modules/1713/circuit_turret.dm` and `code/modules/1713/ammo_feed.dm` in the shared resource-extraction fixture:

- **Gun rest:** a cord can be tied to it; empty it fires nothing; a cord pull fires one round, the bullet leaves the rest's tile with no firer and flies down its line; the gun's next-shot time holds; a lever thrown back fires nothing; turned, it fires the new way; on a vehicle it is a part a lever can work.
- **Protected ground:** barracks ground refuses, and a rest there never fires.
- **Empty:** a gun with no live rounds fires nothing.
- **Turret:** with no gun it offers nothing to a group; with one it fires along its bearing and range with nobody seated; a group set off fires nothing.
- **Circuit turret:** the mount finds the rest on its tile and counts its rounds; a badge carried in a pack answers; a matching code holds fire, another is fired on and the rest is laid on the target; a badge taken away gets its owner fired on and spares whoever holds it; past ten tiles or behind a wall is unseen.
- **Belt feed:** a dry gun clicks; a crate alone feeds nothing; a fitted feed takes nothing from a padlocked crate, and once unlocked loads the spare magazine and fires, dropping the empty one at the rest.

Not covered: the bullet's flight and hits (the probe runs no projectile process), the picker of a turret's weapons and the grace period on round maps.
