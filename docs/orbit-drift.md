# Free heading and drift in orbit

Things floating free in orbit, such as module pods and satellites, can face
any angle and move any way by pixels instead of hopping whole tiles. The core
is `code/modules/space/orbit_drift.dm`; its probe is
`tests/orbit_world/drift_probe.dm`.

## Model

- **Heading**: whole degrees clockwise from north, `orbit_heading` on
  `/obj/structure` (saved). `set_orbit_heading()` normalises it and calls
  `orbit_heading_drawn()`, which turns the sprite; objects with their own
  transform override that hook.
- **Velocity**: `vel_x`, `vel_y` in pixels per second on a
  `/datum/vehicle_offset/drift` (`drift_body()` makes it). Space has no drag:
  a `push(px, heading)` keeps the body coasting until a `brake()`, a
  counter-push or a bump. `ORBIT_DRIFT_MAX_SPEED` caps it.
- **Spin**: degrees per second. `twist()` adds a free spin; `turn_by(deg,
  rate)` is an RCS turn that stops by itself on the asked heading.
  `ORBIT_DRIFT_MAX_SPIN` caps it.

## Movement

The drift is a `/datum/vehicle_offset` (see `docs/vehicle-offset.md`): each
step turns velocity into a pixel advance, `pulse()` writes the sub-tile
offset and runs the whole-tile step when the offset passes half a tile, so
tiles stay the truth for contents, saves, collisions and docking. A refused
tile (`can_cover()`) zeroes that axis of the velocity and calls
`orbit_drift_bumped(dir, speed)` on the body; bodies with a bigger footprint
(pods) override `can_cover()`.

It steps every tick while a player is within view range and once a second,
by the same distance, with nobody near. It stops stepping at rest and calls
`orbit_drift_stopped()`.

## Saves

Velocity and spin are runtime only. A save squares every drifter on its tile
(`vehicle_offset_snap_all()`); a drift caught by a save waits it out and goes
on. After a reload a body starts at rest, facing its saved heading.

## Helpers

`orbit_heading_normal()`, `orbit_heading_delta()` (short way round),
`orbit_heading_cardinal()` (square within `ORBIT_HEADING_SQUARE` degrees,
used for docking) and `orbit_heading_name()` (compass name).

## Plan

1. This core.
2. Module pods turn and thrust at any angle; magboots clamp a person to a
   pod's surface and keep them from stepping off any surface into space.
3. Satellites as objects in orbit whose pointing affects their ground link.
4. Station attitude hold: knocks, drift penalties, RCS jets and gyroscopes.
5. The sky turns around the crew aboard a turned craft, with a heading
   compass.
6. Prototype: turning nearby objects around the crew as well.
