// ============================================================
// Conversions: car to tank and back (docs/vehicle-maintenance.md, part 4c)
// ------------------------------------------------------------
// A hand-built car becomes a tank in three jobs, all by hand or from the
// Inspect vehicle window:
//
// - Axis swap: with the vehicle stopped, its engine off and at least one
//   corner on a jack, a loose axis of the other kind (a heavy axis for a car,
//   a car axis for a heavy vehicle) standing beside it takes the old one's
//   place. The vehicle is taken apart and assembled again round the new axis
//   in the same facing, keeping its name, paint, battery, key and sheet tag;
//   the old axis is left loose where the new one stood. The heavy axis
//   carries 2500 weight, is slower and crushes what it drives over, and its
//   crew leave by the hatch: all the rules the heavy axis already has.
// - Armour plates bolt onto open outer sides of a heavy vehicle, like body
//   panels (vehicle_body_parts.dm), and give the armour of the stock tank
//   wall. Plates a player fitted come off again with a wrench; a stock tank's
//   own armour does not.
// - Turret: a built tank turret beside a heavy vehicle is set on its middle
//   frame with any loose tank cannon, machine gun and crew seats beside it,
//   and fitted (vehicle_turret.dm, fit_parts()).
// ============================================================

#define VEHICLE_SWAP_TIME (20 SECONDS)
#define VEHICLE_TURRET_TIME (10 SECONDS)
#define VEHICLE_CONVERT_REACH 2

/obj/item/vehicle_body_part/armour_plate
	name = "armour plate"
	desc = "A thick rolled steel plate drilled for bolts. It goes on an open side of a heavy vehicle and gives the cover of a tank's own armour. Hold it with a wrench in your other hand and use it on the frame."
	icon_state = "armour_plate"
	default_wall = "c_armoredwall"

/obj/structure/vehicleparts/frame
	// Sides holding armour plates a player bolted on; only these come off.
	var/list/plated = null

/// Returns TRUE when this frame's vehicle takes armour plates: a heavy axis.
/obj/structure/vehicleparts/frame/proc/armour_allowed()
	return istype(axis, /obj/structure/vehicleparts/axis/heavy)

// ------------------------------------------------------------ axis swap

/// Returns TRUE when A is a heavy axis.
/proc/vehicle_axis_heavy(obj/structure/vehicleparts/axis/A)
	return istype(A, /obj/structure/vehicleparts/axis/heavy)

/// Returns a loose, unassembled axis of the other kind beside this vehicle, or null.
/obj/structure/vehicleparts/axis/proc/swap_candidate()
	var/want_heavy = !vehicle_axis_heavy(src)
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/obj/structure/vehicleparts/axis/N in range(VEHICLE_CONVERT_REACH, F))
			if (N == src || N.components.len)
				continue
			if (!istype(N, /obj/structure/vehicleparts/axis/car) && !istype(N, /obj/structure/vehicleparts/axis/heavy))
				continue
			if (vehicle_axis_heavy(N) == want_heavy)
				return N
	return null

/// Returns why H cannot swap this vehicle's axis for N, or null.
/obj/structure/vehicleparts/axis/proc/swap_refusal(obj/structure/vehicleparts/axis/N, mob/living/human/H)
	if (!uses_starter())
		return "only cars and heavy vehicles change axis"
	if (!N)
		return "set a loose [vehicle_axis_heavy(src) ? "car" : "heavy"] axis beside it first"
	var/why = take_apart_refusal(H)
	if (why)
		return why
	if (!jacked_frame())
		return "put a jack under it first"
	return null

/// Swaps this vehicle onto axis N in the same facing. Returns null on success, or why it could not.
/obj/structure/vehicleparts/axis/proc/swap_axis(obj/structure/vehicleparts/axis/N)
	var/facing = dir
	var/turf/here = get_turf(src)
	var/turf/there = get_turf(N)
	if (!here || !there)
		return "there is no room"
	var/old_name = name
	var/old_color = color
	take_apart()
	N.forceMove(here)
	forceMove(there)
	N.name = old_name
	N.color = old_color
	var/why = N.assemble(facing)
	if (why)
		N.take_apart()
		N.name = initial(N.name)
		N.color = initial(N.color)
		N.forceMove(there)
		forceMove(here)
		name = old_name
		color = old_color
		assemble(facing)
		return why
	N.battery_charge = battery_charge
	battery_charge = initial(battery_charge)
	N.vehicle_sheet_code = vehicle_sheet_code
	vehicle_sheet_code = null
	if (keyed_vehicle_id)
		N.keyed_vehicle_id = keyed_vehicle_id
		N.key_generation = key_generation
		keyed_vehicle_id = null
		key_generation = 0
		if (N.engine)
			N.engine.key_axis = N
	name = initial(name)
	color = initial(color)
	if (GLOB.nanomanager)
		GLOB.nanomanager.close_uis(src)
	return null

/// H swaps this vehicle onto the loose axis beside it. Returns the new axis, or null.
/obj/structure/vehicleparts/axis/proc/swap_axis_by(mob/living/human/H)
	var/obj/structure/vehicleparts/axis/N = swap_candidate()
	var/why = swap_refusal(N, H)
	if (why)
		to_chat(H, SPAN_WARNING("You can't change its axis: [why]."))
		return null
	H.visible_message(SPAN_NOTICE("[H] starts changing \the [src] onto \the [N]."))
	if (!do_after(H, trade_time(H, VEHICLE_SWAP_TIME, "mechanic"), src) || QDELETED(N) || swap_refusal(N, H))
		return null
	why = swap_axis(N)
	if (why)
		to_chat(H, SPAN_WARNING("It would not go back together on \the [N]: [why]. It is back on its old axis."))
		return null
	log_game("[key_name(H)] changed the vehicle [N.name] onto a [vehicle_axis_heavy(N) ? "heavy" : "car"] axis at [N.x],[N.y],[N.z].")
	H.visible_message(SPAN_NOTICE("[H] changes \the [N] onto its new axis."))
	return N

// ------------------------------------------------------------ turret

/// Returns a built tank turret standing on this vehicle's frames, or null.
/obj/structure/vehicleparts/axis/proc/fitted_turret()
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/obj/structure/turret/built/B = locate() in get_turf(F)
		if (B)
			return B
	return null

/// Returns the frame nearest the middle of the vehicle, where a turret goes.
/obj/structure/vehicleparts/axis/proc/middle_frame()
	var/sx = 0
	var/sy = 0
	var/n = 0
	for (var/obj/structure/vehicleparts/frame/F in components)
		sx += F.x
		sy += F.y
		n++
	if (!n)
		return null
	var/obj/structure/vehicleparts/frame/best = null
	var/best_d = 1000
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/d = abs(F.x - sx / n) + abs(F.y - sy / n)
		if (d < best_d)
			best_d = d
			best = F
	return best

/// Returns a loose structure of type path beside this vehicle that nobody uses, or null.
/obj/structure/vehicleparts/axis/proc/loose_beside(path)
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/obj/structure/S in range(VEHICLE_CONVERT_REACH, F))
			if (!istype(S, path))
				continue
			// A built turret stands anchored on its own; it is loose when no vehicle carries it.
			if (istype(S, /obj/structure/turret/built))
				if (locate(/obj/structure/vehicleparts/frame) in get_turf(S))
					continue
			else if (S.anchored)
				continue
			if (istype(S, /obj/structure/bed/chair))
				var/obj/structure/bed/chair/C = S
				if (C.buckled_mob)
					continue
			return S
	return null

/// Returns why H cannot fit a turret to this vehicle now, or null.
/obj/structure/vehicleparts/axis/proc/turret_refusal(mob/living/human/H)
	if (!vehicle_axis_heavy(src))
		return "only a heavy vehicle carries a turret"
	if (!hand_built)
		return "only a hand-built vehicle takes new parts"
	var/obj/structure/turret/built/B = fitted_turret()
	if (B)
		var/list/lacks = B.lacking()
		if (!lacks.len)
			return "its turret is already fitted"
		if (!loose_beside(/obj/structure/cannon/modern/tank) && !loose_beside(/obj/structure/bed/chair/gunner))
			return "its turret still needs [english_list(lacks)] beside the vehicle"
		return null
	if (!loose_beside(/obj/structure/turret/built))
		return "set a tank turret beside it first"
	return null

/// Sets a loose turret on the middle frame, brings the loose cannon and seats onto its tile and fits them. Returns the turret, or null.
/obj/structure/vehicleparts/axis/proc/fit_turret()
	var/obj/structure/turret/built/B = fitted_turret()
	if (!B)
		var/obj/structure/vehicleparts/frame/M = middle_frame()
		B = loose_beside(/obj/structure/turret/built)
		if (!B || !M)
			return null
		B.forceMove(get_turf(M))
	var/turf/T = get_turf(B)
	for (var/path in list(/obj/structure/cannon/modern/tank, /obj/structure/bed/chair/gunner, /obj/structure/bed/chair/loader, /obj/structure/bed/chair/commander))
		var/obj/structure/S = loose_beside(path)
		if (S && get_turf(S) != T)
			S.forceMove(T)
	for (var/obj/item/weapon/gun/projectile/automatic/stationary/G in range(VEHICLE_CONVERT_REACH, T))
		if (turret_can_take_gun(G) && !G.anchored)
			G.forceMove(T)
			break
	fit_parts()
	B.fit()
	centre_turret(B)
	return B

/// Offsets turret B so it draws over the middle of the hull, not over the one frame it stands on.
/obj/structure/vehicleparts/axis/proc/centre_turret(obj/structure/turret/B)
	var/turf/T = get_turf(B)
	var/sx = 0
	var/sy = 0
	var/n = 0
	for (var/obj/structure/vehicleparts/frame/F in components)
		sx += F.x
		sy += F.y
		n++
	if (!T || !n)
		return
	// Pixels from the turret's tile to the hull's middle, on the map.
	var/wx = round((sx / n - T.x) * world.icon_size)
	var/wy = round((sy / n - T.y) * world.icon_size)
	// turret_x and turret_y are kept as the vehicle faces south (turret.dm update_dir()).
	switch (dir)
		if (NORTH)
			B.turret_x = -wx
			B.turret_y = -wy
		if (WEST)
			B.turret_x = -wy
			B.turret_y = wx
		if (EAST)
			B.turret_x = wy
			B.turret_y = -wx
		else
			B.turret_x = wx
			B.turret_y = wy
	B.update_icon()

/// H fits a turret to this vehicle. Returns TRUE when something was fitted.
/obj/structure/vehicleparts/axis/proc/fit_turret_by(mob/living/human/H)
	var/why = turret_refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING("You can't fit a turret: [why]."))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] starts fitting a turret to \the [src]."))
	if (!do_after(H, trade_time(H, VEHICLE_TURRET_TIME, "mechanic"), middle_frame()) || turret_refusal(H))
		return FALSE
	var/obj/structure/turret/built/B = fit_turret()
	if (!B)
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] fits \the [B] to \the [src]."))
	to_chat(H, SPAN_NOTICE(B.fitting_text()))
	return TRUE

// ------------------------------------------------------------ the window

/// Returns the Inspect window rows for the axis and turret.
/obj/structure/vehicleparts/axis/proc/conversion_rows()
	. = list()
	var/heavy = vehicle_axis_heavy(src)
	. += list(panel_row("Axis", heavy ? "Heavy axis (tank)" : "Car axis", "good", list(panel_button(heavy ? "Swap for a car axis" : "Swap for a heavy axis", "job", job_id("swap_axis")))))
	if (heavy)
		var/obj/structure/turret/built/B = fitted_turret()
		if (B)
			var/list/lacks = B.lacking()
			. += list(panel_row("Turret", lacks.len ? "Needs [english_list(lacks)]" : "Fitted", lacks.len ? "warn" : "good", lacks.len ? list(panel_button("Fit parts", "job", job_id("fit_turret"))) : null))
		else
			. += list(panel_row("Turret", "None", "muted", list(panel_button("Fit", "job", job_id("fit_turret")))))

#undef VEHICLE_SWAP_TIME
#undef VEHICLE_TURRET_TIME
#undef VEHICLE_CONVERT_REACH
