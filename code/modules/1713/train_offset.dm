// ============================================================
// Train offsets (docs/trains.md "Smooth movement", docs/vehicle-offset.md
// Phase 4): a train on straight track moves by pixels
// ------------------------------------------------------------
// A driven train moves a whole tile at a time; train_glide.dm draws each step
// as one glide. On a straight run, while a player is near, the train is drawn
// by pixels instead, the way vehicles are (craft/vehicle_offset.dm): every
// tick every car, deck part, load and rider moves by the same few pixels
// along the rails, so riders walking on a moving car stay with it to the
// pixel and their views follow their own step offset. The tile step itself
// is the drive loop's own (process_rail_forward/reverse), run when the train
// has come half a tile, with everything square for it, as on whole tiles.
// The offset then wraps back by a tile and runs on to the square.
//
// Only along the rail: a step is drawn by pixels only when everything the
// train carried moved the same way on its last step and the track ahead runs
// on that way. Round bends, switches and wide curves the cars head different
// ways, so those steps glide as before. The two meet square on the tiles, so
// one hands over to the other without a jump.
//
// Nothing here is saved. A save, or nobody near, squares the train at once
// and its steps glide again.
// ============================================================

#define TRAIN_OFFSET_HALF 16

// During a train step: each thing the step moved, to the way it moved one
// tile (0 for anything else: a swing round a curve, a jump).
var/global/list/train_step_moves = null

/obj/structure/trains/locomotive
	var/tmp/datum/vehicle_offset/train/offset_mover = null
	var/tmp/train_offset_dir = 0       // The way everything moved on its last step, when all moved the same way.
	var/tmp/list/train_offset_args = null // The step the next commit makes: list(way, route, cars).

/obj/structure/trains/locomotive/persistence_runtime_var(key)
	return key == "offset_mover" || key == "train_offset_dir" || key == "train_offset_args" || key == "train_offset_any" || ..()

/// Returns the offset mover datum used to slide cars smoothly, creating it when needed.
/obj/structure/trains/locomotive/proc/train_offset_mover()
	if (!offset_mover)
		offset_mover = new /datum/vehicle_offset/train(src)
	return offset_mover

// Records the one-tile move of AM with the train (from train_glide_after()).
/// Records that AM moved a step from a turf, for drawing train runs by pixels.
/proc/train_step_moved(atom/movable/AM, turf/from)
	if (!train_step_moves || !AM || !isturf(AM.loc) || !istype(from) || AM.z != from.z)
		return
	var/dx = AM.x - from.x
	var/dy = AM.y - from.y
	var/d = (abs(dx) + abs(dy) == 1) ? get_dir(from, AM.loc) : 0
	if (!isnull(train_step_moves[AM]) && train_step_moves[AM] != d)
		d = 0
	train_step_moves[AM] = d

// The way everything moved, when everything moved the same one tile; else 0.
/// Returns the direction most recorded moves share, or 0 if there is none.
/proc/train_step_common_dir(list/moves)
	. = 0
	if (!moves || !moves.len)
		return 0
	for (var/atom/movable/AM in moves)
		var/d = moves[AM]
		if (!d || (. && d != .))
			return 0
		. = d

// Starts recording a step's moves. Returns the record to pass to train_step_record_end().
/// Starts recording train step moves and returns the previous record.
/proc/train_step_record_begin()
	var/list/was = train_step_moves
	train_step_moves = list()
	return was

/// Ends the step recording and returns the moves made, restoring the previous record.
/proc/train_step_record_end(list/was)
	. = train_step_moves
	train_step_moves = was

// The lead car and the route of the next step, as the drive loop works them out.
/// Works out the next step of the train for the given way: the lead car, the rail route and the cars. Returns null when there is none.
/obj/structure/trains/locomotive/proc/train_offset_next(way, list/route, list/cars)
	var/obj/structure/trains/lead
	if (way > 0)
		lead = (drive_head && !QDELETED(drive_head) && isturf(drive_head.loc)) ? drive_head : src
	else
		if (!cars)
			cars = reverse_consist()
		lead = cars.len ? cars[cars.len] : null
	if (!lead || !isturf(lead.loc))
		return null
	if (!route)
		route = lead.rail_target(way > 0 ? lead.train_heading() : OPPOSITE_DIR(lead.train_heading()))
	if (!route)
		return null
	return list(lead, route, cars)

// TRUE while the next step can be drawn by pixels: a player near, no save,
// and a straight run (everything moved the same way last step and the track
// ahead runs on that way).
/// Returns TRUE when the next step is a straight one that can be drawn with an offset, otherwise releases anything carried.
/obj/structure/trains/locomotive/proc/train_offset_ready(way, list/next)
	. = train_offset_straight(way, next)
	// A gliding step carries nothing on the offset.
	if (!. && offset_mover && offset_mover.carried.len)
		offset_mover.release()

/// Checks whether the next step runs straight ahead and prepares the offset mover for it. Returns FALSE when it cannot.
/obj/structure/trains/locomotive/proc/train_offset_straight(way, list/next)
	if (!train_offset_dir || !next || persistence_save_in_progress || !isturf(loc))
		return FALSE
	var/obj/structure/trains/lead = next[1]
	var/list/route = next[2]
	var/turf/ahead = route[1]
	if (!istype(ahead) || get_step(lead.loc, train_offset_dir) != ahead)
		return FALSE
	// A wide curve ahead poses the cars on its arc (train_arcs.dm).
	if (rail_arc_facing(ahead, train_offset_dir) != train_offset_dir)
		return FALSE
	var/datum/vehicle_offset/train/O = train_offset_mover()
	return O.watched()

// The drive loop's tile step, recorded: the moves it made set whether the
// next step can be drawn by pixels.
/// Makes one step on the rails in the given way, recording the moves to learn the common direction. Returns the result of the step.
/obj/structure/trains/locomotive/proc/train_offset_rail_step(way, list/route, list/reverse_cars)
	var/list/was = train_step_record_begin()
	var/moved
	try
		moved = (way > 0) ? process_rail_forward(route) : process_rail_reverse(route, reverse_cars)
	catch (var/exception/E)
		train_step_record_end(was)
		train_offset_dir = 0
		throw E
	var/list/moves = train_step_record_end(was)
	train_offset_dir = moved ? train_step_common_dir(moves) : 0
	// Round a bend the moves still tell the next bend step what rides (train_offset_bends.dm).
	train_offset_any = !!moved
	if (moved)
		var/datum/vehicle_offset/train/O = train_offset_mover()
		O.last_moves = moves
	else if (offset_mover)
		offset_mover.last_moves = null
	return moved ? moves : null

// One step of the drive loop drawn by pixels over time deciseconds: half a
// tile on, the tile step, then on to the square. Returns TRUE if it moved.
// Sleeps, as the drive loop does.
/// Makes a drive step drawn in two halves with the offset mover over the given time. Returns whether the step was made.
/obj/structure/trains/locomotive/proc/train_offset_drive_step(way, list/route, list/cars, time)
	var/datum/vehicle_offset/train/O = train_offset_mover()
	var/d = train_offset_dir
	O.take_up(d)
	train_offset_args = list(way, route, cars)
	. = FALSE
	try
		var/half = max(world.tick_lag, time / 2)
		// The first half: on towards the next tile. Passing half a tile makes the step.
		if (!train_offset_half(O, d, 0, half, TRUE))
			// Nobody near any more, or a save: square, and the step is made on whole tiles.
			O.release()
			if (!QDELETED(src))
				. = !!train_offset_rail_step(way, route, cars)
			return
		. = O.stepped
		if (!.)
			O.release()
	catch (var/exception/E)
		train_offset_args = null
		if (O && !QDELETED(O))
			O.release()
		throw E
	train_offset_args = null

// The second half of a pixel step: from half a tile behind on to the square,
// over the second half of the step's time deciseconds; sleeps. Squares the train if it is cut short.
/// Finishes the second half of a drawn step over the given time, or waits that long when nothing was drawn.
/obj/structure/trains/locomotive/proc/train_offset_finish(time)
	// The second half of a step drawn round a bend (train_offset_bends.dm).
	if (train_bend_finish(time))
		return
	var/datum/vehicle_offset/train/O = offset_mover
	if (!O || !O.stepped)
		sleep(time)
		return
	O.stepped = FALSE
	var/started = world.time
	var/half = max(world.tick_lag, time / 2)
	if (!train_offset_half(O, O.heading, -TRAIN_OFFSET_HALF, half, FALSE))
		O.release()
	var/left = half - (world.time - started)
	if (left > 0)
		sleep(left)

// Moves the offset along d from start over time deciseconds, a pulse a tick,
// to half a tile on (forward, which makes the tile step) or to the square.
// FALSE when cut short (nobody near, a save, the train gone).
/// Draws one half tile of a step in direction d from start over time. Returns FALSE when nobody watches or the step is interrupted.
/obj/structure/trains/locomotive/proc/train_offset_half(datum/vehicle_offset/train/O, d, start, time, forward)
	var/began = world.time
	var/goal = start + TRAIN_OFFSET_HALF
	while (TRUE)
		if (QDELETED(src) || QDELETED(O) || persistence_save_in_progress || !O.watched())
			return FALSE
		var/f = clamp((world.time - began) / time, 0, 1)
		var/want = (f >= 1) ? goal : start + round(TRAIN_OFFSET_HALF * f)
		var/now = O.along()
		if (want != now)
			O.speed_x = (d & EAST) ? (want - now) : ((d & WEST) ? (now - want) : 0)
			O.speed_y = (d & NORTH) ? (want - now) : ((d & SOUTH) ? (now - want) : 0)
			O.pulse()
			O.speed_x = 0
			O.speed_y = 0
			if (O.blocked_dir || (forward && f >= 1 && !O.stepped))
				return TRUE
		if (f >= 1)
			return TRUE
		sleep(world.tick_lag)

// Squares the train where it stands, everything let go.
/// Resets the offset state of the train and releases any bend.
/obj/structure/trains/locomotive/proc/train_offset_rest()
	if (offset_mover)
		offset_mover.bend_release()
	train_offset_dir = 0
	train_offset_any = FALSE

// ---- The offset -----------------------------------------------------------

/datum/vehicle_offset/train
	var/heading = 0        // The way the rails run under it on this step.
	var/stepped = FALSE    // The tile step of this pixel step is made.

// The offset along the heading, in pixels.
/// Returns the offset along the train's heading.
/datum/vehicle_offset/train/proc/along()
	switch (heading)
		if (NORTH)
			return oy
		if (SOUTH)
			return -oy
		if (EAST)
			return ox
		if (WEST)
			return -ox
	return 0

// Carries what the train moved on its last step, square on its tiles.
/// Takes up a new heading d for the train offset, snapping carried objects as needed.
/datum/vehicle_offset/train/proc/take_up(d)
	heading = d
	stepped = FALSE
	if (ox || oy)
		release()
	var/list/moves = train_last_moves()
	for (var/atom/movable/A in carried)
		if (!moves[A] || !isturf(A.loc))
			drop(A, TRUE)
			vehicle_offset_refile(A)
	for (var/atom/movable/A in moves)
		if (!QDELETED(A) && isturf(A.loc) && !carried[A])
			carry(A, !ismob(A))

/datum/vehicle_offset/train/var/list/last_moves = null
/// Returns the moves recorded in the last step, or an empty list.
/datum/vehicle_offset/train/proc/train_last_moves()
	return last_moves || list()

// Back to whole tiles: square, nobody carried.
/// Snaps the train offset back and drops everything it carries.
/datum/vehicle_offset/train/proc/release()
	snap()
	for (var/atom/movable/A in carried)
		drop(A, TRUE)
		vehicle_offset_refile(A)
	stepped = FALSE

// A player near the train: its length is added to the range.
/datum/vehicle_offset/train/watched()
	if (world.time < watch_checked + VEHICLE_OFFSET_WATCH_RECHECK)
		return watch_cached
	watch_checked = world.time
	watch_cached = FALSE
	var/turf/here = get_turf(owner)
	if (here)
		var/range = VEHICLE_OFFSET_WATCH_RANGE + carried.len / 3
		for (var/client/C in clients)
			for (var/turf/there in vehicle_offset_view_turfs(C))
				if (there.z == here.z && get_dist(here, there) <= range)
					watch_cached = TRUE
					break
			if (watch_cached)
				break
	return watch_cached

// The rails are the train's own business: its tile step checks them.
/datum/vehicle_offset/train/can_cover(dir)
	var/obj/structure/trains/locomotive/L = owner
	return istype(L) && !QDELETED(L) && dir == heading

// The drive loop's tile step, with everything square for it as on whole
// tiles (a car's Move() takes it square anyway). Afterwards it carries what
// the step moved; anything left behind is let go where it is drawn.
/datum/vehicle_offset/train/commit(dir)
	var/obj/structure/trains/locomotive/L = owner
	if (!istype(L) || QDELETED(L) || dir != heading || stepped || !L.train_offset_args)
		return FALSE
	var/list/drawn = list()
	if (free_view_straights && carried.len)
		free_view_raised_dirty = TRUE
	for (var/atom/movable/A in carried)
		var/list/own = carried[A]
		drawn[A] = list(A.step_x, A.step_y)
		A.step_x = own[1]
		A.step_y = own[2]
	// Drawn by the offset, not glided: the step is made at once.
	var/list/glides = list()
	var/list/holder_was = craft_glide_holder
	craft_glide_holder = glides
	for (var/atom/movable/A in carried)
		if (craft_glides_natively(A))
			glide_hold(glides, A, world.icon_size)
	var/list/args_now = L.train_offset_args
	var/list/moves
	try
		moves = L.train_offset_rail_step(args_now[1], args_now[2], args_now[3])
	catch (var/exception/E)
		craft_glide_holder = holder_was
		glide_give_back(glides, null)
		throw E
	craft_glide_holder = holder_was
	glide_give_back(glides, null)
	if (QDELETED(src))
		return FALSE
	if (!moves)
		// Refused (a crash, the end of the line): back where it was drawn.
		for (var/atom/movable/A in drawn)
			if (!QDELETED(A))
				var/list/at = drawn[A]
				A.step_x = at[1]
				A.step_y = at[2]
		return FALSE
	stepped = TRUE
	last_moves = moves
	for (var/atom/movable/A in carried.Copy())
		if (!moves[A] || !isturf(A.loc))
			if (!QDELETED(A) && drawn[A])
				var/list/at = drawn[A]
				A.step_x = at[1]
				A.step_y = at[2]
			drop(A, TRUE)
			vehicle_offset_refile(A)
	// Anything the step picked up rides on from where it is now.
	for (var/atom/movable/A in moves)
		if (!QDELETED(A) && isturf(A.loc) && !carried[A])
			carry_at(A, A.step_x, A.step_y, !ismob(A))
	return TRUE

#undef TRAIN_OFFSET_HALF
