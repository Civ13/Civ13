// Player-dug shafts are holes, not free ladders. Mapped tunnel pairs are unchanged.
/obj/structure/multiz/ladder/ww2/tunneltop/pit
	name = "dug hole"
	desc = "An open shaft. Leaves can disguise it. From below, face a solid rim and use Climb Up."
	var/leaf_covered = FALSE

/obj/structure/multiz/ladder/ww2/tunneltop/pit/New()
	..()
	ladder_list -= src // Unpaired pits must not shift mapped ladder numbering.

/obj/structure/multiz/ladder/ww2/tunneltop/pit/get_saved_vars()
	. = ..()
	. |= list("leaf_covered")

/obj/structure/multiz/ladder/ww2/tunneltop/pit/find_target()
	target = null
	return null // No automatically created lower ladder or inferred map pair.

/obj/structure/multiz/ladder/ww2/tunneltop/pit/update_icon()
	icon = initial(icon)
	icon_state = initial(icon_state)
	name = initial(name)
	if (leaf_covered)
		icon = 'icons/obj/items.dmi'
		icon_state = "punji2"
		name = "leaves"

/// Returns the clear turf at the bottom of this pit, or null if there is none.
/obj/structure/multiz/ladder/ww2/tunneltop/pit/proc/landing()
	var/level = multiz_level_below(z)
	var/turf/T = level ? locate(x, y, level) : null
	return ledge_landing_clear(T, TRUE) ? T : null

/obj/structure/multiz/ladder/ww2/tunneltop/pit/attackby(obj/item/I, mob/user)
	if (!istype(I, /obj/item/stack/material/leaf))
		return ..()
	var/obj/item/stack/material/leaf/leaves = I
	if (leaf_covered || !Adjacent(user) || user.stat || user.restrained() || user.get_active_hand() != leaves || !leaves.can_use(5) || persistence_save_in_progress)
		return
	to_chat(user, SPAN_NOTICE("You start covering the hole with leaves."))
	if (!do_after(user, 30, src))
		return
	if (QDELETED(src) || QDELETED(leaves) || leaf_covered || !Adjacent(user) || user.stat || user.restrained() || user.get_active_hand() != leaves || persistence_save_in_progress || !leaves.use(5))
		return
	leaf_covered = TRUE
	update_icon()
	to_chat(user, SPAN_NOTICE("You disguise the hole. The leaves will not support anyone's weight."))

/obj/structure/multiz/ladder/ww2/tunneltop/pit/attack_hand(mob/user)
	if (!isliving(user) || !isturf(user.loc) || !Adjacent(user) || user.stat || user.restrained())
		return
	if (leaf_covered)
		if (persistence_save_in_progress)
			return
		leaf_covered = FALSE
		update_icon()
		to_chat(user, SPAN_NOTICE("You brush the leaves aside, revealing the hole."))
		return
	if (!user.may_do_after)
		return // at it already, or at something else
	to_chat(user, SPAN_NOTICE("You start lowering yourself into the hole."))
	var/mob/living/human/H = ishuman(user) ? user : null
	var/datum/storey_climb/by_hand/climb = H?.hand_climb(get_dir(user, src), FALSE, 20, kind = HAND_CLIMB_LEVEL)
	if (!do_after(user, 20, src) || QDELETED(src) || !Adjacent(user) || user.stat || user.restrained() || user.pulling || user.pulledby || user.buckled)
		H?.hand_climb_back(climb)
		return
	var/turf/T = landing()
	if (!T || !persistence_movement_allowed(user, T))
		H?.hand_climb_back(climb)
	else
		trench_climb_place(user, T, climb)

/obj/structure/multiz/ladder/ww2/tunneltop/pit/Crossed(atom/movable/A)
	// Crossed follows existing traps' collision semantics. Never call the ladder
	// parent, which would perform a second cross-level move for items.
	var/mob/living/L = A
	if (!istype(L) || !isturf(L.loc) || L.z != z || L.anchored || L.buckled || persistence_save_in_progress || storey_spared_opening(L, storey_fitting))
		return
	var/turf/T = landing()
	if (!T || !persistence_movement_allowed(A, T))
		return
	// A pull link must not bridge the pit: the faller lets go and is let go.
	if (L.pulledby)
		L.pulledby.stop_pulling()
	if (L.pulling)
		L.stop_pulling()
	if (trench_climb_place(L, T))
		canopy_fall_impact(T, storey_top_floor(T), L)
		leaf_covered = FALSE
		update_icon()
		A.visible_message(SPAN_WARNING("[A] falls into the hole!"))
		L.Stun(3)
		L.adjustBruteLoss(10)

// A deliberately conservative landing test: do not bypass doors, border
// barriers, occupied cells, deep water or lava, unsupported air, or another
// dug shaft. Shallow water you can wade in, and a floor built over any water,
// are footing.
/// Returns TRUE when turf T is a clear place to land after climbing, optionally allowing occupants.
// past_railings: a railing along the tile's edge still leaves the tile to stand on.
/proc/ledge_landing_clear(turf/T, allow_occupants = FALSE, past_railings = FALSE)
	if (!T || T.density || istype(T, /turf/floor/dirt/underground) || istype(T, /turf/floor/lava))
		return FALSE
	if (locate(/obj/structure/multiz/ladder/ww2/tunneltop/pit) in T) // any storey: a pit holds the whole tile
		return FALSE
	var/supported = !building_open_turf(T) || trapdoor_shut_at(T)
	var/floored = FALSE
	for (var/atom/movable/A in storey_contents_at(T, 0))
		if (allow_occupants && isliving(A))
			continue // A victim at the bottom must not disable the pit.
		if (past_railings && istype(A, /obj/structure/railing))
			continue
		if (A.density || isliving(A))
			return FALSE
		if (istype(A, /obj/covers))
			var/obj/covers/C = A
			if (C.wall || C.incomplete)
				return FALSE
			supported = TRUE
			floored = TRUE
	if (istype(T, /turf/floor/beach/water/deep) && !floored)
		return FALSE
	return supported

/// Returns TRUE when H is able to climb a ledge right now.
/proc/ledge_climber_ready(mob/living/human/H)
	return istype(H) && !ledge_climber_problem(H)

// Why a climber cannot climb right now, or null. Each refusal names its cause
// so a player stuck in a hole knows what to change.
/// Returns the reason H cannot climb a ledge right now, or null if they can.
/proc/ledge_climber_problem(mob/living/human/H)
	if (!istype(H) || !isturf(H.loc) || H.stat)
		return "You can't climb right now."
	if (H.lying || H.restrained() || H.buckled)
		return "You can't climb while lying down, restrained or buckled."
	if (H.pulling || H.pulledby)
		return "You can't climb while pulling something or being pulled."
	if (!H.has_empty_hand())
		return "You need a free hand to climb."
	if (persistence_save_in_progress)
		return "You can't climb while the world is saving."
	return null

// The upper turf a climb from H toward direction lands on, or null. When it is
// null and why is a list, why[1] says what stopped the climb. With
// terrain_only, only the ground is checked, not whether H can climb right now.
/// Returns the turf H would reach by climbing the ledge in direction, or null. Fills why with the reason.
/proc/ledge_climb_destination(mob/living/human/H, direction, list/why, terrain_only = FALSE)
	. = null
	var/problem = terrain_only ? null : ledge_climber_problem(H)
	if (!problem && !(direction in list(NORTH, SOUTH, EAST, WEST)))
		problem = "Face straight toward the wall or rim you want to climb."
	if (!problem)
		var/turf/here = get_turf(H)
		var/level = multiz_level_above(here.z)
		if (here && canopy_at_storey(here, storey_of_own(H)))
			problem = "There is a canopy over you. Climb where the sky is open."
		var/turf/overhead = level ? locate(here.x, here.y, level) : null
		var/obj/structure/multiz/ladder/ww2/tunneltop/pit/shaft = overhead ? locate() in overhead : null // any storey: the shaft above is on another z-level
		if (!problem)
			if (!overhead || overhead.density)
				problem = "There is nothing above you to climb up to."
			else if (!shaft && !building_open_turf(overhead))
				problem = "There is a solid ceiling over you. Stand right under the opening." // No climbing through a solid ceiling.
			else if (trapdoor_shut_at(overhead))
				problem = "A shut trapdoor is in the way above you."
			else
				for (var/atom/movable/A in overhead) // any storey: the shaft above is on another z-level
					if (A != shaft && (A.density || istype(A, /obj/covers)))
						problem = "Something above is blocking the opening."
						break
		var/turf/wall_turf = problem ? null : get_step(here, direction)
		if (!problem)
			var/wall = wall_turf && (wall_turf.density || istype(wall_turf, /turf/floor/dirt/underground))
			if (wall_turf)
				for (var/obj/covers/C in wall_turf)
					if (C.wall && !C.incomplete && C.health > 0)
						wall = TRUE
			// A dug shaft has an earthen rim even if its cave cell opens into a room.
			if (!wall_turf || (!wall && !shaft))
				problem = "There is no wall in front of you to climb."
		if (!problem)
			var/turf/destination = locate(wall_turf.x, wall_turf.y, level)
			if (!ledge_landing_clear(destination))
				problem = "The ground above on that side is not clear, solid footing. Try another side."
			else if ((map && map.check_caribbean_block(H, destination)) || !persistence_movement_allowed(H, destination))
				problem = "You can't climb up there right now."
			else
				return destination
	if (islist(why))
		why.Cut()
		why += problem

// Cardinal directions to try for a facing: the facing itself, or both halves
// of a diagonal (free movement often leaves a body facing diagonally).
/// Returns the directions in which a mob facing facing may try to climb a ledge.
/proc/ledge_climb_directions(facing)
	if (facing in list(NORTH, SOUTH, EAST, WEST))
		return list(facing)
	. = list()
	if (facing & (NORTH|SOUTH))
		. += facing & (NORTH|SOUTH)
	if (facing & (EAST|WEST))
		. += facing & (EAST|WEST)

/// Climbs the wall or dug hole rim you face to the floor above, or climbs the stairs you stand on.
/mob/living/human/verb/climb_up_ledge()
	set name = "Climb Up"
	set category = "IC"
	set desc = "Face a wall or the rim of a dug hole and climb to the floor above. Keep a hand free. On stairs, climbs the stairs."
	// Hanging from an edge: pull up onto it (gap_jump.dm).
	if (edge_hang_from)
		edge_hang_climb()
		return
	var/obj/covers/stairs = stairs_in(get_turf(src))
	if (stairs)
		climb_stairs(stairs)
		return
	var/list/directions = ledge_climb_directions(dir)
	// Onto the storey over a wall (multiz/storey_levels_retired.dm).
	if (storey_ledge_climb_applies(src))
		for (var/direction in directions)
			if (storey_ledge_destination(src, direction))
				storey_wall_climb(direction)
				return
		storey_wall_climb(directions.len ? directions[1] : dir)
		return
	for (var/direction in directions)
		if (ledge_climb_destination(src, direction))
			climb_ledge(direction)
			return
	climb_ledge(directions.len ? directions[1] : dir)

// Shared by the Climb Up verb and an empty-handed grab-intent click on the wall
// or rim, so both take the same checks, wait and placement.
/// Climbs this mob up the ledge in direction, if possible.
/mob/living/human/proc/climb_ledge(direction)
	var/turf/start = get_turf(src)
	var/list/why = list()
	var/turf/destination = ledge_climb_destination(src, direction, why)
	if (!destination)
		to_chat(src, SPAN_WARNING(why.len && why[1] ? why[1] : "You can't climb up here."))
		return FALSE
	if (!may_do_after)
		return FALSE // at it already, or at something else
	if (dir != direction)
		set_dir(direction)
	visible_message(SPAN_NOTICE("[src] starts climbing toward the ledge above."))
	var/datum/storey_climb/by_hand/climb = hand_climb(direction, TRUE, 30, kind = HAND_CLIMB_LEVEL)
	// Re-resolve terrain and actor admission after the interruptible wait.
	if (!do_after(src, 30, start) || get_turf(src) != start || dir != direction || ledge_climb_destination(src, direction) != destination)
		hand_climb_back(climb)
		return FALSE
	if (trench_climb_place(src, destination, climb))
		visible_message(SPAN_NOTICE("[src] climbs onto the ledge."))
		return TRUE
	return FALSE

// Grab intent with an empty hand on a wall or hole rim next to you climbs it,
// exactly as Climb Up would. Returns TRUE only when it took over the click;
// otherwise the click falls through to the normal attack_hand().
/// Climbs a ledge A when clicked with grab intent and an empty hand. Returns TRUE if it did.
/mob/living/human/proc/grab_climb_ledge(atom/A)
	if (a_intent != I_GRAB || get_active_hand())
		return FALSE
	var/turf/target = get_turf(A)
	if (!target || (A != target && !istype(A, /obj/covers) && !istype(A, /obj/structure/loft)))
		return FALSE
	var/turf/here = get_turf(src)
	if (!here || target.z != here.z)
		return FALSE
	var/direction = get_dir(here, target)
	if (!(direction in list(NORTH, SOUTH, EAST, WEST)) || get_step(here, direction) != target)
		return FALSE
	if (storey_ledge_climb_applies(src)) // multiz/storey_levels_retired.dm
		if (!storey_ledge_destination(src, direction))
			return FALSE
		storey_wall_climb(direction)
		return TRUE
	if (istype(A, /obj/structure/loft))
		return FALSE
	if (!ledge_climb_destination(src, direction) && !ledge_under_shaft(src))
		return FALSE // Not climbable and not in a hole: an ordinary wall click.
	climb_ledge(direction) // In a hole this explains a refusal.
	return TRUE

// True when a dug hole opens directly over H.
/// Returns TRUE when H stands under a pit shaft that leads to the level above.
/proc/ledge_under_shaft(mob/living/human/H)
	var/turf/here = get_turf(H)
	var/level = here ? multiz_level_above(here.z) : 0
	var/turf/overhead = level ? locate(here.x, here.y, level) : null
	return overhead && (locate(/obj/structure/multiz/ladder/ww2/tunneltop/pit) in overhead) // any storey: the shaft above is on another z-level
