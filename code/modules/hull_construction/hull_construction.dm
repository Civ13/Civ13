// ============================================================
// Hull construction: lattice, plating, girders and staged walls
// ------------------------------------------------------------
// Station engineers grow and rebuild a station tile by tile, one stage at a
// time, the way SS13 walls are built (tg is the reference; the stages are
// our own):
//
//   vacuum   -1 metal rod->      lattice (a handhold on a spacewalk)
//   lattice  -1 steel sheet->    plating            (crowbar pries it back up)
//   plating  -2 steel sheets->   girder             (wrench takes it apart)
//   girder   -2 steel sheets->   hull wall
//   hull wall: wrench loosens the panel bolts, a welder then cuts the
//            seams and leaves the girder (a welder on a tight wall repairs it)
//   hull wall -4 metal rods->    reinforced hull wall
//   reinforced: screwdriver backs out the support bolts, a welder cuts the
//            cover plate, a crowbar pries it off and leaves a hull wall
//
// Every wall or floor change goes through ChangeTurf, so the room
// compartments around it (compartments.dm) are found again and the air
// follows. Building and prying up plating only works where open space lies
// under the station (open_space_eva(), orbit_eva.dm).
// ============================================================

#define HULL_ICON 'icons/obj/structures/hull_construction.dmi'
#define HULL_STAGE_TIGHT 0
#define HULL_STAGE_LOOSE 1
#define HULL_STAGE_CUT 2
#define HULL_CONTACT_BLAST 200 // damage a blast right beside a hull wall does: all of a plain one, half of a reinforced one
#define HULL_FALL_TIME 3

// ---------------------------------------------------------------- helpers

/// Uses amount from stack S in user's hand after a do_after of delay on target. Returns TRUE when the stage may be built.
/proc/hull_build_step(mob/user, obj/item/stack/S, amount, delay, atom/target, start_message)
	if (!istype(S) || !S.can_use(amount))
		to_chat(user, SPAN_WARNING("You need [amount] [S ? S.singular_name : "pieces"]\s for that."))
		return FALSE
	to_chat(user, SPAN_NOTICE(start_message))
	if (!do_after(user, delay, target))
		return FALSE
	if (QDELETED(S) || !S.use(amount))
		return FALSE
	return TRUE

/// Returns TRUE when W can weld.
/proc/hull_welder_ready(obj/item/W, mob/user)
	return is_tool(W, TOOL_WELDER)

// Hull work changes the turf itself, which is the ground storey's tile. On a
// storey above or below it would rebuild the wrong level, so it is refused.
/// Returns TRUE when user stands on the ground storey, where hull work is possible; tells them otherwise.
/proc/hull_on_ground(mob/user)
	if (user && storey_of(user))
		to_chat(user, SPAN_WARNING("Hull work only reaches the ground storey from here."))
		return FALSE
	return TRUE

/// Returns TRUE when a girder or wall could stand on turf T: nothing dense in the way.
/proc/hull_tile_clear(turf/T)
	if (!T || T.density)
		return FALSE
	for (var/atom/movable/A in storey_contents_at(T, 0))
		if (A.density)
			return FALSE
	return TRUE

// ---------------------------------------------------------------- lattice

/obj/structure/hull_lattice
	name = "lattice"
	desc = "A frame of steel rods over open space. Good to hold on a spacewalk, and the start of a new floor."
	icon = HULL_ICON
	icon_state = "lattice"
	anchored = TRUE
	density = FALSE
	layer = TURF_LAYER + 0.05
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/hull_lattice/attackby(obj/item/W, mob/user)
	if (!hull_on_ground(user))
		return ..()
	if (istype(W, /obj/item/stack/material/steel))
		if (hull_build_step(user, W, 1, 15, src, "You start laying plating on \the [src]..."))
			user.visible_message(SPAN_NOTICE("[user] lays plating over \the [src]."), SPAN_NOTICE("You lay plating over \the [src]."))
			hull_lay_plating()
		return
	if (is_tool(W, TOOL_WIRECUTTER) || is_tool(W, TOOL_WELDER))
		to_chat(user, SPAN_NOTICE("You start cutting \the [src] loose..."))
		if (do_after(user, 20, src))
			new /obj/item/stack/rods(get_turf(src))
			user.visible_message(SPAN_NOTICE("[user] cuts \the [src] loose."), SPAN_NOTICE("You cut \the [src] loose."))
			qdel(src)
		return
	..()

/// Covers this lattice with plating. Returns the new floor.
/obj/structure/hull_lattice/proc/hull_lay_plating()
	var/turf/T = get_turf(src)
	qdel(src)
	return T.ChangeTurf(/turf/floor/plating)

/turf/floor/space/orbit/attackby(obj/item/W, mob/user)
	if (!hull_on_ground(user))
		return ..()
	if (istype(W, /obj/item/stack/rods) && !(locate(/obj/structure/hull_lattice) in src))
		if (hull_build_step(user, W, 1, 10, src, "You start fixing a lattice in place..."))
			new /obj/structure/hull_lattice(src)
			user.visible_message(SPAN_NOTICE("[user] fixes a lattice in place."), SPAN_NOTICE("You fix a lattice in place."))
		return
	return ..()

// ---------------------------------------------------------------- plating

/turf/floor/plating/attackby(obj/item/C, mob/user)
	if (!hull_on_ground(user))
		return ..()
	if (istype(C, /obj/item/stack/material/steel) && hull_tile_clear(src))
		if (hull_build_step(user, C, 2, 20, src, "You start setting up a girder..."))
			if (hull_raise_girder())
				user.visible_message(SPAN_NOTICE("[user] sets up a girder."), SPAN_NOTICE("You set up a girder."))
		return
	if (is_tool(C, TOOL_CROWBAR) && open_space_eva() && !(locate(/obj/structure) in src) && !(locate(/mob/living) in src))
		to_chat(user, SPAN_NOTICE("You start prying up the plating..."))
		if (do_after(user, 30, src) && !(locate(/obj/structure) in src))
			hull_pry_plating()
			user.visible_message(SPAN_WARNING("[user] pries up the plating, leaving bare lattice."), SPAN_NOTICE("You pry up the plating, leaving bare lattice."))
		return
	return ..()

/// Stands a girder on this plating. Returns the girder, or null when something is in the way.
/turf/floor/plating/proc/hull_raise_girder()
	if (!hull_tile_clear(src))
		return null
	return new /obj/structure/hull_girder(src)

/// Pries this plating up into bare lattice over vacuum and returns the steel. Returns the vacuum turf.
/turf/floor/plating/proc/hull_pry_plating()
	new /obj/item/stack/material/steel(src)
	var/turf/T = ChangeTurf(/turf/floor/space/orbit)
	new /obj/structure/hull_lattice(T)
	return T

// ---------------------------------------------------------------- girder

/obj/structure/hull_girder
	name = "girder"
	desc = "A bare steel wall frame. Two steel sheets close it into a wall; a wrench takes it apart."
	icon = HULL_ICON
	icon_state = "girder"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/hull_girder/attackby(obj/item/W, mob/user)
	if (!hull_on_ground(user))
		return ..()
	if (istype(W, /obj/item/stack/material/steel))
		if (hull_build_step(user, W, 2, 30, src, "You start plating \the [src]..."))
			user.visible_message(SPAN_NOTICE("[user] plates \the [src] into a wall."), SPAN_NOTICE("You plate \the [src] into a wall."))
			hull_plate_wall()
		return
	if (is_tool(W, TOOL_WRENCH))
		to_chat(user, SPAN_NOTICE("You start taking \the [src] apart..."))
		if (do_after(user, 20, src))
			user.visible_message(SPAN_NOTICE("[user] takes \the [src] apart."), SPAN_NOTICE("You take \the [src] apart."))
			hull_take_apart()
		return
	..()

/// Closes this girder into a hull wall. Returns the wall.
/obj/structure/hull_girder/proc/hull_plate_wall()
	var/turf/T = get_turf(src)
	qdel(src)
	return T.ChangeTurf(/turf/wall/sub_bulkhead/hull)

/// Takes this girder apart into two steel sheets.
/obj/structure/hull_girder/proc/hull_take_apart()
	new /obj/item/stack/material/steel(get_turf(src), 2)
	qdel(src)

// ---------------------------------------------------------------- hull walls

/turf/wall/sub_bulkhead/hull
	name = "hull wall"
	desc = "Steel panels bolted over a girder. A wrench loosens the panel bolts."
	// HULL_STAGE_TIGHT, HULL_STAGE_LOOSE or HULL_STAGE_CUT.
	var/stage = HULL_STAGE_TIGHT

/turf/wall/sub_bulkhead/hull/proc/stage_overlay()
	return stage == HULL_STAGE_LOOSE ? "panel_bolts" : null

/turf/wall/sub_bulkhead/hull/update_icon()
	..()
	var/state = stage_overlay()
	if (state)
		overlays += image(HULL_ICON, state)

/turf/wall/sub_bulkhead/hull/examine(mob/user, distance = -1, infix = "", suffix = "")
	..()
	switch (stage)
		if (HULL_STAGE_LOOSE)
			to_chat(user, SPAN_NOTICE("Its bolts are loose."))
		if (HULL_STAGE_CUT)
			to_chat(user, SPAN_NOTICE("Its cover plate is cut free."))

/turf/wall/sub_bulkhead/hull/proc/set_stage(new_stage)
	stage = new_stage
	update_icon()

/turf/wall/sub_bulkhead/hull/attackby(obj/item/weapon/W, mob/user)
	if (!hull_on_ground(user))
		return ..()
	if (is_tool(W, TOOL_WRENCH))
		var/loosen = stage == HULL_STAGE_TIGHT
		to_chat(user, SPAN_NOTICE(loosen ? "You start loosening the panel bolts..." : "You start tightening the panel bolts..."))
		if (do_after(user, 20, src))
			set_stage(loosen ? HULL_STAGE_LOOSE : HULL_STAGE_TIGHT)
			to_chat(user, SPAN_NOTICE(loosen ? "The panel bolts are loose." : "The panel bolts are tight."))
		return
	if (stage == HULL_STAGE_LOOSE && is_tool(W, TOOL_WELDER))
		if (!hull_welder_ready(W, user))
			return
		to_chat(user, SPAN_NOTICE("You start cutting the panel seams..."))
		if (do_after(user, 50, src) && stage == HULL_STAGE_LOOSE)
			user.visible_message(SPAN_WARNING("[user] cuts the panels off \the [src]."), SPAN_NOTICE("You cut the panels off, leaving the girder."))
			hull_strip_to_girder()
		return
	if (istype(W, /obj/item/stack/rods) && stage == HULL_STAGE_TIGHT)
		if (hull_build_step(user, W, 4, 40, src, "You start bolting reinforcement over \the [src]..."))
			user.visible_message(SPAN_NOTICE("[user] reinforces \the [src]."), SPAN_NOTICE("You reinforce \the [src]."))
			hull_reinforce()
		return
	return ..()

// A blast that breaks the wall takes it down: to bare plating right beside the
// charge, to its girder further off. One charge can strike the wall twice (its
// blast, then the thing it was fixed to), so the broken wall takes both before
// it falls.
/turf/wall/sub_bulkhead/hull/ex_act(severity)
	if (severity == 1)
		take_bulkhead_damage(HULL_CONTACT_BLAST)
	else
		..()
	if (health <= 0)
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(hull_wall_falls), src, severity == 1), HULL_FALL_TIME)

/// Takes down hull wall W, broken by a blast: to bare plating when clear, else to its girder.
/proc/hull_wall_falls(turf/wall/sub_bulkhead/hull/W, clear)
	if (!istype(W) || W.health > 0)
		return
	if (clear)
		W.ChangeTurf(/turf/floor/plating)
	else
		W.hull_strip_to_girder()

/// Bolts reinforcement over this wall. Returns the reinforced wall.
/turf/wall/sub_bulkhead/hull/proc/hull_reinforce()
	return ChangeTurf(/turf/wall/sub_bulkhead/hull/reinforced)

/// Turns this wall back into plating with its girder standing on it and returns the panels.
/turf/wall/sub_bulkhead/hull/proc/hull_strip_to_girder()
	var/turf/T = ChangeTurf(/turf/floor/plating)
	new /obj/item/stack/material/steel(T, 2)
	new /obj/structure/hull_girder(T)
	return T

/turf/wall/sub_bulkhead/hull/reinforced
	name = "reinforced hull wall"
	desc = "A hull wall under bolted steel ribs. A screwdriver backs out the support bolts."
	health = 400
	max_health = 400

/turf/wall/sub_bulkhead/hull/reinforced/stage_overlay()
	switch (stage)
		if (HULL_STAGE_LOOSE)
			return "reinforced_loose"
		if (HULL_STAGE_CUT)
			return "reinforced_cut"
	return "reinforced"

/turf/wall/sub_bulkhead/hull/reinforced/attackby(obj/item/weapon/W, mob/user)
	if (!hull_on_ground(user))
		return ..()
	if (is_tool(W, TOOL_SCREWDRIVER) && stage != HULL_STAGE_CUT)
		var/loosen = stage == HULL_STAGE_TIGHT
		to_chat(user, SPAN_NOTICE(loosen ? "You start backing out the support bolts..." : "You start driving the support bolts home..."))
		if (do_after(user, 30, src))
			set_stage(loosen ? HULL_STAGE_LOOSE : HULL_STAGE_TIGHT)
		return
	if (stage == HULL_STAGE_LOOSE && is_tool(W, TOOL_WELDER))
		if (!hull_welder_ready(W, user))
			return
		to_chat(user, SPAN_NOTICE("You start cutting the cover plate free..."))
		if (do_after(user, 80, src) && stage == HULL_STAGE_LOOSE)
			set_stage(HULL_STAGE_CUT)
			to_chat(user, SPAN_NOTICE("The cover plate is cut free."))
		return
	if (stage == HULL_STAGE_CUT && is_tool(W, TOOL_CROWBAR))
		to_chat(user, SPAN_NOTICE("You start prying off the cover plate..."))
		if (do_after(user, 40, src) && stage == HULL_STAGE_CUT)
			user.visible_message(SPAN_WARNING("[user] pries the reinforcement off \the [src]."), SPAN_NOTICE("You pry the reinforcement off."))
			hull_pry_cover()
		return
	// Wrench and welder steps belong to the plain wall under the ribs.
	if (is_tool(W, TOOL_WRENCH) || istype(W, /obj/item/stack/rods))
		to_chat(user, SPAN_WARNING("The reinforcement is in the way."))
		return
	if (is_tool(W, TOOL_WELDER) && stage != HULL_STAGE_TIGHT)
		return
	return ..(W, user)

/// Pries the cut reinforcement off, leaving a plain hull wall and four rods. Returns the wall.
/turf/wall/sub_bulkhead/hull/reinforced/proc/hull_pry_cover()
	var/turf/T = ChangeTurf(/turf/wall/sub_bulkhead/hull)
	new /obj/item/stack/rods(T, 4)
	return T

#undef HULL_ICON
#undef HULL_STAGE_TIGHT
#undef HULL_STAGE_LOOSE
#undef HULL_STAGE_CUT
#undef HULL_CONTACT_BLAST
#undef HULL_FALL_TIME
