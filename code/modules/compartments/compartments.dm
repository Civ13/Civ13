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
// Maps turn this on with /obj/map_metadata/proc/room_compartments(). Nothing
// ticks: a room keeps the time it was last settled, and air() works out the
// leaking and cooling since then in one closed-form step whenever someone
// reads it. Breathing takes oxygen out during the breath each person already
// takes (compartment_breath). When a breach opens, the room works out when its
// pressure will cross the fire-door line and sets one wake for that moment
// (compartment_shutter_wake, airlocks.dm). Rooms are on the ground storey;
// storeys come with the storey map pipeline.
// ============================================================

#define COMPARTMENT_MAX_TILES 4096
// Leak and heat rates per second, the same as the habitat ledger's
// (HABITAT_LEAK_FRACTION_PER_BREACH, HABITAT_HEAT_LOSS_PER_SECOND), applied as
// exponential decay so any span of time settles in one step.
#define COMPARTMENT_LEAK_RATE 0.02
#define COMPARTMENT_HEAT_RATE 0.001
// Oxygen one breath turns into CO2 (kPa-tiles): the ledger's per-second rate,
// since Life() (and so each breath) runs once a second.
#define COMPARTMENT_BREATH 0.01
#define COMPARTMENT_E 2.718281828
// Life support units settle in steps of about this many seconds, at most this many steps at once.
#define COMPARTMENT_MACHINE_STEP 10
#define COMPARTMENT_MACHINE_STEPS 30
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
	// Read it through air(), which settles it first.
	var/datum/habitat_ledger/air
	// world.time the air was last brought up to date.
	var/settled_at = 0
	var/gone = FALSE
	// TRUE once its fire doors shut against a pressure drop (airlocks.dm).
	var/shuttered = FALSE
	// Life support units working on this room's air; null until looked for.
	var/list/machines
	// A unit about to be unbolted or removed: it still works the time up to now (compartment_machine_changed).
	var/tmp/obj/structure/life_support/leaving_unit

/datum/compartment/proc/volume()
	return max(1, turfs.len)

/// Brings the air up to date: breaches vent it and let the cold in, and its life support units work, for all the time since it was last settled.
/datum/compartment/proc/settle()
	var/seconds = (world.time - settled_at) / 10
	settled_at = world.time
	if (gone || seconds <= 0)
		return
	var/list/units = room_machines()
	if (!units.len)
		settle_leaks(seconds)
		return
	// Units chase targets, so a long span runs in a few large steps, each
	// leaking between the units' work so what they make leaks as it would.
	var/steps = clamp(round(seconds / COMPARTMENT_MACHINE_STEP, 1), 1, COMPARTMENT_MACHINE_STEPS)
	var/dt = seconds / steps
	for (var/i in 1 to steps)
		settle_leaks(dt)
		for (var/obj/structure/life_support/M in units)
			M.work(air, dt)

/// Vents and cools the air through its breaches over seconds.
/datum/compartment/proc/settle_leaks(seconds)
	if (!breaches)
		return
	var/keep = COMPARTMENT_E ** (-COMPARTMENT_LEAK_RATE * breaches * seconds)
	air.oxygen *= keep
	air.co2 *= keep
	air.inert *= keep
	var/ambient = orbit_ambient_c()
	air.temperature = ambient + (air.temperature - ambient) * (COMPARTMENT_E ** (-COMPARTMENT_HEAT_RATE * (1 + breaches) * seconds))
	air.clamp_contents()

/// Returns the life support units working on this room's air, looking for them when the room is new or one was added.
/datum/compartment/proc/room_machines()
	if (!machines)
		machines = list()
		for (var/turf/T in turfs)
			for (var/obj/structure/life_support/M in T)
				if ((M.anchored || M == leaving_unit) && !compartment_module_unit(M))
					machines += M
	for (var/obj/structure/life_support/M in machines)
		var/turf/T = M.loc
		if (M == leaving_unit)
			continue
		if (QDELETED(M) || !M.anchored || !istype(T) || T.compartment != src)
			machines -= M
	return machines

/// Returns how many living people breathe this room's air now.
/datum/compartment/proc/breathers()
	. = 0
	for (var/mob/living/human/H in human_mob_list)
		var/turf/T = H.loc
		if (H.stat != DEAD && istype(T) && T.compartment == src)
			.++

/// Returns TRUE when unit M belongs to a habitat module, which runs it on the module's own air.
/proc/compartment_module_unit(obj/structure/life_support/M)
	var/turf/floor/habitat/H = get_turf(M)
	return istype(H) && H.breather_core(null)

/// A life support unit was built, unbolted or taken away on turf T: its room works out the time so far, then looks for its units again.
/// Pass the leaving unit M while it is still powered and in place, so it works the time up to now.
/proc/compartment_machine_changed(turf/T, obj/structure/life_support/M = null)
	if (!istype(T) || !T.compartment || T.compartment.gone)
		return
	var/datum/compartment/R = T.compartment
	R.leaving_unit = M
	R.settle()
	R.leaving_unit = null
	R.machines = null

/// Returns this room's air, settled to now.
/datum/compartment/proc/air()
	settle()
	return air

/// Returns the seconds until this room's pressure falls to kpa through its breaches, 0 when it already has, or null when it never will.
/datum/compartment/proc/seconds_until_pressure(kpa)
	var/now = air().pressure_kpa()
	if (now <= kpa)
		return 0
	if (!breaches || kpa <= 0)
		return null
	return log(COMPARTMENT_E, now / kpa) / (COMPARTMENT_LEAK_RATE * breaches)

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
	R.settled_at = world.time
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
	if (breaches)
		compartment_shutter_wake(R) // airlocks.dm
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
		R.settle()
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

// ---------------------------------------------------------------- reading

/// Returns TRUE or FALSE for whether this tile's room can be breathed, or null when the tile is in no room.
/turf/proc/compartment_breathable()
	var/datum/compartment/R = compartment_at(src)
	return R ? R.air().breathable() : null

/// Returns this tile's room temperature in Celsius, or null when the tile is in no room.
/turf/proc/compartment_temperature_c()
	var/datum/compartment/R = compartment_at(src)
	return R ? R.air().temperature : null

#undef COMPARTMENT_MAX_TILES
/// Takes one breath's oxygen out of this tile's room. Returns FALSE when the tile is in no room.
/turf/proc/compartment_breath()
	var/datum/compartment/R = compartment_at(src)
	if (!R)
		return FALSE
	var/datum/habitat_ledger/A = R.air()
	var/breath = min(A.oxygen, COMPARTMENT_BREATH)
	A.oxygen -= breath
	A.co2 += breath
	return TRUE

#undef COMPARTMENT_LEAK_RATE
#undef COMPARTMENT_HEAT_RATE
#undef COMPARTMENT_BREATH
#undef COMPARTMENT_E
#undef COMPARTMENT_MACHINE_STEP
#undef COMPARTMENT_MACHINE_STEPS
#undef COMPARTMENT_FRESH_OXYGEN
#undef COMPARTMENT_FRESH_INERT
