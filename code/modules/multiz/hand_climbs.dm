// Climbing by hand, as players see it: up a wall onto the floor or the roof over it, out of a hole or a trench, onto a vehicle, and
// back down over an edge. What each of those needs and where it leads is up to its own code (pit_climbing.dm, edge_climbing.dm,
// gap_jump.dm, storey_levels_retired.dm, vehicle_decks.dm, trench.dm); here is only how it is drawn.
//
// It has two parts, each a storey_climb of its own (storey_climbing.dm). While the climber's wait runs, hand_climb() takes the body
// up the wall, or back over the edge until it hangs from it. They still are where they began, and can be stopped: hand_climb_back()
// lets them down again. Once they have been put where they climb to, hand_climb_on() goes on from there, over the edge or down to
// the ground.
//
//	var/datum/storey_climb/by_hand/climb = hand_climb(direction, TRUE, 30)
//	if (!do_after(src, 30, start))
//		hand_climb_back(climb)
//		return FALSE
//	if (hand_climb_put(destination, climb)) ...

#define HAND_CLIMB_NEAR 8 // pixels that somebody at a wall is nearer to it than the middle of their tile
#define HAND_CLIMB_OVER 24 // and that somebody who hangs from an edge is past the middle of theirs
#define HAND_CLIMB_FIRST 0.65 // the share of the height that the first part covers
#define HAND_CLIMB_KEEP 10 // most deciseconds between the first part and what follows it: until then they stay where they got to
#define HAND_CLIMB_PULL 7 // deciseconds the second part takes over the edge,
#define HAND_CLIMB_DROP 8 // or down to the ground,
#define HAND_CLIMB_FALL 5 // or to fall there from the storey over it,
#define HAND_CLIMB_FALL_MORE 2 // and from each one more,
#define HAND_CLIMB_LOW_TIME 5 // or either way at something low
#define HAND_CLIMB_BACK 3 // deciseconds they take back if they give up
#define HAND_CLIMB_FADE 2.5 // deciseconds a body fades in or out that goes to another level
#define HAND_CLIMB_HANG 12 // pixels of a whole storey that the flat map shows

/datum/storey_climb/by_hand
	rungs = TRUE
	fades_out = FALSE
	fades_in = FALSE
	var/kind = HAND_CLIMB_STOREY
	var/direction = 0 // the way over the ground, or 0 for straight up or down
	var/height = 0 // pixels from one level to the other
	var/list/keys = null // see fade_keys()
	/// How far the body was from where it began when this part did: list(pixels east, north, up).
	var/list/reached = null
	var/first_part = FALSE
	var/falls = FALSE // whether they let go: outside from the first moment, and seen from down there all the way
	var/off_x = 0 // where on its tile the body stood when it began, in pixels
	var/off_y = 0

/datum/storey_climb/by_hand/fade_keys(out = TRUE, in_ = TRUE)
	return keys || (kind == HAND_CLIMB_STOREY && !first_part ? ..() : null)

/datum/storey_climb/by_hand/view_left(later = 0)
	if (kind == HAND_CLIMB_SHOWN || kind == HAND_CLIMB_LOW)
		return 0 // too little for the view to follow
	var/list/now = at(later)
	return now[3]

/datum/storey_climb/by_hand/order_ends(rows, east, north)
	if (!first_part)
		. = ..()
		if (!stairs_first) // it hangs beyond the edge, and what is on that covers it
			.[1] -= max(0, rows) * TILT_ROW
		return
	if (stairs_first)
		return list(0, 0, turn)
	var/list/way_ = hand_climb_way(direction)
	return list(0, (way_[1] * east + way_[2] * north) * TILT_ROW, passes)

/datum/storey_climb/by_hand/limbs_do()
	return stairs_first ? "over the edge" : "off the wall"

/// Returns direction as list(tiles east, north).
/proc/hand_climb_way(direction)
	return list(!!(direction & EAST) - !!(direction & WEST), !!(direction & NORTH) - !!(direction & SOUTH))

/// Lays the way out for the first part, which takes wait deciseconds, and begins it now.
/datum/storey_climb/by_hand/proc/wait(wait)
	first_part = TRUE
	started = world.time
	turn = wait
	time = wait + HAND_CLIMB_KEEP
	var/list/way_ = hand_climb_way(direction)
	var/near = stairs_first ? HAND_CLIMB_NEAR : HAND_CLIMB_OVER
	var/up = height * HAND_CLIMB_FIRST * (stairs_first ? 1 : -1)
	passes = wait * (stairs_first ? 0.1 : 0.3)
	path = list(list(0, 0, 0, 0), list(passes, way_[1] * near, way_[2] * near, 0), list(wait, way_[1] * near, way_[2] * near, up), list(time - world.tick_lag, way_[1] * near, way_[2] * near, up), list(time, 0, 0, 0))
	var/shown = shows(up)
	if (kind == HAND_CLIMB_LEVEL)
		fades_out = TRUE
		var/before = max(passes, wait - HAND_CLIMB_FADE)
		keys = list(list(0, 1, 0), list(passes, 1, 0), list(before, 1, shown * (before - passes) / (wait - passes)), list(wait, 0, shown), list(time - world.tick_lag, 0, shown), list(time, 1, 0))
	else if (shown)
		keys = list(list(0, 1, 0), list(passes, 1, 0), list(wait, 1, shown), list(time - world.tick_lag, 1, shown), list(time, 1, 0))

/// Returns how much of up pixels the flat map shows.
/datum/storey_climb/by_hand/proc/shows(up)
	switch (kind)
		if (HAND_CLIMB_SHOWN)
			return up * VEHICLE_DECK_PIXEL_Y / max(height, 1)
		if (HAND_CLIMB_LOW)
			return 0
	return up * HAND_CLIMB_HANG / max(height, 1)

/// Returns the same climb from where the body has got to now, with nothing laid out yet.
/datum/storey_climb/by_hand/proc/from_here()
	var/datum/storey_climb/by_hand/C = new
	C.kind = kind
	C.direction = direction
	C.height = height
	C.stairs_first = stairs_first
	C.start = start
	C.from_storey = from_storey
	C.to_storey = to_storey
	C.way = way
	C.off_x = off_x
	C.off_y = off_y
	C.reached = at()
	C.hung = shows(C.reached[3])
	C.faded_before = faded
	return C

/// Returns the second part of this climb, which leads to storey.
/datum/storey_climb/by_hand/proc/next_part(storey = 0)
	var/datum/storey_climb/by_hand/C = from_here()
	if (kind == HAND_CLIMB_STOREY)
		C.fades_out = TRUE
		C.fades_in = TRUE
	else
		C.from_storey = storey
		C.fades_in = kind == HAND_CLIMB_LEVEL
		C.appears = C.fades_in
		if (C.appears)
			C.faded_before = null // nobody there has seen it fade, and those who climb see a new body of their own
	C.to_storey = storey
	C.time = kind == HAND_CLIMB_LOW ? HAND_CLIMB_LOW_TIME : stairs_first ? HAND_CLIMB_PULL : HAND_CLIMB_DROP
	return C

/// Returns the second part of this climb over an edge for somebody who lets go there and falls to storey.
/datum/storey_climb/by_hand/proc/let_go(storey = 0)
	var/datum/storey_climb/by_hand/C = next_part(storey)
	C.fall_to(storey)
	return C

/// Has this climb end in a fall to storey.
/datum/storey_climb/by_hand/proc/fall_to(storey)
	var/far = max(1, from_storey - storey)
	falls = TRUE
	appears = TRUE
	fades_out = FALSE
	fades_in = FALSE
	height = TILT_STOREY * far
	time = HAND_CLIMB_FALL + HAND_CLIMB_FALL_MORE * (far - 1)

/// Returns the fall of M over an edge to tile dest on storey, for a body that does not climb by hand, or null when no player is near enough to see it.
/proc/storey_fall_drawn(mob/living/M, turf/dest, storey = 0)
	var/turf/from = get_turf(M)
	if (!from || !storey_climb_watched(from))
		return null
	var/datum/storey_climb/by_hand/C = new
	C.direction = get_dir(from, dest)
	C.way = C.direction
	C.start = from
	C.from_storey = storey_of(M)
	C.to_storey = storey
	C.reached = list(0, 0, 0)
	C.fall_to(storey)
	return C

/// Begins the second part of the climb. dx, dy: how many pixels off the end of it the body stood when it began the first.
/datum/storey_climb/by_hand/begin(dx, dy)
	started = world.time
	dx += reached[1]
	dy += reached[2]
	var/up = reached[3] - height * (stairs_first ? 1 : -1)
	if (stairs_first)
		path = list(list(0, dx, dy, up), list(time * 0.5, dx * 0.6, dy * 0.6, 0), list(time, 0, 0, 0))
	else
		path = list(list(0, dx, dy, up), list(time * 0.7, dx * 0.6, dy * 0.6, 0), list(time, 0, 0, 0))
	turn = kind == HAND_CLIMB_STOREY && !falls ? time * 0.35 : 0
	passes = path[2][1]
	if (turn)
		path.Insert(2, list(list(turn) + at(turn)))
	if (kind == HAND_CLIMB_LEVEL)
		keys = list(list(0, 0, shows(up)), list(HAND_CLIMB_FADE, 1, shows(at(HAND_CLIMB_FADE)[3])), list(time, 1, 0))
	else if (kind == HAND_CLIMB_SHOWN || falls)
		keys = list()
		for (var/list/point as anything in path)
			keys += list(list(point[1], 1, shows(point[4])))

/// Returns the way back for a body that gave this climb up. same_tile: it still is where it began.
/datum/storey_climb/by_hand/proc/way_back(same_tile)
	var/datum/storey_climb/by_hand/C = from_here()
	C.first_part = TRUE
	C.started = world.time
	C.time = HAND_CLIMB_BACK
	C.passes = null
	C.turn = 0
	var/list/off = C.reached
	C.path = list(list(0, same_tile ? off[1] : 0, same_tile ? off[2] : 0, off[3]), list(C.time, 0, 0, 0))
	var/seen = 1
	if (fades_out)
		seen = clamp((turn - (world.time - started)) / HAND_CLIMB_FADE, 0, 1)
	if (C.hung || seen < 1)
		C.keys = list(list(0, seen, C.hung), list(C.time, 1, 0))
	return C

/// Somebody who steps down into a trench, facing the way they go. It has the one part.
/datum/storey_climb/by_hand/step_down
	kind = HAND_CLIMB_LOW
	time = HAND_CLIMB_LOW_TIME

/datum/storey_climb/by_hand/step_down/next_part(storey = 0)
	return src

/datum/storey_climb/by_hand/step_down/begin(dx, dy)
	started = world.time
	passes = time * 0.45
	path = list(list(0, dx, dy, height), list(passes, dx * 0.5, dy * 0.5, height), list(time, 0, 0, 0))

/datum/storey_climb/by_hand/step_down/order_ends(rows, east, north)
	return list(max(0, rows) * TILT_ROW, 0, passes)

/datum/storey_climb/by_hand/step_down/limbs_do()
	return "steps down"

// ---- Whoever climbs ----

/// Draws this human climbing by hand while they wait time deciseconds for it: up a wall in direction, or down over the edge there. height: pixels between the two levels in a tilted view. kind: one of the HAND_CLIMB_ kinds. Returns the climb, for hand_climb_on(), hand_climb_put() or hand_climb_back(), or null when no player is near enough to see it or the way is a diagonal one.
/mob/living/human/proc/hand_climb(direction, up, time, height = TILT_STOREY, kind = HAND_CLIMB_STOREY)
	storey_climb_end()
	if (!isturf(loc) || lying || prone || (direction & (direction - 1)))
		return null
	var/turf/end = loc
	if (kind == HAND_CLIMB_LEVEL)
		end = locate(x, y, up ? multiz_level_above(z) : multiz_level_below(z)) || loc // it is seen from there too
	if (!storey_climb_watched(loc) && !storey_climb_watched(end))
		return null
	var/datum/storey_climb/by_hand/C = new
	C.kind = kind
	C.direction = direction
	C.height = height
	C.stairs_first = up
	C.start = loc
	C.from_storey = storey_of(src)
	C.to_storey = C.from_storey
	C.way = !direction ? dir : up ? direction : turn(direction, 180)
	C.off_x = step_x
	C.off_y = step_y
	C.wait(time)
	storey_climb = C
	loft_slide_claim(C.time) // the client would draw the step at the end of it as well
	set_dir(C.way)
	limb_work_as("climb")
	storey_climb_slide(C)
	// The wait moves the limbs, and they are drawn apart from the body then.
	addtimer(CALLBACK(src, PROC_REF(hand_climb_fade), C), world.tick_lag)
	return C

/// Draws this human climbing out of a trench for time deciseconds, from the tile from (the one they are on, if none is given) to destination. Returns the climb, as hand_climb() does.
/mob/living/human/proc/trench_climb_out(turf/destination, time, turf/from = get_turf(src))
	return hand_climb(get_dir(from, destination), TRUE, time, trench_drop(destination, from), HAND_CLIMB_LOW)

/// Returns this human's step down into a trench from the tile from to destination, for hand_climb_put() or hand_climb_on(), or null when it does not lead down or no player is near enough to see it.
/mob/living/human/proc/trench_step_down(turf/destination, turf/from = get_turf(src))
	if (!from || !isturf(destination) || from.z != destination.z || get_dist(from, destination) != 1 || lying || prone)
		return null
	var/deep = trench_drop(from, destination)
	if (deep <= 0 || !storey_climb_watched(from))
		return null
	storey_climb_end()
	var/datum/storey_climb/by_hand/step_down/C = new
	C.height = deep
	C.start = loc
	C.off_x = step_x
	C.off_y = step_y
	var/direction = get_dir(from, destination)
	C.way = direction & (direction - 1) ? dir : direction
	return C

/// Returns how many pixels lower a tilted view draws somebody on lower than on upper, going by the trenches there.
/proc/trench_drop(turf/upper, turf/lower)
	return (istype(lower, /turf/floor/trench) ? tilt_pit_depth(lower) : 0) - (istype(upper, /turf/floor/trench) ? tilt_pit_depth(upper) : 0)

/// Shows the first part of climb C to players who see the flat map, if this human is still at it.
/mob/living/human/proc/hand_climb_fade(datum/storey_climb/by_hand/C)
	if (storey_climb == C)
		storey_climb_fade(C)

/// Goes on with climb now that this human has been put at its other end.
/mob/living/human/proc/hand_climb_on(datum/storey_climb/by_hand/climb)
	if (!climb || !isturf(loc) || lying)
		storey_climb_end()
		return
	storey_climb_start(climb.next_part(max(0, storey_of(src))), (climb.start.x - x) * world.icon_size + climb.off_x - step_x, (climb.start.y - y) * world.icon_size + climb.off_y - step_y)

/// Puts this human on destination, where climb leads, and goes on with that. Returns TRUE when they got there.
/mob/living/human/proc/hand_climb_put(turf/destination, datum/storey_climb/by_hand/climb)
	trench_climb_align(src)
	human_tile_walking_step = TRUE // or the move would be drawn as a step too (human_tile_moved)
	. = forceMove(destination)
	human_tile_walking_step = FALSE
	if (.)
		hand_climb_on(climb)
	else
		hand_climb_back(climb)

/// Lets this human, who has given up climb, down to where they stand.
/mob/living/human/proc/hand_climb_back(datum/storey_climb/by_hand/climb)
	if (!climb || storey_climb != climb)
		return
	var/datum/storey_climb/by_hand/C = climb.way_back(loc == climb.start)
	storey_climb = C
	if (loc == climb.start)
		storey_climb_slide(C)
	storey_climb_fade(C)

#undef HAND_CLIMB_NEAR
#undef HAND_CLIMB_OVER
#undef HAND_CLIMB_FIRST
#undef HAND_CLIMB_KEEP
#undef HAND_CLIMB_PULL
#undef HAND_CLIMB_DROP
#undef HAND_CLIMB_FALL
#undef HAND_CLIMB_FALL_MORE
#undef HAND_CLIMB_LOW_TIME
#undef HAND_CLIMB_BACK
#undef HAND_CLIMB_FADE
#undef HAND_CLIMB_HANG
