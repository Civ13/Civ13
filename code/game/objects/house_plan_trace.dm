// ============================================================
// Tracing a standing building onto a house plan (docs/house-plans.md)
// ------------------------------------------------------------
// A builder with a blank sheet and a pen can draw the building around them:
// the sheet takes the 20 by 20 tiles round the tracer, north to the top, and
// draws what stands on each tile as the nearest part of the plan. A tracer
// draws only what they can walk to: the tiles reached from where they stand
// without passing anything solid (a shut door stops them), and what stands
// beside those tiles. So a locked house is traced from outside only.
//
// The first trace is of the ground floor. The sheet keeps the site (as pegs
// do: peg_x, peg_y, peg_z), and "Trace the storey I stand on" adds the storey
// above or the cellar below, standing in it. Traced from up on a loft, the
// storey is laid as a loft over the one under it: its boards are drawn as the
// roofing of the storey below, and the roof over it as its own roofing.
// ============================================================

#define HOUSE_TRACE_TIME 50 /// deciseconds a trace takes

/// The plan key of the piece standing on T, or null.
/proc/house_trace_piece(turf/T)
	for (var/obj/structure/building_brace/B in storey_contents_at(T, 0))
		if (istype(B, /obj/structure/building_brace/corbel/wood))
			return "W"
		if (istype(B, /obj/structure/building_brace/corbel))
			return "K"
		if (istype(B, /obj/structure/building_brace/flying))
			return "F"
		return "B"
	for (var/obj/structure/simple_door/D in storey_contents_at(T, 0))
		return "D"
	for (var/obj/structure/window_frame/W in storey_contents_at(T, 0))
		return istype(W, /obj/structure/window_frame/stone) || istype(W, /obj/structure/window_frame/stonefull) || istype(W, /obj/structure/window_frame/joined/brick) || istype(W, /obj/structure/window_frame/joined/stonebrick) ? "M" : "N"
	for (var/obj/structure/roof_support/R in storey_contents_at(T, 0))
		return "R"
	for (var/obj/structure/mine_support/M in storey_contents_at(T, 0))
		if (istype(M, /obj/structure/mine_support/stone/concrete))
			return "Q"
		return istype(M, /obj/structure/mine_support/stone) ? "P" : "Y"
	for (var/obj/covers/C in T)
		if (QDELETED(C) || C.incomplete)
			continue
		if (C.stairs)
			return "U"
		if (C.wall)
			var/tier = C.building_support_tier() - building_brace_tier_bonus(C)
			return tier >= BUILDING_TIER_CONCRETE ? "C" : (tier >= BUILDING_TIER_CLAY ? "S" : "T")
	for (var/obj/structure/multiz/ladder/L in T) // any storey: a ladder holds the whole tile
		return "H"
	return null

/// The plan key of a floor laid on T (not the upper face of a roof), or null.
/proc/house_trace_floor(turf/T)
	for (var/obj/covers/C in T)
		if (QDELETED(C) || C.wall || C.stairs || C.incomplete || C.building_pair_id)
			continue
		if (C.building_foundation())
			return lowertext(C.material) == "concrete" ? "c" : "s"
		return "w"
	return null

/// The plan key of the roofing on T, or null.
/proc/house_trace_roof(turf/T)
	for (var/obj/roof/R in T)
		if (QDELETED(R))
			continue
		if (istype(R, /obj/roof/glass))
			return "g"
		if (istype(R, /obj/roof/concrete))
			return "k"
		if (istype(R, /obj/roof/clay))
			return "c"
		if (istype(R, /obj/roof/thatch))
			return "t"
		return "w"
	return null

/// The plan key of the furniture on storey storey of T, or null.
/proc/house_trace_furniture(turf/T, storey = 0)
	for (var/key in house_plan_furniture())
		if (house_plan_furnished(key, T, storey))
			return key
	return null

/// Whether a dug-out tile of the cave level lies on T.
/proc/house_trace_dug(turf/T)
	return istype(T, /turf/floor) && !istype(T, /turf/floor/dirt/underground) && !T.density && !dug_underground_unformed(T)

/// Whether a tracer can walk onto T.
/proc/house_trace_passable(turf/T)
	if (!T || T.density)
		return FALSE
	for (var/atom/movable/A in storey_contents_at(T, 0))
		// An empty window frame lets a body through, but a tracer goes in by
		// the door.
		if ((A.density && !ismob(A)) || istype(A, /obj/structure/window_frame))
			return FALSE
	return TRUE

/// The tiles of the box from_x..to_x, from_y..to_y on start's level a tracer
/// on start can see: those they can walk to and those beside them.
/proc/house_trace_seen(turf/start, from_x, from_y, to_x, to_y)
	. = list()
	var/list/reached = list(start)
	var/list/queue = list(start)
	var/at = 1
	while (at <= queue.len)
		var/turf/Q = queue[at++]
		for (var/d in cardinal)
			var/turf/N = get_step(Q, d)
			if (!N || N.x < from_x || N.x > to_x || N.y < from_y || N.y > to_y || (N in reached) || !house_trace_passable(N))
				continue
			reached += N
			queue += N
	for (var/turf/R in reached)
		for (var/turf/N in range(1, R))
			if (N.x >= from_x && N.x <= to_x && N.y >= from_y && N.y <= to_y)
				.[N] = TRUE

/// Draws storey s of plan D from the level the tracer stands on, with tile
/// 0,0 of the sheet at origin_x, origin_y. Returns the tiles drawn.
/proc/house_plan_trace(datum/house_plan/D, s, turf/start, origin_x, origin_y)
	. = 0
	var/list/seen = house_trace_seen(start, origin_x + 1, origin_y - HOUSE_PLAN_SIDE, origin_x + HOUSE_PLAN_SIDE, origin_y - 1)
	for (var/turf/T in seen)
		var/x = T.x - origin_x
		var/y = origin_y - T.y
		if (!D.in_grid(s, x, y))
			continue
		var/piece = house_trace_piece(T)
		var/floor = house_trace_floor(T)
		var/roof = s ? house_trace_roof(T) : null
		// A loft over the room: the roofing drawn here is its boards.
		if (s && D.is_loft(s + 1) && loft_at(T, 1))
			roof = "w"
		if (!s)
			if (!house_trace_dug(T))
				continue
			if (piece == "U")
				piece = null
			if (!floor)
				floor = "d"
		var/furniture = piece ? null : house_trace_furniture(T)
		if (!piece && !floor && !roof && !furniture)
			continue
		if (D.set_cell(s, x, y, floor, piece, roof, furniture))
			.++

/// Draws loft storey storey that the tracer H stands on as storey s of plan D
/// (a loft over storey s - 1), with tile 0,0 of the sheet at origin_x,
/// origin_y. Returns the tiles drawn.
/proc/house_plan_trace_loft(datum/house_plan/D, s, mob/living/human/H, storey, origin_x, origin_y)
	. = 0
	var/list/seen = storey_plan_footprint(H)
	for (var/turf/T in seen)
		var/x = T.x - origin_x
		var/y = origin_y - T.y
		if (!D.in_grid(s, x, y))
			continue
		var/list/cell = storey_plan_loft_cell(T, storey, null)
		var/piece = null
		switch (cell[2])
			if ("T", "S", "D")
				piece = cell[2]
			if ("^", "f")
				piece = "U"
		var/boards = cell[1] == "w" || cell[1] == "s"
		var/roof = null
		if (boards && !loft_at(T, storey + 1))
			roof = house_trace_roof(T)
		else if (loft_at(T, storey + 1))
			roof = "w"
		if (!piece && !boards && !roof)
			continue
		if (boards)
			D.set_roof(s - 1, x, y, "w")
		if (D.set_cell(s, x, y, null, piece, roof, piece || !boards ? null : house_trace_furniture(T, storey)))
			.++

/// "Trace the building around me" on a blank sheet, or "Trace the storey I
/// stand on" on a house plan whose site is known.
/obj/item/ship_draught/proc/house_trace_menu(mob/living/human/H)
	if (sketch_refused(H))
		return
	if (!ship_designer_can_draw(H, src))
		to_chat(H, SPAN_WARNING("Hold the sheet and a pen or pencil to draw on it."))
		return
	var/turf/here = get_turf(H)
	if (!here)
		return
	var/datum/house_plan/D = house_plan()
	if (draught_code && !D)
		to_chat(H, SPAN_WARNING("The sheet already holds another drawing."))
		return
	var/fresh = !D || !peg_z
	var/s = 1
	var/storey = storey_of(H)
	var/new_loft = FALSE
	if (fresh)
		if (building_open_turf(here) || underground_added(here.z) || storey)
			to_chat(H, SPAN_WARNING("Start the tracing on the ground floor of the building."))
			if (D)
				qdel(D)
			return
	else if (storey > 0)
		// Up on a loft: the storey it already is on the sheet, or a new loft over the storey under it.
		s = house_peg_storey_of(D, here.z, storey)
		if (!s)
			var/under = house_peg_storey_of(D, here.z, storey - 1)
			if (under && under < HOUSE_PLAN_STOREYS)
				s = under + 1
				new_loft = TRUE
	else if (storey < 0)
		to_chat(H, SPAN_WARNING("Trace the house from its rooms and lofts; a crawlspace or a cellar under the floor is not drawn on a house plan."))
		qdel(D)
		return
	else
		s = here.z == house_peg_cellar_level(peg_z) ? 0 : house_peg_storey_of(D, here.z, 0)
	if (!fresh)
		if ((!s && (storey || here.z != house_peg_cellar_level(peg_z))) || abs(here.x - (peg_x + HOUSE_PLAN_SIDE / 2)) > HOUSE_PLAN_SIDE || abs(here.y - (peg_y - HOUSE_PLAN_SIDE / 2)) > HOUSE_PLAN_SIDE)
			to_chat(H, SPAN_WARNING("This sheet was drawn somewhere else. Stand in a storey or the cellar of that building to trace it."))
			qdel(D)
			return
	H.visible_message(SPAN_NOTICE("[H] walks about, sketching the building."), SPAN_NOTICE("You start tracing the [house_plan_storey_name(s)] onto the sheet..."))
	if (!do_after(H, HOUSE_TRACE_TIME, src) || QDELETED(src) || loc != H || get_turf(H) != here)
		if (D)
			qdel(D)
		return
	if (!D)
		D = new
		D.name = "traced house"
	var/origin_x = fresh ? here.x - HOUSE_PLAN_SIDE / 2 : peg_x
	var/origin_y = fresh ? here.y + HOUSE_PLAN_SIDE / 2 : peg_y
	for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
		for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
			D.set_cell(s, x, y, null, null, null)
	var/drawn = 0
	if (storey > 0)
		D.set_loft(s, TRUE)
		drawn = house_plan_trace_loft(D, s, H, storey, origin_x, origin_y)
	else
		drawn = house_plan_trace(D, s, here, origin_x, origin_y)
	if (!drawn)
		to_chat(H, SPAN_WARNING("You find nothing built here to draw."))
		qdel(D)
		return
	if (fresh)
		peg_set = ""
		peg_x = origin_x
		peg_y = origin_y
		peg_z = here.z
	take_house(D)
	to_chat(H, SPAN_NOTICE("You draw [drawn] tile\s of the [house_plan_storey_name(s)] onto the sheet[storey > 0 ? (new_loft ? ", laid as a loft over the storey under it" : ", a loft") : ""]: only what you can walk to and what stands beside it. To add another storey or the cellar, stand in it and trace again."))
	qdel(D)

#undef HOUSE_TRACE_TIME
