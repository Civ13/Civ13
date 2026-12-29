// NPCs and animals on storeys (loft_storeys.dm, storey_routes.dm).
//
// Every simple animal can stand and walk on a storey: a loft, a cellar, a rock
// gallery or a cavern. It walks the floor as a person does: across its
// boards, around its walls and fittings, down the stairs at its edge, and its
// wandering never drops it onto the ground under it. One that has someone in
// its sights follows them up or down the stairs when they change storey.
// Hostile humans (/mob/living/simple_animal/hostile/human) also take ladders
// and hatches; animals use stairs and steps only (npc_storey_can_take).
// Animals only pick targets on their own storey (FindTarget).
//
// Up on a storey an NPC is drawn like a person there: on the loft's layer and
// hidden from the room below once the climb's glide ends, and it sees what
// that storey sees (update_sight raises see_invisible from loft_floor). The
// room below sees its figure overhead near the loft's open edge, as it does
// a person's (/obj/effect/loft_tread).
//
// A ranged NPC whose target went to another storey shoots at them through the
// floor or ceiling when their tile is in its sight and within range, and
// climbs after them only when it can't (npc_storey_fire_through). The shot
// crosses the boards at the target's tile (loft_shot_plan, loft_shot_cross).
//
// The chase plans with the storey route planner (click_route_plan) toward the
// target's storey and steps along it in its own loop, in place of the ground
// AI's do_movement. It plans again each time the AI looks for its target and
// the old route has run out or gone stale.
//
// tests/storey_npcs/probe.dm checks the climb, the loft walk and the chase.

// Deciseconds between plans when no way was found.
#define NPC_STOREY_RETRY 20
// Most steps one plan is followed for before the AI plans again.
#define NPC_STOREY_MAX_STEPS 24
// Tiles within which a ranged NPC shoots through a floor at someone on another storey.
#define NPC_STOREY_FIRE_RANGE 12

/mob/living/simple_animal/var/tmp/npc_storey_chase_gen = 0
/mob/living/simple_animal/var/tmp/npc_storey_chasing = FALSE
/mob/living/simple_animal/var/tmp/npc_storey_failed_at = -1000
/mob/living/simple_animal/var/tmp/npc_loft_old_layer = null
/mob/living/simple_animal/var/tmp/npc_loft_moved_at = 0

/// Returns TRUE when this NPC should follow target_mob across storeys rather than by the ground AI.
/mob/living/simple_animal/proc/npc_storey_chase_wanted()
	if (!length(loft_pieces) || !target_mob || QDELETED(target_mob) || target_mob.z != z || !isturf(loc) || !isturf(target_mob.loc))
		return FALSE
	var/mine = storey_of(src)
	var/theirs = storey_of(target_mob)
	if (!mine && !theirs)
		return FALSE
	if (get_dist(src, target_mob) > aggro_vision_range)
		return FALSE
	if (mine == theirs && within_reach(src, target_mob))
		return FALSE
	return TRUE

// Called from AttackTarget when the target is on another storey, and from
// MoveToTarget while this NPC is up on one. Returns TRUE when the storey chase
// moves this NPC (now or in a walk already running), so the ground AI leaves it be.
/// Follows target_mob across storeys and their stairs. Returns TRUE when the chase has the NPC.
/mob/living/simple_animal/proc/npc_storey_chase()
	if (stat != CONSCIOUS || buckled || !canmove || !npc_storey_chase_wanted())
		return FALSE
	stance = HOSTILE_STANCE_ATTACK
	wander = FALSE
	if (npc_storey_chasing)
		return TRUE
	if (world.time < npc_storey_failed_at + NPC_STOREY_RETRY)
		return FALSE
	var/list/storeys = list()
	var/list/stairs = list()
	var/list/path = click_route_plan(src, get_turf(src), get_turf(target_mob), storey_of(target_mob), storeys, stairs)
	if (!islist(path) || !path.len)
		npc_storey_failed_at = world.time
		return FALSE
	// The ground AI's walk and pathing stop while the chase walks.
	walk(src, 0)
	move_gen++
	moving = FALSE
	found_path = list()
	if (npc_subtile_pursuit)
		npc_subtile_stop_pursuit()
	npc_storey_chasing = TRUE
	var/gen = ++npc_storey_chase_gen
	// Its own loop, as do_movement runs one (pathfinding.dm).
	spawn(0)
		npc_storey_chase_walk(path, storeys, stairs, gen)
	return TRUE

/// Walks a route from storey_route_plan, taking stairs where it says, until the target is in reach or the route goes stale.
/mob/living/simple_animal/proc/npc_storey_chase_walk(list/path, list/storeys, list/stairs, gen)
	var/i = 1
	var/steps = 0
	while (i <= path.len && gen == npc_storey_chase_gen && !QDELETED(src) && stat == CONSCIOUS && canmove && !buckled && isturf(loc))
		var/atom/movable/T = target_mob
		if (!T || QDELETED(T) || T.z != z)
			break
		if (storey_of(src) == storey_of(T) && within_reach(src, T))
			break
		// The target left the end of the route: plan again from here.
		var/turf/last = path[path.len]
		if (storeys[path.len] != storey_of(T) || get_dist(last, T) > 1)
			break
		if (++steps > NPC_STOREY_MAX_STEPS)
			break
		var/turf/next = path[i]
		var/obj/structure/loft_stairs/S = stairs[i]
		var/delay = max(1, move_to_delay)
		if (S)
			if (!storey_route_take_stairs(src, S, storey_of(src) == S.from_storey && storeys[i] == S.storey))
				break
			delay = max(LOFT_STAIRS_GLIDE, delay, storey_climb_left())
		else if (loc != next)
			// A diagonal step can land and still report failure: judge it by where it ended.
			if (get_dist(src, next) > 1)
				break
			step(src, get_dir(src, next))
			if (loc != next)
				break
		i++
		sleep(delay)
	if (gen == npc_storey_chase_gen)
		npc_storey_chasing = FALSE

/// TRUE when this NPC can go up and down S: animals take stairs and steps, not ladders or hatches.
/mob/living/simple_animal/proc/npc_storey_can_take(obj/structure/loft_stairs/S)
	return !istype(S, /obj/structure/loft_stairs/hatch) && !istype(S, /obj/structure/loft_stairs/folding) && !istype(S, /obj/structure/loft_stairs/deck_ladder) && !istype(S, /obj/structure/loft_stairs/upper_ladder) && !istype(S, /obj/structure/loft_stairs/scaffold)

/mob/living/simple_animal/hostile/human/npc_storey_can_take(obj/structure/loft_stairs/S)
	return TRUE

/// Takes stairs S up (up TRUE) or down for this NPC, as a person would. Returns TRUE when it went.
/mob/living/simple_animal/proc/npc_storey_take_stairs(obj/structure/loft_stairs/S, up)
	if (!S || QDELETED(S) || stat != CONSCIOUS || buckled || !isturf(loc) || !npc_storey_can_take(S))
		return FALSE
	if (up)
		if (storey_of(src) != S.from_storey || get_turf(src) != get_turf(S) || storey_trapdoor_lid_refusal(S, TRUE) || S.climb_refusal(src))
			return FALSE
		var/obj/structure/loft/L = loft_walkable(S.top_turf(), src, S.storey)
		if (!L)
			return FALSE
		npc_loft_board(L, S)
		return TRUE
	if (!loft_floor || storey_of(src) != S.storey || get_turf(src) != S.top_turf() || storey_trapdoor_lid_refusal(S, FALSE) || S.descent_refusal(src))
		return FALSE
	if (!S.from_storey)
		npc_loft_leave(get_turf(S), FALSE, S)
		return TRUE
	var/obj/structure/loft/F = loft_walkable(get_turf(S), src, S.from_storey)
	if (!F)
		return FALSE
	npc_loft_board(F, S)
	return TRUE

/// Puts this NPC on storey floor L, gliding onto its tile, climbing there by stairs via, or drawn as climb goes on.
/mob/living/simple_animal/proc/npc_loft_board(obj/structure/loft/L, obj/structure/loft_stairs/via = null, datum/storey_climb/climb = null)
	if (!L)
		return FALSE
	var/obj/structure/loft/was_on = loft_floor
	storey_climb_end()
	if (via)
		climb = storey_climb_by(src, via, get_turf(L), L.storey == via.storey, move_to_delay)
	loft_floor = L
	npc_loft_moved_at = world.time
	if (isnull(npc_loft_old_layer))
		npc_loft_old_layer = creature_depth_true_layer(src)
	creature_depth_set_layer(LOFT_WALKER_LAYER)
	creature_depth_keep_together(TRUE)
	npc_loft_cues()
	if (was_on && !climb)
		invisibility = L.hide_level
	else if (!climb) // else storey_climb_settle() sees to it
		// The room below watches it go up before it passes out of sight.
		addtimer(CALLBACK(src, PROC_REF(npc_loft_hide)), LOFT_STAIRS_GLIDE)
	npc_loft_glide(get_turf(L), max(LOFT_STAIRS_GLIDE, move_to_delay), climb)
	update_sight()
	storey_sight_arrived(src)
	return TRUE

/// Hides this NPC from the room below once it is up on the loft.
/mob/living/simple_animal/proc/npc_loft_hide()
	if (loft_floor)
		invisibility = loft_floor.hide_level

/// Draws this NPC as one on the ground again, which everybody there can see.
/mob/living/simple_animal/proc/npc_loft_ground_look()
	creature_depth_set_layer(isnull(npc_loft_old_layer) ? initial(layer) : npc_loft_old_layer)
	npc_loft_old_layer = null
	creature_depth_keep_together(initial(appearance_flags) & KEEP_TOGETHER)
	invisibility = initial(invisibility)

/// Takes this NPC off its storey to dest (the foot of stairs via, or where climb ends), or onto its own tile when dest is null.
/mob/living/simple_animal/proc/npc_loft_leave(turf/dest, fell = FALSE, obj/structure/loft_stairs/via = null, datum/storey_climb/climb = null)
	if (!loft_floor)
		return
	var/from_storey = loft_floor.storey
	storey_climb_end()
	if (via)
		climb = storey_climb_by(src, via, dest, FALSE, move_to_delay)
	loft_floor = null
	npc_loft_moved_at = world.time
	if (!climb)
		npc_loft_ground_look()
	npc_loft_cues_clear()
	if (dest && (dest != loc || climb))
		npc_loft_glide(dest, max(LOFT_STAIRS_GLIDE, move_to_delay), climb)
	update_sight()
	storey_sight_arrived(src)
	// A floor under the ground storey going leaves it on the ground, with no fall.
	if (fell && from_storey > 0)
		// Down to the next floor under it that holds (storey_support.dm), or the ground.
		var/obj/structure/loft/landed = storey_fall_floor(get_turf(src), from_storey)
		// Onto that floor even beside someone standing there: it can't fall through them.
		if (landed)
			npc_loft_land_on(landed)
		visible_message(SPAN_DANGER("[src] falls through from the [landed ? "storey" : "loft"] above!"))
		var/drop = max(1, from_storey - (landed ? landed.storey : 0))
		adjustBruteLoss(rand(3, 8) * drop)
		Weaken(2 * drop)

/// Moves this NPC to dest, its sprite gliding over time deciseconds, or by climb, up or down stairs (storey_climbing.dm).
/mob/living/simple_animal/proc/npc_loft_glide(turf/dest, time, datum/storey_climb/climb = null)
	var/turf/start = get_turf(src)
	if (!dest || !start)
		return
	var/dx = (start.x - dest.x) * world.icon_size + step_x
	var/dy = (start.y - dest.y) * world.icon_size + step_y
	var/base_x = pixel_x
	var/base_y = pixel_y
	forceMove(dest)
	step_x = 0
	step_y = 0
	if (loft_tread)
		loft_tread.follow(dest, dx, dy, climb ? 0 : time)
	// On a deck under way their tile is drawn at her offset (craft/vehicle_offset.dm).
	vehicle_offset_square_on_deck(src)
	dx -= step_x
	dy -= step_y
	if (climb)
		storey_climb_start(climb, dx, dy)
		return
	if (!time || (!dx && !dy))
		return
	gait_moved(-dx, -dy, time) // its legs, before the slide: a change of picture can cut one short
	if (!client && !(ride && rider))
		// As on the ground: the next step goes on from where this one is drawn.
		npc_smooth_slide(-dx, -dy, time + NPC_SMOOTH_BUFFER * world.tick_lag)
		return
	// In a craft's swing or a turned or tilted view it is drawn as a step on the ground is.
	if (step_lag_drawn(dx, dy, time))
		return
	pixel_x = base_x + dx
	pixel_y = base_y + dy
	animate(src, pixel_x = base_x, pixel_y = base_y, time = time)

/// Gives this NPC its figure overhead for the room below, when its storey shows walkers; takes it away when not.
/mob/living/simple_animal/proc/npc_loft_cues()
	if (!loft_floor || !loft_floor.walkers_seen_below())
		npc_loft_cues_clear()
		return
	if (loft_tread && !QDELETED(loft_tread))
		return
	loft_tread = new(get_turf(src))
	loft_tread.attach(src)
	GLOB.destroyed_event && GLOB.destroyed_event.register(src, loft_tread, /obj/effect/loft_tread/proc/walker_gone)

/// Takes away this NPC's figure overhead.
/mob/living/simple_animal/proc/npc_loft_cues_clear()
	if (!loft_tread)
		return
	var/obj/effect/loft_tread/tread = loft_tread
	loft_tread = null
	if (!QDELETED(tread))
		qdel(tread)

/// Moves this NPC one step in direct across its storey, or down stairs there. Returns TRUE if it moved.
/mob/living/simple_animal/proc/npc_loft_step(direct)
	var/turf/here = loc
	var/turf/dest = get_step(here, direct)
	set_dir(direct)
	if (!dest || !loft_floor)
		return FALSE
	var/obj/structure/loft/on = loft_floor
	for (var/obj/structure/loft_stairs/S in dest) // any storey: the storey is checked below
		if (S.top_turf() == here && S.storey == on.storey)
			return npc_storey_take_stairs(S, FALSE)
	if (direct in cornerdirs)
		if (!loft_walkable(get_step(here, direct & (NORTH|SOUTH)), src, on.storey) || !loft_walkable(get_step(here, direct & (EAST|WEST)), src, on.storey))
			return FALSE
	var/obj/structure/loft/L = storey_fitting_edge_blocks(here, dest, on.storey) ? null : loft_walkable(dest, src, on.storey)
	if (!L)
		return FALSE
	loft_floor = L
	npc_loft_glide(dest, max(1, move_to_delay))
	return TRUE

// Up on a storey a step goes across its floor (npc_loft_step), never onto the
// ground under it; there is no sliding by pixels within a tile up there.
/mob/living/simple_animal/Move(NewLoc, Dir, new_step_x, new_step_y)
	if (loft_floor && isturf(loc))
		if (!isturf(NewLoc) || NewLoc == loc || get_dist(loc, NewLoc) > 1)
			return FALSE
		return npc_loft_step(get_dir(loc, NewLoc))
	return ..()

// The storey an animal or NPC stood on, kept over a save like a person's
// (loft_saved_storey, loft_storeys.dm): loft_floor itself is never saved, so
// without this everything up on a loft woke on the ground under it.
/mob/living/simple_animal/var/npc_saved_storey = 0

/mob/living/simple_animal/before_save()
	. = ..()
	storey_climb_settle() // or the look of the storey it is leaving would be saved
	npc_saved_storey = loft_floor ? loft_floor.storey : 0

/mob/living/simple_animal/after_load()
	. = ..()
	var/storey = npc_saved_storey
	npc_saved_storey = 0
	npc_loft_wake_on(storey)

/// Puts this NPC on storey (0: the ground) on its own tile at once, with no climb. Returns TRUE when it is up there.
/mob/living/simple_animal/proc/npc_loft_wake_on(storey)
	if (loft_floor && (QDELETED(loft_floor) || get_turf(loft_floor) != loc || loft_floor.storey != storey))
		npc_loft_leave(null, QDELETED(loft_floor))
	if (loft_floor)
		return TRUE
	var/obj/structure/loft/L = (storey && isturf(loc)) ? loft_walkable(loc, src, storey) : null
	if (!L)
		return FALSE
	npc_loft_land_on(L)
	return TRUE

/// Puts this NPC on storey floor L on its own tile at once, with no climb and no crowd check.
/mob/living/simple_animal/proc/npc_loft_land_on(obj/structure/loft/L)
	storey_climb_end()
	loft_floor = L
	npc_loft_moved_at = world.time
	if (isnull(npc_loft_old_layer))
		npc_loft_old_layer = creature_depth_true_layer(src) == LOFT_WALKER_LAYER ? initial(layer) : creature_depth_true_layer(src)
	creature_depth_set_layer(LOFT_WALKER_LAYER)
	creature_depth_keep_together(TRUE)
	invisibility = L.hide_level
	npc_loft_cues()
	storey_sight_arrived(src)

// Once per Life tick (simple_animal/Life).
/// Keeps this NPC's storey state right, dropping it to the room below if its floor went.
/mob/living/simple_animal/proc/npc_storey_check()
	if (!loft_floor)
		if (storey_climb_due)
			return // still on the stairs down, as players see it
		if (loft_tread)
			npc_loft_cues_clear()
		if (invisibility && storey_from_hide_level(invisibility))
			invisibility = initial(invisibility)
		if (creature_depth_true_layer(src) == LOFT_WALKER_LAYER)
			creature_depth_set_layer(isnull(npc_loft_old_layer) ? initial(layer) : npc_loft_old_layer)
			npc_loft_old_layer = null
		return
	if (QDELETED(loft_floor) || get_turf(loft_floor) != loc || !isturf(loc))
		npc_loft_leave(null, QDELETED(loft_floor))
		return
	if (npc_subtile_pursuit)
		npc_subtile_stop_pursuit()
	// A lost figure gets made again; one that strayed follows.
	if (loft_floor.walkers_seen_below() ? (!loft_tread || QDELETED(loft_tread)) : !!loft_tread)
		npc_loft_cues()
	if (loft_tread)
		if (loft_tread.loc != loc)
			loft_tread.follow(loc)
		else
			loft_tread.refresh()
			loft_tread.sight_update()
	if (invisibility != loft_floor.hide_level && world.time >= npc_loft_moved_at + LOFT_STAIRS_GLIDE && !storey_climb_due)
		invisibility = loft_floor.hide_level
	if (see_invisible < loft_floor.hide_level)
		update_sight()

// Called from AttackTarget when the target is on another storey.
/// Shoots at target_mob through the floor or ceiling between them when this ranged NPC can. Returns TRUE when it fired.
/mob/living/simple_animal/hostile/human/proc/npc_storey_fire_through()
	if (!ranged || !target_mob || stat != CONSCIOUS || !isturf(loc) || !isturf(target_mob.loc) || target_mob.z != z)
		return FALSE
	if (storey_of(src) == storey_of(target_mob) || get_dist(src, target_mob) > NPC_STOREY_FIRE_RANGE)
		return FALSE
	// It aims at where they stand: their tile in sight, nobody of its own side in the way.
	var/turf/at = get_turf(target_mob)
	if (at != loc && (!(at in view(NPC_STOREY_FIRE_RANGE, src)) || los_terrain_ray_blocked(src, at) || check_friendly_fire(target_mob)))
		return FALSE
	// The chase stops while it shoots.
	npc_storey_chase_gen++
	npc_storey_chasing = FALSE
	walk(src, 0)
	do_movement(loc)
	stance = HOSTILE_STANCE_ATTACK
	wander = FALSE
	set_dir(get_dir(src, at))
	OpenFire(target_mob)
	return TRUE

#undef NPC_STOREY_RETRY
#undef NPC_STOREY_MAX_STEPS
#undef NPC_STOREY_FIRE_RANGE
