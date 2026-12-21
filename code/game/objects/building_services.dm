// Services through walls: power cables and pipes in a chase.
//
// A player-built wall can carry one power cable and one pipe run inside it.
// First cut a chase: a chisel or a pickaxe on the wall, not on harm intent
// (a pickaxe for stone, brick and concrete, whose faces a chisel carves). It
// takes longer in harder walls and costs the wall a tenth of its strength.
// - A cable coil on a chased wall lays a straight cable through it, in the
//   direction you face. It joins cables on either side like any other.
// - A wrench on a chased wall slides the clay or lead water pipe, factory pipe
//   or sewer pipe on your own tile into the wall. Build the pipe beside the
//   wall first, then push it in; it joins its neighbours by adjacency as before.
// What runs inside shows when the wall is examined. When the wall breaks, the
// cable snaps and the pipe bursts.
//
// Floor sleeves carry pipes between storeys, the way cable risers carry power.
// Set one sleeve on a tile and another at the same spot on the storey above or
// below. Pipes built up on a storey join only the pipes of their own storey
// (storey_plumbing.dm), so a sleeve pair is the only way between floors.
// Factory pipes on the two storeys join one network, both ways, since a pump
// drives them. Aqueduct water falls through a pair, and rises through one only
// where it stands as high as the storey above. Sewage only falls: a drain over
// a sleeve feeds the piece under the sleeve below, never the other way. To
// lift water higher, pump it in a factory pipe or fill a header cistern above.
// Nothing is saved for the pairing; it is read from where the sleeves stand.

#define SERVICE_CHASE_SOFT_TIME 60
#define SERVICE_CHASE_HARD_TIME 150

/obj/covers
	var/service_chase = FALSE

/// Returns TRUE when cover C is made of a hard wall material such as masonry, steel or iron.
/proc/building_service_hard_wall(obj/covers/C)
	return building_masonry(C.material) || (lowertext("[C.material]") in list("steel", "iron"))

/// The pipe pieces a chase can hold.
/proc/building_service_pipe(obj/O)
	if (istype(O, /obj/structure/aqueduct/pipe) || istype(O, /obj/structure/fluid_pipe))
		return TRUE
	if (istype(O, /obj/structure/sewer_piece) && !istype(O, /obj/structure/sewer_piece/drain) && !istype(O, /obj/structure/sewer_piece/cesspit))
		return TRUE
	// Covered drains run through a wall too, so a sink's drain need not cross the floor.
	if (istype(O, /obj/structure/sewer_piece/drain/stone) || istype(O, /obj/structure/sewer_piece/drain/brick))
		return TRUE
	return FALSE

/// Returns the cable running through this cover's tile, on its storey, or null.
/obj/covers/proc/service_cable()
	for (var/obj/structure/cable/C in storey_contents(get_turf(src), src))
		if (!QDELETED(C) && storey_of(C) == storey_of(src))
			return C
	return null

/// Returns the pipe running through this cover's tile, on its storey, or null.
/obj/covers/proc/service_pipe()
	for (var/obj/O in storey_contents(get_turf(src), src))
		if (building_service_pipe(O) && storey_of(O) == storey_of(src))
			return O
	return null

/// Handles a service tool used on a wall. TRUE when it took the action.
/obj/covers/proc/building_service_attackby(obj/item/W, mob/living/user)
	if (!wall || incomplete || !ishuman(user))
		return FALSE
	// Straw, cloth or wool lines the wall against the cold (building_insulation.dm).
	if (user.a_intent != I_HARM && building_lining_kind(W))
		building_line_wall(W, user)
		return TRUE
	// Plaster over the lining, or a crowbar to strip it (wall_layers.dm).
	if (wall_layer_attackby(W, user))
		return TRUE
	if (!service_chase)
		if ((is_tool(W, TOOL_CHISEL) || is_tool(W, TOOL_PICKAXE)) && user.a_intent != I_HARM)
			cut_service_chase(W, user)
			return TRUE
		if (istype(W, /obj/item/stack/cable_coil))
			to_chat(user, SPAN_WARNING("Cut a chase in \the [src] first: a chisel or a pickaxe, not on harm intent."))
			return TRUE
		return FALSE
	if (istype(W, /obj/item/stack/cable_coil))
		fit_service_cable(W, user)
		return TRUE
	if (is_tool(W, TOOL_WRENCH) && user.a_intent != I_HARM)
		fit_service_pipe(user)
		return TRUE
	return FALSE

/// Cuts a service chase into this wall with tool W by user. Hard walls need a pickaxe.
/obj/covers/proc/cut_service_chase(obj/item/W, mob/living/user)
	var/hard = building_service_hard_wall(src)
	if (hard && !is_tool(W, TOOL_PICKAXE))
		to_chat(user, SPAN_WARNING("A chisel only scratches [src]. Cut the chase with a pickaxe."))
		return
	user.visible_message(SPAN_NOTICE("[user] starts cutting a chase into \the [src]."), SPAN_NOTICE("You start cutting a chase into \the [src] for cables and pipes."))
	if (!do_after(user, hard ? SERVICE_CHASE_HARD_TIME : SERVICE_CHASE_SOFT_TIME, src) || QDELETED(src) || service_chase)
		return
	open_service_chase()
	user.visible_message(SPAN_NOTICE("[user] cuts a chase into \the [src]."), SPAN_NOTICE("You cut a chase into \the [src]. A cable coil or a pipe beside it can now go inside."))

/// Opens the chase: the wall loses a tenth of its strength.
/obj/covers/proc/open_service_chase()
	service_chase = TRUE
	maxhealth = max(1, round(maxhealth * 0.9))
	health = min(health, maxhealth)

/// Deciseconds to cut a chase into this wall.
/obj/covers/proc/service_chase_time()
	return building_service_hard_wall(src) ? SERVICE_CHASE_HARD_TIME : SERVICE_CHASE_SOFT_TIME

/// Runs cable from coil through this wall for user, who must stand straight in front of it.
/obj/covers/proc/fit_service_cable(obj/item/stack/cable_coil/coil, mob/living/user)
	var/dirn = get_dir(user, src)
	if (!(dirn in cardinal) || !within_reach(user, src))
		to_chat(user, SPAN_WARNING("Stand straight in front of \the [src] to run a cable through it."))
		return
	if (service_cable())
		to_chat(user, SPAN_WARNING("A cable already runs through \the [src]."))
		return
	if (coil.amount < 1)
		return
	service_wall_lay_cable(src, dirn, cable_reverse_dir(dirn), coil, user) // storey_plan_fish.dm
	coil.use(1)
	user.visible_message(SPAN_NOTICE("[user] feeds a cable through \the [src]."), SPAN_NOTICE("You feed a cable through the chase in \the [src]."))

/// Pushes a pipe through this wall for user, who must stand straight in front of it.
/obj/covers/proc/fit_service_pipe(mob/living/user)
	if (!within_reach(user, src) || !(get_dir(user, src) in cardinal))
		to_chat(user, SPAN_WARNING("Stand straight in front of \the [src] to push a pipe into it."))
		return
	if (service_pipe())
		to_chat(user, SPAN_WARNING("A pipe already runs through \the [src]."))
		return
	var/turf/from = get_turf(user)
	var/obj/structure/P
	for (var/obj/structure/O in storey_contents(from, src))
		if (building_service_pipe(O))
			P = O
			break
	if (!P)
		to_chat(user, SPAN_WARNING("Build the water pipe, factory pipe or sewer pipe on your own tile first, then push it into the chase."))
		return
	user.visible_message(SPAN_NOTICE("[user] starts working \the [P] into \the [src]."), SPAN_NOTICE("You start working \the [P] into the chase."))
	if (!do_after(user, 40, src) || QDELETED(src) || QDELETED(P) || P.loc != from || service_pipe())
		return
	building_service_move(P, get_turf(src))
	user.visible_message(SPAN_NOTICE("[user] fits \the [P] into \the [src]."), SPAN_NOTICE("You fit \the [P] into the chase."))

/// Moves a pipe piece to T and lets both ends of its network know.
/proc/building_service_move(obj/structure/P, turf/T)
	var/turf/from = get_turf(P)
	P.forceMove(T)
	if (istype(P, /obj/structure/aqueduct))
		aqueduct_revision++
		aqueduct_update_around(from)
		aqueduct_update_around(T)
	else if (istype(P, /obj/structure/sewer_piece))
		sewer_update_around(from)
		sewer_update_around(T)
	else if (istype(P, /obj/structure/fluid_pipe))
		fluid_mark_dirty()

/obj/covers/examine(mob/user)
	..()
	if (wall && insulation_lining)
		to_chat(user, "<span class='notice'>It is lined with [insulation_lining] against the cold.</span>")
	var/layer_text = wall ? wall_layer_examine() : null
	if (layer_text)
		to_chat(user, "<span class='notice'>[layer_text]</span>")
	var/surface_text = wall ? wall_surface_examine() : null
	if (surface_text)
		to_chat(user, "<span class='notice'>[surface_text]</span>")
	if (!wall || !service_chase)
		return
	var/obj/structure/cable/C = service_cable()
	var/obj/P = service_pipe()
	if (!C && !P)
		to_chat(user, "<span class='notice'>An empty chase is cut into it for cables and pipes.</span>")
		return
	var/list/runs = list()
	if (C)
		runs += "a power cable"
	if (P)
		runs += P.name
	to_chat(user, "<span class='notice'>[capitalize(english_list(runs))] run[runs.len == 1 ? "s" : ""] through a chase in it.</span>")

/// A wall that breaks takes what runs inside with it.
/obj/covers/Destroy()
	if (wall && service_chase && isturf(loc))
		var/turf/T = loc
		var/storey = storey_of(src)
		for (var/obj/structure/cable/C in storey_contents(T, src))
			if (storey_of(C) != storey)
				continue
			visible_message(SPAN_WARNING("The cable inside \the [src] snaps!"))
			qdel(C)
		for (var/obj/structure/P in storey_contents(T, src))
			if (!building_service_pipe(P) || storey_of(P) != storey)
				continue
			visible_message(SPAN_WARNING("\The [P] inside \the [src] bursts and spills!"))
			qdel(P)
	return ..()

// ---- floor sleeves ----------------------------------------------------------

/obj/structure/floor_sleeve
	name = "floor sleeve"
	desc = "A short lined shaft through the floor. Set another directly above or below to join the pipes of two storeys. Factory pipes join both ways. Water pipes carry water down, and up only as high as the water stands. Sewer drains need a sleeve at both ends and flow down only."
	icon = 'icons/obj/floor_sleeves.dmi'
	icon_state = "sleeve"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = 2.02
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = FALSE

/obj/structure/floor_sleeve/New()
	..()
	floor_sleeve_changed(get_turf(src))

/obj/structure/floor_sleeve/on_runtime_spawn()
	..()
	floor_sleeve_changed(get_turf(src))

/obj/structure/floor_sleeve/Destroy()
	var/turf/T = get_turf(src)
	. = ..()
	floor_sleeve_changed(T)

/obj/structure/floor_sleeve/storey_fitting_put(storey)
	var/previous = storey_fitting
	. = ..()
	if (previous != storey_fitting)
		floor_sleeve_changed(get_turf(src))

// On a built floor, keep the clay collar below the grate or pipe that sits
// across its middle, just as the normal ground layers do.
/obj/structure/floor_sleeve/storey_fitting_show()
	..()
	if (storey_fitting)
		layer -= 0.01

/obj/structure/floor_sleeve/examine(mob/user)
	..()
	var/turf/T = get_turf(src)
	var/list/ends = list()
	if (floor_sleeve_storey_partner(src, TRUE) || (!storey_fitting && floor_sleeve_link(T, TRUE)))
		ends += "the level above"
	if (floor_sleeve_storey_partner(src, FALSE) || (!storey_fitting && floor_sleeve_link(T, FALSE)))
		ends += "the level below"
	if (ends.len)
		to_chat(user, SPAN_NOTICE("It meets a sleeve on [english_list(ends)]. Pipes of the same kind on both storeys of this tile join through it; a sewer stack needs a grate, drain or cesspit at each end."))
	else
		to_chat(user, SPAN_WARNING("No sleeve meets it on the level above or below."))

/// Returns a floor sleeve on turf T on the specified storey, defaulting to ground.
/proc/floor_sleeve_at(turf/T, storey = 0)
	if (!T)
		return null
	for (var/obj/structure/floor_sleeve/S in T) // any storey: the storey is checked below
		if (!QDELETED(S) && S.storey_fitting == storey && !aloft_aboard(S))
			return S
	return null

/// Returns the other end of a sleeve pair on two adjacent built storeys of this tile.
/proc/floor_sleeve_storey_partner(obj/structure/floor_sleeve/S, up)
	if (!S || QDELETED(S) || aloft_aboard(S))
		return null
	var/turf/T = get_turf(S)
	var/other_storey = S.storey_fitting + (up ? 1 : -1)
	if (!T || (S.storey_fitting && !loft_at(T, S.storey_fitting)) || (other_storey && !loft_at(T, other_storey)))
		return null
	return floor_sleeve_at(T, other_storey)

/// The turf a ground-storey sleeve joins on a separate native z-level, or null.
/proc/floor_sleeve_link(turf/T, up)
	if (!floor_sleeve_at(T))
		return null
	var/level = up ? multiz_level_above(T.z) : multiz_level_below(T.z)
	if (!level || level == T.z)
		return null
	var/turf/O = locate(T.x, T.y, level)
	return floor_sleeve_at(O) ? O : null

/// Pipe networks on both ends notice a sleeve set or taken away.
/proc/floor_sleeve_changed(turf/T)
	if (!T)
		return
	aqueduct_revision++
	sewer_revision++
	fluid_mark_dirty()

#undef SERVICE_CHASE_SOFT_TIME
#undef SERVICE_CHASE_HARD_TIME
