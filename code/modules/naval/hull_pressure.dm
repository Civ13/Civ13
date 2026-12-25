// A bounded pressure pocket for rebuilt surface ships, not a submarine
// atmosphere. Actual steel floors, paired ceilings, and closed watertight
// walls form pockets on the main deck or in the hold. Neither a cover nor
// a painted room is a seal. There is no underwater source of fresh room air.
//
// Every storey of her (naval/sub_storeys.dm) has pockets of its own: a room
// is a set of tiles on one storey, joined to the storeys above and below by
// the ladders and hatches between them. Room keys are "storey,x,y".

#define HULL_PRESSURE_MIN_INTEGRITY 0.75

/datum/hull_ledger
	var/tmp/list/pressure_air = null
	var/tmp/list/pressure_rooms = null
	var/tmp/pressure_mapped_at = -1
	// Spots (list(turf, storey)) not inside a sealed room at the last scan, or
	// null when the last scan could not map her.
	var/tmp/list/pressure_open = null

/// Returns TRUE when turf T holds an intact bulkhead or closed watertight door on storey (0: her deck).
/proc/hull_pressure_barrier(turf/T, storey = 0)
	for (var/obj/structure/hull_bulkhead/W in T) // any storey: the storey is checked below
		if (!QDELETED(W) && W.loc == T && W.storey_fitting == storey && W.health >= initial(W.health) * HULL_PRESSURE_MIN_INTEGRITY)
			return TRUE
	for (var/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight/D in T) // any storey: the storey is checked below
		if (!QDELETED(D) && D.loc == T && D.storey_fitting == storey && !D.state && D.health >= initial(D.health) * HULL_PRESSURE_MIN_INTEGRITY)
			return TRUE
	return FALSE

/// Returns TRUE when turf T has intact steel plating and a sound ceiling (the deck above or a roof) to hold pressure.
/proc/hull_pressure_shell(turf/T, turf/top = null)
	var/obj/covers/steelplating/F = locate() in T
	if (QDELETED(F) || F.loc != T || F.health < F.maxhealth * HULL_PRESSURE_MIN_INTEGRITY || istype(F, /obj/covers/steelplating/hold/breach))
		return FALSE
	if ((locate(/obj/structure/multiz) in T) || (locate(/obj/structure/cargo_hatch) in T)) // any storey: a ladder or hatch pierces her hull whatever deck it starts from
		return FALSE
	var/obj/covers/C
	if (top)
		// The existing main deck can be the hold's pressure ceiling.
		C = locate(/obj/covers/steelplating) in top
	else
		var/obj/roof/R = locate() in T
		if (QDELETED(R) || R.loc != T || R.onfire || R.health < initial(R.health) * HULL_PRESSURE_MIN_INTEGRITY)
			return FALSE
		// Her upper deck on this roof, plated (sub_storeys.dm), is the ceiling.
		if (storey_ceiling_sealed(T, 0))
			return TRUE
		C = R.building_floor()
		// A plated upper face or a solid concrete slab, not an ordinary
		// wood deck, awning, or glass roof. The slab belongs to this roof.
		if (!istype(C, /obj/covers/steelplating) && !istype(R, /obj/roof/concrete))
			return FALSE
		// A concrete roof with no level above (her deck over it is a storey) is its own slab.
		if (!C && istype(R, /obj/roof/concrete))
			return TRUE
	if (QDELETED(C) || C.health < C.maxhealth * HULL_PRESSURE_MIN_INTEGRITY || !isturf(C.loc))
		return FALSE
	if ((locate(/obj/structure/multiz) in C.loc) || (locate(/obj/structure/cargo_hatch) in C.loc))
		return FALSE
	return TRUE

/// Returns a text key for turf T on storey (0: her deck) relative to the hull's origin, or null when T is not on the hull.
/datum/hull_ledger/proc/pressure_key(turf/T, storey = 0)
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!T || !istype(B) || !B.placed() || (T.z != B.z && T.z != B.lower_z()))
		return null
	return "[T.z == B.z ? storey : -1],[T.x - B.px],[T.y - B.py]"

/// Rebuilds the map of sealed air pockets in the hull, at most once per tick.
/datum/hull_ledger/proc/pressure_scan()
	if (pressure_mapped_at == world.time)
		return
	pressure_mapped_at = world.time
	pressure_rooms = list()
	pressure_open = null
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed() || !B.offsets.len || B.offsets.len > SHIP_DRAUGHT_MAX_TILES)
		return
	pressure_open = list()
	var/list/main = B.cells()
	pressure_scan_storeys(main)
	pressure_scan_deck(B.lower_cells(main), main)
	// Vent by cell, not by room ID: opening or splitting bulkheads cannot
	// manufacture breaths. A remote room with all seals shut is unaffected.
	if (!pressure_air)
		return
	for (var/key in pressure_air.Copy())
		if (!pressure_rooms[key])
			pressure_air -= key

/// Scans one deck of the hull for sealed rooms, optionally using the deck above as the ceiling.
/datum/hull_ledger/proc/pressure_scan_deck(list/on_deck, list/above = null)
	var/list/shell = list()
	var/list/walls = list()
	var/list/wet = list()
	var/list/visited = list()
	var/split = depth_disabled && bays_split()
	for (var/i = 1, i <= on_deck.len, i++)
		var/turf/T = on_deck[i]
		if (!T)
			continue
		var/turf/top = above ? above[i] : null
		shell[T] = (!above || top) && hull_pressure_shell(T, top)
		walls[T] = hull_pressure_barrier(T)
		if (depth_disabled && hull_depth_underwater(T))
			var/bay = split ? cell_bay[i] : (bay_water.len ? 1 : 0)
			var/cap = bay ? bay_capacity(bay) : 0
			wet[T] = cap <= 0 || (split ? (bay_water[bay] >= cap * 0.98) : (water >= cap * 0.98))
	for (var/turf/seed in on_deck)
		if (visited[seed] || walls[seed])
			continue
		var/list/open = list(seed)
		var/list/keys = list()
		var/intact = TRUE
		visited[seed] = TRUE
		for (var/i = 1, i <= open.len, i++)
			var/turf/T = open[i]
			keys += pressure_key(T)
			if (!shell[T] || wet[T])
				intact = FALSE
			for (var/d in cardinal)
				var/turf/N = get_step(T, d)
				if (!N || isnull(shell[N]))
					// A docking collar to a base seals her edge (hull_docking.dm).
					if (!pressure_docked_edge(T, N))
						intact = FALSE
					continue
				if (walls[N])
					if (!shell[N])
						intact = FALSE
					continue
				if (!visited[N])
					visited[N] = TRUE
					open += N
		if (intact)
			for (var/key in keys)
				pressure_rooms[key] = keys

/// Returns TRUE when turf T on storey (0: her deck) lies in a sealed, intact room.
/datum/hull_ledger/proc/pressure_room_intact(turf/T, storey = 0)
	pressure_scan()
	var/key = pressure_key(T, storey)
	return key && pressure_rooms[key] ? TRUE : FALSE

/// Returns the sealed room list for turf T on storey (0: her deck) if it still holds air on a submerged hull, otherwise null.
/datum/hull_ledger/proc/pressure_room_air(turf/T, storey = 0)
	if (!depth_disabled || !pressure_air || !pressure_air.len || !submerged_built_hull_deck(T))
		return null
	pressure_scan()
	var/key = pressure_key(T, storey)
	var/list/room = key ? pressure_rooms[key] : null
	if (!islist(room))
		return null
	// A storey above her deck stays dry while its room is sealed, unless
	// water let down to it fills it (sub_storey_water.dm).
	if (storey > 0)
		if (storey_water_at(T, storey) < STOREY_WATER_FULL)
			return room
		for (var/k in room)
			if (storey_water && isnum(storey_water[k]) && storey_water[k] >= STOREY_WATER_FULL)
				pressure_air -= k
		return null
	var/bay = bay_at(T)
	if (!bay || bay_capacity(bay) <= 0 || water_at(T) >= bay_capacity(bay) * 0.98)
		for (var/k in room)
			pressure_air -= k
		return null
	return room

/// Returns TRUE when the room at T on storey has breathable air left. When consume is TRUE, uses up one breath.
/datum/hull_ledger/proc/pressure_breath(turf/T, consume = FALSE, storey = 0)
	var/list/room = pressure_room_air(T, storey)
	for (var/key in room)
		var/remaining = pressure_air[key]
		if (remaining <= 0)
			continue
		if (consume)
			pressure_air[key] = remaining - 1
		return TRUE
	return FALSE

// Called once, only on the first successful surface-to-sea-layer move.
// A saved submerged hull with no record conservatively starts with no air.
/// Fills every sealed room with a full supply of breaths before the hull descends.
/datum/hull_ledger/proc/pressure_prepare_descent()
	pressure_clear()
	pressure_scan()
	for (var/key in pressure_rooms)
		LAZYINITLIST(pressure_air)
		pressure_air[key] = HULL_PRESSURE_CELL_BREATHS

// A room's air (and the water standing on a storey over her deck) is kept by
// the offset of its cell from her pivot (pressure_key). A quarter turn turns
// every offset: left alone, every cell came out of the turn with no air, the
// bank paid to fill them all again and her crew were out on the seabed until
// it had.
/// Carries her stored air and storey water over a turn, from the offsets in was to the offsets in now (paired by index).
/datum/hull_ledger/proc/pressure_turn_keys(list/was, list/now)
	if (!islist(was) || !islist(now) || was.len != now.len || (!pressure_air && !storey_water))
		return
	var/list/moved = list()
	for (var/i in 1 to was.len)
		var/list/A = was[i]
		var/list/N = now[i]
		moved["[A[1]],[A[2]]"] = "[N[1]],[N[2]]"
	pressure_air = hull_offset_rekey(pressure_air, moved)
	storey_water = hull_offset_rekey(storey_water, moved)
	pressure_mapped_at = -1

/// Returns a copy of L, keyed "storey,x,y" by cell offset, with each offset moved as moved maps it.
/proc/hull_offset_rekey(list/L, list/moved)
	if (!L)
		return L
	. = list()
	for (var/key in L)
		var/comma = findtext(key, ",")
		var/onto = comma ? moved[copytext(key, comma + 1)] : null
		.[onto ? "[copytext(key, 1, comma)],[onto]" : key] = L[key]

/// Discards the stored room air and room map.
/datum/hull_ledger/proc/pressure_clear()
	pressure_air = null
	pressure_rooms = null
	pressure_mapped_at = -1

/// Returns a copy of the stored room air counts for saving, or null if none.
/datum/hull_ledger/proc/pressure_to_list()
	if (!pressure_air)
		return null
	pressure_scan()
	return pressure_air.Copy()

/// Restores the stored room air counts from a saved record, ignoring invalid entries.
/datum/hull_ledger/proc/pressure_from_list(list/record)
	pressure_clear()
	if (!depth_disabled || !islist(record))
		return
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed() || B.offsets.len > SHIP_DRAUGHT_MAX_TILES)
		return
	var/list/tiles = list()
	for (var/list/O in B.offsets)
		tiles["[O[1]],[O[2]]"] = TRUE
	// Keys are "storey,x,y": any storey of hers, on a tile of hers.
	for (var/key in record)
		if (!istext(key) || !isnum(record[key]) || record[key] < 0)
			continue
		var/list/parts = splittext(key, ",")
		if (parts.len != 3 || !tiles["[parts[2]],[parts[3]]"])
			continue
		var/storey = text2num(parts[1])
		if (!isnum(storey) || storey != round(storey))
			continue
		LAZYINITLIST(pressure_air)
		pressure_air[key] = clamp(round(record[key]), 0, HULL_PRESSURE_CELL_BREATHS)

// Doors can briefly open and close between life ticks. Vent while they are
// actually open, not only when someone next breathes beside one.
/// Marks the pressure map of the hull at turf T for rescanning after a change.
/proc/hull_pressure_changed(turf/T)
	if (!hull_ledgers.len || !T)
		return
	var/datum/hull_ledger/L = hull_ledger_at(T)
	if (L && L.pressure_air)
		L.pressure_mapped_at = -1
		L.pressure_scan()

/// Returns TRUE when a sunken hull has breathable air at T on storey. When consume is TRUE, uses up one breath.
/proc/sunken_hull_pressure_breath(turf/T, consume = FALSE, storey = 0)
	if (!submerged_built_hull_deck(T))
		return FALSE
	var/datum/hull_ledger/L = hull_ledger_at(T)
	return L ? L.pressure_breath(T, consume, storey) : FALSE

// An oxygen-depleted but still sealed pocket is not open to the surrounding
// water. This never substitutes for a successful breath.
/// Returns TRUE when T on storey is inside a sunken hull room that still holds air.
/proc/sunken_hull_pressure_sheltered(turf/T, storey = 0)
	if (!submerged_built_hull_deck(T))
		return FALSE
	var/datum/hull_ledger/L = hull_ledger_at(T)
	var/list/room = L ? L.pressure_room_air(T, storey) : null
	for (var/key in room)
		if (isnum(L.pressure_air[key]))
			return TRUE
	return FALSE

#undef HULL_PRESSURE_MIN_INTEGRITY
