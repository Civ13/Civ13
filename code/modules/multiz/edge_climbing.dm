// Ways down from an upper level, and ways between levels that players build.
//
// - Climb down an edge: grab intent with a free hand on the open air beside
//   you (or IC > Climb Down) lowers you, after a few seconds, onto the ground
//   below that open tile. It is the reverse of Climb Up (pit_climbing.dm).
// - Jump Down: face an open edge and jump immediately.
// - Wooden ladder: use it on open air beside you on an upper level, or on the
//   ground under open air, to stand a ladder between the two levels.
// - Stairs: built stairs under open air lead to the level above. Walk onto
//   them the way they were built (or click them) to go up; walk onto the open
//   air above them to go down without falling. Built from an upper floor while
//   facing an opening, they go on the floor below it (stairs_down_spot).

#define EDGE_CLIMB_DOWN_TIME 30
#define EDGE_LADDER_PLACE_TIME 40
#define EDGE_LADDER_REMOVE_TIME 30
#define STAIRS_CLIMB_TIME 5
#define STAIRS_REPEAT_DELAY 10

/mob/living/human/var/tmp/stairs_moved_at = 0

/mob/living/human/persistence_runtime_var(key)
	return key == "stairs_moved_at" || ..()

// Open air you can climb down past: no floor, wall or roof on it.
/// Returns TRUE when T is open air with nothing solid in it.
/proc/edge_open_air(turf/T)
	if (!T || T.density || !building_open_turf(T) || trapdoor_shut_at(T))
		return FALSE
	for (var/atom/movable/A in T) // any storey: open air has nothing in it at any height
		if (A.density || istype(A, /obj/covers))
			return FALSE
	return TRUE

// The lower turf a climb down from H over the open air in direction lands on,
// or null. When it is null and why is a list, why[1] says what stopped it.
// With terrain_only, only the ground is checked, not whether H can climb now.
/// Returns the turf H would reach by climbing down the edge in direction, or null. Fills why with the reason.
/proc/edge_descent_destination(mob/living/human/H, direction, list/why, terrain_only = FALSE)
	. = null
	var/problem = terrain_only ? null : ledge_climber_problem(H)
	if (!problem && !(direction in list(NORTH, SOUTH, EAST, WEST)))
		problem = "Face straight toward the edge you want to climb down."
	var/turf/here = problem ? null : get_turf(H)
	var/turf/edge = here ? get_step(here, direction) : null
	if (!problem && !edge_open_air(edge))
		problem = "There is no open edge there to climb down."
	if (!problem && edge_open_air(here))
		problem = "You need solid footing to climb down from."
	if (!problem)
		var/level = multiz_level_below(edge.z)
		var/turf/destination = level ? locate(edge.x, edge.y, level) : null
		if (!destination)
			problem = "There is nothing below to climb down to."
		else if (!ledge_landing_clear(destination))
			problem = building_open_turf(destination) ? "The drop is more than one storey. Build a floor or a ladder lower down first." : "The ground below is not clear, solid footing. Try another side."
		else if ((map && map.check_caribbean_block(H, destination)) || !persistence_movement_allowed(H, destination))
			problem = "You can't climb down there right now."
		else
			return destination
	if (islist(why))
		why.Cut()
		why += problem

// The facing first, then the other sides, so Climb Down finds any edge.
/// Returns the directions in which a mob facing facing may try to climb down an edge.
/proc/edge_descent_directions(facing)
	. = ledge_climb_directions(facing)
	for (var/d in list(NORTH, SOUTH, EAST, WEST))
		. |= d

/// Climbs this mob down the edge in direction, if possible.
/mob/living/human/proc/climb_down_edge(direction)
	var/turf/start = get_turf(src)
	var/list/why = list()
	var/turf/destination = edge_descent_destination(src, direction, why)
	if (!destination)
		to_chat(src, SPAN_WARNING(why.len && why[1] ? why[1] : "You can't climb down here."))
		return FALSE
	if (!may_do_after)
		return FALSE // at it already, or at something else
	if (dir != direction)
		set_dir(direction)
	visible_message(SPAN_NOTICE("[src] starts climbing down over the edge."), SPAN_NOTICE("You start lowering yourself over the edge..."))
	// A railing along that edge has to be climbed over first (railing_built.dm).
	var/climb_time = EDGE_CLIMB_DOWN_TIME + railing_climb_delay(start, direction, src)
	var/datum/storey_climb/by_hand/climb = hand_climb(direction, FALSE, climb_time, kind = HAND_CLIMB_LEVEL)
	// Re-resolve terrain and actor admission after the interruptible wait.
	if (!do_after(src, climb_time, start) || get_turf(src) != start || edge_descent_destination(src, direction) != destination)
		hand_climb_back(climb)
		return FALSE
	if (trench_climb_place(src, destination, climb))
		visible_message(SPAN_NOTICE("[src] climbs down from above."), SPAN_NOTICE("You climb down safely."))
		return TRUE
	return FALSE

// Called by Climb Down when not up a tree: the facing edge first, then any.
/// Climbs this mob down the first edge around it that works, or says why none does.
/mob/living/human/proc/climb_down_any_edge()
	if (storey_edge_descent_applies(src)) // storey_levels_retired.dm
		return storey_climb_down_any_edge()
	var/list/why = list()
	var/first_problem
	for (var/direction in edge_descent_directions(dir))
		if (edge_descent_destination(src, direction, why))
			return climb_down_edge(direction)
		var/turf/edge = get_step(src, direction)
		if (!first_problem && edge_open_air(edge) && why.len && why[1])
			first_problem = why[1]
	if (!first_problem)
		first_problem = ledge_climber_problem(src)
	to_chat(src, SPAN_WARNING(first_problem ? first_problem : "There is no open edge next to you to climb down. Stand beside open air."))
	return FALSE

// A deliberate jump uses ordinary movement admission, including railings.
/// Jumps down an open edge the player is facing.
/mob/living/human/verb/jump_down_edge()
	set name = "Jump Down"
	set category = "IC"
	if (!try_jump_down_edge())
		to_chat(src, SPAN_WARNING("Face an open edge you can move across to jump down."))

/// Tries to jump down the edge this mob faces. Returns TRUE when it did.
/mob/living/human/proc/try_jump_down_edge()
	// Hanging from an edge: let go and drop with control (gap_jump.dm).
	if (edge_hang_from)
		return edge_hang_drop("You let go.", TRUE)
	if (!canmove || incapacitated() || lying || restrained() || buckled || pulling || pulledby || climbed_tree || vehicle_deck || !isturf(loc) || jump_down_edge_target)
		return FALSE
	if (!(dir in cardinal))
		return FALSE
	if (loft_floor)
		return storey_drop(get_step(src, dir)) // window_drop.dm
	var/turf/here = loc
	var/turf/edge = get_step(here, dir)
	if (!edge_open_air(edge) || edge_open_air(here) || (!istype(edge, /turf/sky/building) && !istype(edge, /turf/floor/broken_floor)))
		return FALSE
	var/turf/floor/broken_floor/hole = edge
	var/below_z = istype(hole) ? (hole.push_dir ? 0 : edge.z - 1) : multiz_level_below(edge.z)
	var/turf/below = below_z > 0 ? locate(edge.x, edge.y, below_z) : null
	if (!below || below.density || (map && (map.check_caribbean_block(src, edge) || map.check_caribbean_block(src, below))) || !persistence_movement_allowed(src, below))
		return FALSE
	jump_down_edge_target = edge
	Move(edge, dir)
	jump_down_edge_target = null
	return loc != here

// Grab intent with an empty hand on open air beside you climbs down over it.
// Returns TRUE only when it took over the click.
/// Climbs down an edge turf A when clicked with grab intent and an empty hand. Returns TRUE if it did.
/mob/living/human/proc/grab_climb_down_edge(atom/A)
	if (a_intent != I_GRAB || get_active_hand())
		return FALSE
	var/turf/target = get_turf(A)
	var/turf/here = get_turf(src)
	if (storey_edge_descent_applies(src)) // storey_levels_retired.dm: the open air shows the ground below
		if (!target || (A != target && !istype(A, /obj/covers)) || get_dist(here, target) != 1 || loft_at(target, loft_floor.storey))
			return FALSE
		storey_edge_climb_down(get_dir(here, target)) // Explains a refusal.
		return TRUE
	if (A != target || !here || target.z != here.z || !edge_open_air(target) || edge_open_air(here))
		return FALSE
	var/direction = get_dir(here, target)
	if (!(direction in list(NORTH, SOUTH, EAST, WEST)) || get_step(here, direction) != target)
		return FALSE
	climb_down_edge(direction) // Explains a refusal.
	return TRUE

//////// Wooden ladders between building levels ////////

/obj/structure/multiz/ladder/placed
	name = "wooden ladder"
	desc = "A wooden ladder leading down to the level below. Use grab intent to take it down."
	icon_state = "ladderdown_wood"
	flammable = TRUE

/obj/structure/multiz/ladder/up/placed
	name = "wooden ladder"
	desc = "A wooden ladder leading up to the level above. Use grab intent to take it down."
	icon_state = "ladderup_wood"
	flammable = TRUE

/obj/structure/multiz/ladder/placed/New()
	..()
	ladder_list -= src // Never part of the mapped ladder numbering.

/obj/structure/multiz/ladder/up/placed/New()
	..()
	ladder_list -= src

/obj/structure/multiz/ladder/placed/find_target()
	var/turf/T = paired_turf()
	set_target(T ? locate(/obj/structure/multiz/ladder/up/placed) in T : null) // any storey: the ladder's other end is on another z-level
	return target

/obj/structure/multiz/ladder/up/placed/find_target()
	var/turf/T = paired_turf()
	set_target(T ? locate(/obj/structure/multiz/ladder/placed) in T : null) // any storey: the ladder's other end is on another z-level
	return target

/obj/structure/multiz/ladder/placed/attack_hand(mob/user)
	if (user && user.a_intent == I_GRAB)
		placed_ladder_take_down(src, user)
		return
	if (!target)
		find_target()
	return ..()

/obj/structure/multiz/ladder/up/placed/attack_hand(mob/user)
	if (user && user.a_intent == I_GRAB)
		placed_ladder_take_down(src, user)
		return
	if (!target)
		find_target()
	return ..()

// Either end comes down with the other.
/obj/structure/multiz/ladder/placed/Destroy()
	var/obj/structure/multiz/other = target ? target : find_target()
	set_target(null)
	if (other && !QDELETED(other))
		other.set_target(null)
		qdel(other)
	return ..()

/obj/structure/multiz/ladder/up/placed/Destroy()
	var/obj/structure/multiz/other = target ? target : find_target()
	set_target(null)
	if (other && !QDELETED(other))
		other.set_target(null)
		qdel(other)
	return ..()

/// Takes down placed ladder L for user. Returns TRUE on success.
/proc/placed_ladder_take_down(obj/structure/multiz/ladder/L, mob/user)
	if (!isliving(user) || !isturf(user.loc) || !L.Adjacent(user) || user.stat || user.restrained() || persistence_save_in_progress)
		return FALSE
	if (user.get_active_hand())
		to_chat(user, SPAN_WARNING("You need a free hand to take the ladder down."))
		return FALSE
	to_chat(user, SPAN_NOTICE("You start taking \the [L] down."))
	if (!do_after(user, EDGE_LADDER_REMOVE_TIME, L) || QDELETED(L) || !L.Adjacent(user) || user.stat || user.restrained() || persistence_save_in_progress)
		return FALSE
	qdel(L)
	var/obj/item/weapon/hole_ladder/item = new(get_turf(user))
	user.put_in_hands(item)
	to_chat(user, SPAN_NOTICE("You take the ladder down."))
	return TRUE

// The pair a wooden ladder used on T would stand: list(lower turf, upper
// turf), or null with why[1] naming the reason. T is open air beside an upper
// floor, or ground (or a floor) with open air straight above it.
/// Returns the spot on turf T where user could place a ladder, or null. Fills why with the reason.
/proc/placed_ladder_spot(turf/T, mob/user, list/why)
	. = null
	var/problem
	var/turf/lower
	var/turf/upper
	if (!T)
		problem = "You can't stand a ladder there."
	else if (edge_open_air(T))
		var/level = multiz_level_below(T.z)
		lower = level ? locate(T.x, T.y, level) : null
		upper = T
		if (!lower)
			problem = "There is nothing below to stand the ladder on."
	else
		var/level = multiz_level_above(T.z)
		upper = level ? locate(T.x, T.y, level) : null
		lower = T
		if (!upper)
			problem = "There is no level above to lean the ladder against."
		else if (!edge_open_air(upper))
			problem = "There is a ceiling or something solid above. Stand the ladder under open air."
	if (!problem && ((locate(/obj/structure/multiz) in lower) || (locate(/obj/structure/multiz) in upper))) // any storey: the ladder ends are on two z-levels
		problem = "There already is a ladder or stairs there."
	if (!problem && !ledge_landing_clear(lower, TRUE))
		problem = building_open_turf(lower) ? "The ladder is too short for more than one storey. It needs solid ground below." : "The ladder needs clear, solid ground at its foot."
	if (!problem && (istype(get_area(upper), /area/caribbean/no_mans_land) || istype(get_area(lower), /area/caribbean/no_mans_land)))
		problem = "You can't stand a ladder here."
	if (!problem && persistence_save_in_progress)
		problem = "You can't build while the world is saving."
	if (problem)
		if (islist(why))
			why.Cut()
			why += problem
		return null
	return list(lower, upper)

/// Tries to stand the ladder at atom A for user. Returns TRUE when it was handled.
/obj/item/weapon/hole_ladder/proc/try_stand_ladder(atom/A, mob/user)
	var/turf/T = get_turf(A)
	var/turf/here = get_turf(user)
	if (!T || !here || T.z != here.z || get_dist(here, T) > 1)
		return FALSE
	// Only open air beside you, or ground and floors, take a standing ladder.
	if (!isturf(A))
		var/obj/covers/C = A
		var/obj/structure/loft/F = A
		if (istype(F) && !F.blocks)
			return storey_ladder_stand(src, T, user) // multiz/storey_levels_retired.dm
		if (!istype(C) || C.wall)
			return FALSE
	var/obj/structure/multiz/ladder/ww2/tunneltop/pit/P = dug_pit_above_ladder_site(T)
	if (P)
		P.fit_ladder(src, user, T)
		return TRUE
	// Up to a storey, where storeys replace the upper levels.
	if (storey_ladder_stand(src, T, user))
		return TRUE
	var/list/why = list()
	var/list/spot = placed_ladder_spot(T, user, why)
	if (storey_placed_ladder_refused(spot, why))
		spot = null
	if (!spot)
		// Ground with no level above is an ordinary click, not a ladder attempt.
		if (!edge_open_air(T) && !multiz_level_above(T.z))
			return FALSE
		to_chat(user, SPAN_WARNING(why.len && why[1] ? why[1] : "You can't stand a ladder there."))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts standing up \the [src]."), SPAN_NOTICE("You start standing up \the [src]..."))
	if (!do_after(user, EDGE_LADDER_PLACE_TIME, T))
		return TRUE
	if (QDELETED(src) || user.get_active_hand() != src || get_dist(get_turf(user), T) > 1)
		return TRUE
	spot = placed_ladder_spot(T, user, why)
	if (storey_placed_ladder_refused(spot, why))
		spot = null
	if (!spot)
		to_chat(user, SPAN_WARNING(why.len && why[1] ? why[1] : "You can't stand a ladder there."))
		return TRUE
	var/turf/lower = spot[1]
	var/turf/upper = spot[2]
	qdel(src)
	var/obj/structure/multiz/ladder/up/placed/bottom = new(lower)
	var/obj/structure/multiz/ladder/placed/top = new(upper)
	bottom.set_target(top)
	top.set_target(bottom)
	playsound(T, 'sound/effects/ladder.ogg', 50, TRUE, -1)
	user.visible_message(SPAN_NOTICE("[user] stands up a ladder between the levels."), SPAN_NOTICE("You stand the ladder up. Click either end to climb it."))
	return TRUE

/obj/item/weapon/hole_ladder/resolve_attackby(atom/A, mob/user, icon_x, icon_y)
	if (try_stand_ladder(A, user))
		return TRUE
	return ..()

//////// Stairs ////////

/obj/covers/var/stairs = FALSE

/obj/covers/wood/stairs
	stairs = TRUE

/obj/covers/cobblestone/stairs
	stairs = TRUE

/obj/covers/sandstone/stairs
	stairs = TRUE

/// Returns the stairs on turf T, or null.
/proc/stairs_in(turf/T)
	if (!T)
		return null
	for (var/obj/covers/C in T)
		if (C.stairs && !C.gc_destroyed && !C.gcDestroyed)
			return C
	// The top section of a full ramp climbs like stairs (ramps.dm).
	return ramp_top_in(T)

/// Returns TRUE when the cover type path is a staircase.
/proc/cover_type_is_stairs(path)
	if (!ispath(path, /obj/covers))
		return FALSE
	var/obj/covers/C = path
	return initial(C.stairs)

// Stairs built from an upper floor go down. Standing on a floor and facing an
// opening in it (open air beside you), the stairs are laid on the ground or
// supported floor below the opening and climb back up to where you stand.
// Returns list(lower turf, stairs dir), or null. When null, why[1] says why
// the stairs can't go down, or is empty when they are built underfoot as usual.
/// Returns the spot where user could build stairs of stairs_type going down, or null. Fills why with the reason.
/proc/stairs_down_spot(mob/user, stairs_type, list/why)
	. = null
	if (islist(why))
		why.Cut()
	var/turf/here = user ? get_turf(user) : null
	if (!here || user.loc != here)
		return
	var/problem
	var/direction = user.dir
	var/turf/well = (direction in list(NORTH, SOUTH, EAST, WEST)) ? get_step(here, direction) : null
	var/level = well ? multiz_level_below(well.z) : 0
	var/turf/lower = level ? locate(well.x, well.y, level) : null
	if (!lower || !edge_open_air(well) || edge_open_air(here))
		// Not facing an opening: stairs go underfoot where they can. On an upper
		// floor that can't take them, say how to build them down instead.
		var/underfoot = tile_build_refusal(here, stairs_type)
		if (!underfoot || !building_open_turf(here))
			return
		problem = "[underfoot] To build stairs down to the level below, stand beside an opening in the floor and face it."
	else if (stairs_in(lower) || (locate(/obj/structure/multiz) in lower) || (locate(/obj/structure/multiz) in well)) // any storey: a ladder or stairs holds the whole tile
		problem = "There already are stairs or a ladder at that opening."
	else
		var/obj/covers/floor = tile_floor_cover(lower)
		var/subfloor = floor && tile_subfloor_for(lower, stairs_type)
		if (floor && !subfloor)
			problem = "There is already \a [floor] below that opening. Take it up with a hammer from below first."
		else if (lower.density || tile_wall_piece(lower))
			problem = "Something solid fills the space below that opening."
		else if (subfloor)
			problem = null // The stairs are laid over it and take its place.
		else if (building_open_turf(lower))
			if (building_floor_error(lower))
				problem = "The drop below that opening is more than one storey. Stairs need solid ground or a supported floor under them."
		else if (!ledge_landing_clear(lower, TRUE))
			problem = "The ground below that opening can't take stairs. It needs clear, solid footing."
		if (!problem)
			for (var/atom/movable/A in lower) // any storey: the opening below is on another z-level
				if (A.density && !isliving(A))
					problem = "Something is in the way below that opening."
					break
		if (!problem && !ledge_landing_clear(here, TRUE))
			problem = "The stairs need clear floor where you stand to come up onto."
		if (!problem && (istype(get_area(lower), /area/caribbean/no_mans_land) || istype(get_area(well), /area/caribbean/no_mans_land)))
			problem = "You can't build stairs here."
		if (!problem && persistence_save_in_progress)
			problem = "You can't build while the world is saving."
	if (problem)
		if (islist(why))
			why += problem
		return null
	return list(lower, turn(direction, 180))

// The upper turf stairs S take H to, or null with why[1] naming the reason.
// The open air above the stairs is the stairwell; the top step lands on the
// floor beyond it, the way the stairs were built first.
/// Returns the turf H reaches by taking stairs S, or null. Fills why with the reason.
/proc/stairs_destination(mob/living/human/H, obj/covers/S, list/why)
	. = null
	var/problem
	var/turf/T = get_turf(S)
	if (!istype(H) || !isturf(H.loc) || H.stat || H.lying || H.restrained() || (H.buckled && !ramp_takes_chair(H, S)))
		problem = "You can't climb the [S && S.ramp_sections ? "ramp" : "stairs"] right now."
	else if (persistence_save_in_progress)
		problem = "You can't climb while the world is saving."
	var/level = (!problem && T) ? multiz_level_above(T.z) : 0
	var/turf/well = level ? locate(T.x, T.y, level) : null
	if (!problem && !well && !S.ramp_sections && storeys_replace_levels()) // storey_levels_retired.dm
		problem = "These stairs lead nowhere. Take them up with a hammer and build loft stairs instead."
	else if (!problem && !well)
		problem = "These stairs don't lead anywhere: there is no level above."
	else if (!problem && trapdoor_shut_at(well))
		problem = "The trapdoor over these stairs is shut."
	else if (!problem && !edge_open_air(well))
		problem = "There is a ceiling over these stairs. Leave the space above them open."
	if (!problem)
		var/list/directions = list()
		if (S.dir in list(NORTH, SOUTH, EAST, WEST))
			directions += S.dir
		// A ramp leaves straight ahead; stairs onto any side.
		if (!S.ramp_sections)
			directions |= ledge_climb_directions(H.dir)
			directions |= list(NORTH, SOUTH, EAST, WEST)
		for (var/d in directions)
			var/turf/landing = get_step(well, d)
			if (!ledge_landing_clear(landing))
				continue
			if ((map && map.check_caribbean_block(H, landing)) || !persistence_movement_allowed(H, landing))
				continue
			return landing
		problem = "There is no floor at the top of these stairs to step onto."
	if (islist(why))
		why.Cut()
		why += problem

/// Climbs this mob up stairs S, waiting first unless wait is FALSE.
/mob/living/human/proc/climb_stairs(obj/covers/S, wait = TRUE)
	// A shut trapdoor over the stairs: a click pushes on it instead.
	var/turf/stairs_turf = get_turf(S)
	var/turf/well_turf = stairs_turf ? locate(stairs_turf.x, stairs_turf.y, multiz_level_above(stairs_turf.z)) : null
	if (well_turf && trapdoor_shut_at(well_turf))
		if (wait)
			trapdoor_from_below(stairs_turf, src)
		return FALSE
	var/list/why = list()
	var/turf/destination = stairs_destination(src, S, why)
	if (!destination)
		// Stairs that can never lead anywhere say so to whoever walks onto them too.
		if (wait || (!well_turf && !S.ramp_sections && storeys_replace_levels()))
			to_chat(src, SPAN_WARNING(why.len && why[1] ? why[1] : "You can't climb these stairs."))
		return FALSE
	var/turf/start = get_turf(src)
	// Two people haul a heavy load up a gentle ramp, as slowly as a hoist.
	var/heavy = S.ramp_carries >= RAMP_HEAVY && pulling && needs_hoist(pulling) && ramp_haul_helper(src, pulling)
	if (heavy)
		visible_message(SPAN_NOTICE("[src] and [ramp_haul_helper(src, pulling)] start hauling \the [pulling] up \the [S]."), SPAN_NOTICE("You start hauling \the [pulling] up \the [S] with help."))
	if ((wait || heavy) && !do_after(src, heavy ? RAMP_HEAVY_TIME : STAIRS_CLIMB_TIME, S))
		return FALSE
	if (QDELETED(S) || get_turf(src) != start || stairs_destination(src, S) != destination)
		return FALSE
	stairs_check_load(src, destination, S)
	if (pulledby)
		pulledby.stop_pulling()
	stairs_moved_at = world.time
	if (!S.stairwell_top)
		stairs_refresh_top(S)
	var/obj/chair = ramp_takes_chair(src, S) ? buckled : null
	if (trench_climb_place(src, destination))
		if (chair && chair.loc != loc)
			chair.forceMove(loc)
		stairs_bring_load(src)
		level_change_ease(TRUE) // loft_storeys.dm: the camera eases in instead of cutting
		to_chat(src, SPAN_NOTICE(S.ramp_sections ? "You [chair ? "roll" : "walk"] up \the [S]." : "You climb up the stairs."))
		return TRUE
	return FALSE

// Clicking stairs, or the top of a ramp, you stand on or beside climbs them.
/obj/covers/attack_hand(mob/user)
	if ((stairs || ramp_sections) && ishuman(user) && Adjacent(user) && user.a_intent != I_HARM)
		var/mob/living/human/H = user
		var/ramp_why = ramp_sections ? ramp_problem(src) : null
		if (ramp_why)
			to_chat(H, SPAN_NOTICE(ramp_why))
		else
			H.climb_stairs(src)
		return
	return ..()

// Walking onto stairs the way they climb takes you up.
/// Moves H up the stairs on T when they walk onto them from OL facing the right way.
/proc/stairs_step_on(mob/living/human/H, turf/T, atom/OL)
	if (!H.client || H.stat || H.lying || H.buckled || !isturf(OL) || OL.z != T.z || world.time < H.stairs_moved_at + STAIRS_REPEAT_DELAY)
		return
	var/obj/covers/S = stairs_in(T)
	if (!S || !(get_dir(OL, T) & S.dir))
		return
	stairs_step_up_later(H, T, S)

// After the move that triggered it has finished.
/// Climbs H up stairs S just after the current step finishes.
/proc/stairs_step_up_later(mob/living/human/H, turf/T, obj/covers/S)
	set waitfor = FALSE
	sleep(0)
	if (H && H.loc == T && !QDELETED(S))
		H.climb_stairs(S, FALSE)

// Walking off an upper floor onto the open air over stairs steps down onto
// them instead of falling. Returns TRUE when it handled the move.
/// Returns TRUE when A lands softly on stairs in the turf below.
/proc/stairs_soft_descent(atom/movable/A, turf/below)
	var/obj/covers/route = (ishuman(A) && below) ? stairs_in(below) : null
	if (!route || below.density)
		return FALSE
	// The stairs are the footing, whatever they were built on (shallow water,
	// a floor over open air); only something solid on them stops the step down.
	for (var/atom/movable/M in below) // any storey: the stairs below are on another z-level
		if (M.density && !isliving(M))
			return FALSE
	var/mob/living/human/H = A
	if (H.lower_level_fall || !persistence_movement_allowed(H, below))
		return FALSE
	stairs_check_load(H, below, route)
	if (H.pulledby)
		H.pulledby.stop_pulling()
	H.stairs_moved_at = world.time
	if (!trench_climb_place(H, below) && H.loc != below)
		return FALSE
	stairs_bring_load(H)
	H.level_change_ease(FALSE) // loft_storeys.dm
	to_chat(H, SPAN_NOTICE(route.ramp_sections ? "You walk down \the [route]." : "You walk down the stairs."))
	return TRUE

//////// The top of the stairs, seen from above ////////

// The open air over stairs shows the top step and its rails, so from the floor
// above the safe way down reads apart from a plain drop. It is drawn over the
// view of the level below and under any floor or trapdoor laid over it, takes
// no clicks and is never saved: the stairs put it back when they load.
// Art: tests/sprites/create_stairwell_top.py.
/obj/effect/stairwell_top
	name = "top of the stairs"
	desc = "The top of a flight of stairs. Walk onto it to go down."
	icon = 'icons/obj/stairwell_top.dmi'
	icon_state = "stairwell_top"
	plane = FLOOR_PLANE
	layer = 1.97
	anchored = TRUE
	mouse_opacity = 0
	simulated = FALSE
	should_save = FALSE
	var/tmp/obj/covers/stairs = null // holder

/obj/effect/stairwell_top/Destroy()
	if (stairs && stairs.stairwell_top == src)
		stairs.stairwell_top = null
	stairs = null
	return ..()

/obj/covers/var/tmp/obj/effect/stairwell_top/stairwell_top = null // owned

// Puts the marker over stairs S, turned the way they climb, or takes it away
// when there is no level above them.
/// Refreshes the top end of stairs S on the level above.
/proc/stairs_refresh_top(obj/covers/S)
	if (!S || !S.stairs)
		return
	var/turf/T = get_turf(S)
	var/level = (T && !QDELETED(S)) ? multiz_level_above(T.z) : 0
	var/turf/well = level ? locate(T.x, T.y, level) : null
	var/obj/effect/stairwell_top/top = S.stairwell_top
	if (!well)
		if (top)
			qdel(top)
		return
	if (top && top.loc != well)
		qdel(top)
		top = null
	if (!top)
		top = new(well)
		top.stairs = S
		S.stairwell_top = top
	top.icon_state = lowertext(S.material) == "wood" ? "stairwell_top" : "stairwell_top_stone"
	top.set_dir(S.dir)

// After the stairs are placed and turned (a level above may load after them).
/// Refreshes the top of stairs S after a short delay.
/proc/stairs_refresh_top_later(obj/covers/S)
	set waitfor = FALSE
	sleep(1)
	if (S && !QDELETED(S))
		stairs_refresh_top(S)

/obj/covers/New()
	. = ..()
	if (stairs)
		stairs_refresh_top_later(src)

/obj/covers/set_dir(new_dir)
	. = ..()
	if (stairs && stairwell_top)
		stairs_refresh_top(src)

/obj/covers/Destroy()
	if (stairwell_top)
		qdel(stairwell_top)
		stairwell_top = null
	return ..()

#undef EDGE_CLIMB_DOWN_TIME
#undef EDGE_LADDER_PLACE_TIME
#undef EDGE_LADDER_REMOVE_TIME
#undef STAIRS_CLIMB_TIME
#undef STAIRS_REPEAT_DELAY
