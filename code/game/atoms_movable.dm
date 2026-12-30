/// Save admission owns this restriction, including preparation and cleanup.
/// Imports must be free to reconstruct locations. Same-z save hooks (for
/// example paid rack transfers) remain valid; never wait inside the serializer.
/proc/persistence_live_contents(atom/movable/container)
	for (var/atom/movable/child in container)
		if (!child.gcDestroyed && !child.gc_destroyed)
			return TRUE
		if (persistence_live_contents(child))
			return TRUE
	return FALSE

/// Returns TRUE when mover may move to destination given the state of persistent saves.
/proc/persistence_movement_allowed(atom/movable/mover, atom/destination)
	if (!persistence_save_active())
		return TRUE
	if (!mover)
		return FALSE
	var/turf/origin = get_turf(mover)
	var/turf/target = get_turf(destination)
	// Retirement is a deletion exception, never permission to re-enter a level.
	if (target && (mover.gcDestroyed || mover.gc_destroyed))
		return FALSE
	if (!origin)
		// Permit empty new atoms, not a nullspace carrier of existing live atoms.
		return !persistence_live_contents(mover)
	if (!target)
		// Retirement must still detach deleted atoms. Ordinary nullspace hops
		// cannot be used to evade the cross-z restriction in a second move.
		return !destination && (mover.gcDestroyed || mover.gc_destroyed) && !persistence_live_contents(mover)
	return origin.z == target.z

/// An atom that can change location: every [/obj] and [/mob].
///
/// Adds movement, pulling, throwing and buckling on top of [/atom]. Turfs and areas are not movable.
/atom/movable
	layer = 3
	plane = GAME_PLANE
	var/last_move = null
	var/anchored = FALSE
	var/l_move_time = TRUE
	var/throwing = FALSE
	var/thrower = null
	var/speed = 0
	var/range = 0
	var/turf/throw_source = null
	var/turf/last_throw_source = null // when we need a longterm reference
	/// Only the initial, uninterrupted overlap of a human's released item.
	/// The custom saver enumerates tmp fields; see persistence_runtime_var.
	var/tmp/mob/living/human/throw_launch_source = null
	var/tmp/throw_launch_dx = null
	var/tmp/throw_launch_dy = null
	var/tmp/throw_launch_x = null
	var/tmp/throw_launch_y = null
	/// Identity of one accepted flight, never a reusable permission flag.
	var/tmp/list/throw_flight_token = null
	var/atom/original_target = null
	var/throw_speed = 2
	var/throw_range = 7
	var/moved_recently = FALSE
	LAZY_VAR(/mob, pulledby)
	var/item_state = null // Used to specify the item state for the on-mob overlays.

	var/auto_init = TRUE
	var/nothrow = FALSE
	var/throwmode = 0

	// temp vars
	var/dist_x = 0
	var/dist_y = 0
	var/dx = null
	var/dy = null
	var/dist_travelled = 0
	var/error = 0
	var/area/a = null

	var/load_datums = 1
	
// Lazy queue of /atom/movable instances whose type overrides initialize(), collected before
// setup_everything() so boot skips scanning hundreds of thousands of lighting overlays.
var/global/list/world_init_movables
var/global/world_init_movables_done = FALSE

/atom/movable/var/tmp/needs_world_init = FALSE

/atom/movable/New()
	if (persistence_saved_atom_construction)
		restoring = TRUE
	if (args.len && isturf(args[1]))
		var/turf/pre_t = args[1]
		if (pre_t.dmm_preloader)
			dmm_preloader_apply(pre_t)
	..()
	if (light_power && light_range)
		update_light()
	if (opacity && isturf(loc))
		var/turf/T = loc
		T.has_opaque_atom = TRUE
	if (!persistence_saved_atom_construction && !ground_placing && streamed_ground && isturf(loc))
		var/turf/NT = loc
		if (NT.z == streamed_ground.z && !ground_ignores(src))
			ground_mark_turf_dirty(NT)
	restore_contract_runtime_spawn()
	if (needs_world_init && !world_init_movables_done)
		if (!world_init_movables)
			world_init_movables = list()
		world_init_movables += src
	if (auto_init && ticker && ticker.current_state == GAME_STATE_PLAYING)
		initialize()

/atom/movable/Del()
	if (!gcDestroyed && loc)
//		testing("GC: -- [type] was deleted via del() rather than qdel() --")
		crash_with("GC: -- [type] was deleted via del() rather than qdel() --") // stick a stack trace in the runtime logs
//	else if (!gcDestroyed))
//		testing("GC: [type] was deleted via GC without qdel()") //Not really a huge issue but from now on, please qdel()
//	else
//		testing("GC: [type] was deleted via GC with qdel()")
	..()

/atom/movable/Destroy()
	if (!ground_placing && streamed_ground && ground_mark && isturf(loc))
		ground_mark_turf_dirty(loc)
	subtile_pull_ownership.retire_member(src)
	clear_throw_launch()
	throw_flight_token = null
	. = ..() // the core's /atom/movable/Destroy() destroys what it still holds
	if (pulledby)
		if (pulledby.pulling == src)
			SET_LAZY_ON(pulledby, pulling, null)
		SET_LAZY(pulledby, null)
	forceMove(null)

/// called by mobs when e.g. having the atom as their machine, pulledby, loc (AKA mob being inside the atom) or buckled var set.
/// see code/modules/mob/mob_movement.dm for more.
/atom/movable/proc/relaymove(var/mob/mob, direction)

	if (direction)
		// prevents going over the invisible wall
		var/list/dirs = list()

		switch (direction)
			if (NORTHEAST)
				dirs += NORTH
				dirs += EAST
			if (NORTHWEST)
				dirs += NORTH
				dirs += WEST
			if (SOUTHEAST)
				dirs += SOUTH
				dirs += EAST
			if (SOUTHWEST)
				dirs += SOUTH
				dirs += WEST
			else
				dirs += direction

		for (var/refdir in dirs)
			var/turf/ref = get_step(mob, refdir)

			if (ref && map.check_caribbean_block(mob, ref))
				mob.dir = direction
				return FALSE

	// bug abusers btfo
	if (map.check_caribbean_block(mob, get_turf(mob)))
		return FALSE

	return TRUE

/// Late setup after the map loads. Warns if called on a deleted object.
/atom/movable/proc/initialize()
	if (gcDestroyed)
		crash_with("GC: -- [type] had initialize() called after qdel() --")

/atom/movable/Bump(var/atom/A, yes)

	if (throwing)
		clear_throw_launch()
		throw_flight_token = null
		throw_impact(A)
		if (isnull(throw_flight_token))
			throwing = FALSE

	spawn(0)
		if (A && yes)
			A.last_bumped = world.time
			A.Bumped(src)
		return

	..()
	return

/// Moves the atom straight into destination, skipping movement checks but calling Exited/Entered. Returns TRUE when it moved.
/atom/movable/proc/forceMove(atom/destination, var/special_event, list/throw_hop_token = null)
	if (!isnull(throw_hop_token) && throw_hop_token != throw_flight_token)
		return FALSE
	if (!persistence_movement_allowed(src, destination))
		return FALSE
	if (loc == destination)
		return FALSE
	// Only this flight's processor-owned hop may preserve initial overlap.
	// Nested callbacks use their own default null; a newer throw has a new token.
	if (throw_launch_source && isnull(throw_hop_token))
		clear_throw_launch()

	var/is_origin_turf = isturf(loc)
	var/is_destination_turf = isturf(destination)
	if (!is_destination_turf || (is_origin_turf && z != destination.z))
		clear_throw_launch()
		throw_flight_token = null
	// It is a new area if:
	//  Both the origin and destination are turfs with different areas.
	//  When either origin or destination is a turf and the other is not.
	var/is_new_area = (is_origin_turf ^ is_destination_turf) || (is_origin_turf && is_destination_turf && loc.loc != destination.loc)

	var/atom/origin = loc
	#if CIV13_ROOT_TREE_PRESENTATION
	var/list/los_move_contexts = root_tree_invalidate(src)
	#endif
	loc = destination
	#if CIV13_ROOT_TREE_PRESENTATION
	los_invalidate(src)
	#endif

	if (origin)
		origin.Exited(src, destination)
		if (is_origin_turf)
			for (var/atom/movable/AM in origin)
				AM.Uncrossed(src)
			if (is_new_area && is_origin_turf)
				origin.loc.Exited(src, destination)

	if (destination)
		destination.Entered(src, origin, special_event)
		if (is_destination_turf) // If we're entering a turf, cross all movable atoms
			for (var/atom/movable/AM in loc)
				if (AM != src)
					AM.Crossed(src)
			if (is_new_area && is_destination_turf)
				destination.loc.Entered(src, origin)
	#if CIV13_ROOT_TREE_PRESENTATION
	los_refresh_moved_viewer(src, TRUE, los_move_contexts)
	#endif
	if (isliving(src))
		if (isturf(loc))
			npc_spatial_index_mob(src)
		else
			npc_spatial_unindex_mob(src)
	return TRUE

/// Preserve raw loc-assignment semantics at legacy teleport sites: adding
/// forceMove callbacks there changes collision/Entered behavior and can recurse.
/atom/movable/proc/persistence_set_loc(atom/destination)
	if (!persistence_movement_allowed(src, destination))
		return FALSE
	var/atom/origin = loc
	#if CIV13_ROOT_TREE_PRESENTATION
	var/list/los_move_contexts = root_tree_invalidate(src)
	#endif
	loc = destination
	// Raw movement skips the lighting hooks in Entered()/Exited().
	if (origin != loc && light_sources)
		for (var/datum/light_source/L in light_sources)
			if (L.source_atom)
				L.source_atom.update_light()
	#if CIV13_ROOT_TREE_PRESENTATION
	los_invalidate(src)
	los_refresh_moved_viewer(src, TRUE, los_move_contexts)
	#endif
	paper_authoring_notify(src, "relocated")
	item_pile_moved(src, origin, destination) // raw loc changes skip Entered/Exited (item_piles.dm)
	if (open_air_view_any)
		open_air_view_moved(src, origin)
	return TRUE

/// Moves one participant using the same callbacks its machine normally uses.
/proc/level_load_move(atom/movable/M, turf/T, call_movement_hooks)
	if (M.loc == T)
		return TRUE
	if (call_movement_hooks)
		return M.forceMove(T)
	return M.persistence_set_loc(T)

/// Attempts to restore participants in structural order, without bypassing save guards.
/proc/level_load_restore(list/ordered, list/origins, list/destinations, call_movement_hooks)
	for (var/atom/movable/M in ordered)
		if (QDELETED(M) || M.loc == origins[M])
			continue
		if (M.loc != destinations[M])
			log_debug("Level load rollback found [M] outside both stops.")
			continue
		try
			if (!level_load_move(M, origins[M], call_movement_hooks) || M.loc != origins[M])
				log_debug("Level load rollback could not return [M] to its departure tile.")
		catch(var/exception/e)
			log_debug("Level load rollback could not return [M]: [e.name]")

/// Moves a machine's ordered, top-level participants together. Nested contents stay in their containers.
/proc/level_load_transfer(list/ordered, list/destinations, call_movement_hooks = FALSE)
	var/list/origins = list()
	for (var/atom/movable/M in ordered)
		var/turf/D = destinations[M]
		if (QDELETED(M) || !isturf(M.loc) || !isturf(D) || !persistence_movement_allowed(M, D))
			return FALSE
		origins[M] = M.loc
	try
		for (var/atom/movable/M in ordered)
			if (QDELETED(M) || (M.loc != origins[M] && M.loc != destinations[M]))
				level_load_restore(ordered, origins, destinations, call_movement_hooks)
				return FALSE
			if (!level_load_move(M, destinations[M], call_movement_hooks) || QDELETED(M) || M.loc != destinations[M])
				level_load_restore(ordered, origins, destinations, call_movement_hooks)
				return FALSE
		// A later movement hook can displace an earlier participant.
		for (var/atom/movable/M in ordered)
			if (QDELETED(M) || M.loc != destinations[M])
				level_load_restore(ordered, origins, destinations, call_movement_hooks)
				return FALSE
	catch(var/exception/e)
		level_load_restore(ordered, origins, destinations, call_movement_hooks)
		throw e
	return TRUE

/// Moves the atom to the same x and y on level target_z. Returns TRUE when it moved.
/atom/movable/proc/persistence_set_z(target_z)
	var/turf/T = get_turf(src)
	if (!T)
		return FALSE
	var/turf/destination = locate(T.x, T.y, target_z)
	if (!destination)
		return FALSE
	return persistence_set_loc(destination)

/// forceMove that refuses a dense turf.
/atom/movable/proc/forceMove_nondenseturf(atom/destination, var/special_event, list/throw_hop_token = null)
	if (isturf(destination))
		var/turf/T = destination
		// Up on a storey's floor, the wall in the room below is not in the way.
		if (T.density && !(length(loft_pieces) && storey_of(src) && loft_at(T, storey_of(src))))
			return FALSE
	return forceMove(destination, special_event, throw_hop_token)


///called when src is thrown into hit_atom
/atom/movable/proc/throw_impact(atom/hit_atom, var/speed)
	if (istype(hit_atom,/mob/living))
		var/mob/living/M = hit_atom
		M.hitby(src,speed)

	else if (isobj(hit_atom))
		var/obj/O = hit_atom
		if (!O.anchored)
			shove_step(O, last_move)
		O.hitby(src,speed)

	else if (isturf(hit_atom))
		throwing = FALSE
		var/turf/T = hit_atom
		if (T.density)
			spawn(2)
				step(src, turn(last_move, 180))
			if (istype(src,/mob/living))
				var/mob/living/M = src
				M.turf_collision(T, speed)

	spawn (1)
		if (istype(src, /obj/item))
			var/obj/item/I = src
			playsound(get_turf(src), I.dropsound, 100, TRUE)

		if (istype(src, /obj/item/weapon/snowball))
			var/obj/item/weapon/snowball/SB = src
			SB.icon_state = "snowball_hit"
			SB.update_icon()
			spawn(6)
				qdel(SB)
			return

/// Forgets where the current throw was launched from.
/atom/movable/proc/clear_throw_launch()
	throw_launch_source = null
	throw_launch_dx = null
	throw_launch_dy = null
	throw_launch_x = null
	throw_launch_y = null

/// Records the thrower's position for an item thrown from the thrower's own tile.
/atom/movable/proc/begin_throw_launch()
	clear_throw_launch()
	if (!isitem(src) || !ishuman(thrower) || !isturf(loc))
		return
	var/mob/living/human/source = thrower
	if (!isturf(source.loc) || source.loc != loc || source.z != z || bounds_dist(src, source) >= 0)
		return
	throw_launch_source = source
	throw_launch_dx = dx
	throw_launch_dy = dy
	throw_launch_x = x
	throw_launch_y = y

/// Sample AFTER each attempted hop, including an empty destination. Movement of
/// the human across an anchor before the first hop must not reopen the launch race.
/atom/movable/proc/update_throw_launch(advanced)
	if (!throw_launch_source)
		return
	if (!advanced || !throwing || thrower != throw_launch_source || isDeleted(throw_launch_source) || !isturf(loc) || !isturf(throw_launch_source.loc) || z != throw_launch_source.z || dx != throw_launch_dx || dy != throw_launch_dy)
		clear_throw_launch()
		return
	var/hop_x = x - throw_launch_x
	var/hop_y = y - throw_launch_y
	// Forced relocations, reverse hops and changed flight directions end the
	// initial outbound segment even if the item never cleared its source.
	if (abs(hop_x) + abs(hop_y) != 1 || (hop_x && ((hop_x > 0 ? EAST : WEST) != throw_launch_dx)) || (hop_y && ((hop_y > 0 ? NORTH : SOUTH) != throw_launch_dy)) || bounds_dist(src, throw_launch_source) >= 0)
		clear_throw_launch()
		return
	throw_launch_x = x
	throw_launch_y = y

/// Decide whether a movable atom being thrown can pass through its current turf.
/atom/movable/proc/hit_check(var/speed, advanced = FALSE)
	update_throw_launch(advanced)
	var/list/flight_token = throw_flight_token
	if (throwing)
		var/turf/here = get_turf(src)
		storey_fall_through(here) // loft_storeys.dm: over open loft floor it falls, as over open_space
		for (var/atom/movable/A in here) // any storey: the storey is checked below
			if (A == src) continue
			if (storey_out_of_reach(src, A)) continue // loft_storeys.dm: flies past what is on another storey
			if (istype(A,/mob/living))
				if (A:lying) continue
				if (A.loc != here && !throw_reaches_body(A, here)) continue
				if (A == throw_launch_source) continue
				if (A == thrower)
					if (storey_locate(/obj/structure/window/barrier, get_turf(src), src))
						continue
				throw_impact(A,speed)
				if (throw_flight_token != flight_token)
					return
			else if (isobj(A))
				var/obj/structure/window/barrier/S = A
				if (istype(S) && S.CanPass(src, get_turf(src)))
					continue
				else if (A.density && !A.throwpass)	// **TODO: Better behaviour for windows which are dense, but shouldn't always stop movement
					throw_impact(A,speed)
					if (throw_flight_token != flight_token)
						return

/// A turf's contents include every body overlapping it, however slightly. A
/// thrown thing flies through the middle of the tile and is about half a tile
/// across, so a body filed under a neighbouring tile is hit only when it reaches
/// at least a quarter tile in (where it is drawn). Launch clearance still keeps
/// the thrower's own body out of its first hops (update_throw_launch).
/atom/movable/proc/throw_reaches_body(mob/living/L, turf/T)
	if (!isturf(L.loc))
		return FALSE
	var/size = world.icon_size
	var/cx = T.x * size + size / 2
	var/cy = T.y * size + size / 2
	var/reach = size / 4
	var/bx = L.x * size + L.step_x + L.bound_x
	var/by = L.y * size + L.step_y + L.bound_y
	return bx < cx + reach && bx + L.bound_width > cx - reach && by < cy + reach && by + L.bound_height > cy - reach

/// Throws the atom at target up to _range tiles at _speed, by _thrower. Returns FALSE when it cannot.
/atom/movable/proc/throw_at(atom/target, _range, _speed, _thrower)
	. = TRUE
	if (!target || !src)	return FALSE

	throw_flight_token = list()
	original_target = target

	//use a modified version of Bresenham's algorithm to get from the atom's current position to that of the target

	throwing = TRUE
	if (target.allow_spin && allow_spin)
		SpinAnimation(5,1)
	thrower = _thrower
	speed = _speed
	range = _range
	throw_source = get_turf(src)	//store the origin turf
	last_throw_source = throw_source

	dist_x = abs(target.x - x)
	dist_y = abs(target.y - y)

	if (target.x > x)
		dx = EAST
	else
		dx = WEST

	if (target.y > y)
		dy = NORTH
	else
		dy = SOUTH

	dist_travelled = 0
	a = get_area(loc)
	if (dist_x > dist_y)
		error = dist_x/2 - dist_y
		throwmode = 0
	else
		error = dist_y/2 - dist_x
		throwmode = 1
	begin_throw_launch()
	thrown_list += src

/// Throws the atom at a random turf within maxrange, optionally including its own turf.
/atom/movable/proc/throw_at_random(var/include_own_turf, var/maxrange, var/speed)
	var/list/turfs = trange(maxrange, src)
	if(!maxrange)
		maxrange = 1

	if(!include_own_turf)
		turfs -= get_turf(src)
	if (length(turfs))
		throw_at(pick(turfs), maxrange, speed)

/// Ends a throw: lands the atom and runs its impact.
/atom/movable/proc/finished_throwing()
	clear_throw_launch()
	throw_flight_token = null
	thrown_list -= src
	var/turf/new_loc = get_turf(src)
	throw_land_storey(new_loc)
	// Clear the completed target before impact/Entered can start a newer throw.
	original_target = null
	if (isobj(src)) throw_impact(new_loc,speed)
	if (!isnull(throw_flight_token))
		return // A callback started a newer flight; old cleanup must not cancel it.
	if (src && new_loc)
		new_loc.Entered(src)
		if (!isnull(throw_flight_token))
			return
		throwing = FALSE
		thrower = null
		throw_source = null

		// if we're a bottle we shatter even if we didn't hit anything
		var/obj/item/weapon/reagent_containers/food/drinks/bottle/B = src
		if (istype(B))
			B.throw_impact(new_loc, speed)

/// Moves the atom into destination, or where destination redirects it with onDropInto.
/atom/movable/proc/dropInto(atom/destination)
	while(istype(destination))
		var/atom/drop_destination = destination.onDropInto(src)
		if(!istype(drop_destination) || drop_destination == destination)
			return forceMove(destination)
		destination = drop_destination
	return forceMove(null)

/// Where AM dropped into this atom should go instead; null keeps it here.
/atom/proc/onDropInto(atom/movable/AM)
	return // If onDropInto returns null, then dropInto will forceMove AM into us.

/atom/movable/onDropInto(atom/movable/AM)
	return loc // If onDropInto returns something, then dropInto will attempt to drop AM there.

//Overlays
/atom/movable/overlay
	var/atom/master = null
	anchored = TRUE

/atom/movable/overlay/New()
	for (var/x in verbs)
		verbs -= x
	..()

/atom/movable/overlay/attackby(a, b)
	if (master)
		return master.attackby(a, b)
	return

/atom/movable/overlay/attack_hand(a, b, c)
	if (master)
		return master.attack_hand(a, b, c)
	return

///This list contains the z-level numbers which can be accessed via space travel and the percentile chances to get there.
var/list/accessible_z_levels = list("1" = 5, "3" = 10, "4" = 15, "6" = 60)

///by default, transition randomly to another zlevel
/atom/movable/proc/get_transit_zlevel()
	var/list/candidates = accessible_z_levels.Copy()
	candidates.Remove("[z]")

	if (!candidates.len)
		return null
	return text2num(pickweight(candidates))

