// ============================================================
// Cells of a station deck, as the Wizard's spells see them
// ------------------------------------------------------------
// A cell is a turf and a storey. Spells reach only the cells of the caster's
// own deck that air could reach from where they stand: a wall, a shut door, a
// window, a hole in the floor and open space all stop them, so nothing goes
// through a deck or out through the hull. Travel spells look for a cell with
// breathable air to land on (compartments.dm).
// ============================================================

/// TRUE when someone could stand on turf T on storey: a floor that holds air, with nothing solid or standing on it. mover is left out.
/proc/station_cell_free(turf/T, storey, mob/mover = null)
	if (!istype(T) || compartment_tile_closed(T, storey)) // compartments.dm
		return FALSE
	if (storey)
		return !!loft_walkable(T, mover, storey) // loft_storeys.dm
	if (T.density)
		return FALSE
	for (var/atom/movable/A in T) // any storey: the storey is checked below
		if (A.density && A != mover && !(A.flags & ON_BORDER) && storey_of(A) == 0)
			return FALSE
	return TRUE

/// TRUE when someone landing on turf T on storey can stand and breathe there.
/proc/station_cell_safe(turf/T, storey, mob/mover = null)
	if (!station_cell_free(T, storey, mover))
		return FALSE
	var/datum/compartment/R = compartment_at(T, storey)
	return R && !R.breaches && R.air().breathable()

/// TRUE when turf T has any floor or wall of storey on it, indoors: where someone without a body can pass. Open space and rooftops are not.
/proc/station_cell_built(turf/T, storey)
	if (!istype(T) || compartment_cell_vacuum(T, storey))
		return FALSE
	return storey ? !!loft_at(T, storey) : TRUE

/// The cells within reach steps of turf T that air could reach on the same storey, T first: turf = steps.
/proc/station_cells_reached(turf/T, storey, reach)
	. = list()
	if (!istype(T))
		return
	.[T] = 0
	var/i = 0
	while (i < length(.))
		var/turf/here = .[++i]
		var/steps = .[here]
		if (steps >= reach)
			continue
		for (var/d in cardinal)
			var/turf/N = get_step(here, d)
			if (!N || !isnull(.[N]) || compartment_tile_closed(N, storey))
				continue
			.[N] = steps + 1

/// TRUE when nothing closes the straight line from turf A to turf B on storey. B itself may be closed.
/proc/station_line_open(turf/A, turf/B, storey)
	if (!A || !B || A.z != B.z)
		return FALSE
	for (var/turf/T in getline(A, B))
		if (T != A && T != B && compartment_tile_closed(T, storey))
			return FALSE
	return TRUE

/// The living people and animals on turf T on storey.
/proc/station_living_on(turf/T, storey)
	. = list()
	for (var/mob/living/M in T) // any storey: the storey is checked below
		if (M.stat != DEAD && storey_of(M) == storey)
			. += M

/// Puts M on turf T on storey at once, letting go of whatever holds them. Returns TRUE when they stand there.
/proc/station_put(mob/living/M, turf/T, storey)
	if (QDELETED(M) || !istype(T))
		return FALSE
	if (M.buckled)
		M.buckled.unbuckle_mob()
	M.stop_pulling()
	for (var/obj/item/weapon/grab/G in M.grabbed_by)
		qdel(G)
	M.forceMove(T)
	if (ishuman(M))
		var/mob/living/human/H = M
		H.loft_wake_on(storey)
	else if (storey)
		storey_put_new(M, storey) // storey_world_queries.dm
	return M.loc == T && storey_of(M) == storey

/// Shoves M up to tiles cells in direct along their own storey, a cell a tick, stopping at anything solid. Hitting something hurts.
/proc/station_shove(mob/living/M, direct, tiles)
	if (QDELETED(M) || !isturf(M.loc) || tiles <= 0)
		return
	var/storey = storey_of(M)
	var/turf/N = get_step(M, direct)
	if (!station_cell_free(N, storey, M))
		if (N && compartment_tile_closed(N, storey) && !compartment_cell_vacuum(N, storey))
			M.adjustBruteLoss(5)
			playsound(M.loc, 'sound/weapons/thudswoosh.ogg', 50, TRUE)
		return
	station_put(M, N, storey)
	if (tiles > 1)
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(station_shove), M, direct, tiles - 1), 1)

// ---------------------------------------------------------------- places aboard

/// The places a wizard can name, and the rooms each one stands for (room_description markers of the station map).
/proc/station_wizard_places()
	var/static/list/places = null
	if (!places)
		places = list(
			"Command" = list("Deck 3 - Briefing Room", "Deck 3 - Meeting Room", "Deck 3 - Bridge Walk East", "Deck 3 - Bridge Walk West", "Deck 3 - Communications"),
			"Security" = list("Deck 2 - Security Wing", "Deck 2 - Security Checkpoint", "Deck 2 - Courtroom", "Deck 2 - Visiting Room"),
			"Engineering" = list("Deck 1 - Engineering Hall", "Deck 1 - Engineering Workshop", "Deck 1 - Turbine Hall", "Deck 1 - Reactor Hall", "Deck 1 - Atmospherics"),
			"Supply" = list("Deck 1 - Supply Hall", "Deck 1 - Cargo Bay", "Deck 1 - Warehouse", "Deck 1 - Mail Room"),
			"Medical" = list("Deck 2 - Medbay Hall", "Deck 2 - Medbay Lobby", "Deck 2 - Patient Ward", "Deck 2 - Medical Storage"),
			"Science" = list("Deck 2 - Science Wing", "Deck 2 - Research and Development", "Deck 2 - Robotics", "Deck 2 - Sample Lab"),
			"Service" = list("Deck 2 - Bar Walk East", "Deck 2 - Bar Walk West", "Deck 2 - Kitchen", "Deck 2 - Library", "Deck 2 - Chapel", "Deck 2 - Hydroponics"),
			"Crew deck" = list("Deck 3 - Crew Hall", "Deck 3 - Recreation Hall", "Deck 3 - Mess Hall", "Deck 3 - Gym"),
			"Maintenance" = list("Maint A - North Tunnel", "Maint A - South Tunnel", "Maint A - East Tunnel", "Maint A - West Tunnel", "Maint B - North Tunnel", "Maint B - South Tunnel", "Maint B - East Tunnel", "Maint B - West Tunnel"),
		)
	return places

/// A free cell with good air in one of the rooms place stands for (any place when null), as list(turf, storey), or null when there is none. mover is who will land there.
/proc/station_wizard_landing(place = null, mob/mover = null)
	var/list/places = station_wizard_places()
	var/list/wanted = list()
	if (place)
		wanted = places[place]
	else
		for (var/name in places)
			wanted += places[name]
	if (!length(wanted))
		return null
	var/list/markers = list()
	for (var/obj/structure/room_description/D in room_description_markers)
		if ((D.room_name in wanted) && isturf(D.loc))
			markers += D
	while (markers.len)
		var/obj/structure/room_description/D = pick_n_take(markers)
		var/list/cells = station_cells_reached(get_turf(D), D.room_storey, 4)
		while (cells.len)
			var/turf/T = pick(cells)
			cells -= T
			if (station_cell_safe(T, D.room_storey, mover))
				return list(T, D.room_storey)
	return null
