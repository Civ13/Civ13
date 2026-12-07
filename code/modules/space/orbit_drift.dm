// ============================================================
// Free heading and drift in orbit (docs/orbit-drift.md)
// ------------------------------------------------------------
// Things floating free in orbit (module pods, satellites) face any angle and
// move any way by pixels, as players and boats already move. Each has:
//
// - a heading, in whole degrees clockwise from north, saved on the object
//   (orbit_heading) and drawn by turning its sprite;
// - a velocity in pixels per second along x and y, which never decays on its
//   own: a push keeps the object coasting until a counter-push or a bump;
// - a spin in degrees per second, which also keeps going until stopped.
//
// The moving part is a /datum/vehicle_offset/drift (vehicle_offset.dm): its
// pulse writes the sub-tile offset and runs the object's whole-tile step when
// the offset passes half a tile, so tiles stay the truth for saves, contents,
// collisions and docking. Velocity and spin are runtime only; a save squares
// the object on its tile and a loaded object starts at rest, still facing the
// heading it was saved with.
//
// While a player is near it steps every tick; with nobody near it steps once
// a second by the same distance, so nothing drifts faster unwatched.
// Nothing here stores world.time except the last step of a live drift.
// ============================================================

// Degrees clockwise from north. Saved; drawn by orbit_heading_drawn().
/obj/structure/var/orbit_heading = 0
/obj/structure/var/tmp/datum/vehicle_offset/drift/orbit_body_drift = null

// Every object drifting right now (lazy: the global initialiser is full).
var/global/list/orbit_drift_bodies = null

/// Returns heading in whole degrees from 0 to 359.
/proc/orbit_heading_normal(heading)
	if (!isnum(heading))
		return 0
	heading = round(heading, 1) % 360
	return heading < 0 ? heading + 360 : heading

/// Returns the signed difference from heading a to heading b, from -180 to 179.
/proc/orbit_heading_delta(a, b)
	var/d = orbit_heading_normal(b - a)
	return d >= 180 ? d - 360 : d

/// Returns the cardinal direction within tolerance degrees of heading, or 0.
/proc/orbit_heading_cardinal(heading, tolerance = ORBIT_HEADING_SQUARE)
	heading = orbit_heading_normal(heading)
	var/list/dirs = list("0" = NORTH, "90" = EAST, "180" = SOUTH, "270" = WEST, "360" = NORTH)
	for (var/key in dirs)
		if (abs(heading - text2num(key)) <= tolerance)
			return dirs[key]
	return 0

/// Returns the compass name of heading, such as "north-east".
/proc/orbit_heading_name(heading)
	var/list/names = list("north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west")
	return names[(round((orbit_heading_normal(heading) + 22.5) / 45) % 8) + 1]

// ---------------------------------------------------------------- heading

/// Sets the heading, normalised, and redraws it. Returns the new heading.
/obj/structure/proc/set_orbit_heading(heading)
	orbit_heading = orbit_heading_normal(heading)
	orbit_heading_drawn()
	return orbit_heading

/// Draws the heading by turning the sprite. Objects with their own transform override this.
/obj/structure/proc/orbit_heading_drawn()
	var/matrix/M = matrix()
	if (orbit_heading)
		M.Turn(orbit_heading)
	transform = M

/// Hook: the drift was stopped by something in direction dir at speed pixels per second.
/obj/structure/proc/orbit_drift_bumped(dir, speed)
	return

/// Hook: the drift came to rest.
/obj/structure/proc/orbit_drift_stopped()
	return

/// Hook: a step of the drift moved the object by pixels.
/obj/structure/proc/orbit_drift_drawn()
	return

/// Returns this object's drift, creating it when make is set.
/obj/structure/proc/drift_body(make = TRUE)
	if ((!orbit_body_drift || QDELETED(orbit_body_drift)) && make)
		orbit_body_drift = new /datum/vehicle_offset/drift(src)
	return orbit_body_drift

/// Returns the speed of this object's drift in pixels per second.
/obj/structure/proc/drift_speed()
	return orbit_body_drift ? orbit_body_drift.speed() : 0

// ---------------------------------------------------------------- the drift

/datum/vehicle_offset/drift
	var/vel_x = 0          // Pixels per second, signed.
	var/vel_y = 0
	var/spin = 0           // Degrees per second, signed (clockwise positive).
	var/turn_left = 0      // Degrees still to turn before the spin stops by itself.
	var/max_speed = ORBIT_DRIFT_MAX_SPEED
	var/max_spin = ORBIT_DRIFT_MAX_SPIN
	var/heading_float = 0  // The heading with its fraction, between steps.
	var/last_step = -1
	var/drift_timer = null

/datum/vehicle_offset/drift/New(atom/movable/vehicle)
	..()
	carry_at(vehicle, 0, 0, TRUE)
	var/obj/structure/S = vehicle
	heading_float = istype(S) ? S.orbit_heading : 0

/datum/vehicle_offset/drift/Destroy()
	drift_halt()
	if (orbit_drift_bodies)
		orbit_drift_bodies -= src
	var/obj/structure/S = owner
	if (istype(S) && S.orbit_body_drift == src)
		S.orbit_body_drift = null
	return ..()

/// Returns the drift speed in pixels per second.
/datum/vehicle_offset/drift/proc/speed()
	return sqrt(vel_x * vel_x + vel_y * vel_y)

/// Returns TRUE when it neither moves nor turns.
/datum/vehicle_offset/drift/proc/still()
	return speed() < ORBIT_DRIFT_REST && abs(spin) < ORBIT_DRIFT_REST

/// Adds px pixels per second of velocity towards heading, within the top speed. Returns the speed after.
/datum/vehicle_offset/drift/proc/push(px, heading)
	if (!isnum(px) || !isnum(heading))
		return speed()
	vel_x += px * sin(heading)
	vel_y += px * cos(heading)
	var/s = speed()
	if (s > max_speed)
		vel_x *= max_speed / s
		vel_y *= max_speed / s
	drift_start()
	return speed()

/// Takes up to px pixels per second off the speed, straight against the motion. Returns how much it took off.
/datum/vehicle_offset/drift/proc/brake(px)
	var/s = speed()
	if (s <= 0 || !isnum(px) || px <= 0)
		return 0
	var/took = min(s, px)
	vel_x *= (s - took) / s
	vel_y *= (s - took) / s
	if (speed() < ORBIT_DRIFT_REST)
		vel_x = 0
		vel_y = 0
	return took

/// Adds deg degrees per second of spin, within the top spin. Returns the spin after.
/datum/vehicle_offset/drift/proc/twist(deg)
	if (!isnum(deg))
		return spin
	spin = clamp(spin + deg, -max_spin, max_spin)
	turn_left = 0
	drift_start()
	return spin

/// Turns by deg degrees at rate degrees per second, then stops turning by itself (an RCS turn). Returns TRUE when started.
/datum/vehicle_offset/drift/proc/turn_by(deg, rate = ORBIT_DRIFT_TURN_RATE)
	if (!isnum(deg) || !deg || !isnum(rate) || rate <= 0)
		return FALSE
	spin = clamp(deg > 0 ? rate : -rate, -max_spin, max_spin)
	turn_left = abs(deg)
	drift_start()
	return TRUE

/// Stops all spin. Returns the spin it took off.
/datum/vehicle_offset/drift/proc/stop_spin()
	. = abs(spin)
	spin = 0
	turn_left = 0
	heading_float = orbit_heading_normal(heading_float)

/// Schedules the next step unless one is waiting.
/datum/vehicle_offset/drift/proc/drift_start()
	if (drift_timer || QDELETED(src) || !owner || QDELETED(owner))
		return
	if (!orbit_drift_bodies)
		orbit_drift_bodies = list()
	orbit_drift_bodies |= src
	if (last_step < 0)
		last_step = world.time
	drift_timer = addtimer(CALLBACK(src, PROC_REF(drift_tick)), watched() ? world.tick_lag : ORBIT_DRIFT_IDLE_STEP, TIMER_STOPPABLE)

/// Cancels the next step.
/datum/vehicle_offset/drift/proc/drift_halt()
	if (drift_timer)
		deltimer(drift_timer)
		drift_timer = null
	last_step = -1

/// The timed step: moves by the time since the last one.
/datum/vehicle_offset/drift/proc/drift_tick()
	drift_timer = null
	var/now = world.time
	var/seconds = last_step < 0 ? 0 : min(ORBIT_DRIFT_MAX_STEP, max(0, (now - last_step) / 10))
	last_step = now
	if (persistence_save_active())
		// A save collects the world square on its tiles: wait it out.
		snap()
		drift_timer = addtimer(CALLBACK(src, PROC_REF(drift_tick)), ORBIT_DRIFT_IDLE_STEP, TIMER_STOPPABLE)
		return
	if (drift_step(seconds))
		drift_start()
	else
		drift_halt()
		if (orbit_drift_bodies)
			orbit_drift_bodies -= src
		var/obj/structure/S = owner
		if (istype(S))
			S.orbit_drift_stopped()

/// Moves and turns by seconds of drift. Returns TRUE while it still moves or turns.
/datum/vehicle_offset/drift/proc/drift_step(seconds)
	var/obj/structure/S = owner
	if (!istype(S) || QDELETED(S) || !isturf(S.loc))
		return FALSE
	if (!isnum(seconds) || seconds <= 0)
		return !still()
	if (spin)
		var/deg = spin * seconds
		if (turn_left > 0)
			if (abs(deg) >= turn_left)
				deg = deg > 0 ? turn_left : -turn_left
				spin = 0
				turn_left = 0
			else
				turn_left -= abs(deg)
		heading_float += deg
		var/whole = orbit_heading_normal(heading_float)
		if (whole != S.orbit_heading)
			S.set_orbit_heading(whole)
		if (!spin)
			heading_float = S.orbit_heading
	if (vel_x || vel_y)
		var/before = speed()
		speed_x = vel_x * seconds
		speed_y = vel_y * seconds
		pulse()
		speed_x = 0
		speed_y = 0
		S.orbit_drift_drawn()
		if (blocked_dir)
			if (blocked_dir & (EAST|WEST))
				vel_x = 0
			if (blocked_dir & (NORTH|SOUTH))
				vel_y = 0
			S.orbit_drift_bumped(blocked_dir, before)
	if (still())
		vel_x = 0
		vel_y = 0
		spin = 0
		return FALSE
	return TRUE

/// Squares the drifter on its tile and stops it dead. Returns TRUE when it was moving.
/datum/vehicle_offset/drift/proc/stop_dead()
	. = !still()
	vel_x = 0
	vel_y = 0
	stop_spin()
	snap()
	var/obj/structure/S = owner
	if (istype(S))
		S.orbit_drift_drawn()
	drift_halt()
	if (orbit_drift_bodies)
		orbit_drift_bodies -= src

/// Returns how far the drawn position sits off the tile, in pixels.
/datum/vehicle_offset/drift/proc/off_square()
	return max(abs(ox), abs(oy))

/// Returns the cardinal direction nearest to heading.
/proc/orbit_heading_side(heading)
	var/list/sides = list(NORTH, EAST, SOUTH, WEST)
	return sides[(round((orbit_heading_normal(heading) + 45) / 90) % 4) + 1]
