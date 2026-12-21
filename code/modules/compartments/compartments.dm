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
// power_points.dm) dissolves the rooms around it, and each room found again
// there takes its tiles' shares of the air they held. So opening a door mixes
// two rooms, closing it splits them with the same air, a wall knocked through
// spreads the air into the new tiles, and a hole into vacuum vents the room
// it opens.
//
// Maps turn this on with /obj/map_metadata/proc/room_compartments(). Nothing
// ticks: a room keeps the time it was last settled, and air() works out the
// leaking and cooling since then in one closed-form step whenever someone
// reads it. Breathing takes oxygen out during the breath each person already
// takes (compartment_breath). When a breach opens, the room works out when its
// pressure will cross the fire-door line and sets one wake for that moment
// (compartment_shutter_wake, airlocks.dm).
//
// Storeys (loft_storeys.dm): a room is a set of cells, a tile on a storey. The
// ground storey's cell is the turf; a cell above it is a loft floor piece on
// that tile. Walls, shut doors and full windows close a cell only on their own
// storey (storey_fitting). Where a storey has no floor (a hole, a stairwell
// left open) the air drops to the first floor below it, so a room on a deck
// joins the room under a hole in its floor, and a hole down to open space
// vents it. A rooftop on a map whose open space is vacuum is vacuum too.
// ============================================================

#define COMPARTMENT_MAX_TILES 4096
// The highest storey a hole in the floor is followed up to, and the offset that
// turns a storey into a bit of a tile's seen mask (storeys -8 to 15).
#define COMPARTMENT_TOP_STOREY 15
#define COMPARTMENT_STOREY_BIT(s) (1 << ((s) + 8))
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
	// The room this tile belongs to on the ground storey, once asked for (compartments.dm).
	var/tmp/datum/compartment/compartment
	// Rooms on its other storeys, "storey" = room; null until one is found.
	var/tmp/list/compartment_storeys

/datum/compartment
	// Its cells: turfs[i] on storey storeys[i]. A tile may appear once per storey.
	var/list/turfs = list()
	var/list/storeys = list()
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
	/// While settle() runs for a unit that is leaving, its "\ref" tag, so nested room_machines() calls still count it. A tag, not a reference: nothing holds the unit after settle returns.
	var/tmp/leaving_tag = null

/datum/compartment/proc/volume()
	return max(1, turfs.len)

/// Brings the air up to date: breaches vent it and let the cold in, and its life support units work, for all the time since it was last settled.
/// leaving: a unit about to be unbolted or removed, which still works the time up to now (compartment_machine_changed).
/datum/compartment/proc/settle(obj/structure/life_support/leaving = null)
	var/seconds = (world.time - settled_at) / 10
	settled_at = world.time
	if (gone || seconds <= 0)
		return
	leaving_tag = leaving ? "\ref[leaving]" : null
	var/list/units = room_machines(leaving)
	if (!units.len)
		leaving_tag = null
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
	leaving_tag = null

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
/// leaving: a unit about to leave that still counts until it goes.
/datum/compartment/proc/room_machines(obj/structure/life_support/leaving = null)
	if (!leaving && leaving_tag)
		leaving = locate(leaving_tag)
	if (!machines)
		machines = list()
		for (var/i in 1 to turfs.len)
			var/turf/T = turfs[i]
			var/storey = storeys[i]
			for (var/obj/structure/life_support/M in T)
				if (M.storey_fitting == storey && (M.anchored || M == leaving) && !compartment_module_unit(M))
					machines += M
	for (var/obj/structure/life_support/M in machines)
		var/turf/T = M.loc
		if (M == leaving)
			continue
		if (QDELETED(M) || !M.anchored || !istype(T) || compartment_get(T, M.storey_fitting) != src)
			machines -= M
	return machines

/// Returns how many living people breathe this room's air now.
/datum/compartment/proc/breathers()
	. = 0
	for (var/mob/living/human/H in human_mob_list)
		var/turf/T = get_turf(H)
		if (H.stat != DEAD && istype(T) && compartment_get(T, storey_of(H)) == src)
			.++

/// Returns TRUE when unit M belongs to a habitat module, which runs it on the module's own air.
/// Modules are ground-storey floors, so a unit on a deck above or below one is the room's.
/proc/compartment_module_unit(obj/structure/life_support/M)
	var/turf/floor/habitat/H = get_turf(M)
	return istype(H) && !M.storey_fitting && H.breather_core(null)

/// A life support unit was built, unbolted or taken away on turf T: its room works out the time so far, then looks for its units again.
/// Pass the leaving unit M while it is still powered and in place, so it works the time up to now.
/proc/compartment_machine_changed(turf/T, obj/structure/life_support/M = null, storey = 0)
	if (!istype(T))
		return
	var/datum/compartment/R = compartment_get(T, storey)
	if (!R || R.gone)
		return
	R.settle(M)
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

/// Returns TRUE when this loft piece is open vacuum that vents a room beside it.
/obj/structure/loft/proc/compartment_vacuum()
	return FALSE

// A rooftop is out in the open: vacuum where open space is.
/obj/structure/loft/built/roof_top/compartment_vacuum()
	return open_space_eva()

/// Returns the room on turf T's storey, as found so far (no search), or null.
/proc/compartment_get(turf/T, storey = 0)
	if (!storey)
		return T.compartment
	return T.compartment_storeys ? T.compartment_storeys["[storey]"] : null

/// Records room R (null to forget) as turf T's room on storey.
/proc/compartment_put(turf/T, storey, datum/compartment/R)
	if (!storey)
		T.compartment = R
		return
	if (R)
		LAZYINITLIST(T.compartment_storeys)
		T.compartment_storeys["[storey]"] = R
	else if (T.compartment_storeys)
		T.compartment_storeys -= "[storey]"
		if (!T.compartment_storeys.len)
			T.compartment_storeys = null

/// Returns the storeys turf T has cells on: the ground and each storey with a loft piece there.
/proc/compartment_storeys_on(turf/T)
	. = list(0)
	if (!length(loft_pieces))
		return
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L))
			. |= L.storey

/// Returns the loft piece that makes turf T's cell on storey: its wall when it has one, else its floor, else null.
/proc/compartment_piece(turf/T, storey)
	. = null
	for (var/obj/structure/loft/L in T)
		if (QDELETED(L) || L.storey != storey)
			continue
		if (L.blocks)
			return L
		. = L

/// Returns TRUE when the cell of turf T on storey is open vacuum: open space on the ground, a rooftop in the open above it.
/proc/compartment_cell_vacuum(turf/T, storey = 0)
	if (!T)
		return FALSE
	if (!storey)
		return T.compartment_vacuum()
	var/obj/structure/loft/L = compartment_piece(T, storey)
	return L && !L.blocks && L.compartment_vacuum()

/// Returns the storey air entering turf T on storey comes to rest on: down through each storey with no floor there.
/proc/compartment_landing(turf/T, storey)
	while (storey > 0 && !loft_at(T, storey))
		storey--
	return storey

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

/// Returns TRUE when air cannot stand on turf T's storey at all: a wall, vacuum, no floor up there or a sealing object.
/proc/compartment_tile_closed(turf/T, storey = 0)
	if (!T)
		return TRUE
	if (!storey)
		if (T.density || T.compartment_vacuum())
			return TRUE
	else
		var/obj/structure/loft/L = compartment_piece(T, storey)
		if (!L || L.blocks || L.compartment_vacuum())
			return TRUE
	for (var/obj/O in T)
		if (O.storey_fitting == storey && compartment_seals(O))
			return TRUE
	return FALSE

/// Returns TRUE when a thin window on A or B on storey closes the edge between them.
/proc/compartment_edge_closed(turf/A, turf/B, storey = 0)
	var/towards = get_dir(A, B)
	for (var/obj/structure/window/W in A)
		if (W.storey_fitting == storey && W.density && !W.is_fulltile() && W.dir == towards)
			return TRUE
	var/back = get_dir(B, A)
	for (var/obj/structure/window/W in B)
		if (W.storey_fitting == storey && W.density && !W.is_fulltile() && W.dir == back)
			return TRUE
	return FALSE

// ---------------------------------------------------------------- finding rooms

/// Returns the room turf T belongs to on storey, finding it first when needed, or null for none (walls, vacuum, open ground, maps without rooms).
/proc/compartment_at(turf/T, storey = 0)
	if (!istype(T))
		return null
	var/datum/compartment/R = compartment_get(T, storey)
	if (R && !R.gone)
		return R
	if (!compartments_enabled() || compartment_tile_closed(T, storey))
		return null
	return compartment_fill(T, null, storey)

/// Returns the room atom A is in, on its own storey, or null.
/proc/compartment_of(atom/A)
	return compartment_at(get_turf(A), storey_of(A))

/// Finds the room around start on storey and gives it fresh air, or vacuum when it is open to space.
/// old_cells, when given ("storey" = list(turf = old room), from compartment_flush), gives it instead the air its cells held in the rooms they were part of.
/// Returns the room, or null when it is too big to be a room.
/proc/compartment_fill(turf/start, list/old_cells = null, start_storey = 0)
	var/list/found = list(start)
	var/list/found_storeys = list(start_storey)
	// Per tile, a bit for each storey already reached.
	var/list/seen = list()
	seen[start] = COMPARTMENT_STOREY_BIT(start_storey)
	var/storeys_here = length(loft_pieces)
	var/breaches = 0
	// Each room-cell/vacuum-cell boundary counts once, however it was reached.
	var/list/breach_edges = list()
	var/i = 1
	while (i <= found.len)
		var/turf/T = found[i]
		var/storey = found_storeys[i++]
		// The storeys whose air this cell meets sideways: its own, and each one
		// up an open stairwell or hole over it (nothing between them). Below
		// ground the floorboards overhead close a crawlspace off.
		var/top = storey
		if (storeys_here && storey >= 0)
			while (top < COMPARTMENT_TOP_STOREY && !loft_at(T, top + 1))
				top++
		for (var/level = storey to top)
			for (var/d in cardinal)
				var/turf/N = get_step(T, d)
				if (!N || compartment_edge_closed(T, N, level))
					continue
				// Into a hole on that storey: the air drops to the floor under it.
				var/landing = storeys_here ? compartment_landing(N, level) : 0
				if (compartment_cell_vacuum(N, landing))
					var/edge = "\ref[T]:[storey]:\ref[N]:[landing]"
					if (!breach_edges[edge])
						breach_edges[edge] = TRUE
						breaches++
					continue
				var/bit = COMPARTMENT_STOREY_BIT(landing)
				if (seen[N] & bit)
					continue
				seen[N] |= bit
				if (compartment_tile_closed(N, landing))
					continue
				found += N
				found_storeys += landing
				if (found.len > COMPARTMENT_MAX_TILES)
					return null
	var/datum/compartment/R = new
	R.settled_at = world.time
	R.turfs = found
	R.storeys = found_storeys
	R.breaches = breaches
	R.air = new /datum/habitat_ledger(found.len)
	var/held = 0
	if (old_cells)
		// Each cell brings its share of its old room's air; a new cell (a
		// wall knocked through) brings none, so the air spreads into it.
		var/heat = 0
		R.air.oxygen = 0
		R.air.co2 = 0
		R.air.inert = 0
		for (var/n in 1 to found.len)
			var/list/storey_cells = old_cells["[found_storeys[n]]"]
			var/datum/compartment/old = storey_cells ? storey_cells[found[n]] : null
			if (!old)
				continue
			var/share = 1 / max(1, old.air.volume)
			R.air.oxygen += old.air.oxygen * share
			R.air.co2 += old.air.co2 * share
			R.air.inert += old.air.inert * share
			heat += old.air.temperature
			held++
		if (held)
			R.air.temperature = heat / held
	// A room none of whose tiles held air before (a deck just laid) is found as at the start.
	if (!held)
		if (breaches)
			R.air.temperature = orbit_ambient_c()
		else
			R.air.oxygen = COMPARTMENT_FRESH_OXYGEN * found.len
			R.air.inert = COMPARTMENT_FRESH_INERT * found.len
	R.air.clamp_contents()
	for (var/n in 1 to found.len)
		var/turf/T = found[n]
		var/storey = found_storeys[n]
		var/datum/compartment/old = compartment_get(T, storey)
		if (old && old != R && !old.gone)
			old.dissolve()
		compartment_put(T, storey, R)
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
	for (var/n in 1 to turfs.len)
		var/turf/T = turfs[n]
		if (compartment_get(T, storeys[n]) == src)
			compartment_put(T, storeys[n], null)
	turfs = list()
	storeys = list()
	var/list/rooms = compartment_rooms()
	rooms -= src

// ---------------------------------------------------------------- barriers

// Called from power_point_barrier_changed (power_points.dm) whenever a
// barrier on T changes, and when a storey's floor or wall piece comes or goes
// there (loft_register in loft_storeys.dm). Changes are gathered and settled
// next tick, so a whole explosion is one pass.
/// Notes that a barrier changed on turf T so the rooms there are found again.
/proc/compartment_barrier_changed(turf/T)
	if (!istype(T) || !compartments_enabled())
		return
	// No room found yet anywhere: they are all found fresh when first asked.
	if (!length(compartment_rooms()))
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
	// Every tile changed and beside a change, each with its storeys.
	var/list/near = list()
	for (var/turf/T in changed)
		near[T] = TRUE
		for (var/d in cardinal)
			var/turf/N = get_step(T, d)
			if (N)
				near[N] = TRUE
	var/list/start_turfs = list()
	var/list/start_storeys = list()
	var/list/touched = list()
	for (var/turf/T in near)
		for (var/storey in compartment_storeys_on(T))
			start_turfs += T
			start_storeys += storey
			var/datum/compartment/R = compartment_get(T, storey)
			if (R && !R.gone)
				touched[R] = TRUE
	// Nobody asked about these rooms yet: they are found fresh when first asked.
	if (!touched.len)
		return
	// Where each cell's air was: rooms found again take their cells' shares.
	var/list/old_cells = list()
	for (var/datum/compartment/R in touched)
		R.settle()
		for (var/n in 1 to R.turfs.len)
			var/key = "[R.storeys[n]]"
			var/list/storey_cells = old_cells[key]
			if (!storey_cells)
				storey_cells = list()
				old_cells[key] = storey_cells
			storey_cells[R.turfs[n]] = R
	for (var/datum/compartment/R in touched)
		R.dissolve()
	for (var/n in 1 to start_turfs.len)
		var/turf/T = start_turfs[n]
		var/storey = start_storeys[n]
		var/datum/compartment/R = compartment_get(T, storey)
		if (R && !R.gone)
			continue
		if (compartment_tile_closed(T, storey))
			continue
		compartment_fill(T, old_cells, storey)

// ---------------------------------------------------------------- reading

/// Returns TRUE or FALSE for whether this tile's room on storey can be breathed, FALSE for vacuum, or null when the tile is in no room.
/turf/proc/compartment_breathable(storey = 0)
	var/datum/compartment/R = compartment_at(src, storey)
	if (R)
		return R.air().breathable()
	if (storey && compartments_enabled())
		// Up a storey with no floor here, the air is the one it drops into.
		var/landing = compartment_landing(src, storey)
		if (landing != storey)
			return compartment_breathable(landing)
		if (compartment_cell_vacuum(src, storey))
			return FALSE
	return null

/// Returns this tile's room temperature on storey in Celsius, or null when the tile is in no room.
/turf/proc/compartment_temperature_c(storey = 0)
	var/datum/compartment/R = compartment_at(src, storey)
	if (R)
		return R.air().temperature
	if (storey && compartments_enabled())
		var/landing = compartment_landing(src, storey)
		if (landing != storey)
			return compartment_temperature_c(landing)
		if (compartment_cell_vacuum(src, storey))
			return orbit_ambient_c()
	return null

/// Takes one breath's oxygen out of this tile's room on storey. Returns FALSE when the tile is in no room.
/turf/proc/compartment_breath(storey = 0)
	var/datum/compartment/R = compartment_at(src, storey)
	if (!R)
		var/landing = (storey && compartments_enabled()) ? compartment_landing(src, storey) : storey
		return landing != storey ? compartment_breath(landing) : FALSE
	var/datum/habitat_ledger/A = R.air()
	var/breath = min(A.oxygen, COMPARTMENT_BREATH)
	A.oxygen -= breath
	A.co2 += breath
	return TRUE

#undef COMPARTMENT_MAX_TILES
#undef COMPARTMENT_TOP_STOREY
#undef COMPARTMENT_STOREY_BIT
#undef COMPARTMENT_LEAK_RATE
#undef COMPARTMENT_HEAT_RATE
#undef COMPARTMENT_BREATH
#undef COMPARTMENT_E
#undef COMPARTMENT_MACHINE_STEP
#undef COMPARTMENT_MACHINE_STEPS
#undef COMPARTMENT_FRESH_OXYGEN
#undef COMPARTMENT_FRESH_INERT
