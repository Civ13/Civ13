// ============================================================
// Cables and pipes through the walls of a storey
// ------------------------------------------------------------
// A wall built up on a storey (storey_building.dm) carries one power cable and
// one pipe run in a chase, like a wall on the ground (building_services.dm).
// Standing on that storey beside the wall:
// - a chisel, or a pickaxe for a stone wall, not on harm intent, cuts the
//   chase;
// - a cable coil lays a straight cable through it in the direction you face,
//   on that storey;
// - a wrench slides the water pipe, factory pipe or sewer pipe on your own
//   tile of that storey into the wall.
// What runs inside belongs to the wall's storey, so it joins only the cables
// and pipes of that storey. It shows when the wall is examined, and a wall
// that comes down snaps the cable and bursts the pipe inside.
// ============================================================

#define STOREY_CHASE_SOFT_TIME 60
#define STOREY_CHASE_HARD_TIME 150

/obj/structure/loft
	// Whether a chase for a cable and a pipe is cut into this storey wall.
	var/service_chase = FALSE

/// Returns TRUE when this storey piece is a wall that can take a chase.
/obj/structure/loft/proc/storey_wall_takes_chase()
	return blocks && storey > 0 && istype(src, /obj/structure/loft/wall/built)

/// Returns the cable running through this storey wall, or null.
/obj/structure/loft/proc/storey_wall_cable()
	for (var/obj/structure/cable/C in get_turf(src)) // any storey: the storey is checked below
		if (!QDELETED(C) && storey_of(C) == storey)
			return C
	return null

/// Returns the pipe running through this storey wall, or null.
/obj/structure/loft/proc/storey_wall_pipe()
	for (var/obj/structure/O in get_turf(src)) // any storey: the storey is checked below
		if (!QDELETED(O) && building_service_pipe(O) && storey_of(O) == storey)
			return O
	return null

/// Handles a service tool used on a storey wall. TRUE when it took the action.
/obj/structure/loft/proc/storey_wall_service_attack(obj/item/W, mob/living/user)
	if (!storey_wall_takes_chase() || !ishuman(user) || user.a_intent == I_HARM)
		return FALSE
	var/is_coil = istype(W, /obj/item/stack/cable_coil)
	var/is_chase_tool = is_tool(W, TOOL_CHISEL) || is_tool(W, TOOL_PICKAXE)
	var/is_wrench = is_tool(W, TOOL_WRENCH)
	if (!is_coil && !is_chase_tool && !is_wrench)
		return FALSE
	if (!user.loft_floor || user.loft_floor.storey != storey || !within_reach(user, src))
		to_chat(user, SPAN_WARNING("Stand beside \the [src] on its own storey to work on it."))
		return TRUE
	if (!service_chase)
		if (is_chase_tool)
			storey_wall_cut_chase(W, user)
			return TRUE
		if (is_coil)
			to_chat(user, SPAN_WARNING("Cut a chase in \the [src] first: a chisel or a pickaxe, not on harm intent."))
			return TRUE
		return FALSE
	if (is_coil)
		storey_wall_fit_cable(W, user)
		return TRUE
	if (is_wrench)
		storey_wall_fit_pipe(user)
		return TRUE
	return FALSE

/// Cuts a service chase into this storey wall with tool W by user. Stone needs a pickaxe.
/obj/structure/loft/proc/storey_wall_cut_chase(obj/item/W, mob/living/user)
	var/hard = !wooden
	if (hard && !is_tool(W, TOOL_PICKAXE))
		to_chat(user, SPAN_WARNING("A chisel only scratches [src]. Cut the chase with a pickaxe."))
		return
	user.visible_message(SPAN_NOTICE("[user] starts cutting a chase into \the [src]."), SPAN_NOTICE("You start cutting a chase into \the [src] for cables and pipes."))
	if (!do_after(user, hard ? STOREY_CHASE_HARD_TIME : STOREY_CHASE_SOFT_TIME, src) || QDELETED(src) || service_chase)
		return
	service_chase = TRUE
	user.visible_message(SPAN_NOTICE("[user] cuts a chase into \the [src]."), SPAN_NOTICE("You cut a chase into \the [src]. A cable coil or a pipe beside it can now go inside."))

/// Runs cable from coil through this storey wall for user, who stands straight in front of it.
/obj/structure/loft/proc/storey_wall_fit_cable(obj/item/stack/cable_coil/coil, mob/living/user)
	var/dirn = get_dir(user, src)
	if (!(dirn in cardinal))
		to_chat(user, SPAN_WARNING("Stand straight in front of \the [src] to run a cable through it."))
		return
	if (storey_wall_cable())
		to_chat(user, SPAN_WARNING("A cable already runs through \the [src]."))
		return
	if (coil.amount < 1)
		return
	var/obj/structure/cable/C = new /obj/structure/cable(get_turf(src))
	C.storey_fitting_put(storey)
	C.color = coil.color
	C.cable_color = coil.cable_color
	C.set_cable_shape(dirn, cable_reverse_dir(dirn))
	C.add_fingerprint(user)
	C.link_end_neighbors(user)
	C.rebuild_supply()
	coil.use(1)
	user.visible_message(SPAN_NOTICE("[user] feeds a cable through \the [src]."), SPAN_NOTICE("You feed a cable through the chase in \the [src]."))

/// Pushes the pipe on user's tile of this storey into the wall.
/obj/structure/loft/proc/storey_wall_fit_pipe(mob/living/user)
	if (!(get_dir(user, src) in cardinal))
		to_chat(user, SPAN_WARNING("Stand straight in front of \the [src] to push a pipe into it."))
		return
	if (storey_wall_pipe())
		to_chat(user, SPAN_WARNING("A pipe already runs through \the [src]."))
		return
	var/turf/from = get_turf(user)
	var/obj/structure/P
	for (var/obj/structure/O in from) // any storey: the storey is checked below
		if (!QDELETED(O) && building_service_pipe(O) && storey_of(O) == storey)
			P = O
			break
	if (!P)
		to_chat(user, SPAN_WARNING("Build the water pipe, factory pipe or sewer pipe on your own tile first, then push it into the chase."))
		return
	user.visible_message(SPAN_NOTICE("[user] starts working \the [P] into \the [src]."), SPAN_NOTICE("You start working \the [P] into the chase."))
	if (!do_after(user, 40, src) || QDELETED(src) || QDELETED(P) || P.loc != from || storey_wall_pipe())
		return
	storey_wall_move_pipe(P, get_turf(src))
	user.visible_message(SPAN_NOTICE("[user] fits \the [P] into \the [src]."), SPAN_NOTICE("You fit \the [P] into the chase."))

/// Moves storey pipe P into this wall's tile, keeping it on the wall's storey.
/obj/structure/loft/proc/storey_wall_move_pipe(obj/structure/P, turf/T)
	building_service_move(P, T)
	if (P.storey_fitting != storey)
		P.storey_fitting_put(storey)
	else
		P.storey_fitting_show()

/// Tells user what runs through this storey wall's chase.
/obj/structure/loft/proc/storey_wall_service_examine(mob/user)
	if (!service_chase || !storey_wall_takes_chase())
		return
	var/obj/structure/cable/C = storey_wall_cable()
	var/obj/P = storey_wall_pipe()
	if (!C && !P)
		to_chat(user, SPAN_NOTICE("An empty chase is cut into it for cables and pipes."))
		return
	var/list/runs = list()
	if (C)
		runs += "a power cable"
	if (P)
		runs += P.name
	to_chat(user, SPAN_NOTICE("[capitalize(english_list(runs))] run[runs.len == 1 ? "s" : ""] through a chase in it."))

/// A storey wall that comes down takes what runs inside with it.
/obj/structure/loft/proc/storey_wall_service_break()
	if (!service_chase || !isturf(loc))
		return
	var/obj/structure/cable/C = storey_wall_cable()
	if (C)
		visible_message(SPAN_WARNING("The cable inside \the [src] snaps!"))
		qdel(C)
	var/obj/structure/P = storey_wall_pipe()
	if (P)
		visible_message(SPAN_WARNING("\The [P] inside \the [src] bursts and spills!"))
		qdel(P)

/obj/structure/loft/wall/built/Destroy()
	storey_wall_service_break()
	var/turf/T = get_turf(src)
	. = ..()
	storey_wall_joins_refresh(T, storey) // storey_walls.dm

#undef STOREY_CHASE_SOFT_TIME
#undef STOREY_CHASE_HARD_TIME
