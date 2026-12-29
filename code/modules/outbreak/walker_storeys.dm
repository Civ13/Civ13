// The dead on upper floors (upper_floors.dm) and on every other storey.
//
// One whose prey, or the noise it goes for, is on another floor heads for the
// nearest stairs there, through whatever is in its way, and takes them. Up on
// a floor it finds its way round the walls and furniture that stand there.
// Down to somebody in the street it also goes headlong out of a broken window,
// when that is the shorter way (multiz/window_drop.dm has what they drop to).

/// Tiles within which one finds the stairs to where it wants to be.
#define STAIRS_REACH 14
/// Tiles one looks over for a way across an upper floor.
#define FLOOR_REACH 220
/// Tiles within which one upstairs finds a broken window to go out of.
#define SILL_REACH 8

/mob/living/simple_animal/hostile/human/zombie/walker
	/// The storey of the place it goes for.
	var/tmp/goal_storey = 0
	/// TRUE while it makes a noise itself.
	var/tmp/deaf = FALSE
	/// Where the stairs it last looked for stand, for which storey, and until when it remembers.
	var/tmp/turf/stairs_at = null
	var/tmp/stairs_to = 0
	var/tmp/stairs_until = 0
	/// The broken window it last looked for, the tile outside it, and until when it remembers.
	var/tmp/turf/sill_at = null
	var/tmp/turf/sill_out = null
	var/tmp/sill_until = 0

/// Returns stairs near it that lead from its own storey to that one or towards it, or null.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/stairs_towards(storey)
	var/mine = storey_of(src)
	if (stairs_until > world.time && stairs_to == storey)
		return stairs_at ? stairs_on(stairs_at, mine, storey) : null
	stairs_to = storey
	stairs_until = world.time + 6 SECONDS
	stairs_at = null
	var/obj/structure/loft_stairs/best = null
	for (var/turf/T in range(STAIRS_REACH, src))
		var/obj/structure/loft_stairs/S = stairs_on(T, mine, storey)
		if (S && (!best || get_dist(src, S) < get_dist(src, best)))
			best = S
	if (best)
		stairs_at = get_turf(best)
	return best

/// Returns stairs on T that one on storey mine can take towards storey, or null.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/stairs_on(turf/T, mine, storey)
	for (var/obj/structure/loft_stairs/S in T) // any storey: stairs carry the storeys they join
		if (!npc_storey_can_take(S))
			continue
		if (storey > mine ? (min(S.storey, S.from_storey) == mine) : (max(S.storey, S.from_storey) == mine))
			return S
	return null

/// Takes one step on the way to storey: towards the stairs, or up or down them. Returns FALSE when it knows of none.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/change_floor(storey)
	if (prey && storey < storey_of(src) && leave_by_window(storey))
		return TRUE
	var/obj/structure/loft_stairs/S = stairs_towards(storey)
	if (!S)
		return FALSE
	var/up = storey_of(src) == S.from_storey
	// Up from the tile they stand on, down from the one at their top.
	var/turf/from = up ? get_turf(S) : S.top_turf()
	if (loc != from)
		go(from, pace)
		return TRUE
	next_act = world.time + pace * 2
	var/turf/beyond = up ? S.top_turf() : get_turf(S)
	dir = get_dir(src, beyond) || dir
	if (npc_storey_take_stairs(S, up))
		stairs_until = 0
		stuck = 0
		return TRUE
	// Something was pushed in front of them.
	var/obj/structure/thing = in_the_way(beyond, up ? S.storey : S.from_storey)
	if (!thing) // there is no way round it here, so chests and the like go too
		for (var/obj/structure/heavy in storey_contents_at(beyond, up ? S.storey : S.from_storey))
			if (heavy.density)
				thing = heavy
	if (thing)
		beat(thing)
		var/obj/structure/closet/chest = thing
		if (istype(chest) && !QDELETED(chest) && prob(5))
			chest.visible_message(SPAN_DANGER("[chest] is broken to pieces!"))
			chest.dump_contents()
			qdel(chest)
		return TRUE
	// Or somebody stands there and holds them.
	for (var/mob/living/human/H in beyond) // any storey: the storey is checked below
		if (storey_of(H) == storey && H.stat != DEAD && !H.lying)
			pull_down(H)
			return TRUE
	return TRUE

/// Finds the broken window with a drop to storey that is nearest for it and its prey, if that is nearer than the stairs. Returns TRUE when there is one.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/find_sill(storey)
	if (sill_until > world.time)
		return !!sill_at
	sill_until = world.time + 6 SECONDS
	sill_at = null
	var/mine = storey_of(src)
	var/obj/structure/loft_stairs/S = stairs_towards(storey)
	var/best = S ? get_dist(src, S) + get_dist(S, prey) : 100
	for (var/turf/T in range(SILL_REACH, src))
		var/far = get_dist(src, T) + get_dist(T, prey)
		if (far >= best || !window_frame_on(T, mine) || !loft_walkable(T, src, mine) || (T != loc && !floor_way(T)))
			continue
		for (var/way in cardinal)
			var/turf/edge = get_step(T, way)
			var/atom/landing = storey_drop_landing(src, edge)
			if (landing && storey_drop_to(landing) == storey)
				best = far
				sill_at = T
				sill_out = edge
	return !!sill_at

/// Takes one step towards a broken window on the way down to its prey on storey, or falls out of it. Returns FALSE when there is none for it.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/leave_by_window(storey)
	if (!find_sill(storey))
		return FALSE
	if (loc != sill_at)
		go(sill_at, pace)
		return TRUE
	sill_until = 0
	return fall_out(sill_out)

/// Falls out of a window upstairs to tile edge. Returns TRUE when it went.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/fall_out(turf/edge)
	var/atom/landing = storey_drop_landing(src, edge)
	if (!landing)
		return FALSE
	var/to_storey = storey_drop_to(landing)
	var/far = storey_of(src) - to_storey
	visible_message(SPAN_WARNING("[src] falls out of the window!"))
	var/datum/storey_climb/fall = storey_fall_drawn(src, edge, to_storey)
	var/time = fall ? fall.time : 1
	if (to_storey)
		npc_loft_board(landing, null, fall)
	else
		npc_loft_leave(edge, FALSE, null, fall)
	next_act = world.time + time + 2
	addtimer(CALLBACK(src, PROC_REF(fell_out), far), time)
	return TRUE

/// Hits the ground, far storeys down.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/fell_out(far)
	if (QDELETED(src) || stat == DEAD || !isturf(loc))
		return
	playsound(src, 'sound/effects/thud.ogg', 60, TRUE)
	drop_on_somebody(far)
	adjustBruteLoss(rand(6, 16) * far * far)
	if (!QDELETED(src) && stat != DEAD)
		sprawl(30)

/mob/living/simple_animal/hostile/human/zombie/walker/dropped_on(mob/living/by, far)
	..()
	if (stat == DEAD)
		return
	set_pose(WALKER_DOWN, 25)
	if (ishuman(by))
		notice(by)

/// Grabs at H, who stands at the other end of the stairs it is on, until they lose their footing.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/pull_down(mob/living/human/H)
	next_act = world.time + 14
	do_attack_animation(H)
	limb_act("dead claw")
	if (!prob(35 * strength()))
		H.visible_message(SPAN_WARNING("[src] grabs at [H] from the stairs."), SPAN_DANGER("[src] grabs at you from the stairs."))
		return
	H.Weaken(3)
	H.visible_message(SPAN_DANGER("[src] pulls [H]'s legs away!"), SPAN_DANGER("[src] pulls your legs away!"))

/// Returns the next tile on the way to T across the floor it is up on, through shut doors, or null.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/floor_way(turf/T)
	var/storey = storey_of(src)
	var/list/seen = list()
	seen[T] = TRUE
	var/list/queue = list(T)
	for (var/n = 1, n <= queue.len && n <= FLOOR_REACH, n++)
		var/turf/at = queue[n]
		if (n > 1 && !floor_open(at, storey))
			continue
		for (var/way in cardinal)
			var/turf/next = get_step(at, way)
			if (next == loc)
				return n > 1 || floor_open(at, storey) ? at : null
			if (next && !seen[next])
				seen[next] = TRUE
				queue += next
	return null

/// Returns TRUE when there is floor to walk on at T on storey, with nothing there or only a door or boards.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/floor_open(turf/T, storey)
	var/obj/structure/loft/floor = null
	for (var/obj/structure/loft/L in T)
		if (L.storey != storey || QDELETED(L))
			continue
		if (L.blocks)
			return FALSE
		floor = L
	if (!floor)
		return FALSE
	for (var/obj/S in T) // any storey: the storey is checked below
		if (S.storey_fitting == storey && S.density && !(S.flags & ON_BORDER) && !istype(S, /obj/structure/simple_door) && !istype(S, /obj/structure/boards))
			return FALSE
	return TRUE

/// Returns TRUE when nothing hides target from viewer, on whichever storeys they are: also through a window upstairs (los_storeys.dm).
/proc/outbreak_sees_who(atom/viewer, atom/target)
	var/storey = storey_of(viewer)
	return storey == storey_of(target) ? outbreak_sees_on(get_turf(viewer), get_turf(target), storey) : los_between_storeys(viewer, target)

/// Returns TRUE when nothing opaque lies between tiles A and B on storey.
/proc/outbreak_sees_on(turf/A, turf/B, storey)
	if (!storey)
		return outbreak_sees(A, B)
	if (!A || !B || A.z != B.z)
		return FALSE
	var/turf/T = A
	for (var/n in 1 to 40)
		T = get_step_towards(T, B)
		if (!T || T == B)
			return TRUE
		if (loft_wall_on(T, storey))
			return FALSE
		for (var/obj/structure/S in T) // any storey: the storey is checked below
			if (S.storey_fitting == storey && S.storey_hides())
				return FALSE
	return FALSE

/// Puts it on the upper floor of the tile it stands on, when there is room. Returns TRUE when it is up there.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/start_upstairs()
	if (!npc_loft_wake_on(1))
		return FALSE
	draw_pose()
	return TRUE

#undef STAIRS_REACH
#undef FLOOR_REACH
#undef SILL_REACH
