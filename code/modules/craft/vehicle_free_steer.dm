// ============================================================
// Free steering for one-tile vehicles (docs/vehicle-offset.md)
// ------------------------------------------------------------
// Motorcycles, forklifts, bicycles, running bikes, rafts, dugouts and
// outrigger canoes turn to any heading, the way module pods do in orbit
// (space/orbit_drift.dm), and roll along it by pixels. The keys work as on a
// tank, from the driver's seat: left and right (A and D) turn the vehicle
// anticlockwise and clockwise at its own turn rate while held, and it keeps
// rolling the way it now points, so turning at speed carves an arc. Forward
// (W) is the throttle and back (S) the brake: on a motorcycle or forklift a
// press works the handlebars (start the engine, then a gear up; back, a gear
// down), on a bicycle it starts or brakes the pedalling, and on a raft or
// canoe forward paddles while held (free_steer_throttle()).
//
// The heading is whole degrees clockwise from north, as orbit_heading is. The
// vehicle and its driver face the nearest side (dir), so every tile rule that
// reads a facing still works; the sprite is turned by what is left over, at
// most 45 degrees either way. That suits sprites drawn from above (forklifts,
// rafts, canoes). Two-wheelers are drawn from the side when they face east or
// west and end-on otherwise: turned all the way they rear up or fall over
// under a rider who stays upright, so they turn by a third of it
// (free_steer_tilt) - a lean into the heading, 15 degrees at most. Riders are
// never turned: a person's sprite turned reads as falling, but their seat
// turns with the sprite so they stay on it (steer_seat_riders()).
//
// Speed is the same as before: the pace each vehicle already had, now split
// along x and y. Each tile it enters is still checked and paid for by its own
// do_vehicle_check() and do_move(): for that step the vehicle and driver face
// the way of the step (steer_face()), then face the heading again.
//
// Only for a player at the controls (agents steer by facing, a tile at a
// time) and while the vehicle rolls by pixels (vehicle_offset_drives()). Without a
// player near, or while a save runs, it squares up and steps whole tiles the
// old way. The heading is saved, so a vehicle parked at an angle stays so;
// pulling a vehicle squares it on its new facing.
//
// Ctrl with a direction (the face keys: Ctrl+arrows, Ctrl+WASD in hotkey
// mode) swings the vehicle round to that side and squares it with the grid.
// Stopped, it also settles back onto the middle of its tile.
//
// Frame vehicles (cars, trucks, tanks) are 2x2 at least and keep their
// 90-degree turns; boats with a 2x2 hull and carriages with a team in front
// do too.
// ============================================================

/obj/structure/vehicle
	var/free_steer = FALSE                 // TRUE for one-tile vehicles that turn to any heading.
	var/free_steer_rate = 120              // Degrees per second it turns while a turn key is held.
	var/free_steer_tilt = 1                // Share of the angle left over from its facing that the sprite is turned by.
	var/steer_heading = null               // Degrees clockwise from north; null = square on dir. Saved.
	var/tmp/steer_float = null             // The heading with its fraction, between turns.
	var/tmp/steer_last = -1                // world.time of the last turn.
	var/tmp/steer_timer = null             // The turn tick while a key is held.
	var/tmp/steer_facing = FALSE           // TRUE while it faces the way of a tile step.
	var/tmp/steer_tilt = 0                 // The tilt last drawn, in degrees.
	var/tmp/steer_align = null             // A side asked for with Ctrl and a direction, in degrees, or null.
	var/tmp/steer_any_driver = FALSE       // Tests: steer freely for a driver with no client.

// Side-view sprites: a lean, not the whole turn.
/obj/structure/vehicle/motorcycle
	free_steer = TRUE
	free_steer_rate = 150
	free_steer_tilt = 1 / 3

// Drawn from above on every side.
/obj/structure/vehicle/motorcycle/forklift
	free_steer_rate = 90
	free_steer_tilt = 1

/obj/structure/vehicle/bicycle
	free_steer = TRUE
	free_steer_rate = 180
	free_steer_tilt = 1 / 3

/obj/structure/vehicle/bicycle/running
	free_steer_rate = 150

// Aloft the pedal airship rises and sinks square on its tile (pedal_airship.dm).
/obj/structure/vehicle/bicycle/airship
	free_steer = FALSE

/obj/structure/vehicle/raft
	free_steer = TRUE
	free_steer_rate = 60

/obj/structure/vehicle/raft/dugout
	free_steer_rate = 90

/obj/structure/vehicle/raft/dugout/outrigger
	free_steer_rate = 75

/// Returns TRUE when the vehicle steers freely right now: it can, a player drives it and it rolls by pixels.
/obj/structure/vehicle/proc/steer_on()
	if (!free_steer || !driver || !isturf(loc))
		return FALSE
	// Agents steer a tile at a time by facing (agent_boats.dm).
	if (!driver.client && !steer_any_driver)
		return FALSE
	return vehicle_offset_drives()

/// Returns the heading in degrees, from the saved heading or else the facing.
/obj/structure/vehicle/proc/steer_angle()
	if (isnum(steer_heading))
		return steer_heading
	return dir2angle(dir) || 0

/// Returns 1 while the driver holds right (turn clockwise), -1 while they hold left, else 0.
/obj/structure/vehicle/proc/steer_turn_way()
	if (!driver)
		return 0
	if (driver.movement_eastwest == EAST)
		return 1
	if (driver.movement_eastwest == WEST)
		return -1
	return 0

/// Returns TRUE while the heading still has turning to do: a turn key held or a Ctrl side asked for.
/obj/structure/vehicle/proc/steer_turning()
	return steer_turn_way() || isnum(steer_align) || steer_goal

/// Turns the heading by the time since the last turn: with a turn key held, or towards a Ctrl side. Returns TRUE when it turned.
/obj/structure/vehicle/proc/steer_update()
	var/turn = steer_turn_way()
	// A turn key takes over from a Ctrl side asked for.
	if (turn)
		steer_align = null
		steer_goal = null
	var/now = world.time
	// A first turn after a rest is one tick; never more than two at once.
	var/elapsed = (steer_last < 0 || now - steer_last > 2 * world.tick_lag) ? world.tick_lag : now - steer_last
	steer_last = now
	if ((!turn && !isnum(steer_align)) || elapsed <= 0)
		return FALSE
	if (!isnum(steer_float) || orbit_heading_normal(steer_float) != steer_angle())
		steer_float = steer_angle()
	var/most = free_steer_rate * elapsed / 10
	if (turn)
		steer_float += turn * most
		// Keep the fraction: whole degrees only when it is drawn.
		if (steer_float >= 360)
			steer_float -= 360
		else if (steer_float < 0)
			steer_float += 360
	else
		var/delta = orbit_heading_delta(steer_float, steer_align)
		if (!delta && orbit_heading_normal(steer_float) == steer_align)
			if (!steer_goal)
				steer_aligned()
			return FALSE
		if (abs(delta) <= most)
			steer_float = steer_align
		else
			steer_float += delta > 0 ? most : -most
	var/whole = orbit_heading_normal(steer_float)
	if (whole == steer_angle())
		return FALSE
	steer_heading = whole
	steer_draw()
	// Heading for a spot (vehicle_steer_goal.dm) the vehicle holds the bearing instead of squaring up.
	if (isnum(steer_align) && whole == steer_align && !steer_goal)
		steer_aligned()
	return TRUE

/// The vehicle came round to the side asked for with Ctrl: square with the grid, and on the tile when stopped.
/obj/structure/vehicle/proc/steer_aligned()
	steer_align = null
	steer_heading = null
	steer_float = null
	steer_turn_sprite(0)
	if (!moving && offset_coast <= 0 && offset_mover && (offset_mover.ox || offset_mover.oy))
		vehicle_offset_release()
		vehicle_offset_seat()

/// Faces the vehicle and driver the nearest side to the heading and turns the sprite by its share of the rest.
/obj/structure/vehicle/proc/steer_draw()
	var/heading = steer_angle()
	var/side = orbit_heading_side(heading)
	var/was = dir
	dir = side
	buckle_dir = side
	if (driver)
		driver.dir = side
	if (was != side)
		updatepassdir()
	steer_turn_sprite(round(orbit_heading_delta(dir2angle(side), heading) * free_steer_tilt, 1))
	steer_seat_riders()

/// Turns the sprite by tilt degrees from its facing (clockwise positive).
/obj/structure/vehicle/proc/steer_turn_sprite(tilt)
	if (tilt == steer_tilt)
		return
	steer_tilt = tilt
	var/matrix/M = matrix()
	if (tilt)
		M.Turn(tilt)
	transform = M
	steer_tilted()
	// Cameras aboard turn with the sprite (naval/sea_view.dm).
	camera_align_carried(offset_mover)

/// Hook: the sprite was turned to a new tilt (steer_tilt).
/obj/structure/vehicle/proc/steer_tilted()
	return

// Riders and cargo stay where the turned sprite puts their seats: the seat a
// rider is drawn at (its pixel offset from the middle of the tile, which is
// where the sprite turns about) is turned by the same tilt, and the rider is
// carried that much off the vehicle's offset. The rider's own sprite stays
// upright. The seat itself is whatever the vehicle's seating set (a bicycle's
// saddle lift, a canoe's fore and aft paddlers), so nothing here rewrites it.
/// Carries everyone aboard at their seat turned by the sprite's tilt. Returns TRUE when a seat moved.
/obj/structure/vehicle/proc/steer_seat_riders()
	var/datum/vehicle_offset/O = offset_mover
	if (!O)
		return FALSE
	var/cos_t = cos(steer_tilt)
	var/sin_t = sin(steer_tilt)
	for (var/atom/movable/A in O.carried)
		if (A == src || QDELETED(A))
			continue
		var/sx = A.pixel_x - pixel_x
		var/sy = A.pixel_y - pixel_y
		var/dx = round(sx * cos_t + sy * sin_t - sx, 1)
		var/dy = round(-sx * sin_t + sy * cos_t - sy, 1)
		var/list/own = O.carried[A]
		if (!islist(own) || (own[1] == dx && own[2] == dy))
			continue
		own[1] = dx
		own[2] = dy
		O.draw_one(A)
		. = TRUE

/// Drops the free heading: the vehicle is square on its facing again.
/obj/structure/vehicle/proc/steer_square()
	steer_heading = null
	steer_float = null
	steer_align = null
	steer_goal = null
	steer_stop()
	if (steer_tilt)
		steer_tilt = 0
		transform = matrix()
		// Anyone still aboard sits square again with the sprite.
		steer_seat_riders()
		camera_align_carried(offset_mover)

/// Keeps turning every tick while a turn key is held or a Ctrl side is asked for.
/obj/structure/vehicle/proc/steer_start()
	if (steer_timer || QDELETED(src))
		return
	steer_timer = addtimer(CALLBACK(src, PROC_REF(steer_tick)), world.tick_lag, TIMER_STOPPABLE)

/// Cancels the turn tick.
/obj/structure/vehicle/proc/steer_stop()
	if (steer_timer)
		deltimer(steer_timer)
		steer_timer = null

/// The turn tick: turns once and goes on while there is turning to do.
/obj/structure/vehicle/proc/steer_tick()
	steer_timer = null
	if (QDELETED(src) || !steer_on())
		// Out of the driver's hands the spot asked for is forgotten.
		if (!QDELETED(src) && steer_goal && !driver)
			steer_goal = null
			steer_align = null
		return
	if (steer_goal && !steer_goal_bearing())
		return
	if (!steer_turning())
		return
	steer_update()
	steer_start()

/// A movement key from the driver while steering freely: left and right turn, forward and back work the throttle. Returns TRUE when handled.
/obj/structure/vehicle/proc/free_steer_key(mob/living/human/H, direction)
	if (H != driver || !steer_on())
		return FALSE
	if (direction == NORTH || direction == SOUTH)
		free_steer_throttle(H, direction == NORTH)
	steer_update()
	steer_draw()
	steer_start()
	return TRUE

/// Ctrl with a direction from the driver: swing round to that side and square with the grid. Returns TRUE when handled.
/obj/structure/vehicle/proc/free_steer_align(mob/living/human/H, direction)
	if (H != driver || !(direction in cardinal) || !steer_on())
		return FALSE
	steer_align = dir2angle(direction)
	if (steer_angle() == steer_align)
		steer_aligned()
		steer_draw()
		return TRUE
	steer_update()
	steer_start()
	return TRUE

/// Forward (TRUE) or back pressed by the driver: works the handlebars as their use (a gear up) and secondary action (a gear down).
/obj/structure/vehicle/proc/free_steer_throttle(mob/living/human/H, forward)
	if (!dwheel || dwheel.loc != H)
		return
	if (forward)
		dwheel.attack_self(H)
	else
		dwheel.secondary_attack_self(H)

// Pedalling: forward starts it, back brakes.
/obj/structure/vehicle/bicycle/free_steer_throttle(mob/living/human/H, forward)
	if (!forward)
		if (moving)
			secondary_control(H)
		return
	if (moving || !rider_ready())
		return
	startmovementloop()
	if (moving)
		to_chat(H, SPAN_NOTICE("You start pedaling."))

// Paddling goes on while forward is held (vehicle_offset_paddle_held()).
/obj/structure/vehicle/raft/free_steer_throttle(mob/living/human/H, forward)
	return

/// Called from update_icon (turn_swing_facing). Returns TRUE when the free heading drew the facing.
/obj/structure/vehicle/proc/steer_hold()
	if (!free_steer)
		return FALSE
	if (steer_facing)
		return TRUE
	if (!steer_on())
		if (isnum(steer_heading) || steer_tilt)
			steer_square()
		return FALSE
	steer_draw()
	return TRUE

// ---- Tile steps --------------------------------------------------------
// A pixel roll at an angle crosses tiles along x and along y in turn; each
// crossing runs the vehicle's own tile rules for that way.

/// Faces the vehicle and driver the way of a tile step. Returns TRUE when it did; call steer_unface() after.
/obj/structure/vehicle/proc/steer_face(way)
	if (steer_facing || !steer_on())
		return FALSE
	steer_facing = TRUE
	dir = way
	driver.dir = way
	return TRUE

/// Faces the heading again after steer_face().
/obj/structure/vehicle/proc/steer_unface(faced)
	if (!faced)
		return
	steer_facing = FALSE
	if (QDELETED(src))
		return
	steer_draw()

// A bicycle paces by pixels; its tile step must not wait for the last one,
// as an angled roll can cross along x and y in the same tick.
/obj/structure/vehicle/bicycle/steer_face(way)
	. = ..()
	if (.)
		pedal_next_move = world.time

// ---- Sliding round corners ----------------------------------------------
// Stopped along one axis, a vehicle rolling at an angle keeps the other part
// of its motion and slides along the wall. Heading nearly straight at a gap
// it only half fits, it eases sideways into the gap, as players slide round
// corners, instead of catching on the corner.

/// Pixels off its own row or column a vehicle may be and still ease into a gap ahead.
#define STEER_SLIDE_REACH 12

// On for everyone; an admin can turn it off for the whole world with the
// debug verb "Vehicle Corner Sliding".
var/global/vehicle_steer_slide = TRUE

/client/proc/toggle_vehicle_steer_slide()
	set category = "Debug"
	set name = "Vehicle Corner Sliding"
	if (!check_rights(R_DEBUG))
		return
	vehicle_steer_slide = !vehicle_steer_slide
	log_and_message_admins("turned vehicle corner sliding [vehicle_steer_slide ? "on" : "off"].")
	to_chat(src, SPAN_NOTICE("Vehicle corner sliding is now [vehicle_steer_slide ? "on" : "off"] for everyone."))

/// After a blocked pulse: slides along the wall or eases towards a gap. Returns TRUE when it keeps rolling.
/obj/structure/vehicle/proc/steer_slide(datum/vehicle_offset/single/O, list/split)
	if (!vehicle_steer_slide)
		return FALSE
	var/blocked = O.blocked_dir
	var/horizontal = (blocked & (EAST|WEST)) ? TRUE : FALSE
	if ((blocked & (EAST|WEST)) && (blocked & (NORTH|SOUTH)))
		return FALSE
	// The part of the motion along the wall still moves it.
	var/along = horizontal ? split[2] : split[1]
	if (abs(along) >= 0.25)
		return TRUE
	// Head on: ease back onto its own row or column when the way ahead of it is open.
	var/off = horizontal ? O.oy : O.ox
	if (!off || abs(off) > STEER_SLIDE_REACH || !steer_way_open(get_step(loc, blocked)))
		return FALSE
	var/ease = max(1, round(abs(horizontal ? split[1] : split[2])))
	ease = min(abs(off), ease) * (off > 0 ? -1 : 1)
	O.speed_x = horizontal ? 0 : ease
	O.speed_y = horizontal ? ease : 0
	O.pulse()
	return TRUE

/// With corner sliding on: TRUE or FALSE for a sideways crossing (open or not, never a crash), or null for its own rules.
/obj/structure/vehicle/proc/steer_graze(way)
	if (!vehicle_steer_slide || steer_facing || !steer_on() || way == dir)
		return null
	return steer_way_open(get_step(loc, way))

/// Returns TRUE unless the vehicle, drawn part way across the next column (or row), would cut the corner of something solid ahead in dir.
/obj/structure/vehicle/proc/steer_corner_open(datum/vehicle_offset/single/O, dir)
	if (!O || !steer_on())
		return TRUE
	var/upright = (dir & (NORTH|SOUTH)) ? TRUE : FALSE
	var/off = upright ? O.ox : O.oy
	if (!off)
		return TRUE
	var/side = upright ? (off > 0 ? EAST : WEST) : (off > 0 ? NORTH : SOUTH)
	var/turf/beside = get_step(loc, side)
	if (!beside)
		return FALSE
	return steer_way_open(get_step(beside, dir))

/// Returns TRUE when the vehicle could roll onto T: no wall, dense thing or grace wall. Boats and bicycles add their ground.
/obj/structure/vehicle/proc/steer_way_open(turf/T)
	if (!T || T.density)
		return FALSE
	if (map && driver && map.check_caribbean_block(driver, T))
		return FALSE
	var/area/zone = get_area(T)
	if (map && zone && map.caribbean_blocking_area_types.Find(zone.type) && !map.faction1_can_cross_blocks() && !map.faction2_can_cross_blocks())
		return FALSE
	for (var/atom/movable/A in storey_contents(T, src))
		if (A.density && !ismob(A) && A != src)
			return FALSE
	return TRUE

/obj/structure/vehicle/raft/steer_way_open(turf/T)
	return ..() && (istype(T, /turf/floor/beach/water) || istype(T, /turf/floor/trench/flooded))

/obj/structure/vehicle/bicycle/steer_way_open(turf/T)
	return ..() && istype(T, /turf/floor) && !istype(T, /turf/floor/beach/water) && !istype(T, /turf/floor/trench/flooded)

#undef STEER_SLIDE_REACH

/// Returns the pixels per tick along x and y for speed along the heading.
/obj/structure/vehicle/proc/steer_split(speed)
	var/heading = steer_angle()
	return list(speed * sin(heading), speed * cos(heading))
