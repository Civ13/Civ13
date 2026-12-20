# Station security (`code/modules/station_security/station_security.dm`)

Security access is the access word `security` (`docs/framework/access.md`).

- **Records**: `station_security()` keeps one `/datum/security_record` per
  name: status (None, Wanted, Arrested, Released, Parole), crimes and dated
  notes. `set_status(name, status, by)` and `add_crime(name, crime, by)`; status
  changes are said on the Security channel (`crew_channel_notice`, crew
  headsets from `crew_comms.dm`). The records console lists the crew and anyone
  already on record.
- **Brig cells**: cell doors set `brig_cell`; a `/obj/structure/brig_timer`
  with the same `cell_id` (doors within 7 tiles) holds them shut for 1-30
  minutes (`start(minutes, prisoner, by)`), marks the prisoner Arrested, and
  `release()` opens them and marks them Released when its one addtimer fires or
  security ends it early. A held door refuses everyone (`brig_refuses`, called
  from `access_refuses`).
- **Cameras**: `/obj/structure/security_camera` (tag from its area) join
  `world_security_cameras()`; explosions, bullets or a heavy hit break them and
  a welder mends them. The camera console watches through any working camera
  on its level, like the overwatch laptop (`using_object` + `check_eye`); moving
  away ends the watch.
- **Stun batons**: hold an `/obj/item/weapon/cell`; switched on, a hit spends
  100 Wh and stuns and knocks the target down. A screwdriver takes the cell out
  for the cell charger.

Art reuses existing states: `computers.dmi` `computer` with `comm_logs` /
`comm_monitor`, `wallconsole` for timers, `device.dmi` `camera1`/`camerax`,
`weapons.dmi` `baton`.

Probe: `tests/station_security` (controls `no-hold`, `free-hits`).
