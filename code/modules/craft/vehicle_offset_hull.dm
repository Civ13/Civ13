// ============================================================
// Vehicle offsets: built hulls under way (docs/vehicle-offset.md)
// ------------------------------------------------------------
// A hull the players laid themselves (built_body.dm) sails by pixels while a
// player is near: her deck, her walls, her upper deck and everyone and
// everything aboard share one offset that creeps along her heading at her
// pace, a pixel at a time, and her own whole-tile move (move_to) runs only
// when the offset passes half a tile. Her crew can walk her deck as she
// moves (settle() in vehicle_offset.dm). The engine's tile glide is not used.
//
// With nobody near, or while the world saves, she squares on her tiles and
// hops a tile at a time as before. A turn or an all stop squares her too.
// Nothing here is saved.
// ============================================================

/datum/craft
	var/tmp/datum/vehicle_offset/hull/offset_mover = null
	var/tmp/offset_tile_progress = 0 // Fraction of a whole tile completed while unwatched.

/datum/vehicle_offset/hull
	var/datum/craft/craft = null

/datum/vehicle_offset/hull/New(datum/craft/C)
	..(null)
	craft = C

/datum/vehicle_offset/hull/Destroy()
	craft = null
	return ..()

// A player near any part of her: her length is added to the range.
/datum/vehicle_offset/hull/watched()
	if (world.time < watch_checked + VEHICLE_OFFSET_WATCH_RECHECK)
		return watch_cached
	watch_checked = world.time
	watch_cached = FALSE
	var/datum/craft_body/B = craft ? craft.body : null
	var/turf/here = B ? B.origin() : null
	if (here)
		var/range = VEHICLE_OFFSET_WATCH_RANGE + max(B.length_tiles(), B.beam_tiles())
		// Her upper deck and her hold count as near her too.
		var/datum/craft_body/built/BB = B
		var/upper = istype(BB) ? BB.upper_z() : 0
		var/lower = istype(BB) ? BB.lower_z() : 0
		var/top = istype(BB) ? BB.top_z() : 0
		for (var/client/C in clients)
			for (var/turf/there in vehicle_offset_view_turfs(C))
				if ((there.z == here.z || (upper && there.z == upper) || (top && there.z == top) || (lower && there.z == lower)) && get_dist(here, there) <= range)
					watch_cached = TRUE
					break
			if (watch_cached)
				break
	return watch_cached

// She moves along her heading, or to the side her free course leans to
// (naval/hull_course.dm). Starting to overlap the water ahead marks it, as
// the hop warning did, so anyone there is told to get clear.
/datum/vehicle_offset/hull/can_cover(dir)
	var/list/hop = craft ? craft.offset_hop(dir) : null
	if (!hop)
		return FALSE
	craft.mark_path(hop[1], hop[2], craft.body.heading())
	return TRUE

// Her parts move one by one. Worked out in between, her crew's sight dropped the
// black off the water under the walls beside them and put new black there, and a
// strip of sea could be left showing: it is worked out once, when all of her is there.
/datum/vehicle_offset/hull/commit(dir)
	if (!craft)
		return FALSE
	var/list/crew = list()
	for (var/mob/living/human/H in carried)
		if (H.client)
			crew += H.client
			H.client.los_held_at = world.time
	. = craft.offset_commit(dir)
	for (var/client/C in crew)
		C.los_held_at = -1
		if (.)
			C.los_dirty = TRUE
		if (C.los_dirty)
			C.reconcile_geometric_los()

// Carries everything aboard her and drops what has left her. Her planks come
// first, so a newcomer is judged by the deck as it is drawn: someone whose
// centre is over her deck is filed on it and carried from where they stand;
// someone whose centre is over the water beside her (just stepped off, or not
// yet aboard) is left alone.
/// Syncs the carried set with what is now aboard the hull.
/datum/vehicle_offset/hull/proc/sync()
	var/datum/craft_body/B = craft ? craft.body : null
	if (!B)
		return
	var/list/aboard = list()
	var/list/newcomers = list()
	for (var/atom/movable/M in B.aboard())
		if (istype(M, /obj/effect/vessel_path))
			continue
		aboard[M] = TRUE
		if (M in carried)
			continue
		if (istype(M, /obj/covers))
			// A plank laid while she is under way lies square on her too.
			if (M.vehicle_offset_moved_square())
				seat_square(M, TRUE)
			else
				carry(M, TRUE)
		else
			newcomers += M
	var/list/deck = newcomers.len ? deck_tiles() : null
	for (var/atom/movable/M in newcomers)
		// Put down on her deck, or moved there by a whole tile: square on her.
		if (M.vehicle_offset_moved_square())
			seat_square(M)
			deck_swing_join(M) // swing_join.dm
			continue
		// Someone boarding mid-step goes on with it from the plank they are filed on.
		var/mob/living/human/H = M
		var/in_step = istype(H) && H.human_subtile_transaction && !H.human_subtile_transaction.cancelled && human_subtile_same(H.human_subtile_transaction.expected, H.human_subtile_snapshot())
		if (ismob(M) && (M.step_x || M.step_y || ox || oy) && !file_on_deck(M, deck))
			aboard -= M
			continue
		carry(M)
		if (in_step)
			vehicle_offset_rebase_walks(list(H))
	for (var/atom/movable/A in carried)
		if (!aboard[A])
			drop(A, TRUE)
			vehicle_offset_refile(A)

// Back to whole tiles: square on her tiles, nobody carried.
/// Snaps the hull and drops everything it carried.
/datum/vehicle_offset/hull/proc/release()
	snap()
	for (var/atom/movable/A in carried)
		drop(A, TRUE)

// A hull under way is drawn up to half a tile off her tiles, everyone aboard
// with her. Sight worked out with her walls there and her floor on whole tiles
// had each wall cover the tiles beside it, and rows of her went black as she
// glided. For those she carries, sight is worked out as if she lay square.
/// Returns what the hull under way that carries viewer carries, as thing = list(own x, own y, ...), or null when no hull does.
/proc/los_deck(mob/viewer)
	var/datum/vehicle_offset/hull/O = vehicle_offset_riders[viewer]
	return istype(O) && O.carried[viewer] ? O.carried : null

/// Returns TRUE when A, carried in deck (los_deck), lies over T only because the hull is drawn off her tiles.
/// A tile's contents list everything whose bounds overlap it, so a gliding wall is also listed on the next tile over.
/proc/los_deck_overhang(list/deck, atom/movable/A, turf/T)
	var/list/stand = deck ? deck[A] : null
	if (!stand || A.loc == T)
		return FALSE
	var/left = (A.x - T.x) * 32 + stand[1] + A.bound_x
	var/bottom = (A.y - T.y) * 32 + stand[2] + A.bound_y
	return left >= 32 || left + A.bound_width <= 0 || bottom >= 32 || bottom + A.bound_height <= 0

/// Returns the plank carried in deck (los_deck) that floors T, or null.
/proc/los_deck_floor(list/deck, turf/T)
	for (var/obj/covers/C in T)
		if (C.loc == T && deck[C])
			return C
	return null

/// Returns TRUE when something opaque carried in deck (los_deck) stands on T.
/proc/los_deck_walled(list/deck, turf/T)
	for (var/atom/movable/A in T) // any storey: a wall on any of her decks hides the water
		if (A.opacity && A.loc == T && deck[A])
			return TRUE
	return FALSE

/datum/craft/Destroy()
	. = ..()
	if (offset_mover)
		qdel(offset_mover)
		offset_mover = null

// TRUE when she sails by pixels: a hull the players built, gliding, not in a save.
/// Returns TRUE when this craft moves smoothly by pixel offset instead of whole tile hops.
/datum/craft/proc/offset_sails()
	return istype(body, /datum/craft_body/built) && body.glides && !persistence_save_in_progress

/// Returns the craft's offset mover, creating it on first use.
/datum/craft/proc/hull_offset()
	if (!offset_mover)
		offset_mover = new(src)
	return offset_mover

// Deciseconds between pulses: a pixel at a time at her pace.
/// Returns the time between offset pulses.
/datum/craft/proc/offset_period()
	return max(world.tick_lag, sail_interval() / VEHICLE_OFFSET_TILE)

// Squares her on her tiles (a turn, an all stop, a save) and lets go of everyone.
/// Squares the craft back onto the tile grid and releases its offset mover.
/datum/craft/proc/offset_square()
	offset_tile_progress = 0
	course_draw(0) // naval/hull_course.dm
	if (offset_mover)
		offset_mover.release()

// Where her box corner goes for one tile in dir, as list(x, y), or null.
/// Returns the next hop in dir as a list, or null when the craft cannot make it.
/datum/craft/proc/offset_hop(dir)
	// Ahead, or to the side her free course leans to (naval/hull_course.dm).
	if (!body || !body.placed() || !course_crossing_ok(dir))
		return null
	var/turf/O = body.origin()
	if (!O)
		return null
	var/turf/N = get_step(O, dir)
	if (!N || !body.can_move_to(N.x, N.y, body.heading()))
		last_refusal = body.last_refusal
		return null
	return list(N.x, N.y)

// Her whole-tile move under the offset. TRUE when she moved.
/// Commits a hop in dir by moving the body. Returns TRUE when it moved.
/datum/craft/proc/offset_commit(dir)
	var/list/hop = offset_hop(dir)
	clear_path()
	if (!hop)
		return FALSE
	body.glide_time = 0
	var/moved = body.move_to(hop[1], hop[2], body.heading())
	if (!moved)
		last_refusal = body.last_refusal
		return FALSE
	sail_paid(1)
	return TRUE

// Keep the pulse timer on the ordinary cadence. Only the distance earned each
// pulse changes, so moving storms do not need to recreate a running timer.
/// Returns the fraction of a tile the hull advances each pulse.
/datum/craft/proc/offset_hull_fraction()
	var/period = offset_period()
	var/baseline = sail_interval()
	var/interval = ocean_sail_interval(baseline)
	// addtimer rounds the pulse up to the next engine tick. Count that
	// time for the cruise target, without retuning the existing normal pace.
	if (interval < baseline)
		period = CEILING(period, world.tick_lag)
	return min(1, period / interval)

// One pulse of sailing. Unwatched, she waits out a whole hop and hops.
/// Timer callback that moves the hull by one offset pulse, or squares it when it should not move.
/datum/craft/proc/offset_tick()
	if (agent_sea_approach && !agent_sea_approach.may_advance())
		return
	if (sleep_sailing && !sleep_sailing.may_advance())
		return
	// Coming about: she holds where she is until the turn squares her.
	if (turning_to)
		return
	if (!body || !body.placed() || anchored || speed <= 0 || !offset_sails())
		offset_square()
		return
	var/datum/vehicle_offset/hull/O = hull_offset()
	if (!O.watched())
		if (O.ox || O.oy || O.carried.len)
			offset_square()
		// Accumulate distance, not time: if conditions change partway through,
		// the time already spent at the old pace does not buy a faster hop.
		course_update()
		offset_tile_progress += offset_hull_fraction() * course_sea_speed()
		if (offset_tile_progress >= 0.99999)
			offset_tile_progress = 0
			// A mast lost on the way slows her: the pulse is set again.
			var/before = speed
			sail_hop()
			if (speed != before && speed > 0 && !anchored && !turning_to)
				start_sailing()
		return
	offset_tile_progress = 0
	// A mast lost since the last pulse slows her at once.
	var/was = speed
	sail_trim()
	if (agent_sea_approach && thrust() <= 0)
		agent_sea_approach.stop_approach("The approach lost its sail or engine.")
		return
	if (speed != was)
		start_sailing()
		return
	// Squaring, filing and carrying are the deck's moves, not the walker's.
	var/list/walkers = O.walks_in_step()
	O.settle()
	O.sync()
	// Her course turns with the rudder, and she runs along it (naval/hull_course.dm).
	course_update()
	if (turning_to)
		vehicle_offset_rebase_walks(walkers)
		return
	// The current and the swell speed or slow her (naval/sea_currents.dm).
	var/list/split = course_split(VEHICLE_OFFSET_TILE * offset_hull_fraction() * course_sea_speed())
	O.speed_x = split[1]
	O.speed_y = split[2]
	O.pulse()
	course_draw_now()
	vehicle_offset_rebase_walks(walkers)
	if (O.blocked_dir)
		O.blocked_dir = 0
		sail_refused()
