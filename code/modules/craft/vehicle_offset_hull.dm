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

// Deciseconds between pulses: a pixel at a time at her pace, staying responsive during coast-down and dock warping.
/// Returns the time between offset pulses.
/datum/craft/proc/offset_period()
	if (hydro_active && (abs(v_rel) >= NAVAL_COAST_EPSILON || dock_warping || abs(env_drift_x) >= NAVAL_COAST_EPSILON || abs(env_drift_y) >= NAVAL_COAST_EPSILON))
		var/spd = max(abs(v_rel), sqrt(v_ground_x * v_ground_x + v_ground_y * v_ground_y))
		if (spd >= NAVAL_COAST_EPSILON)
			var/step_ds = naval_speed_to_step_delay(spd, NAVAL_MIN_STEP_DELAY)
			if (step_ds > 0)
				return max(world.tick_lag, step_ds / VEHICLE_OFFSET_TILE)
		return max(world.tick_lag, 1.0)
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
	if (tow_out && tow_out.towed)
		tow_ignore_craft = tow_out.towed
	var/can_step = N && body.can_move_to(N.x, N.y, body.heading())
	tow_ignore_craft = null
	if (!can_step)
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
	var/moved = tow_out ? tug_step_with_tow(hop[1], hop[2], dir) : body.move_to(hop[1], hop[2], body.heading())
	if (!moved)
		last_refusal = body.last_refusal
		return FALSE
	sail_paid(1)
	return TRUE

// Keep the pulse timer on the ordinary cadence. Only the distance earned each
// pulse changes, so moving storms do not need to recreate a running timer.
/// Returns the fraction of a tile the hull advances each pulse.
/datum/craft/proc/offset_hull_fraction()
	var/period = CEILING(offset_period(), world.tick_lag)
	var/interval = ocean_sail_interval(sail_interval())
	return min(1, period / max(world.tick_lag, interval))

/// Returns list(cmd_x, cmd_y) representing the craft's ordered water-relative propulsion vector in tiles per second.
/datum/craft/proc/commanded_way_vector()
	if (anchored || (speed <= 0 && !crab_dir))
		return list(0, 0)
	var/cx = 0
	var/cy = 0
	if (speed > 0)
		var/way_ang = course_way_angle()
		var/mag = max(0.25, abs(commanded_water_speed()))
		cx += mag * sin(way_ang)
		cy += mag * cos(way_ang)
	if (crab_dir)
		var/bow_ang = course_angle()
		var/cmag = max(0.25, abs(commanded_crab_speed()))
		cx += (crab_dir > 0 ? 1 : -1) * cmag * cos(bow_ang)
		cy += -(crab_dir > 0 ? 1 : -1) * cmag * sin(bow_ang)
	return list(cx, cy)

/// Returns TRUE when the hull body can physically step one tile in check_dir regardless of transient ground drift sign.
/datum/craft/proc/hull_step_clear_in(check_dir)
	if (!body || !body.placed() || !check_dir)
		return FALSE
	var/turf/orig = body.origin()
	var/turf/dest = orig ? get_step(orig, check_dir) : null
	if (!dest)
		return FALSE
	var/saved_refusal = body.last_refusal
	if (tow_out && tow_out.towed)
		tow_ignore_craft = tow_out.towed
	var/ok = body.can_move_to(dest.x, dest.y, body.heading())
	tow_ignore_craft = null
	body.last_refusal = saved_refusal
	return ok

/// Absorbs blocked contact in blocked_mask when the obstacle only opposes residual/environmental drift or grazes alongside her ordered way. Returns TRUE when absorbed without refusing the helm order.
/datum/craft/proc/absorb_nonblocking_contact(blocked_mask, datum/vehicle_offset/hull/O = null)
	if (!blocked_mask || anchored || (speed <= 0 && !crab_dir))
		return FALSE
	var/list/cmd = commanded_way_vector()
	var/cmd_x = cmd[1]
	var/cmd_y = cmd[2]
	if (abs(cmd_x) < 0.001 && abs(cmd_y) < 0.001)
		return FALSE
	var/bx = (blocked_mask & EAST) ? 1 : ((blocked_mask & WEST) ? -1 : 0)
	var/by = (blocked_mask & NORTH) ? 1 : ((blocked_mask & SOUTH) ? -1 : 0)
	if (bx && bx * cmd_x > 0.001)
		if (by || abs(cmd_y) <= abs(cmd_x) * 1.05)
			return FALSE
		var/prim_y = cmd_y > 0 ? NORTH : SOUTH
		var/y_open = (O && ((prim_y == NORTH && O.oy < 0) || (prim_y == SOUTH && O.oy > 0))) || hull_step_clear_in(prim_y)
		if (!y_open)
			return FALSE
	if (by && by * cmd_y > 0.001)
		if (bx || abs(cmd_x) <= abs(cmd_y) * 1.05)
			return FALSE
		var/prim_x = cmd_x > 0 ? EAST : WEST
		var/x_open = (O && ((prim_x == EAST && O.ox < 0) || (prim_x == WEST && O.ox > 0))) || hull_step_clear_in(prim_x)
		if (!x_open)
			return FALSE
	var/bow = course_angle()
	if (bx)
		var/bow_x = bx * sin(bow)
		if (bow_x * v_rel > 0)
			v_rel = 0
		var/crab_x = bx * cos(bow)
		if (crab_x * v_crab > 0)
			v_crab = 0
		v_ground_x = bx > 0 ? min(0, v_ground_x) : max(0, v_ground_x)
		course_track_x = bx > 0 ? min(0, course_track_x) : max(0, course_track_x)
	if (by)
		var/bow_y = by * cos(bow)
		if (bow_y * v_rel > 0)
			v_rel = 0
		var/crab_y = -by * sin(bow)
		if (crab_y * v_crab > 0)
			v_crab = 0
		v_ground_y = by > 0 ? min(0, v_ground_y) : max(0, v_ground_y)
		course_track_y = by > 0 ? min(0, course_track_y) : max(0, course_track_y)
	return TRUE

/// Advances an unwatched hydrodynamic hull one whole tile in step_dir without resetting course_update().
/datum/craft/proc/hydro_unwatched_step(step_dir)
	if (!body || !body.placed() || turning_to || persistence_save_in_progress)
		return FALSE
	var/turf/orig = body.origin()
	if (!orig)
		return FALSE
	var/prev_refusal = last_refusal
	var/turf/dest = get_step(orig, step_dir)
	if (tow_out && tow_out.towed)
		tow_ignore_craft = tow_out.towed
	var/can_step = dest && body.can_move_to(dest.x, dest.y, body.heading())
	tow_ignore_craft = null
	if (!can_step)
		if (absorb_nonblocking_contact(step_dir))
			last_refusal = prev_refusal
			return FALSE
		last_refusal = body.last_refusal
		v_rel = 0
		v_crab = 0
		v_ground_x = 0
		v_ground_y = 0
		if (!boom_ram())
			if (speed > 0 || crab_dir)
				crab_dir = 0
				sail_refused()
			else
				stop_sailing()
		return FALSE
	clear_path()
	body.glide_time = max(NAVAL_MIN_STEP_DELAY, naval_speed_to_step_delay(sqrt(v_ground_x * v_ground_x + v_ground_y * v_ground_y)))
	var/moved = tow_out ? tug_step_with_tow(dest.x, dest.y, step_dir) : body.move_to(dest.x, dest.y, body.heading())
	body.glide_time = 0
	if (!moved)
		last_refusal = body.last_refusal
		v_rel = 0
		v_ground_x = 0
		v_ground_y = 0
		if (speed > 0)
			sail_refused()
		else
			stop_sailing()
		return FALSE
	if (abs(v_rel) >= NAVAL_COAST_EPSILON && speed > 0)
		sail_paid(1)
	ledger?.step_helm_exposure()
	strait_notice()
	sea_approach_notice()
	return TRUE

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
	if (!body || !body.placed() || !offset_sails())
		offset_square()
		return
	var/can_run_hydro = uses_hydrodynamics() && hydro_enabled && (drives.len || active_poling_push() || azimuth_maneuvering() || abs(v_crab) >= NAVAL_COAST_EPSILON || (!speed && (telegraph > 0 || hydro_active)))
	if (can_run_hydro)
		hydro_active = TRUE
	if (!hydro_active)
		if (anchored || speed <= 0)
			offset_square()
			return
		var/datum/vehicle_offset/hull/O_legacy = hull_offset()
		if (!O_legacy.watched())
			if (O_legacy.ox || O_legacy.oy || O_legacy.carried.len)
				offset_square()
			course_update()
			offset_tile_progress += offset_hull_fraction() * course_sea_speed()
			if (offset_tile_progress >= 0.99999)
				offset_tile_progress = 0
				var/before = speed
				sail_hop()
				if (speed != before && speed > 0 && !anchored && !turning_to)
					start_sailing()
			return
		offset_tile_progress = 0
		var/was_legacy = speed
		sail_trim()
		if (agent_sea_approach && thrust() <= 0)
			agent_sea_approach.stop_approach("The approach lost its sail or engine.")
			return
		if (speed != was_legacy)
			start_sailing()
			return
		ledger?.step_helm_exposure()
		var/list/walkers_legacy = O_legacy.walks_in_step()
		O_legacy.settle()
		O_legacy.sync()
		course_update()
		if (turning_to)
			vehicle_offset_rebase_walks(walkers_legacy)
			return
		var/list/split_legacy = course_split(VEHICLE_OFFSET_TILE * offset_hull_fraction() * course_sea_speed())
		O_legacy.speed_x = split_legacy[1]
		O_legacy.speed_y = split_legacy[2]
		O_legacy.pulse()
		course_draw_now()
		vehicle_offset_rebase_walks(walkers_legacy)
		if (O_legacy.blocked_dir)
			O_legacy.blocked_dir = 0
			sail_refused()
		return

	// Hydrodynamic path: trim drives, integrate rudder heading BEFORE linear translation, then integrate v_rel and drift.
	var/pulse_ds = (isnull(hydro_last_time) || world.time <= hydro_last_time) ? CEILING(offset_period(), world.tick_lag) : clamp(world.time - hydro_last_time, world.tick_lag, 10)
	var/pulse_dt = pulse_ds / 10
	sail_trim()
	if (agent_sea_approach && thrust() <= 0)
		agent_sea_approach.stop_approach("The approach lost its sail or engine.")
		return
	var/datum/vehicle_offset/hull/O = hull_offset()
	var/is_watched = O.watched()
	var/list/walkers = null
	if (is_watched)
		walkers = O.walks_in_step()
		O.settle()
		O.sync()
	else if (O.ox || O.oy || O.carried.len)
		offset_square()

	dock_warping = (speed <= 0 && !anchored && telegraph > 0 && can_dock_warp())
	// 1. Pre-translation rudder & sea heading integration.
	course_update(pulse_ds)
	if (turning_to)
		if (walkers)
			vehicle_offset_rebase_walks(walkers)
		return

	// 2. Integrate water-relative forward speed v_rel and sample environmental tide + wind leeway drift.
	hydro_step(pulse_dt)
	var/ground_speed = sqrt(v_ground_x * v_ground_x + v_ground_y * v_ground_y)
	var/allow_drift = !anchored && (speed > 0 || abs(v_rel) >= NAVAL_COAST_EPSILON || crab_dir || abs(v_crab) >= NAVAL_COAST_EPSILON || has_crew_aboard())
	var/eff_ground_speed = allow_drift ? ground_speed : abs(v_rel)
	var/step_delay = naval_speed_to_step_delay(eff_ground_speed, NAVAL_MIN_STEP_DELAY)

	// 3. Stationary sentinel: skip linear translation cleanly when speed is below coasting epsilon.
	if (step_delay == NAVAL_STATIONARY_DELAY)
		if (is_watched)
			course_draw_now()
			if (walkers)
				vehicle_offset_rebase_walks(walkers)
		if ((dock_warping && can_dock_warp()) || azimuth_maneuvering())
			return
		if (speed <= 0 && !crab_dir)
			var/had_timer = hop_timer
			stop_sailing()
			if (had_timer && !anchored)
				steerage_cue()
		return

	var/gx = allow_drift ? v_ground_x : (v_rel * sin(course_angle()))
	var/gy = allow_drift ? v_ground_y : (v_rel * cos(course_angle()))

	if (!is_watched)
		course_track_x += gx * pulse_dt
		course_track_y += gy * pulse_dt
		offset_tile_progress = max(abs(course_track_x), abs(course_track_y))
		if (offset_tile_progress >= 0.99999)
			var/step_way = abs(course_track_x) >= abs(course_track_y) ? (course_track_x > 0 ? EAST : WEST) : (course_track_y > 0 ? NORTH : SOUTH)
			course_track_x -= (step_way == EAST ? 1 : (step_way == WEST ? -1 : 0))
			course_track_y -= (step_way == NORTH ? 1 : (step_way == SOUTH ? -1 : 0))
			offset_tile_progress = max(abs(course_track_x), abs(course_track_y))
			hydro_unwatched_step(step_way)
		return

	offset_tile_progress = 0
	ledger?.step_helm_exposure()
	var/prev_refusal = last_refusal
	O.speed_x = clamp(gx * pulse_dt * VEHICLE_OFFSET_TILE, -VEHICLE_OFFSET_HALF, VEHICLE_OFFSET_HALF)
	O.speed_y = clamp(gy * pulse_dt * VEHICLE_OFFSET_TILE, -VEHICLE_OFFSET_HALF, VEHICLE_OFFSET_HALF)
	O.pulse()
	course_draw_now()
	if (walkers)
		vehicle_offset_rebase_walks(walkers)
	if (O.blocked_dir)
		var/blocked_now = O.blocked_dir
		O.blocked_dir = 0
		if (absorb_nonblocking_contact(blocked_now, O))
			last_refusal = prev_refusal
			return
		v_rel = 0
		v_crab = 0
		v_ground_x = 0
		v_ground_y = 0
		if (speed > 0 || crab_dir)
			crab_dir = 0
			sail_refused()
		else
			stop_sailing()
