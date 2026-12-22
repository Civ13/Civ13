// ============================================================
// Fishing cables and pipes through walls from the building plan
// ------------------------------------------------------------
// Val 2026-12-14: "For hidden cables and pipes, it should be possible to fish
// pipes and cables through a wall using only the MFD interface, making new
// cable runs easier to connect to outlets, switches, and appliances."
//
// On the SERVICES page of the building plan (storey_plan_mfd.dm) a click on a
// wall of the storey the viewer stands on, within STOREY_FISH_REACH tiles,
// offers FISH CABLE and FISH PIPE. Nothing has to be held in hand: the tools
// are taken from anywhere on the character (hands, belt, pockets, bags).
//
// - Either one first cuts the chase when the wall has none, with a chisel, or
//   a pickaxe for stone, brick, concrete and metal (building_services.dm and
//   storey_wall_services.dm, same time and the same tenth of the wall's
//   strength on the ground).
// - FISH CABLE feeds one cable piece from a coil through the chase. Its two
//   ends are picked from what waits on each side: a cable end pointing at the
//   wall, a cable in the next wall's chase, a wall outlet facing the wall or
//   switchgear beside it. With nothing waiting it runs straight across, on
//   the line from the viewer. Where an outlet or switchgear stands beside the
//   wall with no cable under it, a short lead is laid under it from the same
//   coil, hidden under the floor where there is a built one, and the outlet
//   or switchgear is joined to it (an outlet is fixed down too when a wrench
//   is carried). Appliances then draw from the outlet as usual.
// - FISH PIPE needs a wrench and works the pipe piece standing beside the
//   wall on that storey (the viewer's own tile first, then the nearest) into
//   the chase, exactly as the wrench on the wall does.
// The wall's chase and runs are the same state the hand tools use, so
// everything else (examine, breaking, flush switchgear, the SERVICES page)
// sees them. Nothing here runs per tick or is saved.
// ============================================================

#define STOREY_FISH_REACH 3   // tiles from the viewer a wall can be fished
#define STOREY_FISH_TIME 30   // deciseconds to feed a run through a chased wall

// ---------------------------------------------------------------- the wall

/// The wall on T of storey s that can carry a chase: a built ground wall or a built storey wall. Null when none.
/proc/service_wall_at(turf/T, s)
	if (!T)
		return null
	if (s > 0)
		for (var/obj/structure/loft/L in T)
			if (!QDELETED(L) && L.storey == s && L.storey_wall_takes_chase())
				return L
		return null
	for (var/obj/covers/C in T)
		if (!QDELETED(C) && C.wall && !C.incomplete && storey_of(C) == s)
			return C
	return null

/// The storey wall W stands on.
/proc/service_wall_storey(atom/W)
	if (istype(W, /obj/structure/loft))
		var/obj/structure/loft/L = W
		return L.storey
	return storey_of(W)

/// TRUE when wall W has a chase cut.
/proc/service_wall_chased(atom/W)
	if (istype(W, /obj/covers))
		var/obj/covers/C = W
		return C.service_chase
	if (istype(W, /obj/structure/loft))
		var/obj/structure/loft/L = W
		return L.service_chase
	return FALSE

/// TRUE when wall W needs a pickaxe rather than a chisel for its chase.
/proc/service_wall_hard(atom/W)
	if (istype(W, /obj/covers))
		return building_service_hard_wall(W)
	var/obj/structure/loft/L = W
	return !L.wooden

/// The cable in wall W's chase, or null.
/proc/service_wall_cable(atom/W)
	if (istype(W, /obj/covers))
		var/obj/covers/C = W
		return C.service_cable()
	var/obj/structure/loft/L = W
	return L.storey_wall_cable()

/// The pipe in wall W's chase, or null.
/proc/service_wall_pipe(atom/W)
	if (istype(W, /obj/covers))
		var/obj/covers/C = W
		return C.service_pipe()
	var/obj/structure/loft/L = W
	return L.storey_wall_pipe()

/// Cuts the chase into wall W, as the hand tools do.
/proc/service_wall_open_chase(atom/W)
	if (istype(W, /obj/covers))
		var/obj/covers/C = W
		C.open_service_chase()
	else if (istype(W, /obj/structure/loft))
		var/obj/structure/loft/L = W
		L.service_chase = TRUE
	storey_plan_changed()

/// Deciseconds to cut the chase into wall W.
/proc/service_wall_chase_time(atom/W)
	if (istype(W, /obj/covers))
		var/obj/covers/C = W
		return C.service_chase_time()
	return service_wall_hard(W) ? 150 : 60

/// Lays one cable piece through wall W with ends end_a and end_b, coloured like coil, on the wall's storey, and joins it up. Returns the cable.
/proc/service_wall_lay_cable(atom/W, end_a, end_b, obj/item/stack/cable_coil/coil, mob/user)
	var/obj/structure/cable/C = storey_fish_new_cable(get_turf(W), service_wall_storey(W), end_a, end_b, coil, user)
	C.rebuild_supply()
	return C

/// A new cable piece on T of storey s with ends end_a and end_b, coloured like coil, joined to the cable ends around it. Returns it.
/proc/storey_fish_new_cable(turf/T, s, end_a, end_b, obj/item/stack/cable_coil/coil, mob/user)
	var/obj/structure/cable/C = new coil.cable_type(T)
	if (s && C.storey_fitting != s)
		C.storey_fitting_put(s)
	C.color = coil.color
	C.cable_color = coil.cable_color
	C.set_cable_shape(end_a, end_b)
	if (user)
		C.add_fingerprint(user)
	C.link_end_neighbors(user, FALSE)
	return C

// ---------------------------------------------------------------- what the viewer carries

/// The first thing on H (hands, worn, and what those hold) that check accepts, or null.
/proc/storey_fish_carried(mob/living/human/H, check)
	for (var/obj/item/I in H.GetAllContents(3))
		if (QDELETED(I))
			continue
		switch (check)
			if ("coil")
				if (istype(I, /obj/item/stack/cable_coil))
					var/obj/item/stack/cable_coil/coil = I
					if (coil.amount > 0)
						return coil
			if ("chisel")
				if (is_tool(I, TOOL_CHISEL))
					return I
			if ("pickaxe")
				if (is_tool(I, TOOL_PICKAXE))
					return I
			if ("wrench")
				if (is_tool(I, TOOL_WRENCH))
					return I
	return null

/// What H would cut wall W's chase with, or null.
/proc/storey_fish_chase_tool(mob/living/human/H, atom/W)
	var/obj/item/pick = storey_fish_carried(H, "pickaxe")
	if (pick || service_wall_hard(W))
		return pick
	return storey_fish_carried(H, "chisel")

// ---------------------------------------------------------------- picking the ends

/// Switchgear or an outlet on N of storey s that a cable through the wall in dir from N would feed, or null.
/proc/storey_fish_fitting(turf/N, s, back)
	if (!N)
		return null
	for (var/obj/structure/power_point/outlet/O in N) // any storey: the storey is checked below
		if (!QDELETED(O) && storey_of(O) == s && (!O.anchored || O.dir == back))
			return O
	for (var/obj/structure/power_protection/P in N) // any storey: the storey is checked below
		if (!QDELETED(P) && storey_of(P) == s)
			return P
	return null

/// The cable on N of storey s with an end pointing back, or null.
/proc/storey_fish_cable_end(turf/N, s, back)
	if (!N)
		return null
	for (var/obj/structure/cable/C in N) // any storey: the storey is checked below
		if (!QDELETED(C) && storey_of(C) == s && (back in C.cable_ends()))
			return C
	return null

/// TRUE when a run through wall W can carry on into the tile in dir.
/proc/storey_fish_open(atom/W, dir)
	var/turf/N = get_step(W, dir)
	if (!N || N.density)
		return FALSE
	var/atom/next = service_wall_at(N, service_wall_storey(W))
	return !next || service_wall_chased(next)

/// The two ends of a cable fished through wall W for viewer H, as list(end_a, end_b).
/proc/storey_fish_cable_ends(atom/W, mob/living/human/H)
	var/s = service_wall_storey(W)
	var/list/wants = list()
	var/list/opens = list()
	for (var/d in cardinal)
		var/turf/N = get_step(W, d)
		var/back = cable_reverse_dir(d)
		if (storey_fish_cable_end(N, s, back) || storey_fish_fitting(N, s, back))
			wants += d
		if (storey_fish_open(W, d))
			opens += d
	if (wants.len >= 2)
		for (var/d in wants)
			if (cable_reverse_dir(d) in wants)
				return list(d, cable_reverse_dir(d))
		return list(wants[1], wants[2])
	if (wants.len == 1)
		var/a = wants[1]
		if (cable_reverse_dir(a) in opens)
			return list(a, cable_reverse_dir(a))
		for (var/d in opens)
			if (d != a)
				return list(a, d)
		return list(a, cable_reverse_dir(a))
	// Nothing waits: straight across, on the line from the viewer where it is open.
	var/from = get_dir(W, H)
	for (var/d in list(from & (NORTH|SOUTH), from & (EAST|WEST), NORTH, EAST))
		if (d && (d in opens) && (cable_reverse_dir(d) in opens))
			return list(d, cable_reverse_dir(d))
	var/side = from & (NORTH|SOUTH) ? NORTH : EAST
	return list(side, cable_reverse_dir(side))

// ---------------------------------------------------------------- the orders

/// Why H cannot fish through the wall W at all, or null.
/proc/storey_fish_refusal(mob/living/human/H, atom/W)
	if (!W)
		return "Pick a built wall to fish a run through."
	if (!istype(H) || H.stat != CONSCIOUS || H.incapacitated() || H.restrained())
		return "You cannot work on a wall just now."
	if (H.z != W.z || storey_of(H) != service_wall_storey(W))
		return "Fish runs through the walls of the storey you stand on."
	if (get_dist(H, W) > STOREY_FISH_REACH)
		return "That wall is too far away: come within [STOREY_FISH_REACH] tiles of it."
	return null

/// Cuts the chase into W for H when it has none. Returns null when the wall is chased, or why not.
/proc/storey_fish_chase(mob/living/human/H, atom/W)
	if (service_wall_chased(W))
		return null
	var/obj/item/tool = storey_fish_chase_tool(H, W)
	if (!tool)
		return service_wall_hard(W) ? "Carry a pickaxe to cut a chase into \the [W]." : "Carry a chisel or a pickaxe to cut a chase into \the [W]."
	H.visible_message(SPAN_NOTICE("[H] starts cutting a chase into \the [W]."), SPAN_NOTICE("You start cutting a chase into \the [W] with \the [tool]."))
	if (!do_after(H, service_wall_chase_time(W), W, FALSE) || QDELETED(W))
		return "You stop before the chase is cut."
	if (!service_wall_chased(W))
		service_wall_open_chase(W)
	return null

/// Fishes a cable through wall W for H. Returns null when done, or why not.
/proc/storey_fish_cable(mob/living/human/H, atom/W)
	var/why = storey_fish_refusal(H, W)
	if (why)
		return why
	if (service_wall_cable(W))
		return "A cable already runs through \the [W]."
	var/obj/item/stack/cable_coil/coil = storey_fish_carried(H, "coil")
	if (!coil)
		return "Carry a cable coil to fish a cable through \the [W]."
	why = storey_fish_chase(H, W)
	if (why)
		return why
	H.visible_message(SPAN_NOTICE("[H] starts fishing a cable through \the [W]."), SPAN_NOTICE("You start fishing a cable through \the [W]."))
	if (!do_after(H, STOREY_FISH_TIME, W, FALSE) || QDELETED(W) || QDELETED(coil) || coil.amount < 1)
		return "You stop before the cable is through."
	why = storey_fish_refusal(H, W)
	if (why)
		return why
	if (service_wall_cable(W))
		return "A cable already runs through \the [W]."
	var/list/ends = storey_fish_cable_ends(W, H)
	var/s = service_wall_storey(W)
	if (!cable_endpoints_available(get_turf(W), ends[1], ends[2], modular_wiring_frame(get_turf(W)), s))
		return "Another cable in \the [W] already takes one of those ends."
	var/obj/structure/cable/C = storey_fish_new_cable(get_turf(W), s, ends[1], ends[2], coil, H)
	coil.use(1)
	var/list/joined = list()
	for (var/d in ends)
		var/what = storey_fish_lead(H, C, d, coil)
		if (what)
			joined += what
	C.rebuild_supply()
	storey_plan_changed()
	H.visible_message(SPAN_NOTICE("[H] fishes a cable through \the [W]."), SPAN_NOTICE("You fish a cable through \the [W]."))
	if (joined.len)
		return "The cable is through \the [W], joined to [english_list(joined)]."
	return "The cable is through \the [W], running [dir2text(ends[1])] to [dir2text(ends[2])]."

/// Joins the end of wall cable C in dir to what waits there: a cable, or an outlet or switchgear with a short lead under it. Returns words for what it joined, or null.
/proc/storey_fish_lead(mob/living/human/H, obj/structure/cable/C, dir, obj/item/stack/cable_coil/coil)
	var/turf/N = get_step(C, dir)
	var/s = storey_of(C)
	var/back = cable_reverse_dir(dir)
	var/obj/structure/cable/end = storey_fish_cable_end(N, s, back)
	var/obj/structure/fitting = storey_fish_fitting(N, s, back)
	if (!fitting)
		return end ? "the cable to the [dir2text(dir)]" : null
	if (!end)
		if (QDELETED(coil) || coil.amount < 1 || !cable_endpoints_available(N, back, dir, modular_wiring_frame(N), s))
			return null
		end = storey_fish_new_cable(N, s, back, dir, coil, H)
		coil.use(1)
		if (!end.hidden_run && !hidden_run_refusal(end, "floor"))
			end.hide_run("floor")
	if (istype(fitting, /obj/structure/power_point/outlet))
		var/obj/structure/power_point/outlet/O = fitting
		if (!O.anchored && storey_fish_carried(H, "wrench"))
			O.face_wall(back)
			O.anchored = TRUE
		if (O.anchored && !O.in_service())
			SET_LAZY_ON(O, powersource, end)
			O.attach_cable()
			O.serve_nearby()
		return O.in_service() ? "\the [O]" : "the cable under \the [O] (secure it with a wrench)"
	var/obj/structure/power_protection/P = fitting
	if (P.anchored && !P.in_service())
		SET_LAZY_ON(P, powersource, end)
		P.attach_cable()
	return P.in_service() ? "\the [P]" : "the cable under \the [P] (secure it with a wrench)"

/// Fishes the pipe beside wall W into its chase for H. Returns null when done, or why not.
/proc/storey_fish_pipe(mob/living/human/H, atom/W)
	var/why = storey_fish_refusal(H, W)
	if (why)
		return why
	if (service_wall_pipe(W))
		return "A pipe already runs through \the [W]."
	if (!storey_fish_carried(H, "wrench"))
		return "Carry a wrench to work a pipe into \the [W]."
	if (!storey_fish_pipe_beside(W, H))
		return "Build a water pipe, factory pipe or sewer pipe beside \the [W] first, on this storey."
	why = storey_fish_chase(H, W)
	if (why)
		return why
	var/obj/structure/P = storey_fish_pipe_beside(W, H)
	if (!P)
		return "The pipe beside \the [W] is gone."
	var/turf/from = get_turf(P)
	H.visible_message(SPAN_NOTICE("[H] starts working \the [P] into \the [W]."), SPAN_NOTICE("You start working \the [P] into the chase in \the [W]."))
	if (!do_after(H, STOREY_FISH_TIME, W, FALSE) || QDELETED(W) || QDELETED(P) || P.loc != from)
		return "You stop before the pipe is in."
	if (service_wall_pipe(W))
		return "A pipe already runs through \the [W]."
	if (istype(W, /obj/structure/loft))
		var/obj/structure/loft/L = W
		L.storey_wall_move_pipe(P, get_turf(W))
	else
		building_service_move(P, get_turf(W))
	storey_plan_changed()
	H.visible_message(SPAN_NOTICE("[H] fits \the [P] into \the [W]."), SPAN_NOTICE("You fit \the [P] into the chase in \the [W]."))
	return "\The [P] is in \the [W]."

/// The pipe piece standing beside wall W on its storey, on H's own tile first, then the nearest to H. Null when none.
/proc/storey_fish_pipe_beside(atom/W, mob/living/human/H)
	var/s = service_wall_storey(W)
	var/obj/structure/best = null
	var/best_dist = 0
	for (var/d in cardinal)
		var/turf/N = get_step(W, d)
		if (!N || service_wall_at(N, s))
			continue
		for (var/obj/structure/O in N) // any storey: the storey is checked below
			if (QDELETED(O) || !building_service_pipe(O) || storey_of(O) != s)
				continue
			var/dist = get_dist(O, H)
			if (!best || dist < best_dist)
				best = O
				best_dist = dist
	return best

// ---------------------------------------------------------------- the SERVICES page

/// Words for the chase of the wall on T of storey s, or null when no wall that takes one stands there.
/proc/storey_plan_wall_text(turf/T, s)
	var/atom/W = service_wall_at(T, s)
	if (!W)
		return null
	if (!service_wall_chased(W))
		return "No chase is cut in this wall yet. Fishing cuts one with a [service_wall_hard(W) ? "pickaxe" : "chisel or pickaxe"] you carry."
	var/list/runs = list()
	if (service_wall_cable(W))
		runs += "a cable"
	var/obj/P = service_wall_pipe(W)
	if (P)
		runs += P.name
	if (!runs.len)
		return "An empty chase runs through this wall."
	return "[capitalize(english_list(runs))] run[runs.len == 1 ? "s" : ""] in the chase of this wall."

#undef STOREY_FISH_REACH
#undef STOREY_FISH_TIME
