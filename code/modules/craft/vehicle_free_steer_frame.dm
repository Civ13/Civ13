// ============================================================
// Free steering for frame vehicles (docs/vehicle-offset.md)
// ------------------------------------------------------------
// Cars, trucks, buses and tanks steer like the one-tile vehicles
// (craft/vehicle_free_steer.dm): while a player drives and the vehicle rolls
// by pixels, left and right (A and D) turn its heading at its own turn rate
// (a quarter turn in loaded_turntimer()), and it rolls along the heading.
// Wheeled vehicles turn only while rolling; tracked ones also turn standing.
//
// The body keeps its frames on whole tiles, facing the nearest side to the
// heading, so every rule that reads tiles and facings still works. Drawn, the
// whole body (frames, wheels, seats, crew, cargo) is turned about its middle
// by a share of the angle left over (free_steer_tilt, a third: at most 15
// degrees), so what you see stays close to the tiles it fills. Riders stay
// upright. The drawn turn is pixel_x/pixel_y on each part (never step_x/y,
// which the offset owns, nor pixel_w/pixel_z, which stay put on screen when
// the view turns with the vehicle) plus a transform on frames, covers and roofs.
//
// Past 45 degrees off its facing the body makes its usual quarter turn
// (do_matrix, with the turning swing). If it has no room, the heading stops
// at 45 degrees until it has.
//
// Each tile crossed is the vehicle's own tile step: for a crossing at the
// side it faces that way for the step (steer_face()), so do_vehicle_check()
// (crashes, mines, running over, grace walls) and do_move() work unchanged.
//
// Ctrl with a direction swings it round to that side and eases it back into
// line with the tiles as it rolls on (steer_align), then squares it.
//
// Agents and drivers without a client, aircraft, boats, bikes and carriages,
// and anything that rolls by whole tiles keep their quarter turns. Frame ships
// steer this way too, by the rudder at their wheel (naval/ship_free_steer.dm).
// ============================================================

#define STEER_TURN_AHEAD 3 // ticks before a quarter turn that her parts stop gliding
#define STEER_TURN_AT 45.5 // degrees off her facing at which she makes it: the heading, in whole degrees, is past 45
#define STEER_SETTLE_TICKS 2 // ticks to each degree she is still off her heading's lean when a swing ends

/obj/structure/vehicleparts/axis
	var/free_steer = TRUE                   // TRUE for ground frame vehicles that turn to any heading.
	var/free_steer_tilt = 1 / 3             // Share of the angle left over from its facing that the body is drawn turned by.
	var/tmp/steer_heading = null            // Degrees clockwise from north; null = square on dir.
	var/tmp/steer_float = null              // The heading with its fraction, between turns.
	var/tmp/steer_last = -1                 // world.time of the last turn.
	var/tmp/steer_timer = null              // The turn tick while a turn key is held and it stands.
	var/tmp/steer_facing = FALSE            // TRUE while it faces the way of a tile step.
	var/tmp/steer_side = 0                  // The facing to go back to after a tile step.
	var/tmp/steer_was_reverse = FALSE       // reverse to go back to after a tile step.
	var/tmp/list/steer_part_dirs = null     // Part = list(dir, pixel_x, pixel_y) it had before a tile step (do_move faces every part the step's way).
	var/tmp/steer_tilt = 0                  // The turn last drawn, in degrees.
	var/tmp/steer_align = null              // A side asked for with Ctrl and a direction, in degrees, or null.
	var/tmp/steer_any_driver = FALSE        // Tests: steer freely for a driver with no client.
	var/tmp/list/steer_drawn = null         // Part = list(pixel_x, pixel_y[, transform before the turn]) it is drawn off by for the turn.
	var/tmp/list/steer_drawn_set = null     // Part = list(pixel_x, pixel_y) it was left at (vehicle_tilt_shift).
	var/tmp/steer_swing_until = 0           // world.time the turning swing of a quarter turn ends.
	var/tmp/list/steer_swing_plan = null    // While a quarter turn is made: list(lean drawn before, its middle x, y in tiles), for glide_turn() to swing from.
	var/tmp/steer_swing_time = 0            // How long the last quarter turn's swing is drawn for.
	var/tmp/steer_settles = FALSE           // TRUE from a quarter turn until she is drawn as her heading has her again.
	var/tmp/steer_settle_next = 0           // world.time she may be drawn a degree nearer to it.
	var/tmp/steer_rolls = 0                 // Pixels she rolls in the pulse under way.
	var/tmp/steer_ahead_late = FALSE        // TRUE when her parts still glide though her quarter turn is near: she is crossing a tile line.
	var/tmp/steer_ahead_waits = 0           // Pulses a quarter turn has waited for that.
	var/tmp/steer_bumped = FALSE            // TRUE when the last refusal was a graze or a corner, not a crash.

/obj/structure/vehicleparts/axis/aircraft
	free_steer = FALSE

/obj/structure/vehicleparts/axis/boat
	free_steer = FALSE

/obj/structure/vehicleparts/axis/bike
	free_steer = FALSE

/obj/structure/vehicleparts/axis/carriage
	free_steer = FALSE

// Every frame vehicle drawn turned right now (lazy: the global initialiser is full).
var/global/list/steer_drawn_axes = null

/// Returns TRUE when the vehicle steers freely right now: it can, a player drives it and it rolls by pixels.
/obj/structure/vehicleparts/axis/proc/steer_on()
	if (!free_steer || !driver || !isturf(loc) || transforming_vehicle)
		return FALSE
	if (!driver.client && !steer_any_driver)
		return FALSE
	return vehicle_offset_drives()

/// Returns the heading in degrees, from the heading or else the facing.
/obj/structure/vehicleparts/axis/proc/steer_angle()
	if (isnum(steer_heading))
		return steer_heading
	return dir2angle(dir) || 0

/// Returns TRUE when the vehicle runs on tracks and so turns standing.
/obj/structure/vehicleparts/axis/proc/steer_tracked()
	for (var/obj/structure/vehicleparts/movement/MV in wheels)
		if (MV.is_track())
			return TRUE
	return FALSE

/// Returns TRUE when the vehicle may turn now: rolling, or standing on tracks.
/obj/structure/vehicleparts/axis/proc/steer_can_turn()
	if (isnull(turntimer))
		return FALSE
	if ((moving && currentspeed > 0) || offset_coast > 0)
		return TRUE
	return steer_tracked()

/// Returns 1 while the driver holds right (turn clockwise), -1 while they hold left, else 0.
/obj/structure/vehicleparts/axis/proc/steer_turn_way()
	if (!driver)
		return 0
	if (driver.movement_eastwest == EAST)
		return 1
	if (driver.movement_eastwest == WEST)
		return -1
	return 0

/// Returns the heading Ctrl asked for, eased back towards the tile line while off it, or null.
/obj/structure/vehicleparts/axis/proc/steer_align_target()
	// Heading for a Ctrl+clicked spot (vehicle_steer_goal.dm): straight at it.
	if (steer_goal)
		return steer_goal_bearing()
	if (!isnum(steer_align))
		return null
	var/datum/vehicle_offset/axis/O = offset_mover
	if (!O || !(moving || offset_coast > 0))
		return steer_align
	// Off the line of its tiles: head back into it, more the further off it is.
	var/off = 0
	switch (steer_align)
		if (0)
			off = -O.ox
		if (90)
			off = O.oy
		if (180)
			off = O.ox
		if (270)
			off = -O.oy
	return orbit_heading_normal(steer_align + clamp(off * 2, -30, 30))

/// Turns the heading by the time since the last turn: with a turn key held, or towards a Ctrl side. Returns TRUE when it turned.
/obj/structure/vehicleparts/axis/proc/steer_update()
	var/turn = steer_turn_way()
	if (turn)
		// A ship's passage ends with it (vehicle_steer_goal.dm).
		steer_goal_end()
		steer_align = null
	var/now = world.time
	var/pulse = steer_last < 0 ? world.tick_lag : now - steer_last
	var/elapsed = (steer_last < 0 || now - steer_last > 2 * world.tick_lag) ? world.tick_lag : now - steer_last
	steer_last = now
	var/target = turn ? null : steer_align_target()
	if ((!turn && !isnum(target)) || elapsed <= 0 || !steer_can_turn())
		if (isnum(steer_align) && !turn)
			steer_check_aligned()
		return FALSE
	if (!isnum(steer_float) || orbit_heading_normal(steer_float) != steer_angle())
		steer_float = steer_angle()
	// A quarter turn in loaded_turntimer() deciseconds.
	var/most = 900 / max(1, loaded_turntimer()) * elapsed / 10
	var/comes = steer_float
	if (turn)
		steer_float += turn * most
		if (steer_float >= 360)
			steer_float -= 360
		else if (steer_float < 0)
			steer_float += 360
	else
		var/delta = orbit_heading_delta(steer_float, target)
		if (!delta && orbit_heading_normal(steer_float) == target)
			steer_check_aligned()
			return FALSE
		if (abs(delta) <= most)
			steer_float = target
		else
			steer_float += delta > 0 ? most : -most
	var/late = steer_ahead_late
	var/near = steer_off_facing(steer_float)
	var/step = near - steer_off_facing(comes) // she comes round as much again each pulse
	steer_ahead_late = FALSE
	if (step > 0 && near + step * STEER_TURN_AHEAD >= STEER_TURN_AT)
		// Stopping their gliding as she crosses a tile line would draw her half a tile ahead for one picture: it waits, and the turn with it.
		if (steer_crosses(near + step >= STEER_TURN_AT ? 1 : 2))
			steer_ahead_late = TRUE
		else
			steer_turn_ahead(clamp(pulse, world.tick_lag, 1) - world.tick_lag)
	var/whole = orbit_heading_normal(steer_float)
	if (whole == steer_angle())
		return FALSE
	steer_heading = whole
	// Past 45 degrees off its facing the body makes its quarter turn, if it has room.
	var/off = orbit_heading_delta(dir2angle(dir), whole)
	if (abs(off) > 45)
		var/wait = late && steer_ahead_waits < STEER_TURN_AHEAD
		steer_ahead_waits = wait ? steer_ahead_waits + 1 : 0
		if (wait || !steer_quarter_turn(off > 0 ? "right" : "left"))
			steer_heading = orbit_heading_normal(dir2angle(dir) + (off > 0 ? 45 : -45))
			steer_float = steer_heading
	steer_draw()
	steer_check_aligned()
	return TRUE

/// About to make her quarter turn: her parts stop gliding now. Dream Seeker takes that up a tick late, so parts told as she
/// turned were still glided to their new tiles, and her deck was torn for a frame as the swing began. hold: the time to her
/// next pulse past the coming tick. Standing or slow she has one only every few ticks, and would let go in between.
/obj/structure/vehicleparts/axis/proc/steer_turn_ahead(hold = 0)
	var/list/aboard = components.Copy()
	if (offset_mover && offset_mover.carried.len)
		aboard |= offset_mover.carried
	else
		add_transporting(FALSE)
		aboard |= transporting
	for (var/atom/movable/A in aboard)
		if (isturf(A.loc))
			glide_jump_once(A, hold)

/// Returns how many degrees heading lies off her facing, to the fraction, either way.
/obj/structure/vehicleparts/axis/proc/steer_off_facing(heading)
	var/off = abs(heading - dir2angle(dir))
	return min(off, 360 - off)

/// Returns TRUE when she crosses onto another tile within this many pulses, the one under way included.
/obj/structure/vehicleparts/axis/proc/steer_crosses(pulses)
	var/datum/vehicle_offset/O = offset_mover
	if (!O || !steer_rolls)
		return FALSE
	var/way = steer_float + (reverse ? 180 : 0)
	var/half = world.icon_size / 2
	var/far = steer_rolls * pulses * 1.25 // a little more: her heading and pace change from one pulse to the next
	var/dx = far * sin(way)
	var/dy = far * cos(way)
	var/x = O.ox + O.rest_x + dx
	var/y = O.oy + O.rest_y + dy
	return (dx > 0 && x >= half) || (dx < 0 && x < -half) || (dy > 0 && y >= half) || (dy < 0 && y < -half)

/// Turns the body a quarter towards tdir ("left" or "right"). Returns TRUE when it turned.
/obj/structure/vehicleparts/axis/proc/steer_quarter_turn(tdir)
	var/newdir = tdir == "right" ? TURN_RIGHT(dir) : TURN_LEFT(dir)
	// The swing goes from the lean she is drawn with now to the one she has once round (glide_turn()).
	var/list/middle = steer_body_middle()
	// do_matrix() squares her on her tiles first: how far off them she is drawn now, for the swing to start from.
	steer_swing_plan = middle ? list(steer_tilt || 0, middle[1], middle[2], middle[3], middle[4]) : null
	steer_swing_time = 0
	if (!middle)
		steer_draw_body(0)
	if (isemptylist(corners))
		check_corners()
	if (isemptylist(matrix))
		check_matrix()
	if (!do_matrix(dir, newdir, tdir, driver))
		steer_swing_plan = null
		return FALSE
	steer_swing_plan = null
	steer_swing_until = world.time + (steer_swing_time || turn_swing_time(maxdist)) + world.tick_lag
	steer_settles = TRUE
	steer_settle_next = 0
	addtimer(CALLBACK(src, PROC_REF(steer_settle)), steer_swing_until - world.time, TIMER_UNIQUE | TIMER_OVERRIDE)
	return TRUE

/// Her swing is over: draws her as her heading has her now, also when she has stopped meanwhile.
/obj/structure/vehicleparts/axis/proc/steer_settle()
	if (QDELETED(src) || !steer_settles)
		return
	if (steer_facing)
		addtimer(CALLBACK(src, PROC_REF(steer_settle)), world.tick_lag, TIMER_UNIQUE | TIMER_OVERRIDE)
		return
	steer_draw()
	if (steer_settles)
		addtimer(CALLBACK(src, PROC_REF(steer_settle)), max(world.tick_lag, max(steer_swing_until, steer_settle_next) - world.time), TIMER_UNIQUE | TIMER_OVERRIDE)

/// Returns the degrees (clockwise positive) her heading will turn in the next time deciseconds if the helm is left as it is.
/obj/structure/vehicleparts/axis/proc/steer_turns_in(time)
	var/most = 90 / max(1, loaded_turntimer()) * time
	var/way = steer_turn_way()
	if (way)
		return way * most
	var/target = steer_align_target()
	return isnum(target) ? clamp(orbit_heading_delta(steer_angle(), target), -most, most) : 0

/// Returns the middle of the body as list(x, y, step x, step y) in tiles, offsets counted (the step its frames stand off their tiles), or null without frames on the map.
/obj/structure/vehicleparts/axis/proc/steer_body_middle()
	var/px = 0
	var/py = 0
	var/sx = 0
	var/sy = 0
	var/n = 0
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (F.axis != src || !isturf(F.loc))
			continue
		px += F.x * world.icon_size + F.step_x
		py += F.y * world.icon_size + F.step_y
		sx += F.step_x
		sy += F.step_y
		n++
	return n ? list(px / n / world.icon_size, py / n / world.icon_size, sx / n / world.icon_size, sy / n / world.icon_size) : null

// Just turned a quarter on her tiles (do_matrix), with steer_swing_plan set:
// draws her leaning as she will once the swing ends, and swings her there
// from the old lean at her own rate of turn. Returns list(time, lean before,
// lean after) for turn_swing_all(), or null to swing as before.
/// Draws the lean she has after a quarter turn and returns the swing's time and leans, or null.
/obj/structure/vehicleparts/axis/proc/steer_swing_leans(angle)
	var/list/plan = steer_swing_plan
	steer_swing_plan = null
	if (!plan)
		return null
	var/t0 = plan[1]
	var/rate = abs(steer_turns_in(10)) / 10 // degrees a decisecond
	var/least = turn_swing_time(maxdist)
	// The picture turns the rest of the quarter at her rate of turn; her heading turns on meanwhile.
	var/t1 = steer_lean_at(steer_angle())
	var/time = rate > 0 ? clamp(round(abs(angle + t0 - t1) / rate, 1), least, 40) : least
	t1 = steer_lean_at(steer_angle() + steer_turns_in(time))
	time = rate > 0 ? clamp(round(abs(angle + t0 - t1) / rate, 1), least, 40) : least
	// The lean she ends on is the one her heading reaches when this swing ends, or the view snaps by the difference once it does.
	t1 = steer_lean_at(steer_angle() + steer_turns_in(time))
	steer_draw_body(t1, TRUE)
	var/list/middle = steer_body_middle()
	if (!middle)
		return null
	steer_swing_time = time
	return list(time, list(t0, plan[2], plan[3], plan[4] - middle[3], plan[5] - middle[4]), list(t1, middle[1], middle[2]))

/// Draws A, just put down on frame F, leaning as F does, and notes it as steer_draw_body() does, which goes on from there.
/obj/structure/vehicleparts/axis/proc/steer_lay(atom/movable/A, obj/structure/vehicleparts/frame/F)
	var/list/under = steer_drawn ? steer_drawn[F] : null
	if (!steer_tilt || !under)
		return
	if (!steer_drawn_set)
		steer_drawn_set = list()
	var/list/old = steer_drawn[A]
	var/list/base = vehicle_tilt_base(A, old, steer_drawn_set)
	var/list/middle = A.deck_picture_middle() || list(0, 0) // wider than a tile (1713/sawmill_facing.dm)
	var/sx = (A.x - F.x) * world.icon_size + A.step_x - F.step_x + base[1] + middle[1]
	var/sy = (A.y - F.y) * world.icon_size + A.step_y - F.step_y + base[2] + middle[2]
	var/list/next = list(under[1] + round(sx * cos(steer_tilt) + sy * sin(steer_tilt) - sx, 1), under[2] + round(-sx * sin(steer_tilt) + sy * cos(steer_tilt) - sy, 1))
	if (steer_turns_with_floor(A) && !A.turn_swing_turns())
		next += old && old.len >= 3 ? old[3] : A.transform
		var/matrix/M = matrix(next[3])
		M.Turn(steer_tilt)
		A.transform = M
	vehicle_tilt_shift(A, old ? old[1] : 0, old ? old[2] : 0, next[1], next[2], steer_drawn_set)
	steer_drawn[A] = next

/// Returns the lean she is drawn with at a heading, against her facing now.
/obj/structure/vehicleparts/axis/proc/steer_lean_at(heading)
	var/off = clamp(orbit_heading_delta(dir2angle(dir), orbit_heading_normal(heading)), -45, 45)
	return round(off * free_steer_tilt, 1)

/// The heading came round to the side asked for with Ctrl and it is back in line with its tiles: square it.
/obj/structure/vehicleparts/axis/proc/steer_check_aligned()
	if (steer_goal || !isnum(steer_align) || steer_angle() != steer_align)
		return
	var/datum/vehicle_offset/axis/O = offset_mover
	if (O && (moving || offset_coast > 0))
		var/off = (steer_align == 0 || steer_align == 180) ? O.ox : O.oy
		if (off)
			return
	steer_align = null
	steer_heading = null
	steer_float = null
	steer_draw()

/// Draws the body turned by its share of the angle left over from its facing.
/obj/structure/vehicleparts/axis/proc/steer_draw()
	if (steer_facing)
		return
	var/tilt = round(orbit_heading_delta(dir2angle(dir), steer_angle()) * free_steer_tilt, 1)
	// The swing of a quarter turn draws the body itself until it ends.
	if (world.time < steer_swing_until)
		return
	if (steer_settles)
		// Her heading did not come round as it was to when the swing began: the helm was moved, or the sea took her. She comes round to it as she would turn, or she would spring over in one picture.
		if (world.time < steer_settle_next)
			return
		var/left = tilt - steer_tilt
		if (!left)
			steer_settles = FALSE
			return
		steer_settle_next = world.time + STEER_SETTLE_TICKS * world.tick_lag
		tilt = steer_tilt + sign(left)
	steer_draw_body(tilt)

/// Draws every part of the body turned tilt degrees clockwise about its middle. People aboard lean with it; aimed guns stay upright.
/// Returns TRUE for a thing aboard that is drawn turned with the floor as the body turns: objects, but not people or guns that aim by their own facing.
/obj/structure/vehicleparts/axis/proc/steer_turns_with_floor(atom/movable/A)
	return vehicle_turns_with_floor(A)

var/global/list/vehicle_deck_leans // lazy: person = degrees the deck under them is drawn turned (posture_transform adds it)

/// Draws person A leaning with the deck under them by tilt degrees (0 stands them square). Other things are left alone.
/proc/vehicle_deck_lean_set(atom/movable/A, tilt)
	if (!ishuman(A))
		return
	var/was = vehicle_deck_leans ? (vehicle_deck_leans[A] || 0) : 0
	tilt = tilt || 0
	if (QDELETED(A))
		tilt = 0
	if (was == tilt)
		return
	if (tilt)
		LAZYINITLIST(vehicle_deck_leans)
		vehicle_deck_leans[A] = tilt
	else
		vehicle_deck_leans -= A
		if (!vehicle_deck_leans.len)
			vehicle_deck_leans = null
	if (!QDELETED(A))
		var/mob/living/human/H = A
		H.update_posture_transform()

/// Returns the degrees the deck under M is drawn turned, or 0.
/proc/vehicle_deck_lean(mob/M)
	return vehicle_deck_leans ? (vehicle_deck_leans[M] || 0) : 0

/// After A was drawn turned anew with the floor: what it shows that depends on how it is turned (a mast's shadow) follows.
/proc/vehicle_tilt_turned(atom/movable/A)
	if (istype(A, /obj/structure/vehicleparts/movement/sail))
		var/obj/structure/vehicleparts/movement/sail/S = A
		S.sun_mast_shadow_update()
	else if (istype(A, /obj/structure/vehicleparts/frame))
		// A mast fitted to a frame is drawn by the frame.
		for (var/obj/structure/vehicleparts/movement/sail/S in A)
			S.sun_mast_shadow_update()

/// While A is drawn swinging round for time in steps pieces, its picture turned back by spin degrees at first: a mast's shadow is
/// drawn swinging with it (naval/sea_shadows.dm, sun_mast_shadow_swing()).
/proc/vehicle_tilt_swinging(atom/movable/A, time, steps = 1, spin = 0)
	var/list/masts = null
	if (istype(A, /obj/structure/vehicleparts/movement/sail))
		masts = list(A)
	else if (istype(A, /obj/structure/vehicleparts/frame))
		for (var/obj/structure/vehicleparts/movement/sail/S in A)
			LAZYADD(masts, S)
	for (var/obj/structure/vehicleparts/movement/sail/S in masts)
		S.sun_mast_shadow_swing(time, steps, spin)
		addtimer(CALLBACK(S, TYPE_PROC_REF(/obj/structure/vehicleparts/movement/sail, sun_mast_shadow_update)), time + world.tick_lag, TIMER_UNIQUE | TIMER_OVERRIDE)

/// After a thing taken off the deck got its own transform back: an item picked up mid-tilt was put in its slot turned, so its slot scale is laid again.
/proc/vehicle_tilt_let_go(atom/movable/A)
	if (istype(A, /obj/item) && istype(A.loc, /mob/living/human))
		var/mob/living/human/H = A.loc
		H.sync_inventory_screen_locs()

/// Returns TRUE for a thing aboard a vehicle or hull that is drawn turned with the floor under it as she turns: objects, but not people or guns that aim by their own facing.
/proc/vehicle_turns_with_floor(atom/movable/A)
	if (!isobj(A) || istype(A, /obj/effect))
		return FALSE
	if (istype(A, /obj/structure/cannon) || istype(A, /obj/structure/catapult) || istype(A, /obj/item/weapon/gun/projectile/automatic/stationary))
		return FALSE
	return TRUE

/// After H took a step on a deck drawn leaning: H's own drawn offset follows her lean from where H now stands, so H is drawn walking along her planks, not the world's grid, and does not jump sideways when she is next redrawn.
/proc/vehicle_tilt_follow(mob/living/human/H)
	var/list/place = vehicle_offset_deck_place(H)
	if (!place)
		return
	var/datum/vehicle_offset/O = place[1]
	var/tilt = 0
	var/list/drawn = null
	var/list/set_at = null
	var/cx = 0
	var/cy = 0
	var/n = 0
	if (istype(O, /datum/vehicle_offset/hull))
		var/datum/vehicle_offset/hull/HO = O
		var/datum/craft/C = HO.craft
		if (!C || !C.body || world.time < C.course_swing_until)
			return
		tilt = C.course_tilt
		drawn = C.course_drawn
		set_at = C.course_drawn_set
		if (tilt && drawn && drawn[H])
			for (var/turf/T in C.body.cells())
				cx += T.x
				cy += T.y
				n++
			if (n)
				cx = cx / n * world.icon_size + O.ox
				cy = cy / n * world.icon_size + O.oy
	else if (istype(O.owner, /obj/structure/vehicleparts/axis))
		var/obj/structure/vehicleparts/axis/A = O.owner
		if (world.time < A.steer_swing_until)
			return
		tilt = A.steer_tilt
		drawn = A.steer_drawn
		set_at = A.steer_drawn_set
		if (tilt && drawn && drawn[H])
			for (var/obj/structure/vehicleparts/frame/F in A.components)
				if (F.axis != A || !isturf(F.loc))
					continue
				cx += F.x * world.icon_size + F.step_x
				cy += F.y * world.icon_size + F.step_y
				n++
			if (n)
				cx /= n
				cy /= n
	if (!n || !set_at)
		return
	var/list/old = drawn[H]
	var/list/was = list(old[1], old[2])
	var/list/base = vehicle_tilt_base(H, old, set_at)
	var/sx = H.x * world.icon_size + H.step_x + base[1] - cx
	var/sy = H.y * world.icon_size + H.step_y + base[2] - cy
	var/nx = round(sx * cos(tilt) + sy * sin(tilt) - sx, 1)
	var/ny = round(-sx * sin(tilt) + sy * cos(tilt) - sy, 1)
	if (nx == was[1] && ny == was[2])
		return
	vehicle_tilt_shift(H, was[1], was[2], nx, ny, set_at)
	old[1] = nx
	old[2] = ny
	sea_view_rider_shifted(H, was, old) // naval/sea_view.dm

/obj/structure/vehicleparts/axis/proc/steer_draw_body(tilt, aboard = FALSE)
	var/was_tilt = steer_tilt
	var/list/now = list()
	if (tilt)
		var/list/parts = list()
		var/px = 0
		var/py = 0
		var/n = 0
		for (var/obj/structure/vehicleparts/frame/F in components)
			if (F.axis != src || !isturf(F.loc))
				continue
			px += F.x * world.icon_size + F.step_x
			py += F.y * world.icon_size + F.step_y
			n++
		if (n)
			px /= n
			py /= n
			for (var/atom/movable/A in components)
				parts[A] = TRUE
			if (offset_mover)
				for (var/atom/movable/A in offset_mover.carried)
					parts[A] = TRUE
			// Squared on her tiles for a quarter turn, the offset carries nothing yet: what she took round with her leans with her all the same.
			if (aboard)
				for (var/atom/movable/A in transporting)
					parts[A] = TRUE
			var/cos_t = cos(tilt)
			var/sin_t = sin(tilt)
			for (var/atom/movable/A in parts)
				if (QDELETED(A) || !isturf(A.loc) || A.z != z)
					continue
				// Its own drawn offset (an engine sits half a tile over) turns with the body too.
				var/list/base = vehicle_tilt_base(A, steer_drawn ? steer_drawn[A] : null, steer_drawn_set)
				var/sx = A.x * world.icon_size + A.step_x + base[1] - px
				var/sy = A.y * world.icon_size + A.step_y + base[2] - py
				var/list/middle = A.deck_picture_middle() // wider than a tile (1713/sawmill_facing.dm)
				if (middle)
					sx += middle[1]
					sy += middle[2]
				now[A] = list(round(sx * cos_t + sy * sin_t - sx, 1), round(-sx * sin_t + sy * cos_t - sy, 1))
	var/list/was = steer_drawn
	// Parts that turn with the floor keep the transform they had before the turn, to go back to.
	for (var/atom/movable/A in now)
		if (A.turn_swing_turns() || !steer_turns_with_floor(A))
			continue
		var/list/old = was?[A]
		now[A] += old && old.len >= 3 ? old[3] : A.transform
	var/list/changed = was ? (was | now) : now
	if (changed.len && !steer_drawn_set)
		steer_drawn_set = list()
	for (var/atom/movable/A in changed)
		if (QDELETED(A))
			vehicle_deck_lean_set(A, 0)
			if (steer_drawn_set)
				steer_drawn_set -= A
			continue
		var/list/old = was?[A]
		var/list/next = now[A]
		vehicle_tilt_shift(A, old ? old[1] : 0, old ? old[2] : 0, next ? next[1] : 0, next ? next[2] : 0, steer_drawn_set)
		sea_view_rider_shifted(A, old, next) // naval/sea_view.dm
		// People lean with the floor they stand on.
		vehicle_deck_lean_set(A, next ? tilt : 0)
		if (A.turn_swing_turns())
			var/matrix/M = matrix()
			if (next && tilt)
				M.Scale(VEHICLE_TILT_SEAM_SCALE)
				M.Turn(tilt)
			A.transform = M
			vehicle_tilt_turned(A)
		else if ((old && old.len >= 3) || (next && next.len >= 3))
			// Engines, seats, tanks and cargo turn with the floor they stand on; people lean through posture_transform().
			var/matrix/base = next && next.len >= 3 ? next[3] : old[3]
			var/matrix/M = matrix(base)
			if (next && tilt)
				M.Turn(tilt)
			A.transform = M
			if (!next)
				vehicle_tilt_let_go(A)
			vehicle_tilt_turned(A)
	steer_tilt = tilt
	steer_drawn = now.len ? now : null
	if (!steer_drawn)
		steer_drawn_set = null
	if (steer_drawn)
		LAZYINITLIST(steer_drawn_axes)
		steer_drawn_axes[src] = TRUE
	else if (steer_drawn_axes)
		steer_drawn_axes -= src
	// Cameras aboard turn with the body, also when it turns standing (naval/sea_view.dm).
	if (tilt != was_tilt)
		free_view_leaned() // free_view/carried.dm: a car's sides lean with her deck, not at the next look
		camera_align_carried(offset_mover)

/// Drops the free heading: square on its facing again and drawn square.
/obj/structure/vehicleparts/axis/proc/steer_square()
	steer_heading = null
	steer_float = null
	steer_align = null
	steer_goal = null
	steer_goal_by = null
	steer_settles = FALSE
	steer_stop()
	steer_draw_body(0)

/// Keeps turning every tick while a turn key is held or a Ctrl side is asked for, standing or rolling.
/obj/structure/vehicleparts/axis/proc/steer_start()
	if (steer_timer || QDELETED(src))
		return
	steer_timer = addtimer(CALLBACK(src, PROC_REF(steer_tick)), world.tick_lag, TIMER_STOPPABLE)

/// Cancels the turn tick.
/obj/structure/vehicleparts/axis/proc/steer_stop()
	if (steer_timer)
		deltimer(steer_timer)
		steer_timer = null

/// The turn tick: turns once and goes on while there is turning to do. Rolling, the pixel tick turns it instead.
/obj/structure/vehicleparts/axis/proc/steer_tick()
	steer_timer = null
	if (QDELETED(src) || !steer_on())
		if (!QDELETED(src) && !driver && steer_goal)
			steer_goal = null
			steer_goal_by = null
			steer_align = null
		return
	if (!(steer_turn_way() || isnum(steer_align)))
		return
	if (!(moving || offset_coast > 0))
		steer_update()
	steer_start()

/// A turn key from the driver (wheels.dm turndir): turn while it is held. Returns TRUE when handled.
/obj/structure/vehicleparts/axis/proc/free_steer_turn_key(mob/living/human/H)
	if (H != driver || !steer_on())
		return FALSE
	steer_update()
	steer_start()
	return TRUE

/// Ctrl with a direction from the driver: swing round to that side and back into line with the tiles. Returns TRUE when handled.
/obj/structure/vehicleparts/axis/proc/free_steer_align(mob/living/human/H, direction)
	if (H != driver || !(direction in cardinal) || !steer_on())
		return FALSE
	steer_goal_end()
	steer_align = dir2angle(direction)
	steer_update()
	steer_start()
	return TRUE

/// One pixel tick while steering freely (vehicle_offset_tick): turn, then return list(x, y) pixels for speed along the heading.
/obj/structure/vehicleparts/axis/proc/steer_roll(speed)
	steer_rolls = speed
	steer_update()
	steer_rolls = 0
	steer_draw()
	var/heading = steer_angle() + (reverse ? 180 : 0)
	return list(speed * sin(heading), speed * cos(heading))

/// Called each pixel tick when it does not steer freely: square up a heading left over.
/obj/structure/vehicleparts/axis/proc/steer_off()
	if (isnum(steer_heading) || steer_drawn || steer_timer)
		steer_square()

// ---- Tile steps --------------------------------------------------------

/// Faces the vehicle the way of a tile step, going forwards. Returns TRUE when it did; call steer_unface() after.
/obj/structure/vehicleparts/axis/proc/steer_face(way)
	if (steer_facing || !steer_on())
		return FALSE
	steer_facing = TRUE
	steer_side = dir
	steer_was_reverse = reverse
	steer_part_dirs = list()
	for (var/obj/O in components)
		steer_part_dirs[O] = list(O.dir, O.pixel_x, O.pixel_y)
	if (offset_mover)
		for (var/obj/O in offset_mover.carried)
			steer_part_dirs[O] = list(O.dir, O.pixel_x, O.pixel_y)
	dir = way
	reverse = FALSE
	return TRUE

/// Faces it back after steer_face().
/obj/structure/vehicleparts/axis/proc/steer_unface(faced)
	if (!faced)
		return
	steer_facing = FALSE
	if (QDELETED(src))
		return
	dir = steer_side
	reverse = steer_was_reverse
	// do_move() faced every part the step's way: face them back.
	var/list/was = steer_part_dirs
	steer_part_dirs = null
	for (var/obj/O in was)
		if (QDELETED(O))
			continue
		var/list/had = was[O]
		if (O.dir != had[1])
			O.dir = had[1]
			O.update_icon()
		// An engine or a plate over the line between two tiles is put there anew by its picture, without the lean it is drawn with: back it goes, or it jumps out of the body until she is next drawn (in a quarter turn, once the swing is over).
		if (O.pixel_x != had[2] || O.pixel_y != had[3])
			O.pixel_x = had[2]
			O.pixel_y = had[3]

/// Squares every frame vehicle drawn turned (a save starts: nothing drawn off its tiles is saved).
/proc/steer_square_all_axes()
	if (!steer_drawn_axes)
		return
	for (var/obj/structure/vehicleparts/axis/A in steer_drawn_axes.Copy())
		if (!QDELETED(A))
			A.steer_square()
	steer_drawn_axes = null

// Ctrl and a direction from the driver's seat (mob facedir): the vehicle swings round to it.
/obj/structure/bed/chair/drivers/rider_face(mob/M, ndir)
	var/obj/structure/vehicleparts/axis/A = wheel?.control?.axis
	if (A && ishuman(M) && A.free_steer_align(M, ndir))
		return TRUE
	return ..()

// ---- Sliding round corners ----------------------------------------------
// As for the one-tile vehicles (vehicle_free_steer.dm, on unless an admin
// turns vehicle_steer_slide off): rolling at an angle into a wall, the part of
// its motion along the wall keeps it rolling; a sideways crossing only grazes
// a wall (never a crash); drawn part way across the next column it must not cut the
// corner of something ahead; and nearly head on at a gap it half fits, it eases
// back onto its own tiles.

/// Pixels off its own tiles a frame vehicle may be and still ease into the way ahead.
#define STEER_FRAME_SLIDE_REACH 12

/// Returns TRUE when every tile in tiles is open to the body: no wall, dense object or person.
/datum/vehicle_offset/axis/proc/steer_tiles_open(list/tiles)
	if (!tiles)
		return FALSE
	for (var/turf/T in tiles)
		if (!T || T.density)
			return FALSE
		for (var/atom/movable/M in T) // any storey: the storey is checked below
			if (M.density && !(M in carried) && !vehicle_ground_leaves(M, T))
				return FALSE
	return TRUE

/// With corner sliding on and steering at an angle: FALSE when a crossing to the side of its heading would meet a wall, dense thing or person (a graze, not a crash); otherwise TRUE, or null when it does not apply. Open crossings still go through its own rules.
/obj/structure/vehicleparts/axis/proc/steer_graze(datum/vehicle_offset/axis/O, way)
	if (!vehicle_steer_slide || steer_facing || !steer_on() || way == vehicle_offset_heading() || way == OPPOSITE_DIR(vehicle_offset_heading()))
		return null
	. = O.steer_tiles_open(O.tiles_ahead(way))
	if (!.)
		steer_bumped = TRUE

/// Returns TRUE unless the body, drawn part way across the next column (or row), would cut the corner of something solid ahead in way.
/obj/structure/vehicleparts/axis/proc/steer_corner_open(datum/vehicle_offset/axis/O, way)
	if (!vehicle_steer_slide || !steer_on())
		return TRUE
	var/upright = (way & (NORTH|SOUTH)) ? TRUE : FALSE
	var/off = upright ? O.ox : O.oy
	if (!off)
		return TRUE
	var/side = upright ? (off > 0 ? EAST : WEST) : (off > 0 ? NORTH : SOUTH)
	var/list/corner = list()
	for (var/turf/T in O.tiles_ahead(way))
		var/turf/beside = get_step(T, side)
		if (!beside)
			return FALSE
		corner |= beside
	if (O.steer_tiles_open(corner))
		return TRUE
	steer_bumped = TRUE
	return FALSE

/// After a blocked pulse: slides along the wall or eases towards the way ahead. Returns TRUE when it keeps rolling.
/obj/structure/vehicleparts/axis/proc/steer_slide(datum/vehicle_offset/axis/O, list/split)
	if (!vehicle_steer_slide || !steer_on())
		return FALSE
	var/blocked = O.blocked_dir
	if ((blocked & (EAST|WEST)) && (blocked & (NORTH|SOUTH)))
		return FALSE
	var/horizontal = (blocked & (EAST|WEST)) ? TRUE : FALSE
	// The part of the motion along the wall still moves it.
	var/along = horizontal ? split[2] : split[1]
	if (abs(along) >= 0.25)
		return TRUE
	// Head on: ease back onto its own tiles when the way ahead of them is open.
	var/off = horizontal ? O.oy : O.ox
	if (!off || abs(off) > STEER_FRAME_SLIDE_REACH || !O.steer_tiles_open(O.tiles_ahead(blocked)))
		return FALSE
	var/ease = max(1, round(abs(horizontal ? split[1] : split[2])))
	ease = min(abs(off), ease) * (off > 0 ? -1 : 1)
	O.speed_x = horizontal ? 0 : ease
	O.speed_y = horizontal ? ease : 0
	O.blocked_dir = 0
	O.pulse()
	O.blocked_dir = 0
	return TRUE

#undef STEER_FRAME_SLIDE_REACH

/// Returns list(pixel_x, pixel_y): where A rests without the drawn turn. drawn is list(x, y, ...) it was drawn off by, set_at what vehicle_tilt_shift left it at; something else that set its offset since has given it a new resting offset.
/proc/vehicle_tilt_base(atom/movable/A, list/drawn, list/set_at)
	var/ox = drawn ? drawn[1] : 0
	var/oy = drawn ? drawn[2] : 0
	var/list/left = set_at ? set_at[A] : null
	return list((left && A.pixel_x != left[1]) ? A.pixel_x : A.pixel_x - ox, (left && A.pixel_y != left[2]) ? A.pixel_y : A.pixel_y - oy)

/// Returns list(offset, left): how far H, on a deck drawn turned, is drawn off his place on it as list(x, y), and the list of what each thing there was last left at. Null when no turned deck carries him.
/proc/vehicle_tilt_record(mob/living/human/H)
	var/list/place = vehicle_offset_deck_place(H)
	if (!place)
		return null
	var/datum/vehicle_offset/O = place[1]
	var/list/drawn = null
	var/list/set_at = null
	if (istype(O, /datum/vehicle_offset/hull))
		var/datum/vehicle_offset/hull/HO = O
		drawn = HO.craft?.course_drawn
		set_at = HO.craft?.course_drawn_set
	else if (istype(O.owner, /obj/structure/vehicleparts/axis))
		var/obj/structure/vehicleparts/axis/A = O.owner
		drawn = A.steer_drawn
		set_at = A.steer_drawn_set
	return (drawn && set_at && drawn[H]) ? list(drawn[H], set_at) : null

/// Gives H on a deck drawn turned the resting offset x, y, drawn turned with the deck. Returns FALSE, doing nothing, when no turned deck carries him.
/proc/vehicle_tilt_rest(mob/living/human/H, x, y)
	var/list/lean = vehicle_tilt_record(H)
	if (!lean)
		return FALSE
	var/list/off = lean[1]
	var/list/set_at = lean[2]
	if (H.pixel_x != x + off[1] || H.pixel_y != y + off[2])
		H.pixel_x = x + off[1]
		H.pixel_y = y + off[2]
	if (off[1] || off[2])
		set_at[H] = list(H.pixel_x, H.pixel_y)
	vehicle_tilt_follow(H)
	return TRUE

/// Moves A's drawn turn offset from (ox, oy) to (nx, ny). It goes on pixel_x/pixel_y, which turn with the map like the tiles when a viewer's view is turned; pixel_w/pixel_z stay put on screen. set_at remembers what it was left at.
/proc/vehicle_tilt_shift(atom/movable/A, ox, oy, nx, ny, list/set_at)
	var/list/base = vehicle_tilt_base(A, list(ox, oy), set_at)
	A.pixel_x = base[1] + nx
	A.pixel_y = base[2] + ny
	if (nx || ny)
		set_at[A] = list(A.pixel_x, A.pixel_y)
	else
		set_at -= A

#undef STEER_TURN_AHEAD
#undef STEER_TURN_AT
#undef STEER_SETTLE_TICKS
