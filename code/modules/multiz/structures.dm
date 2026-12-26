//////////////////////////////
//Contents: Ladders, Stairs.//
//////////////////////////////

/// Round start hook that pairs up ladders between levels.
/hook/roundstart/proc/assign_ladder_ids()

	var/list/top_ladders = list()
	var/list/bottom_ladders = list()

	for (var/obj/structure/multiz/ladder/ww2/ladder in ladder_list)
		if (ladder.istop)
			if (!top_ladders[ladder.area_id])
				top_ladders[ladder.area_id] = 0
			++top_ladders[ladder.area_id]
			ladder.ladder_id = "ww2-l-[ladder.area_id]-[top_ladders[ladder.area_id]]"
		else
			if (!bottom_ladders[ladder.area_id])
				bottom_ladders[ladder.area_id] = 0
			++bottom_ladders[ladder.area_id]
			ladder.ladder_id = "ww2-l-[ladder.area_id]-[bottom_ladders[ladder.area_id]]"

	for (var/obj/structure/multiz/ladder/ww2/ladder in ladder_list)
		ladder.set_target(ladder.find_target())
	return TRUE

/obj/structure/multiz
	needs_world_init = TRUE
	name = "ladder"
	density = FALSE
	opacity = FALSE
	anchored = TRUE
	icon = 'icons/obj/stairs.dmi'
	var/istop = TRUE
	var/obj/structure/multiz/target
	var/datum/lazy_ref/target_ref = null // saved form of target (set_target)
	not_movable = TRUE
	not_disassemblable = TRUE
	New()
		. = ..()
		for (var/obj/structure/multiz/M in loc) // any storey: a ladder or stairs holds the whole tile
			if (M != src)
				spawn(1)
					world.log << "##MAP_ERROR: Multiple [initial(name)] at ([x],[y],[z])"
					qdel(src)
				return .

	CanPass(obj/mover, turf/source, height, airflow)
		return airflow || !density

	proc/find_target()
		return

	// Stair/ladder pairs link across levels by design. The pair is saved as a
	// lazy reference (target_ref, core/core/datums/lazy_ref.dm), which restores the
	// exact paired object instead of re-deriving it from load order; target is
	// the live pointer it binds. Set target only through set_target().
	persistence_runtime_var(key)
		return key == "target" || ..()

	after_load()
		. = ..()
		if (target_ref)
			target_ref.bind(src, "target")
		else
			// Saved before lazy references: find the partner once both ends are in place.
			lazy_ref_after_world_load(src, "rederive_target")

	proc/rederive_target()
		if (target_ref || target)
			return
		var/obj/structure/multiz/found = find_target()
		if (!target && istype(found))
			set_target(found)

	proc/set_target(obj/structure/multiz/new_target)
		if (new_target != target || (new_target && !target_ref))
			if (target_ref)
				target_ref.unbind()
			target_ref = lazy_ref(new_target)
		target = new_target
		return new_target

	initialize()
		find_target()
/*
	attack_tk(mob/user)
		return*/

	attack_ghost(mob/user)
		. = ..()
		user.Move(get_turf(target))

	attackby(obj/item/C, mob/user)
		if (!istop && trapdoor_from_below(get_turf(src), user, C))
			return
		. = ..()
		attack_hand(user)
		return



////LADDER////

/obj/structure/multiz/ladder
	name = "ladder"
	desc = "A ladder.  You can climb it up and down."
	icon_state = "ladderdown"
	layer = 2.4 // below crates and tables

/obj/structure/multiz/ladder/New()
	..()
	ladder_list += src

/obj/structure/multiz/ladder/Destroy()
	if (target && istop)
		qdel(target)
	ladder_list -= src
	// Preserve the old registry-cleanup layer's ignored parent return value.
	..()

// The level a ladder or stair pair leads to, through the multiz helpers so a
// dug cave or an added building level counts (GetAbove/GetBelow read a
// connection bitfield that no map sets, so they never found a target).
/// Returns the turf on the connected level above or below this structure, or null.
/obj/structure/multiz/proc/paired_turf()
	var/level = istop ? multiz_level_below(z) : multiz_level_above(z)
	return level ? locate(x, y, level) : null

/obj/structure/multiz/ladder/find_target()
	var/turf/targetTurf = paired_turf()
	set_target(targetTurf ? locate(/obj/structure/multiz/ladder) in targetTurf : null) // any storey: the ladder's other end is on another z-level

/obj/structure/multiz/ladder/up
	icon_state = "ladderup"
	istop = FALSE

/obj/structure/multiz/ladder/attack_hand(var/mob/M)

	if (M.restrained())
		to_chat(M, "<span class='warning'>You can't use \the [src] while you're restrained.</span>")
		return

	if (ladder_refuses_load(M))
		return

	// A trapdoor over the ladder: shut, it is pushed on from below and
	// stops anyone climbing down from above.
	if (!istop && trapdoor_from_below(get_turf(src), M))
		return
	if (istop && trapdoor_shut_at(get_turf(src), storey_fitting))
		to_chat(M, SPAN_WARNING("\The [trapdoor_shut_at(get_turf(src), storey_fitting)] over \the [src] is shut."))
		return

	if (!target || !istype(target.loc, /turf))
		if (!istype(src, /obj/structure/multiz/ladder/ww2/tunneltop) && !istype(src, /obj/structure/multiz/ladder/ww2/tunnelbottom) && !istype(src, /obj/structure/multiz/ladder/ww2) && !istype(src, /obj/structure/multiz/ladder/ww2/up) && !istype(src, /obj/structure/multiz/ladder/ww2/stairsdown) && !istype(src, /obj/structure/multiz/ladder/ww2/stairsup))
			to_chat(M, "<span class='notice'>\The [src] is incomplete and can't be climbed.</span>")
			return

	M.visible_message(
		"<span class='notice'>\A [M] starts to climb [istop ? "down" : "up"] \a [src].</span>",
		"<span class='notice'>You start to climb [istop ? "down" : "up"] \the [src].</span>",
		"You hear the grunting and clanging of a metal ladder being used."
	)

	if (do_after(M, 10, src))
		if (ladder_refuses_load(M))
			return
		var/destination_z = istop ? multiz_level_below(M.z) : multiz_level_above(M.z)
		var/turf/destination = destination_z ? locate(src.x, src.y, destination_z) : null
		if (!destination || !persistence_movement_allowed(M, destination) || (M.pulling && !persistence_movement_allowed(M.pulling, destination)))
			return
		M.visible_message(
			"<span class='notice'>\A [M] climbs [istop ? "down" : "up"] \a [src].</span>",
			"<span class='notice'>You climb [istop ? "down" : "up"] \the [src].</span>",
			"You hear the grunting and clanging of a metal ladder being used."
		)
		playsound(loc, 'sound/effects/ladder.ogg', 50, TRUE, -1)
		// pulling/grabbing people with you
		// Move straight to the ladder's turf on the other level. Changing z first
		// and then writing x/y bypassed every movement hook, so the line-of-sight
		// renderer and lighting kept the climber's pre-ladder column.
		if (M.pulling != null)
			M.pulling.persistence_set_loc(destination)
		M.persistence_set_loc(destination)
		if (ishuman(M))
			var/mob/living/human/climber = M
			storey_ladder_arrived(climber, get_turf(climber)) // storey_cellars.dm: off a storey, or into the cellar a tunnel opens on
			climber.room_description_step() // room_descriptions.dm
		for (var/obj/item/I in M)
			I.update_light()
		return

/mob/living/human/var/laddervision = null
/mob/living/human/var/tmp/laddervision_origin_z = 0

/obj/structure/multiz/ladder/MouseDrop_T(atom/dropping, mob/living/human/user)
	if (!istype(user) || dropping != user || !user.client)
		return
	if (user.laddervision)
		user.update_laddervision(null)
		return
	if (!target)
		return

	var/obj/structure/multiz/ladder/view_target = target
	visible_message("<span class = 'notice'>[user] starts to look [target.laddervision_direction()] \the [src].</span>")
	if (do_after(user, 12, src))
		if (QDELETED(src) || QDELETED(user) || !user.client || user.laddervision || target != view_target || QDELETED(view_target))
			return
		user.update_laddervision(view_target)
		visible_message("<span class = 'notice'>[user] looks [user.laddervision_direction()] \the [src].</span>")

/// Makes this mob see through ladder, remembering the level it started on.
/mob/living/human/proc/update_laddervision(var/obj/structure/multiz/ladder/ladder)
	if (ladder && istype(ladder))
		laddervision = ladder
		laddervision_origin_z = z
		if (client)
			client.perspective = EYE_PERSPECTIVE
			client.eye = laddervision
	else if (!ladder && laddervision)
		var/owned_eye = client && client.eye == laddervision
		laddervision = null
		laddervision_origin_z = 0
		if (owned_eye)
			client.perspective = MOB_PERSPECTIVE
			client.eye = src

// Ladder preview belongs to this viewer on the floor where it began. Never
// reclaim a camera that a vehicle, an admin action or a new client took over.
/// Ends ladder vision when this mob moves levels or the ladder is gone.
/mob/living/human/proc/reconcile_laddervision()
	if (!laddervision)
		return
	var/obj/structure/multiz/ladder/peer = laddervision
	if (z != laddervision_origin_z || QDELETED(peer) || (client && client.eye != peer))
		update_laddervision(null)

/// Returns "up" for a top-end structure and "down" otherwise.
/obj/structure/multiz/proc/laddervision_direction()
	if (istop)
		return "up"
	else
		return "down"

/// Returns the direction (up or down) of the ladder this mob is looking through.
/mob/living/human/proc/laddervision_direction()
	if (!laddervision)
		return ""
	var/obj/structure/multiz/ladder = laddervision
	if (ladder.istop)
		return "up"
	return "down"

/* 1 Z LEVEL LADDERS - Kachnov */

/obj/structure/multiz/ladder/ww2
	var/ladder_id = null
	var/area_id = "defaultareaid"
	name = "ladder downward"
	desc = "A ladder.  You can climb down it but you'll have to look closer to see more."

/obj/structure/multiz/ladder/ww2/stairsdown
	icon_state = "rampbottom"
	name = "stairs down"
	desc = "A stairway leading downward. You'll have to look closer to see more."

/obj/structure/multiz/ladder/ww2/Crossed(var/atom/movable/AM)
	if (find_target() && istop && !storey_spared_opening(AM, storey_fitting))
		if (!AM.pulledby && isitem(AM) && !istype(AM, /obj/item/projectile))
			var/obj/item/I = AM
			if (I.w_class <= ITEM_SIZE_SMALL) // fixes maxim bug and probably some others - Kachnov
				if (!multiz_level_below(I.z) || !I.persistence_set_z(multiz_level_below(I.z)))
					return
				visible_message("\The [I] falls down the ladder.")
		else if (!AM.pulledby && istype(AM, /obj/structure/closet))
			visible_message("\The [AM] falls down the ladder.")
			if (!multiz_level_below(AM.z) || !AM.persistence_set_z(multiz_level_below(AM.z)))
				return

/obj/structure/multiz/ladder/ww2/find_target()
	for (var/obj/structure/multiz/ladder/ww2/ladder in ladder_list)
		if (ladder_id == ladder.ladder_id && ladder != src)
			return ladder

/obj/structure/multiz/ladder/ww2/ex_act(severity)
	return

/obj/structure/multiz/ladder/ww2/up
	icon_state = "ladderup"
	istop = FALSE
	name = "ladder upward"
	desc = "A ladder.  You can climb up it but you'll have to look closer to see more."

/obj/structure/multiz/ladder/ww2/up/manhole
	icon_state = "ladderup"
	istop = FALSE
	name = "ladder upwards"
	desc = "A ladder. Leads upwards to a heavy cover."

/obj/structure/multiz/ladder/ww2/up/manhole/chech/attack_hand(var/mob/M)
	if (istype(M, /mob/living/human))
		var/mob/living/human/H = M
		if (H.faction_text != "CHECHEN")
			to_chat(H, "You can't figure out the hatch!")
			return
		else
			..()
	else
		..()

/obj/structure/multiz/ladder/ww2/manhole
	icon_state = "manhole"
	istop = TRUE
	name = "manhole cover"
	desc = "A heavy cover bars access to an underground tunnel."

/obj/structure/multiz/ladder/ww2/manhole/chech/attack_hand(var/mob/M)
	if (istype(M, /mob/living/human))
		var/mob/living/human/H = M
		if (H.faction_text != "CHECHEN")
			to_chat(H, "You can't figure out the hatch!")
			return
		else
			..()
	else
		..()

/obj/structure/multiz/ladder/ww2/stairsup
	icon_state = "rampup"
	name = "stairs up"
	istop = FALSE
	desc = "A stairway leading upward.  You'll have to look closer to see more."

/obj/structure/multiz/ladder/ww2/Destroy()
	if (target && istop)
		qdel(target)
	return ..()

/obj/structure/multiz/ladder/ww2/tunneltop
	name = "tunnel entrance"
	desc = "A hole dug in the floor, leads to an underground tunnel."
	icon_state = "hole_top"
	istop = TRUE
	var/filled = 0

/obj/structure/multiz/ladder/ww2/tunneltop/vietcong
	icon_state = "pine_closed"
	name = "bush"
	desc = "A hole is dug underneath and leads underground."

/obj/structure/multiz/ladder/ww2/tunneltop/vietcong/attack_hand(var/mob/M)
	if (istype(M, /mob/living/human))
		var/mob/living/human/H = M
		if (H.faction_text != "VIETNAMESE" && H.original_job_title != "USA Commando" && H.faction_text != "JAPANESE")
			to_chat(H, "This tunnel is too small for you!")
			return
		else
			..()
	else
		..()

/obj/structure/multiz/ladder/ww2/tunneltop/retreat
	icon_state = "pine_closed"
	name = "bush"
	desc = "A hole is dug underneath and leads underground."
/obj/structure/multiz/ladder/ww2/tunneltop/retreat/attack_hand(var/mob/M)
	if (istype(M, /mob/living/human))
		var/mob/living/human/H = M
		if (H.faction_text != "CHINESE")
			to_chat(H, "This tunnel is too small for you!")
			return
		else
			..()
	else
		..()

/obj/structure/multiz/ladder/ww2/tunnelbottom
	name = "tunnel exit"
	desc = "A makeshift stairway, leads to the surface."
	icon_state = "hole_bottom"
	istop = FALSE

/obj/structure/multiz/ladder/ww2/tunnelbottom/vietcong/attack_hand(var/mob/M)
	if (istype(M, /mob/living/human))
		var/mob/living/human/H = M
		if (H.faction_text != "VIETNAMESE" && H.original_job_title != "USA Commando" && H.faction_text != "JAPANESE")
			to_chat(H, "This tunnel is too small for you!")
			return
		else
			..()
	else
		..()

/obj/structure/multiz/ladder/ww2/tunnelbottom/retreat/attack_hand(var/mob/M)
	if (istype(M, /mob/living/human))
		var/mob/living/human/H = M
		if (H.faction_text != "CHINESE")
			to_chat(H, "This tunnel is too small for you!")
			return
		else
			..()
	else
		..()


/obj/structure/multiz/ladder/ww2/teleporter
	name = "ladder downwards"
	desc = "A ladder.  You can climb down it but you'll have to look closer to see more."
	icon_state = "ladderdown"
	layer = 2.4 // below crates and tables
/obj/structure/multiz/ladder/ww2/teleporter/up
	icon_state = "ladderup"
	istop = FALSE
	name = "ladder upwards"
	desc = "A ladder.  You can climb up it but you'll have to look closer to see more."
/obj/structure/multiz/ladder/ww2/teleporter/New()
	..()
	spawn(100)
		for (var/obj/structure/multiz/ladder/ww2/teleporter/ladder in world)
			if (!(ladder in ladder_list))
				ladder_list += ladder
			if (!(src in ladder_list))
				ladder_list += src
			if (area_id == ladder.area_id && ladder != src)
				set_target(ladder)
				continue
/obj/structure/multiz/ladder/ww2/teleporter/find_target()
	for (var/obj/structure/multiz/ladder/ww2/teleporter/ladder in ladder_list)
		if (area_id == ladder.area_id && ladder != src && ((ladder.istop && !src.istop) || (!ladder.istop && src.istop)))
			return ladder
	return FALSE
/obj/structure/multiz/ladder/ww2/teleporter/Crossed(var/atom/movable/AM)
	if (target && istop && !storey_spared_opening(AM, storey_fitting))
		if (!AM.pulledby && isitem(AM) && !istype(AM, /obj/item/projectile))
			var/obj/item/I = AM
			if (I.w_class <= 2.0) // fixes maxim bug and probably some others - Kachnov
				if (!I.persistence_set_loc(target.loc))
					return
				visible_message("\The [I] falls down the ladder.")
		else if (!AM.pulledby && istype(AM, /obj/structure/closet))
			visible_message("\The [AM] falls down the ladder.")
			AM.persistence_set_loc(target.loc)
/obj/structure/multiz/ladder/ww2/teleporter/attack_hand(var/mob/M)

	if (M.restrained())
		to_chat(M, "<span class='warning'>You can't use \the [src] while you're restrained.</span>")
		return

	if (ladder_refuses_load(M))
		return

	if (!target || !istype(target.loc, /turf))
		if (!istype(src, /obj/structure/multiz/ladder/ww2/tunneltop) && !istype(src, /obj/structure/multiz/ladder/ww2/tunnelbottom) && !istype(src, /obj/structure/multiz/ladder/ww2) && !istype(src, /obj/structure/multiz/ladder/ww2/up) && !istype(src, /obj/structure/multiz/ladder/ww2/stairsdown) && !istype(src, /obj/structure/multiz/ladder/ww2/stairsup))
			to_chat(M, "<span class='notice'>\The [src] is incomplete and can't be climbed.</span>")
			return

	M.visible_message(
		"<span class='notice'>\A [M] starts to climb [istop ? "down" : "up"] \a [src].</span>",
		"<span class='notice'>You start to climb [istop ? "down" : "up"] \the [src].</span>",
		"You hear the grunting and clanging of a metal ladder being used."
	)

	if (do_after(M, 10, src))
		if (ladder_refuses_load(M))
			return
		if (!target || !target.loc || !persistence_movement_allowed(M, target.loc) || (M.pulling && !persistence_movement_allowed(M.pulling, target.loc)))
			return
		playsound(loc, 'sound/effects/ladder.ogg', 50, TRUE, -1)
		// pulling/grabbing people with you
		if (M.pulling != null)
			M.pulling.persistence_set_loc(target.loc)
		M.persistence_set_loc(target.loc)
		if (ishuman(M))
			var/mob/living/human/climber = M
			storey_ladder_arrived(climber, get_turf(climber)) // storey_cellars.dm: off a storey, or into the cellar a tunnel opens on
			climber.room_description_step() // room_descriptions.dm
		M.visible_message(
			"<span class='notice'>\A [M] climbs [istop ? "down" : "up"] \a [src].</span>",
			"<span class='notice'>You climb [istop ? "down" : "up"] \the [src].</span>",
			"You hear the grunting and clanging of a metal ladder being used."
		)
		return

/obj/structure/multiz/ladder/ww2/teleporter/one
	area_id = "1"
/obj/structure/multiz/ladder/ww2/teleporter/up/one
	area_id = "1"
/obj/structure/multiz/ladder/ww2/teleporter/two
	area_id = "2"
/obj/structure/multiz/ladder/ww2/teleporter/up/two
	area_id = "2"
/obj/structure/multiz/ladder/ww2/teleporter/three
	area_id = "3"
/obj/structure/multiz/ladder/ww2/teleporter/up/three
	area_id = "3"
/obj/structure/multiz/ladder/ww2/teleporter/four
	area_id = "4"
/obj/structure/multiz/ladder/ww2/teleporter/up/four
	area_id = "4"
/obj/structure/multiz/ladder/ww2/teleporter/five
	area_id = "5"
/obj/structure/multiz/ladder/ww2/teleporter/up/five
	area_id = "5"


// Dirt piles thrown into a tunnel entrance fill it; four close it for good.
#define TUNNEL_FILL_PILES 4
#define TUNNEL_FILL_TIME 20
/obj/structure/multiz/ladder/ww2/tunneltop/attackby(obj/item/I as obj, mob/user as mob)
	if (istype(I, /obj/item/weapon/barrier) && !istype(I, /obj/item/weapon/barrier/sandbag))
		if (!Adjacent(user) || user.stat || user.restrained() || persistence_save_in_progress)
			return
		var/delay = TUNNEL_FILL_TIME
		if (ishuman(user))
			var/mob/living/human/H = user
			delay /= max(0.1, H.getStatCoeff("strength"))
		if (!do_after(user, delay, src) || QDELETED(src) || QDELETED(I) || user.get_active_hand() != I || !Adjacent(user) || persistence_save_in_progress)
			return
		user.visible_message("[user] throws the dirt into \the [src].", "You throw the dirt into \the [src].")
		filled++
		qdel(I)
		if (filled < TUNNEL_FILL_PILES)
			to_chat(user, SPAN_NOTICE("[TUNNEL_FILL_PILES - filled] more pile\s of dirt will fill it."))
			return
		visible_message("The hole gets covered.")
		tunnel_filled(user)
		for (var/obj/structure/multiz/ladder/ww2/tunnelbottom/TB in locate(src.x, src.y, multiz_level_below(src.z)))
			qdel(TB)
		log_game("[key_name(user)] filled in [src] at [x],[y],[z]")
		qdel(src)
	else
		..()

// Fill progress survives a save, so a half-filled hole stays half filled.
/obj/structure/multiz/ladder/ww2/tunneltop/get_saved_vars()
	. = ..()
	. |= list("filled")

// Called just before a filled entrance is deleted.
/// Hook called when user fills in the tunnel. Does nothing by default.
/obj/structure/multiz/ladder/ww2/tunneltop/proc/tunnel_filled(mob/user)
	return

/obj/structure/multiz/ladder/ww2/tunneltop/examine(mob/user, distance = -1)
	..(user, distance)
	if (filled > 0)
		to_chat(user, SPAN_NOTICE("It is partly filled with dirt. [TUNNEL_FILL_PILES - filled] more pile\s will close it."))
#undef TUNNEL_FILL_PILES
#undef TUNNEL_FILL_TIME
/obj/structure/multiz/stairs
	name = "stairs"
	icon_state = "rampup"
	layer = 2.4

/obj/structure/multiz/stairs_wood
	name = "wood stairs"
	icon_state = "wood2_stairs"
	layer = 2.4


/////////////////Active/////////////////
/obj/structure/multiz/stairs/enter
	icon_state = "ramptop"

/obj/structure/multiz/stairs/enter/bottom
	icon_state = "rampbottom"
	istop = FALSE

/obj/structure/multiz/stairs/active
	density = TRUE

/obj/structure/multiz/stairs/active/find_target()
	var/turf/targetTurf = paired_turf()
	set_target(targetTurf ? locate(/obj/structure/multiz/stairs/enter) in targetTurf : null) // any storey: the stairs' other end is on another z-level

/obj/structure/multiz/stairs/active/Bumped(var/atom/movable/M)
	if (isnull(M))
		return

	if (ismob(M) && usr.client)
		usr.client.moving = TRUE
		usr.Move(get_turf(target))
		usr.client.moving = FALSE
	else
		M.Move(get_turf(target))
/obj/structure/stairs
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/stairs/active/attack_hand(mob/user)
	. = ..()
	if (Adjacent(user))
		Bumped(user)

/obj/structure/multiz/stairs/active/bottom
	icon_state = "rampdark"
	istop = FALSE

/obj/structure/multiz/stairs/active/bottom/Bumped(var/atom/movable/M)
	//If on bottom, only let them go up stairs if they've moved to the entry tile first.
	if (!locate(/obj/structure/multiz/stairs/enter) in M.loc)
		return
	return ..()
