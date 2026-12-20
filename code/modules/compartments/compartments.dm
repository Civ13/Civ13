// ============================================================
// Room compartments (round maps with sealed rooms, such as a station)
// ------------------------------------------------------------
// Every room is one air pocket: the floor tiles reached from a tile without
// crossing a wall, a closed door or a full window. Each room carries one
// habitat ledger (space/habitat_ledger.dm), so a whole station costs a few
// numbers per room to tick and nothing per tile.
//
// Rooms are found when first asked for (compartment_at), never by a scan at
// start. A barrier that changes (a door opening or closing, a wall built or
// knocked down, a window put in or broken: power_point_barrier_changed in
// power_points.dm) dissolves the rooms around it; their air is pooled and
// shared by tile among the rooms found again there. So opening a door mixes
// two rooms, closing it splits them with the same air, and a hole into
// vacuum vents the room it opens.
//
// Maps turn this on with /obj/map_metadata/proc/room_compartments(). Rooms
// tick only while someone is connected, and only those with a breach or
// somebody inside. Rooms are on the ground storey; storeys come with the
// storey map pipeline.
// ============================================================

#define COMPARTMENT_MAX_TILES 4096
#define COMPARTMENT_TICK 20
// Fresh air per tile (kPa): 21 oxygen and 80 of inert buffer gas.
#define COMPARTMENT_FRESH_OXYGEN 21
#define COMPARTMENT_FRESH_INERT 80

/turf
	// The room this tile belongs to, once asked for (compartments.dm).
	var/tmp/datum/compartment/compartment

/datum/compartment
	var/list/turfs = list()
	// Edges from a room tile into vacuum: each one vents like a hull breach.
	var/breaches = 0
	var/datum/habitat_ledger/air
	var/gone = FALSE
	// TRUE once its fire doors shut against a pressure drop (airlocks.dm).
	var/shuttered = FALSE

/datum/compartment/proc/volume()
	return max(1, turfs.len)

/// Returns TRUE when this map seals its rooms into compartments. Station maps answer TRUE.
/obj/map_metadata/proc/room_compartments()
	return FALSE

/// Returns TRUE when the current map seals rooms into compartments.
/proc/compartments_enabled()
	return istype(map) && map.room_compartments()

/// Returns every live room, created on first use.
/proc/compartment_rooms()
	var/static/list/rooms = list()
	return rooms

/// Returns the turfs whose barriers changed since the last flush, created on first use.
/proc/compartment_dirty_turfs()
	var/static/list/dirty = list()
	return dirty

// ---------------------------------------------------------------- tiles

/// Returns TRUE when this turf is open vacuum that vents a room beside it.
/turf/proc/compartment_vacuum()
	return FALSE

/turf/floor/space/orbit/compartment_vacuum()
	return TRUE

/// Returns TRUE when obj O closes its whole tile to air: a closed door, a full window, a wall-like structure.
/proc/compartment_seals(obj/O)
	if (!O.density)
		return FALSE
	if (istype(O, /obj/structure/simple_door))
		return TRUE
	if (istype(O, /obj/structure/window))
		var/obj/structure/window/W = O
		return W.is_fulltile()
	return power_point_barrier(O)

/// Returns TRUE when air cannot stand on turf T at all: a wall, vacuum or a sealing object.
/proc/compartment_tile_closed(turf/T)
	if (!T || T.density || T.compartment_vacuum())
		return TRUE
	for (var/obj/O in T)
		if (compartment_seals(O))
			return TRUE
	return FALSE

/// Returns TRUE when a thin window on A or B closes the edge between them.
/proc/compartment_edge_closed(turf/A, turf/B)
	var/towards = get_dir(A, B)
	for (var/obj/structure/window/W in A)
		if (W.density && !W.is_fulltile() && W.dir == towards)
			return TRUE
	var/back = get_dir(B, A)
	for (var/obj/structure/window/W in B)
		if (W.density && !W.is_fulltile() && W.dir == back)
			return TRUE
	return FALSE

// ---------------------------------------------------------------- finding rooms

/// Returns the room turf T belongs to, finding it first when needed, or null for none (walls, vacuum, open ground, maps without rooms).
/proc/compartment_at(turf/T)
	if (!istype(T))
		return null
	var/datum/compartment/R = T.compartment
	if (R && !R.gone)
		return R
	if (!compartments_enabled() || compartment_tile_closed(T))
		return null
	return compartment_fill(T)

/// Finds the room around start and gives it fresh air, or vacuum when it is open to space. pool, when given, is shared air (oxygen, co2, inert and heat per tile) to use instead. Returns the room, or null when it is too big to be a room.
/proc/compartment_fill(turf/start, list/pool = null)
	var/list/found = list(start)
	var/list/seen = list()
	seen[start] = TRUE
	var/breaches = 0
	var/i = 1
	while (i <= found.len)
		var/turf/T = found[i++]
		for (var/d in cardinal)
			var/turf/N = get_step(T, d)
			if (!N || seen[N])
				continue
			if (compartment_edge_closed(T, N))
				continue
			if (N.compartment_vacuum())
				breaches++
				continue
			if (compartment_tile_closed(N))
				continue
			seen[N] = TRUE
			found += N
			if (found.len > COMPARTMENT_MAX_TILES)
				return null
	var/datum/compartment/R = new
	R.turfs = found
	R.breaches = breaches
	R.air = new /datum/habitat_ledger(found.len)
	if (pool)
		R.air.oxygen = pool["oxygen"] * found.len
		R.air.co2 = pool["co2"] * found.len
		R.air.inert = pool["inert"] * found.len
		R.air.temperature = pool["temperature"]
	else if (!breaches)
		R.air.oxygen = COMPARTMENT_FRESH_OXYGEN * found.len
		R.air.inert = COMPARTMENT_FRESH_INERT * found.len
	else
		R.air.temperature = orbit_ambient_c()
	R.air.clamp_contents()
	for (var/turf/T in found)
		var/datum/compartment/old = T.compartment
		if (old && old != R && !old.gone)
			old.dissolve()
		T.compartment = R
	var/list/rooms = compartment_rooms()
	rooms += R
	compartment_wake()
	return R

/// Forgets this room: its tiles are asked again next time.
/datum/compartment/proc/dissolve()
	if (gone)
		return
	gone = TRUE
	for (var/turf/T in turfs)
		if (T.compartment == src)
			T.compartment = null
	turfs = list()
	var/list/rooms = compartment_rooms()
	rooms -= src

// ---------------------------------------------------------------- barriers

// Called from power_point_barrier_changed (power_points.dm) whenever a
// barrier on T changes. Changes are gathered and settled next tick, so a
// whole explosion is one pass.
/// Notes that a barrier changed on turf T so the rooms there are found again.
/proc/compartment_barrier_changed(turf/T)
	if (!istype(T) || !compartments_enabled())
		return
	var/list/dirty = compartment_dirty_turfs()
	if (!dirty.len)
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(compartment_flush)), 1)
	dirty[T] = TRUE

/// Settles every barrier change since the last flush: pools the air of the rooms touched and shares it among the rooms found again.
/proc/compartment_flush()
	var/list/dirty = compartment_dirty_turfs()
	if (!dirty.len)
		return
	var/list/changed = dirty.Copy()
	dirty.Cut()
	var/list/starts = list()
	var/list/touched = list()
	for (var/turf/T in changed)
		starts[T] = TRUE
		if (T.compartment && !T.compartment.gone)
			touched[T.compartment] = TRUE
		for (var/d in cardinal)
			var/turf/N = get_step(T, d)
			if (!N)
				continue
			starts[N] = TRUE
			if (N.compartment && !N.compartment.gone)
				touched[N.compartment] = TRUE
	// Nobody asked about these rooms yet: they are found fresh when first asked.
	if (!touched.len)
		return
	var/tiles = 0
	var/oxygen = 0
	var/co2 = 0
	var/inert = 0
	var/heat = 0
	for (var/datum/compartment/R in touched)
		tiles += R.air.volume
		oxygen += R.air.oxygen
		co2 += R.air.co2
		inert += R.air.inert
		heat += R.air.temperature * R.air.volume
		R.dissolve()
	var/list/pool = list("oxygen" = oxygen / tiles, "co2" = co2 / tiles, "inert" = inert / tiles, "temperature" = heat / tiles)
	for (var/turf/T in starts)
		if (T.compartment && !T.compartment.gone)
			continue
		if (compartment_tile_closed(T))
			continue
		compartment_fill(T, pool)

// ---------------------------------------------------------------- ticking

// TRUE while a room tick is queued.
var/global/compartment_ticking = FALSE

/// Schedules the next room tick while any room exists and someone is connected.
/proc/compartment_wake()
	if (compartment_ticking || !compartment_rooms().len || !clients.len)
		return
	compartment_ticking = TRUE
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(compartment_tick)), COMPARTMENT_TICK)

/// Breathes and vents every room with somebody inside or a breach, then schedules the next tick.
/proc/compartment_tick()
	compartment_ticking = FALSE
	var/list/inside = list()
	for (var/client/C in clients)
		var/mob/living/L = C.mob
		if (!istype(L) || L.stat == DEAD)
			continue
		var/turf/T = get_turf(L)
		var/datum/compartment/R = T ? T.compartment : null
		if (R && !R.gone)
			inside[R] = (inside[R] || 0) + 1
	for (var/datum/compartment/R in compartment_rooms())
		R.advance(COMPARTMENT_TICK / 10, inside[R] || 0)
		compartment_pressure_check(R) // airlocks.dm
	compartment_wake()

/// Advances this room's air by seconds with occupants breathing; breaches vent it and let the cold in. Returns FALSE when nothing changed.
/datum/compartment/proc/advance(seconds, occupants = 0)
	if (gone || (!breaches && !occupants))
		return FALSE
	return air.advance(seconds, occupants, breaches, breaches ? orbit_ambient_c() : null)

// ---------------------------------------------------------------- reading

/// Returns TRUE or FALSE for whether this tile's room can be breathed, or null when the tile is in no room.
/turf/proc/compartment_breathable()
	var/datum/compartment/R = compartment_at(src)
	return R ? R.air.breathable() : null

/// Returns this tile's room temperature in Celsius, or null when the tile is in no room.
/turf/proc/compartment_temperature_c()
	var/datum/compartment/R = compartment_at(src)
	return R ? R.air.temperature : null

#undef COMPARTMENT_MAX_TILES
#undef COMPARTMENT_TICK
#undef COMPARTMENT_FRESH_OXYGEN
#undef COMPARTMENT_FRESH_INERT
