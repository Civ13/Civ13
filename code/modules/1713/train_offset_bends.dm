// ============================================================
// Train offsets round bends and through switches (docs/vehicle-offset.md
// Phase 4, "Bends")
// ------------------------------------------------------------
// train_offset.dm draws a step by pixels only on a straight run, where every
// car, load and rider moves the same way. Round a bend or through a switch the
// cars head different ways, but each still moves one whole tile: every car
// takes the tile of the car ahead of it (the lead car takes the next rail),
// and what rides on a car moves with it. So each thing is drawn along its own
// way: half a tile on, the drive loop's tile step, then on from half a tile
// behind to the square along the way it really moved. A rider's view follows
// their own step offset, so it turns with their car.
//
// Only what can be told for certain is drawn so: single-tile cars and what
// stands on their tiles, off wide curves (train_arcs.dm poses those cars on
// the arc). Platform cars swing their wide decks round a bend, and anything
// not standing on a car is not the train's to predict; those steps glide as
// before. Anything whose step went another way than foretold is squared where
// it is and let go, so it never jumps further than it already stood.
// Nothing here is saved; a save or nobody near squares the train at once.
// ============================================================

#define TRAIN_BEND_HALF 16

/obj/structure/trains/locomotive
	var/tmp/train_offset_any = FALSE  // The last step moved, by whatever way.

/datum/vehicle_offset/train
	var/list/bend_dirs = null   // While a bend step is drawn: thing = the way it goes.
	var/bend_stepped = FALSE    // The tile step of this bend step is made.

/// Returns the east-west step, 1, 0 or -1, of direction d.
/proc/train_bend_dx(d)
	return (d & EAST) ? 1 : ((d & WEST) ? -1 : 0)

/// Returns the north-south step, 1, 0 or -1, of direction d.
/proc/train_bend_dy(d)
	return (d & NORTH) ? 1 : ((d & SOUTH) ? -1 : 0)

// What the next step will do to each thing the train moved last step:
// thing = the cardinal way it will move one tile. Null when any of it cannot
// be foretold (a platform car, a wide curve, something not on a car, a jump).
/// Plans a bend step for the given way and next route. Returns the plan of what moves, or null when no bend can be drawn.
/obj/structure/trains/locomotive/proc/train_bend_plan(way, list/next)
	if (!next || !offset_mover || persistence_save_in_progress || !isturf(loc))
		return null
	var/list/moves = offset_mover.train_last_moves()
	if (!moves.len)
		return null
	var/list/route = next[2]
	var/turf/ahead = route[1]
	if (!istype(ahead))
		return null
	var/list/cars = (way > 0) ? train_consist_list(next[1]) : (next[3] || reverse_consist())
	if (!cars || !cars.len || cars.len >= 200)
		return null
	// Where each car goes: the lead car onto the next rail, each other car
	// onto the tile of the car ahead of it.
	var/list/car_dirs = list()
	var/n = cars.len
	for (var/i in 1 to n)
		var/obj/structure/trains/car = cars[i]
		if (!istype(car) || !isturf(car.loc) || istype(car, /obj/structure/trains/platform))
			return null
		var/turf/dest
		if (way > 0)
			dest = (i == 1) ? ahead : get_turf(cars[i - 1])
		else
			dest = (i == n) ? ahead : get_turf(cars[i + 1])
		if (!dest || dest.z != car.z || get_dist(car, dest) != 1)
			return null
		var/d = get_dir(car.loc, dest)
		if (!(d in cardinal))
			return null
		// A wide curve poses the car on its arc: not ours to draw.
		if (train_arc_at(dest) || train_arc_at(car.loc))
			return null
		car_dirs[car] = d
	. = list()
	for (var/atom/movable/A in moves)
		if (QDELETED(A) || !isturf(A.loc))
			continue
		if (car_dirs[A])
			.[A] = car_dirs[A]
			continue
		var/found = 0
		for (var/obj/structure/trains/car in A.loc)
			if (car_dirs[car])
				found = car_dirs[car]
				break
		if (!found)
			return null
		.[A] = found
	for (var/obj/structure/trains/car in car_dirs)
		.[car] = car_dirs[car]

// TRUE when the next step can be drawn by pixels round the bend.
/// Returns TRUE when the next step can be drawn round a bend.
/obj/structure/trains/locomotive/proc/train_offset_bend_ready(way, list/next)
	if (!train_offset_any || !next)
		return FALSE
	var/datum/vehicle_offset/train/O = train_offset_mover()
	if (!O.watched())
		return FALSE
	return !!train_bend_plan(way, next)

// One step of the drive loop drawn round a bend over time deciseconds: the
// first half and the tile step. train_offset_finish() draws the rest.
// Returns TRUE if it moved. Sleeps, as the drive loop does.
/// Makes a step round a bend in two drawn halves over time, falling back to a plain rail step when there is no plan.
/obj/structure/trains/locomotive/proc/train_offset_bend_step(way, list/next, time)
	var/datum/vehicle_offset/train/O = train_offset_mover()
	var/list/plan = train_bend_plan(way, next)
	if (!plan)
		return !!train_offset_rail_step(way, next[2], next[3])
	O.release()
	O.bend_dirs = plan
	O.bend_stepped = FALSE
	for (var/atom/movable/A in plan)
		O.carry(A, !ismob(A))
	. = FALSE
	try
		if (!train_bend_half(O, 0, max(world.tick_lag, time / 2)))
			// Nobody near any more, or a save: square, and the step is made on whole tiles.
			O.bend_release()
			if (!QDELETED(src))
				. = !!train_offset_rail_step(way, next[2], next[3])
			return
		. = train_bend_commit(O, way, next)
		if (!.)
			O.bend_release()
	catch (var/exception/E)
		if (O && !QDELETED(O))
			O.bend_release()
		throw E

// Draws everything carried s pixels along its own way, on top of its own offset.
/// Draws every carried object for a bend at stage s.
/datum/vehicle_offset/train/proc/bend_draw(s)
	if (free_view_straights && carried.len)
		free_view_raised_dirty = TRUE
	for (var/atom/movable/A in carried)
		var/list/own = carried[A]
		if (QDELETED(A) || !isturf(A.loc))
			drop(A, TRUE)
			continue
		// Someone walked on the deck since the last draw: they go their own way.
		if (A.x * world.icon_size + A.step_x != own[3] || A.y * world.icon_size + A.step_y != own[4])
			drop(A, TRUE)
			vehicle_offset_refile(A)
			continue
		var/d = bend_dirs ? bend_dirs[A] : 0
		A.step_x = own[1] + train_bend_dx(d) * s
		A.step_y = own[2] + train_bend_dy(d) * s
		own[3] = A.x * world.icon_size + A.step_x
		own[4] = A.y * world.icon_size + A.step_y
		if (ismob(A))
			A.vehicle_offset_drawn()

// Square on the tiles, nobody carried.
/// Ends the bend drawing and clears the bend directions.
/datum/vehicle_offset/train/proc/bend_release()
	if (bend_dirs)
		bend_draw(0)
	bend_dirs = null
	bend_stepped = FALSE
	release()

// From start, TRAIN_BEND_HALF pixels on over time deciseconds, a draw a tick.
// FALSE when cut short (nobody near, a save, the train gone).
/// Draws one half of a bend step from start over time. Returns FALSE when the drawing is interrupted.
/obj/structure/trains/locomotive/proc/train_bend_half(datum/vehicle_offset/train/O, start, time)
	var/began = world.time
	while (TRUE)
		if (QDELETED(src) || QDELETED(O) || persistence_save_in_progress || !O.watched() || !O.bend_dirs)
			return FALSE
		var/f = clamp((world.time - began) / time, 0, 1)
		O.bend_draw(start + round(TRAIN_BEND_HALF * f))
		if (f >= 1)
			return TRUE
		sleep(world.tick_lag)

// The drive loop's tile step with everything square for it. Afterwards each
// thing carries on from half a tile behind along the way it really moved.
/// Commits a bend step: makes the real rail move while the carried objects glide. Returns the moves.
/obj/structure/trains/locomotive/proc/train_bend_commit(datum/vehicle_offset/train/O, way, list/next)
	O.bend_draw(0)
	var/list/glides = list()
	var/list/holder_was = craft_glide_holder
	craft_glide_holder = glides
	for (var/atom/movable/A in O.carried)
		if (craft_glides_natively(A))
			glide_hold(glides, A, world.icon_size)
	var/list/moves
	try
		moves = train_offset_rail_step(way, next[2], next[3])
	catch (var/exception/E)
		craft_glide_holder = holder_was
		glide_give_back(glides, null)
		throw E
	craft_glide_holder = holder_was
	glide_give_back(glides, null)
	if (QDELETED(O) || !moves)
		return FALSE
	var/list/dirs = list()
	for (var/atom/movable/A in O.carried.Copy())
		var/d = moves[A]
		if (!d || !isturf(A.loc))
			O.drop(A, TRUE)
			vehicle_offset_refile(A)
			continue
		dirs[A] = d
		// It stands square on its new tile: draw on from there.
		var/list/own = O.carried[A]
		own[3] = A.x * world.icon_size + A.step_x
		own[4] = A.y * world.icon_size + A.step_y
	// Anything the step picked up rides on too.
	for (var/atom/movable/A in moves)
		if (!QDELETED(A) && isturf(A.loc) && !O.carried[A] && moves[A])
			O.carry(A, !ismob(A))
			dirs[A] = moves[A]
	O.bend_dirs = dirs
	O.bend_stepped = TRUE
	O.bend_draw(-TRAIN_BEND_HALF)
	return TRUE

// The second half of a bend step, from train_offset_finish(): from half a tile
// behind on to the square; sleeps. TRUE when it ran a bend step.
/// Finishes the second half of a bend step over time. Returns FALSE when no bend step was in progress.
/obj/structure/trains/locomotive/proc/train_bend_finish(time)
	var/datum/vehicle_offset/train/O = offset_mover
	if (!O || !O.bend_stepped)
		return FALSE
	O.bend_stepped = FALSE
	var/started = world.time
	var/half = max(world.tick_lag, time / 2)
	if (!train_bend_half(O, -TRAIN_BEND_HALF, half))
		O.bend_release()
	else
		// Square and let go: the next step takes up what it moves afresh.
		O.bend_release()
	var/left = half - (world.time - started)
	if (left > 0)
		sleep(left)
	return TRUE

#undef TRAIN_BEND_HALF
