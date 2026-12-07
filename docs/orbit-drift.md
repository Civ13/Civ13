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

## Module pods

`code/modules/space/orbit_pods.dm`. A pod drifts on a
`/datum/vehicle_offset/drift/pod`, whose `can_cover()` checks the whole 5x5
footprint (`orbit_pod_blocker()`). Its RCS menu (`orbit_pod_steer()`, at the
pod, an orbit console or the station steward) turns it to a heading, turns
45 degrees, pushes ahead or toward a heading, or brakes to a stop. Propellant:
one unit per `ORBIT_POD_DV_PER_UNIT` (16) px/s pushed or braked, one per
`ORBIT_POD_TURN_PER_UNIT` (45) degrees turned. A bump faster than
`ORBIT_POD_RAM_SPEED` (24 px/s) buckles its frame; slower ones just stop it
that way. Hard docking needs the pod at rest, square to a cardinal heading
(within 5 degrees) and within 4 px of its tile. The sprite is
`icons/obj/orbit_pod.dmi` (160 px, centred with `pixel_x/y = -64`).

## Magboots

- A person wearing magboots with the mag-pulse on can clamp onto a pod's hull
  (click the pod, or drag yourself onto it). They are buckled to it and
  carried by its drift; the movement keys fly it (`relaymove()`, routed from
  `mob_movement.dm`): forward pushes 8 px/s, back brakes 8 px/s, left and
  right turn 15 degrees, each at the same propellant rate as the menu (a
  fraction of a unit). Resist to let go. The rider faces the side nearest
  the pod's heading.
- On an orbit world a magbooted person never pushes off into space: a step
  whose destination has no handhold within reach is refused
  (`/turf/floor/space/orbit/Exit()` in `orbit_eva.dm`), so they walk along
  hulls and around corners instead. A pod's whole footprint counts as a
  handhold (`orbit_pod_hull_at()`).

## Satellites

- A satellite launched from a ground world (`satellites.dm`) is still
  recorded in its ground station, and with an orbit world in the shard group
  it also flies up as a freight payload with a `satellite` field and no cargo
  (`orbit_satellite_send_up()`, `orbit_freight.dm`). It arrives as
  `/obj/structure/orbit_satellite` on the arrival plane, facing 180 degrees
  (the world below). Survey orbiters stay ground-only.
- It points while its heading is within 20 degrees of 180 and it is not
  spinning. The orbit world's shard status carries `satellites` (id and
  `ok`); a ground station keeps each satellite's id in `sat_ids` and
  `talks_to(kind)` drops a satellite reported off pointing. With no word, a
  satellite counts as pointing.
- Anyone beside it can shove it; a drifting pod that bumps into it knocks it
  spinning. With its attitude hold on it corrects shortly after: 1969 kinds
  burn one unit of RCS propellant (40 unit tank, refilled with rocket
  propellant) and brake any drift; 2013 kinds (navigation, data relay) turn on
  gyroscopes for free but cannot brake. Only its party may switch the hold,
  point it or refill it.
- Saved: kind, id, home, party, heading, propellant, hold. Sprites in
  `icons/obj/orbit_satellites.dmi` (64 px, `pixel_x/y = -16`).

## Station attitude

- Each station has an attitude in the orbit registry (`attitude_error`,
  degrees off its proper facing; `attitude_rate`, degrees per minute; both
  plain numbers per party, next to `altitudes`), stepped with the hazard
  clock in `orbit_upkeep_step()` (`orbit_attitude.dm`).
- Knocks (`orbit_attitude_knock()`): a capsule docking at a berth (6), each
  reboost burn (8), a pod released or hard docked on the station's plane
  (4), debris through the hull (12), each in degrees per minute either way.
- Hold (on by default; switched only with the steward's "Attitude hold"
  button): powered control moment gyroscopes (2013) take off 6 deg/min of
  spin and 0.5 degrees of error per second each, for free; RCS jet clusters
  (1969) take off 30 deg/min and 2 degrees per second, at one unit of rocket
  propellant per 10 of either (100 unit tank).
- With nothing fitted, or nothing working, the station's own stiffness takes
  1 deg/min of spin off a second, so a knock ends in a station turned off its
  facing but steady rather than one turning for ever; and a station with no
  gear at all is never shut out of its own berths, since the jets and
  gyroscopes it needs have to come up through them.
- Penalties: fixed solar wings give `cos(error)` of their output, tracking
  arrays lose output only past 45 degrees (`orbit_sun_share()` hook in
  `modern_generation.dm`); a reboost climbs `cos(error)` of its 20 km (at
  least a quarter); past 15 degrees off, or turning faster than 10 deg/min,
  the station is badly off: its berths are not advertised, a capsule bound
  for one flies to open orbit, pods cannot hard dock, and the crew and the
  steward are warned. The steward reads it by voice ("steward, attitude").
- Sprites `rcs_jets`, `rcs_jets_firing`, `gyroscope`, `gyroscope_on` in
  `icons/obj/orbit_drift.dmi`. Probe: `orbit_attitude_checks()` in
  `tests/orbit_world/probe.dm`.

## Turning sky

`code/modules/space/orbit_sky.dm`. The map stays square on the screen; a
player reads a craft's turn from the sky behind it.

- **Reference** (`orbit_sky_reference()`): clamped to a pod, the pod's
  heading and the way it drifts; on a station's plane, the station's attitude
  error as a heading; anywhere else on the orbit world (out in open space),
  0. Off the orbit world there is no sky.
- **Backdrop**: stars and sun turn against the reference heading (a craft
  turned 30 degrees clockwise sees the sky 30 degrees anticlockwise); the
  edge of the world below stays at the bottom of the view and is never
  turned, so the sun sets behind it when the turn carries it down there. The
  sun shows only while `orbit_sunlit()`.
- **Compass**: at the top middle of the screen while clamped to a pod or on a
  station's plane. North on the dial is north on the map (for a station, its
  proper facing); the red needle is the heading and the green arrow the way a
  pod drifts (hidden under 1 px/s). It hides with the other controls while
  looking into the distance.
- **How it is drawn**: vacuum turfs (`/turf/floor/space/orbit`) are on
  `SPACE_PLANE`, under every other plane. A client with a sky holds two plane
  masters of its own (not `/obj/screen/plane_master` subtypes, so no other
  HUD gets them): one keeps `SPACE_PLANE` as the mask `orbit_space` (still
  drawn underneath and still clickable: a hidden `*` target or a plane master
  with no mouse opacity would leave open space unclickable), the other cuts
  the sky on `PARALLAX_PLANE` to that mask. The sky therefore covers exactly
  the vacuum the client is sent;
  hulls, floors and everything on them cover it, and line of sight and
  lighting treat it as they treated the space tile. A client without a sky
  sees the plain space tile as before. Anything drawn on a vacuum turf itself
  (a turf overlay) is hidden under the sky.
- **Size**: the 480 px sprites are enlarged in whole steps to cover the
  view's diagonal (`orbit_sky_scale()`: 2 for the 21x15 and 15x15 views), so
  no turn shows an edge.
- **Cost**: `orbit_sky_tick()` runs once a second from a startup timer and
  returns at once off the orbit world. It reads each client's reference and
  sends new transforms only when the heading, drift, view or day changed; the
  client turns to them over the second with `animate()`. A turn longer than
  90 degrees goes by way of its middle. Clamping on or letting go updates at
  once (`orbit_sky_refresh()` from the pod's `post_buckle_mob()`).
- The "Turning sky and compass in orbit" preference turns it off for one
  player. Nothing is saved.
- Sprites: `icons/mob/screen/orbit_sky.dmi` (`stars`, `limb`) and
  `orbit_sky_small.dmi` (`sun`, `compass`, `compass_needle`,
  `compass_drift`). `tests/sprites/preview_orbit_sky.py <png>` lays them out
  as the HUD does, for review without a client. Probe: `orbit_sky_checks()`
  in `tests/orbit_world/probe.dm`.

## Map turn (prototype, off)

`code/modules/space/orbit_map_turn.dm`. Plan step 6, built to be judged, not
shipped: it is kept only if a click still hits what the player sees under the
pointer. No player has it. The debug verb "Orbit Map Turn (prototype)"
(`R_DEBUG`, orbit world only) switches it on for the client that used it;
nothing is saved and there is no preference.

- **What turns**: clamped to a pod, the pod is drawn upright and the rest of
  the map turned against its heading about the middle of the view
  (`orbit_map_turn_angle()`). Aboard a station the map already is the
  station, so only the sky turns. The verb's test heading stands in for a
  pod's heading anywhere on the orbit world (`orbit_sky_reference()` reads
  it), so clicks can be tried without a pod.
- **With the sky**: the stars already turn against the same heading in screen
  space, so map and stars turn as one world around an upright craft. The
  sky's own plane (`PARALLAX_PLANE`) is therefore not turned - turning it too
  would turn the stars twice - and the limb (the world below) turns with the
  stars.
  The vacuum mask on `SPACE_PLANE` is turned, so the sky is cut to the vacuum
  as it is drawn.
- **How it is drawn**: one matrix on the plane master of every world plane
  (`orbit_map_turn_planes()`): the HUD's own masters where it has them, the
  sky's `space_mask`, and `/obj/screen/orbit_sky/map_plane` masters made for
  planes that have none. Not turned: the HUD, the black backdrop, the sky's
  plane and hidden mask masters (`*` targets). It updates with the sky, once
  a second, and animates the same way. While the root tree compositor holds
  the game plane (trees in view) the map stays square.
- **Clicks**: the server cannot see the picture, and whether Dream Seeker
  allows for a plane master's transform when it picks what is under the
  pointer is not known here. Every click on the map is therefore checked from
  its `screen-loc` against both readings: the tile there in the turned
  picture (`seen`, the point turned back about the middle of the view) and
  the tile there in a square one (`flat`). The verdict is `client` (the
  client followed the turned picture), `flat` (it read a square one), `same`
  or `neither`. Modes: `auto` sends a `flat` click to the top thing on the
  seen tile and leaves the rest alone; `client` never touches a click;
  `server` always remaps. A click in a corner the turned picture leaves empty
  goes to nothing. `icon-x`/`icon-y` of a moved click are the spot inside the
  seen tile. The same check runs for a mouse press and both ends of a drag.
  The verb says in chat what each click did and keeps counts. The hover label
  is left as the client reports it, so it names what the client itself takes
  to be under the pointer.
- **Limit of a server remap**: it knows the tile, not the pixel. It picks the
  top mouse-opaque thing on the seen tile (or a pod whose hull covers it), so
  a click beside a small item on the same tile hits the item, tall sprites
  that overlap a neighbouring tile are missed there, and things seen through
  open space on a lower deck are not reached. If the client reads a square
  picture, tiles can be made right but objects only roughly.
- **Known to break while turned**: the corners of the view are empty (only
  the view's rectangle is sent); movement keys still move by map directions;
  chat bubbles and other map text turn with the map; code that reads the
  pointer's raw screen position itself (football aim) is not remapped; a click made part way through a camera glide can be a tile out.
- Probe: `orbit_map_turn_checks()` in `tests/orbit_world/probe.dm`.

## Plan

1. This core.
2. Module pods turn and thrust at any angle; magboots clamp a person to a
   pod's surface and keep them from stepping off any surface into space.
3. Satellites as objects in orbit whose pointing affects their ground link.
4. Station attitude hold: knocks, drift penalties, RCS jets and gyroscopes.
5. The sky turns around the crew aboard a turned craft, with a heading
   compass (the map itself stays square).
6. Prototype: turning nearby objects around the crew as well ("Map turn"
   above: built, off, waiting for a look in a real client).
