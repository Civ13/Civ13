// Shear legs and cranes (lifting_machines.dm, power_cranes.dm) hoist between
// storeys as they do between levels. Loads are pulled free on stairs and
// ladders between storeys, so an anvil, a furnace or an engine only gets onto
// a loft, a rooftop or a ship's upper deck on a hoist.
//   - Raising takes a load beside the hoist, on the hoist's storey, up through
//     open air over it (no floor and no roof over the load) onto a floor of a
//     storey above within the hoist's reach: a loft floor or a rooftop.
//   - Lowering takes it from the hoist's storey down through open air beside
//     the hoist to a floor of a storey below, or to the ground.
//   - From a storey, click the hoist with an empty hand to haul up something
//     lying on the storey below, under open air within reach.
//   - A crane up on a storey hauls up from any storey below it within its
//     height, the ground too, under open air within reach.
//   - The hauler picks where on the storey the load is set down, among the
//     clear spots within reach (nearest first).
// Shear legs move one storey, a treadwheel crane two, a steam crane three, a
// tower crane six and one more for each mast section built into it
// (storey_levels). Where storeys replace the upper levels
// (storey_levels_retired.dm), the hoist offers no level above.

// The most landing spots a hauler is offered on one storey, nearest first.
#define STOREY_HOIST_SPOTS 24

/// Returns TRUE when a load on storey from at T has open air over it up to storey up.
/proc/storey_hoist_column_open(turf/T, from, up)
	if (!T)
		return FALSE
	if (storey_ladder_under_roof(T, from))
		return FALSE
	for (var/obj/structure/loft/P in T)
		if (!QDELETED(P) && P.storey > from && P.storey <= up)
			return FALSE
	return TRUE

/// Returns why load cannot stand on storey s, or null.
/proc/storey_hoist_load_problem(atom/movable/load, s)
	if (s > 0 && istype(load, /obj/structure) && !storey_fitting_type(load.type))
		return "\The [load] can't stand up on a storey."
	return null

/// Returns TRUE when T is clear ground or floor of storey s for a load to land on.
/proc/storey_hoist_landing_clear(turf/T, s, atom/movable/load)
	if (!T)
		return FALSE
	if (s <= 0)
		if (!ledge_landing_clear(T) || loft_at(T, 0))
			return FALSE
		if (istype(load, /obj/structure))
			for (var/obj/structure/S in T) // any storey: the storey is checked below
				if (S.density && !S.storey_fitting && S != load)
					return FALSE
		return TRUE
	if (!loft_walkable(T, null, s))
		return FALSE
	for (var/mob/living/M in T) // any storey: the storey is checked below
		if (storey_of(M) == s)
			return FALSE
	return TRUE

/// Returns the clear floor of storey s within the hoist's reach nearest it, or null.
/obj/structure/workshop_machine/shear_legs/proc/storey_landing(s, atom/movable/load, from = null)
	var/turf/centre = get_turf(src)
	var/turf/best = null
	var/best_dist = 0
	for (var/turf/T in range(reach, centre))
		if (!storey_hoist_landing_clear(T, s, load))
			continue
		// Lowered, the load passes the storeys between through open air over the landing.
		if (!isnull(from) && from > s && !storey_hoist_column_open(T, s, from))
			continue
		var/d = get_dist(T, centre)
		if (!best || d < best_dist)
			best = T
			best_dist = d
	return best

/// Returns the clear floors of storey s within the hoist's reach, nearest first: label = turf.
/obj/structure/workshop_machine/shear_legs/proc/storey_landing_spots(s, atom/movable/load, from = null)
	var/turf/centre = get_turf(src)
	var/list/found = list()
	for (var/d = 0 to reach)
		for (var/turf/T in range(d, centre))
			if (get_dist(T, centre) != d || !storey_hoist_landing_clear(T, s, load))
				continue
			if (!isnull(from) && from > s && !storey_hoist_column_open(T, s, from))
				continue
			found[storey_hoist_spot_label(T, centre)] = T
			if (length(found) >= STOREY_HOIST_SPOTS)
				return found
	return found

/// Returns where T lies from centre in words, such as "2 north, 1 east".
/proc/storey_hoist_spot_label(turf/T, turf/centre)
	var/list/parts = list()
	var/dy = T.y - centre.y
	var/dx = T.x - centre.x
	if (dy)
		parts += "[abs(dy)] [dy > 0 ? "north" : "south"]"
	if (dx)
		parts += "[abs(dx)] [dx > 0 ? "east" : "west"]"
	return length(parts) ? jointext(parts, ", ") : "right here"

/// Asks H where on storey s to set load down, starting from landing. Returns the chosen turf, landing when there is no other choice, or null when H cancels.
/obj/structure/workshop_machine/shear_legs/proc/storey_pick_landing(mob/living/human/H, atom/movable/load, turf/landing, s, from = null)
	var/list/spots = storey_landing_spots(s, load, from)
	if (length(spots) < 2)
		return landing
	var/choice = player_input(H, "Where should \the [load] be set down? (Tiles from \the [src], nearest first.)", name, spots[1], "anything", spots, TRUE)
	if (!choice || !(choice in spots))
		return null
	return spots[choice]

/// Adds the storeys this hoist can raise or lower load to into choices: label = list(turf, storey).
/obj/structure/workshop_machine/shear_legs/proc/storey_haul_choices(atom/movable/load, list/choices)
	if (!length(loft_pieces) || !load)
		return
	var/from = storey_of(src)
	if (storey_of(load) != from)
		return
	var/turf/LT = get_turf(load)
	for (var/i = 1 to storey_levels)
		var/up = from + i
		if (!storey_hide_level(up) || !storey_hoist_column_open(LT, from, up))
			break
		if (storey_hoist_load_problem(load, up))
			break
		var/turf/top = storey_landing(up, load)
		if (top)
			choices[i == 1 ? "Raise it onto the storey above" : "Raise it [i] storeys"] = list(top, up)
	for (var/i = 1 to storey_levels)
		var/down = from - i
		if (down < 0)
			break
		var/turf/bottom = storey_landing(down, load, from)
		if (bottom && !storey_hoist_load_problem(load, down))
			choices[down == 0 ? "Lower it to the ground" : (i == 1 ? "Lower it to the storey below" : "Lower it [i] storeys")] = list(bottom, down)

/// Returns TRUE when level z is a level this hoist may still haul to: not one that storeys replace.
/obj/structure/workshop_machine/shear_legs/proc/storey_level_allowed(level)
	return level && !(storeys_replace_levels() && storey_retired_level(level))

/// Returns TRUE when load can still go from where it is to storey s at destination.
/obj/structure/workshop_machine/shear_legs/proc/storey_route_valid(atom/movable/load, turf/destination, s)
	var/turf/source = load ? load.loc : null
	if (!istype(source) || !destination || source.z != z || destination.z != z || get_dist(destination, src) > reach)
		return FALSE
	var/from = storey_of(load)
	if (abs(s - from) > storey_levels || s == from || storey_hoist_load_problem(load, s))
		return FALSE
	if (!storey_hoist_landing_clear(destination, s, load))
		return FALSE
	if (s > from)
		return storey_hoist_column_open(source, from, s)
	return storey_hoist_column_open(destination, s, from)

/// Puts a load on the requested floor of its current tile, keeping contents inside it.
/proc/storey_load_set(atom/movable/load, s)
	if (QDELETED(load) || !isturf(load.loc))
		return FALSE
	var/turf/T = load.loc
	if (ishuman(load))
		var/mob/living/human/H = load
		if (H.buckled)
			return FALSE
		if (s)
			var/obj/structure/loft/L = loft_at(T, s)
			if (!L || L.blocks || !H.loft_board(L))
				return FALSE
		else
			H.loft_leave(null, "moved")
	else if (isitem(load))
		var/obj/item/I = load
		if (s)
			I.loft_item_put_up(s)
		else
			I.loft_item_lift()
	else if (isobj(load))
		var/obj/O = load
		O.storey_fitting_put(s)
	else
		return FALSE
	return !QDELETED(load) && load.loc == T && storey_of_own(load) == s

/// Attempts to restore the surviving parts of a shared-storey load on their departure floor.
/proc/storey_load_restore(list/ordered, turf/T, floor, failed_floor)
	for (var/atom/movable/A in ordered)
		if (QDELETED(A) || A.loc != T || storey_of_own(A) != failed_floor)
			continue
		try
			if (!storey_load_set(A, floor))
				log_debug("Storey load rollback could not return [A] to its departure floor.")
		catch (var/exception/e)
			log_debug("Storey load rollback could not return [A]: [e.name]")

/// Transfers an ordered load to another floor of the same tile or restores the surviving load.
/proc/storey_load_transfer(list/ordered, turf/T, from_floor, to_floor)
	if (!T || from_floor == to_floor)
		return FALSE
	for (var/atom/movable/A in ordered)
		if (QDELETED(A) || A.loc != T || storey_of(A) != from_floor || !(isobj(A) || ishuman(A)))
			return FALSE
		var/mob/living/human/H = A
		if (istype(H) && H.buckled)
			return FALSE
	try
		for (var/atom/movable/A in ordered)
			if (QDELETED(A) || A.loc != T || (storey_of(A) != to_floor && (storey_of(A) != from_floor || !storey_load_set(A, to_floor))))
				storey_load_restore(ordered, T, from_floor, to_floor)
				return FALSE
		for (var/atom/movable/A in ordered)
			if (QDELETED(A) || A.loc != T || storey_of(A) != to_floor)
				storey_load_restore(ordered, T, from_floor, to_floor)
				return FALSE
	catch (var/exception/e)
		storey_load_restore(ordered, T, from_floor, to_floor)
		throw e
	return TRUE

/// Loads on the storeys under this hoist within its height, under open air within reach: name = load.
/obj/structure/workshop_machine/shear_legs/proc/storey_loads_below()
	var/list/found = list()
	var/from = storey_of(src)
	if (from <= 0)
		return found
	for (var/turf/T in range(reach, get_turf(src)))
		for (var/obj/O in T) // any storey: the storey is checked below
			var/s = storey_of(O)
			if (O == src || s >= from || s < 0 || from - s > storey_levels || sling_problem(O) || storey_hoist_load_problem(O, from))
				continue
			if (!storey_hoist_column_open(T, s, from))
				continue
			found["[O.name] ([s ? "storey [s]" : "ground"], [length(found) + 1])"] = O
	return found

/// Hauls up something from the storey under this hoist for H. Returns TRUE when it took over the click.
/obj/structure/workshop_machine/shear_legs/proc/storey_attack_hand(mob/living/human/H)
	var/from = storey_of(src)
	if (from <= 0)
		return FALSE
	var/list/loads = storey_loads_below()
	if (!length(loads))
		to_chat(H, SPAN_NOTICE("Nothing unfastened lies on the storeys below within reach, under open air. To raise or lower something on this storey, drag it onto \the [src]."))
		return TRUE
	var/choice = player_input(H, "What should \the [src] haul up?", name, null, "anything", loads, TRUE)
	var/obj/load = choice ? loads[choice] : null
	if (!load || busy || !hauler_ready(H) || QDELETED(load) || sling_problem(load))
		return TRUE
	var/turf/landing = storey_landing(from, load)
	if (!landing)
		to_chat(H, SPAN_WARNING("Clear a spot on this storey within [reach] tiles of \the [src] to land the load on."))
		return TRUE
	landing = storey_pick_landing(H, load, landing, from)
	if (!landing || busy || !hauler_ready(H) || QDELETED(load))
		return TRUE
	haul(H, load, landing, from)
	return TRUE

#undef STOREY_HOIST_SPOTS
