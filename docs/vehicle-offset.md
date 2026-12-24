# Vehicle offsets

Vehicles are moving to pixel positions the way free-moving players do. The
plan is in five phases. The shared core is `code/modules/craft/vehicle_offset.dm`
(Phase 0); motorcycles, boats, bicycles and rafts drive with it
(`vehicle_offset_ride.dm`, Phase 1), and so do carriages, player-built
hulls under way (`vehicle_offset_hull.dm`), frame vehicles
(`vehicle_offset_frame.dm`, Phase 2), aircraft and pedal airships
(`vehicle_offset_air.dm`, Phase 3).

## How it works

- A `/datum/vehicle_offset` holds one shared offset (`ox`, `oy`, -16 to 15 px)
  for a whole vehicle and the things it carries (`carry()`, `drop()`).
- `pulse()` adds the speed (pixels per tick, `vehicle_offset_speed(ds per
  tile)`) and writes `step_x`/`step_y` directly on everything carried. No
  `Move()`, no turf events. Fractions of a pixel carry to the next pulse.
- Starting to overlap the next tile asks `can_cover(dir)`. Passing half a tile
  runs `commit(dir)`, the vehicle's own whole-tile step, and wraps the offset
  back by a tile, so everything stays filed under the tile under its centre.
- `/datum/vehicle_offset/axis` commits with the frame vehicle's `do_move()`
  (only the way it faces or backs). `/datum/vehicle_offset/single` commits
  with a one-object vehicle's `do_move(dir)`.
- `snap()` drops the offset without changing tiles. Nothing in the datum is
  saved.
- `watched()` says whether a player is within 12 tiles (rechecked every two
  seconds), for running whole tiles only when nobody can see the pixels.

## Motorcycles and boats (Phase 1)

- `/obj/structure/vehicle/movementloop()` is overridden in
  `vehicle_offset_ride.dm`; `transports.dm` keeps the tile loop and is called
  through `..()` whenever pixels are off.
- Vehicles with `offset_drive` (motorcycles, boats) roll by pixels while
  `vehicle_offset_drives()`: a driver, a player within 12 tiles and no save
  running. Each tick moves `vehicle_offset_speed(vehicle_m_delay + 1)` pixels
  in the driver's direction; the vehicle's `do_vehicle_check()` (water,
  crashes, grace walls) runs when it starts to overlap the tile ahead.
- Turning keeps the sideways offset. Out of gear it coasts to a stop within
  about half a tile (`offset_coast`). Riders in `ontop` sit at the vehicle's
  offset and step off where it is drawn.
- With nobody near, `vehicle_offset_release()` squares it on its tile and the
  tile loop takes over. A save in progress counts as nobody near, so the next
  tick squares every pixel-driving vehicle; the offsets are runtime vars
  either way. `vehicle_offset_snap_all()` squares them all at once.

## Bicycles, rafts and carriages (Phase 1b)

- Bicycles and running bikes keep their own pedal loop. While someone is near
  it ticks every server tick at `vehicle_offset_speed(vehicle_m_delay)`; the
  bicycle's `do_move()` still runs once per tile (when the offset passes half a
  tile), so stamina, load, ground and hills are paid and set the pace exactly
  as before. Braking or stopping pedalling stops it where it is. Pedal
  airships pedal along by pixels aloft the same way; rising and sinking
  (`float_to()`) square them on their tile first.
- Rafts and dugout canoes are paddled by key: while the driver holds a
  direction key for the way they face, the raft moves by pixels that way
  (`offset_paddling`); let go and it drifts to a stop within about half a
  tile. Before, each key press moved one tile. A dugout is quicker with a
  paddle in hand, as before. With nobody near, a key press is one tile step.
- Carriages roll by pixels the way they face, with the driver, the seats, the
  team in harness and a hand cart hitched behind all on one offset
  (`vehicle_offset_aboard()`). The carriage's `do_move()` still runs once per
  tile (load, team, ground, hills, running into people). Before the rig starts
  to overlap the tiles ahead, the carriage's and its team lane's cells must be
  open ground with no structures (`/datum/vehicle_offset/single/carriage`). A
  turn squares it on its tile first. Reining in stops it where it is.
- Hand carts pulled by hand already follow a free-moving puller by pixels
  (living.dm); one hitched to a carriage rides its offset.
- Riders carried by any vehicle make no footstep sounds
  (`carried_by_vehicle()`); the engine loop is the vehicle's sound.

## Free steering for one-tile vehicles

`code/modules/craft/vehicle_free_steer.dm`. Motorcycles, forklifts, bicycles,
running bikes, rafts, dugouts and outrigger canoes turn to any heading, using
the heading helpers of the orbit pods (`orbit_heading_normal`,
`orbit_heading_delta`, `orbit_heading_side` in `space/orbit_drift.dm`).

- Tank-style keys, from the driver's seat: left and right (A/D) turn it
  anticlockwise and clockwise at `free_steer_rate` degrees per second while
  held (`steer_turn_way()`), and it rolls along its heading, so turning at
  speed carves an arc. Forward and back (W/S) never turn it; they are the
  throttle and brake (`free_steer_throttle()`): a motorcycle or forklift works
  its handlebars (use, then secondary action), a bicycle starts or brakes the
  pedalling, and a raft or canoe paddles while forward is held.
- `steer_heading` (saved, whole degrees clockwise from north; null means square
  on `dir`). The vehicle and its driver face the nearest side, and the sprite
  is turned by the rest (at most 45 degrees either way); two-wheelers, drawn
  from the side, lean by a third of it (`free_steer_tilt`). Riders stay
  upright; a dugout's two paddlers sit along the turned hull.
- `vehicle_offset_roll()` splits the pace along x and y. Each tile crossing
  runs the vehicle's own `do_vehicle_check()` and `do_move()` for that way:
  `steer_face()` turns the vehicle and driver to it for the step and
  `steer_unface()` turns them back. A diagonal costs two tile steps of
  stamina or fuel for about 1.4 tiles of travel.
- Corner sliding (`steer_slide()`, on by default; debug verb "Vehicle Corner
  Sliding" turns it off for everyone): stopped along one axis, it keeps the
  part of its motion along the wall and slides; heading straight at a gap it
  is within 12 px of, it eases sideways into it. A sideways crossing only
  grazes (`steer_graze()`): open or not, never a crash. Drawn part way across
  the next column or row, it may not start into a tile whose corner there is
  solid (`steer_corner_open()`), so it never cuts a wall's end. Rafts slide
  only onto water, bicycles only onto dry floor (`steer_way_open()`).
- Ctrl and a direction (`northface` and its siblings: Ctrl+arrows, and
  Ctrl+WASD in hotkey mode) swings it round to that side and squares it with
  the grid; stopped, it also settles on the middle of its tile.
- Only for a player at the controls and while it rolls by pixels. Agents
  (`agent_drive_step`), unwatched vehicles and saves keep the old tile steps;
  dropping out squares the heading. Pulling a vehicle squares it too.
- Frame vehicles are 2x2 at least and keep their 90-degree turns, as do the
  2x2 outrigger boats, carriages and the pedal airship.

Probe: the free-steering section of `tests/vehicle_offset/probe.dm`.


## Free steering for frame vehicles

`code/modules/craft/vehicle_free_steer_frame.dm`. Cars, trucks, buses and
tanks (base, `car` and `heavy` axes; not ships, aircraft, boats, bikes or
carriages) steer like the one-tile vehicles while a player drives and the
vehicle rolls by pixels.

- A/D (the existing `turndir` keys) turn the heading while held, at a quarter
  turn per `loaded_turntimer()`. Wheeled vehicles turn only while rolling;
  tracked ones (`steer_tracked()`) also turn standing.
- The frames stay on whole tiles facing the nearest side. Past 45 degrees off
  its facing the body makes its usual quarter turn (`do_matrix`, with the
  turning swing); without room the heading stops at 45 degrees. Its parts
  stop gliding a few ticks before (`steer_turn_ahead()`), but never on a tick
  it crosses a tile line (`steer_crosses()`): the client would draw it half a
  tile ahead for one picture, so the turn waits a tick or two instead.
  The swing is drawn to the lean her heading will have when it ends
  (`steer_turns_in()`; a ship adds up the swell and the current along her
  way). If the helm is moved meanwhile, she then comes round to her heading a
  degree every two ticks (`steer_settles`), not in one picture.
- Drawn, the whole body is turned about the middle of its frames by
  `free_steer_tilt` (a third, at most 15 degrees) of the angle left over:
  `pixel_w`/`pixel_z` on every part (the offset owns `step_x`/`step_y`) plus a
  transform on `turn_swing_turns()` types. Riders stay upright. A save
  (`vehicle_offset_snap_all`) draws every turned body square first.
- Each tile crossed runs the axis's own `do_vehicle_check()`/`do_move()` for
  that way: `steer_face()` faces it forwards that way for the step.
- Ctrl and a direction (`rider_face` on the driver's seat) swings it round to
  that side and steers it back into line with its tiles as it rolls
  (`steer_align_target()`), then squares the heading.
- A thing drawn differently from each side of the deck that does not simply take
  her facing overrides `deck_quartered(angle)`: a saw mill turns its front, its
  two tiles and its picture (`1713/sawmill_facing.dm`). A picture wider than a
  tile gives its middle in `deck_picture_middle()`, so it leans and swings about
  the right point.
- Agents and drivers without a client keep quarter turns.
- Corner sliding (`vehicle_steer_slide`, shared with the one-tile vehicles):
  at an angle into a wall, the part of its motion along the wall keeps it
  rolling (`steer_slide()` after a blocked pulse). A crossing to the side of
  its heading that meets a wall, dense thing or person only grazes
  (`steer_graze()`, no `do_vehicle_check()` crash); open ones still go through
  the axis's own rules (mines, water, running people over). Drawn part way
  across the next column it must not cut the corner ahead
  (`steer_corner_open()`), and nearly head on it eases back onto its own tiles.
  A graze or corner refusal that stops it does so without the crash jolt.
## Cars, trucks, buses and tanks (Phase 2)

- `/obj/structure/vehicleparts/axis/movementloop()` is overridden in
  `vehicle_offset_frame.dm`; `axis.dm` keeps the tile loop and is called
  through `..()` whenever pixels are off. The axes of one-object
  boats (`offset_drive = FALSE`), towing rigs (`tow_out`, `tow_in`) and
  vehicles with a cargo trailer hitched stay on whole tiles.
- While a player is within 12 tiles plus its `maxdist`, and no save is
  running, each tick moves `vehicle_offset_speed(vehicle_m_delay + 1)`
  pixels the way it faces (or backs). The frames are the body; the wheels,
  seats, engine, cargo and crew from `add_transporting(FALSE)` ride on them
  (`vehicle_offset_sync()`), with walkers judged by the deck as drawn, as on
  built hulls.
- Starting to overlap the tiles ahead runs `do_vehicle_check()` once (crashes,
  mines, running people over, deep water, grace walls); a refusal is the tile
  loop's stop, roof riders thrown off at speed. Half a tile on, `do_move()`
  makes the tile step with `offset_committing` set: it moves only what the
  offset carries and skips its glide. The load then sets the pace for the next
  tile, as before.
- Out of gear it coasts on, slowing, to the next square and stops there with
  nobody carried. With the engine cut while coasting it stops square at the
  next tile edge. A turn (`do_matrix()`) squares it first and swings round on
  whole tiles.

## Aircraft (Phase 3)

`vehicle_offset_air.dm` taxis and flies planes and helicopters by pixels.
`aircraft.dm`'s `movementloop()` asks `aircraft_offset_movementloop()` first
and keeps its tile loop for when nobody is near. The controls sit inside a
frame, so `vehicle_offset_drives()` accepts an axis filed in one.

- The pace is the tile loop's: `vehicle_offset_tile_time()` is
  `aircraft_step_delay()` (taxi, low flight and cruise, load included).
- Starting to overlap the tiles ahead runs `do_vehicle_check()` once: on the
  ground the deck's crash barrier and the car checks, aloft the edge of the
  world, what she flies into and the hills in low flight. On the ground a
  broken landing gear stops her first (`vehicle_offset_tile_ahead()`).
- After each tile step `vehicle_offset_stepped()` weighs her and runs
  `after_aircraft_move()`: the takeoff roll, altitude, shadows and ground view,
  as after a tile loop step.
- Altitude stays on whole tiles. `aircraft_shift()` squares her before every
  change of level (lift-off, landing, crashes, set-downs). A level change
  made inside a pulse ends that pulse square (`snaps` in the core: a
  `can_cover()` or `commit()` that called `snap()` stops `advance()`).
- Aloft, a refused step holds her course square on her tiles and tries again
  at her pace (`vehicle_offset_blocked()`), as the tile loop does; the stall
  watch brings her down if it lasts. On the ground a refusal stops her and
  stands down a lined-up takeoff.

## Frame ships

`vehicle_offset_ship.dm` sails workshop-built ships (`axis/ship`, submarines
included) the same way. `ships/axis.dm`'s `movementloop()` asks
`ship_offset_movementloop()` first and keeps its tile loop for when nobody is
near. Under sail `check_sails()` (and `sail_pace()` whenever her heading changes, or once a second) sets her gear and pace before she gets under
way. Each time she starts to overlap the water ahead, `can_cover()` runs
`vehicle_offset_tile_ahead()` (load, `check_sails()`, sails set and whole)
and then `do_vehicle_check()`; she stops as on whole tiles, nobody thrown
off. After each tile step `vehicle_offset_stepped()` checks her degaussing
coil and naval mines. A turn ordered while she is between squares is held
(`offset_turn`, `vehicle_offset_hold()` caps her pace at the next square)
and made once she is square, so she never jumps back to her tile before
coming about. A davit hoist and a submarine's dive or surfacing square her
first, since those level changes move whole tiles.

Turns of every frame vehicle are drawn by `glide_turn()`: before the moves
`glide_turn_hold()` sets everything that would glide to move at once and keeps
each thing's facing, then the whole vehicle is drawn swinging round its pivot
on an arc (`turn_swing_all()`, docs/craft-core.md "Turning swings"). Anything
not carried round with it is drawn where it was and slides to its new place.

## Walking on a moving deck

- `settle()` runs at the start of every pulse. Each carried entry is
  `list(own x, own y, drawn x, drawn y)`; the last two are where `draw()` last
  put the thing, in absolute pixels. Anything that has moved since (a person
  walking, a crate shoved) keeps where it went, and its own offset is taken
  again from where it stands. Seated riders and cargo cost one comparison.
- A walker stays filed under the body tile beneath its centre as the body is
  drawn (`file_on_deck()`, a direct `loc` write like `human_subtile_anchor()`),
  so someone at the bow is never filed onto the open tile ahead while the body
  overlaps it. Someone whose centre leaves every body tile has stepped off:
  `drop()` keeps them where they are drawn and `vehicle_offset_refile()` files
  them by their own centre again.
- `vehicle_offset_riders` maps everything carried to its offset. A carried
  person's step offset can reach -32 (deck offset -16 plus their own -16), so
  `human_subtile_shape()` accepts down to -32 for riders, and
  `vehicle_offset_drawn()` gives a free-moving person the offset to own
  (`human_subtile_offset_owned`) so they can walk by pixels. Someone with free
  movement off walks whole tiles, back onto their tile, and is carried on from
  there.
- A turf's contents include anything that overlaps it by pixels. Code that
  asks what stands on a tile while a vehicle may be offset checks `loc`.

## Built hulls under way

`vehicle_offset_hull.dm` sails player-built hulls (`craft_body/built`) by
pixels. `start_sailing()` runs `craft.offset_tick()` every
`offset_period()` (her tile interval / 32, a pixel a pulse: 4.7 ds at slow
ahead). Each tick `settle()`s walkers, `sync()`s the carried set with
`body.aboard()` (her planks are the footprint) and pulses along her heading.
Starting to overlap the water ahead (`can_cover()`) asks `can_move_to()` and
marks the path; half a tile on, `commit()` runs her `move_to()` with no glide
and her drives pay for the tile (`sail_paid()`). A refusal is the usual all
stop (`sail_refused()`). With nobody within 12 tiles plus her length, or during
a save, she squares on her tiles and hops a whole tile per interval as before.
A turn holds her where she is while it is marked, then squares her before she
comes about; all stop and anchoring square her too. `plan()` only counts a
floor filed on a tile as in the way, since her own overlapping planks are
listed there too.

## Cost (native probe, BYOND 516.1688, cloud container)

`python3 tests/vehicle_offset/run.py --byond-bin <BYOND bin>` drives a crate,
a motorcycle with a rider, a 2x3 frame car with a passenger, a carriage, a
frame ship, a light plane (taxi, runway takeoff into open air on z2, flight,
holding at the edge of the world) and a pedal airship, and times the pixel
writes of a pulse:

| Load | Things carried | ms per pulse |
| --- | --- | --- |
| Carriage | 1 | 0.003 |
| 2x3 car with a passenger | 14 | 0.02 |
| Hull-sized load | 1000 | 1.7 |

The whole-tile step (`do_move`) still runs once per tile and costs what it did.
