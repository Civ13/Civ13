// ============================================================
// Room compartments (round maps with sealed rooms, such as a station)
// ------------------------------------------------------------
// Every room is one air pocket: the floor tiles reached from a tile without
// crossing a wall, a closed door or a full window. Each room carries one
// habitat ledger (space/habitat_ledger.dm), so a whole station costs a few
// numbers per room to tick and nothing per tile.
//
// A room is found when first asked for (compartment_at); a station map finds
// them all once in the lobby (compartments_find_all), so nobody waits for it
// in play. A barrier that changes (a door opening or closing, a wall built or
// knocked down, a window put in or broken: power_point_barrier_changed in
// power_points.dm) has the rooms around it found again, and each takes its
// tiles' shares of the air they held. So opening a door mixes two rooms,
// closing it splits them with the same air (its own tile's air is pushed
// aside), a wall knocked through spreads the air into the new tiles, and a
// hole into vacuum vents the room it opens.
//
// Finding again is cheap (compartment_flush): the search starts on every side
// of the change at once and stops when all but one side of each old room is
// known, and that side keeps the rest of the room unsearched. A door between a
// cupboard and a hall costs a search of the cupboard.
//
// Maps turn this on with /obj/map_metadata/proc/room_compartments(). Nothing
// ticks: a room keeps the time it was last settled, and air() works out the
// leaking and cooling since then in one closed-form step whenever someone
// reads it. Breathing takes oxygen out during the breath each person already
// takes (compartment_breath). When a breach opens, the room works out when its
// pressure will cross the fire-door line and sets one wake for that moment
// (compartment_shutter_wake, airlocks.dm). The air alarms on the walls are set
// off and quieted from the same places (air_alarms.dm).
//
// Storeys (loft_storeys.dm): a room is a set of cells, a tile on a storey. The
// ground storey's cell is the turf; a cell above it is a loft floor piece on
// that tile. Walls, shut doors and full windows close a cell only on their own
// storey (storey_fitting). Where a storey has no floor (a hole, a stairwell
// left open) the air drops to the first floor below it, so a room on a deck
// joins the room under a hole in its floor, and a hole down to open space
// vents it. A rooftop on a map whose open space is vacuum is vacuum too.
//
// Barren worlds: the open ground is vacuum, and so is a printed floor with no
// roof over it (landing_party/loom_room.dm). A map whose rooms are built there
// answers FALSE in rooms_start_aired(), so a new room is empty until it is filled.
// ============================================================

#define COMPARTMENT_MAX_TILES 4096
// Cells searched on each side of a change before the sides are compared again.
#define COMPARTMENT_SEARCH_STEP 8
// The highest storey a hole in the floor is followed up to, and the offset that
// turns a storey into a bit of a tile's seen mask (storeys -8 to 15).
#define COMPARTMENT_BOTTOM_STOREY -8
#define COMPARTMENT_TOP_STOREY 15
#define COMPARTMENT_ALL_STOREYS 0xFFFFFF
#define COMPARTMENT_STOREY_BIT(s) (1 << ((s) + 8))
// Leak and heat rates per second, the same as the habitat ledger's
// (HABITAT_LEAK_FRACTION_PER_BREACH, HABITAT_HEAT_LOSS_PER_SECOND), applied as
// exponential decay so any span of time settles in one step.
#define COMPARTMENT_LEAK_RATE 0.02
#define COMPARTMENT_HEAT_RATE 0.001
// Passive cooling rate for sealed rooms on barren / unheated-start worlds, scaled during cold snaps.
#define COMPARTMENT_SEALED_HEAT_RATE 0.00035
#define COMPARTMENT_COLD_SNAP_HEAT_MULT 1.5
// Living hydroponics tray CO2 -> O2 rate (kPa-tiles/s), matching HABITAT_PLANT_PER_SECOND.
#define COMPARTMENT_PLANT_RATE 0.005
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
	// Topology generation when this ground tile was last found in an oversized (> COMPARTMENT_MAX_TILES) open region.
	var/tmp/compartment_overflow_gen = 0

/datum/compartment
	// Its cells: turfs[i] on storey storeys[i]. A tile may appear once per storey.
	var/list/turfs = list()
	var/list/storeys = list()
	// Edges from a room tile into vacuum: each one vents like a hull breach.
	var/breaches = 0
	// The cells those edges are on: list(turf, storey, edges).
	var/list/vents = list()
	// Read it through air(), which settles it first.
	var/datum/habitat_ledger/air
	// world.time the air was last brought up to date.
	var/settled_at = 0
	var/gone = FALSE
	// TRUE once it or a room it was cut from held air: a gap in the hull never did.
	var/held_air = FALSE
	// TRUE once its fire doors shut against a pressure drop (airlocks.dm).
	var/shuttered = FALSE
	// Life support units working on this room's air; null until looked for.
	var/list/machines
	// Pending pressure shutter timer handle (airlocks.dm), cancelled on dissolve().
	var/tmp/shutter_timer = null
	// How many of its cells a door or wall just closed: their air is pushed into the rest (take_air).
	var/tmp/squeezed = 0
	// \ref of a unit about to be unbolted or removed: it still works the time up to now (compartment_machine_changed).
	var/tmp/leaving_unit = null

/datum/compartment/proc/volume()
	return max(1, turfs.len)

/// Returns how many living hydroponics trays stand in this room when there is CO2 for them to convert.
/datum/compartment/proc/living_plants()
	. = 0
	if (!air || air.co2 <= 0)
		return
	for (var/i in 1 to turfs.len)
		var/turf/T = turfs[i]
		var/storey = storeys[i]
		if (!storey && istype(T, /turf/floor/habitat))
			continue // habitat modules settle their own trays
		for (var/obj/structure/hydroponics_tray/P in T) // any storey: the storey is checked below
			if (!QDELETED(P) && P.storey_fitting == storey && P.crop && P.stage > 0 && !P.dead())
				.++

/// Brings the air up to date: breaches vent it and let the cold in, and its life support units and plants work, for all the time since it was last settled.
/datum/compartment/proc/settle()
	var/seconds = (world.time - settled_at) / 10
	settled_at = world.time
	if (gone || seconds <= 0)
		return
	var/list/units = room_machines()
	var/plants = living_plants()
	if (!units.len && !plants)
		settle_leaks(seconds)
		return
	// Units and plants chase targets, so a long span runs in a few large steps, each
	// leaking between their work so what they make leaks as it would.
	var/steps = clamp(round(seconds / COMPARTMENT_MACHINE_STEP, 1), 1, COMPARTMENT_MACHINE_STEPS)
	var/dt = seconds / steps
	for (var/i in 1 to steps)
		settle_leaks(dt)
		if (plants && air.co2 > 0)
			var/turned = air.scrub_co2(COMPARTMENT_PLANT_RATE * plants * dt)
			if (turned > 0)
				air.add_gas(turned)
		for (var/obj/structure/life_support/M in units)
			M.work(air, dt)

/// Vents and cools the air through its breaches over seconds, and passively cools sealed rooms on unheated barren worlds.
/datum/compartment/proc/settle_leaks(seconds)
	var/ambient = compartment_outside_c()
	if (!breaches)
		if (compartments_passive_cooling())
			var/cold_scale = barren_cold_active() ? COMPARTMENT_COLD_SNAP_HEAT_MULT : 1
			air.temperature = ambient + (air.temperature - ambient) * (COMPARTMENT_E ** (-COMPARTMENT_SEALED_HEAT_RATE * cold_scale * seconds))
			air.clamp_contents()
		return
	var/keep = COMPARTMENT_E ** (-COMPARTMENT_LEAK_RATE * breaches * seconds)
	air.oxygen *= keep
	air.co2 *= keep
	air.inert *= keep
	air.temperature = ambient + (air.temperature - ambient) * (COMPARTMENT_E ** (-COMPARTMENT_HEAT_RATE * (1 + breaches) * seconds))
	air.clamp_contents()

/// Returns the life support units working on this room's air, looking for them when the room is new or one was added.
/datum/compartment/proc/room_machines()
	if (!machines)
		machines = list()
		for (var/i in 1 to turfs.len)
			var/turf/T = turfs[i]
			var/storey = storeys[i]
			for (var/obj/structure/life_support/M in T) // any storey: the storey is checked below
				if (M.storey_fitting == storey && (M.anchored || (leaving_unit && "\ref[M]" == leaving_unit)) && !compartment_module_unit(M))
					machines += M
	for (var/obj/structure/life_support/M in machines)
		var/turf/T = M.loc
		if (leaving_unit && "\ref[M]" == leaving_unit)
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
	R.leaving_unit = M ? "\ref[M]" : null
	R.settle()
	R.leaving_unit = null
	R.machines = null

/// Returns this room's air, settled to now.
/datum/compartment/proc/air()
	settle()
	if (alarmed && air_good())
		calm_alarm() // air_alarms.dm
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

/// Returns TRUE when a room found for the first time holds fresh air. A map whose rooms are built where there is none answers FALSE.
/obj/map_metadata/proc/rooms_start_aired()
	return TRUE

/// Returns the temperature in Celsius outside this map's rooms: the surface of a barren world, else open space.
/obj/map_metadata/proc/rooms_outside_c()
	return barren_world() || !rooms_start_aired() ? barren_ambient_c() : orbit_ambient_c()

/// Returns TRUE when sealed rooms on this map passively lose heat to the outside even without a breach.
/obj/map_metadata/proc/rooms_passive_cooling()
	return barren_world() || !rooms_start_aired()

/// Returns TRUE when the current map seals rooms into compartments.
/proc/compartments_enabled()
	return istype(map) && map.room_compartments()

/// Returns TRUE when rooms of the current map start with fresh air in them.
/proc/compartments_start_aired()
	return !istype(map) || map.rooms_start_aired()

/// Returns TRUE when sealed rooms on the current map passively lose heat.
/proc/compartments_passive_cooling()
	return istype(map) && map.rooms_passive_cooling()

/// Returns the temperature in Celsius outside the current map's rooms.
/proc/compartment_outside_c()
	return istype(map) ? map.rooms_outside_c() : orbit_ambient_c()

/// Returns the current barrier topology generation, incremented on barrier edits and flushes to expire overflow negative caches in O(1).
/proc/compartment_topology_gen(bump = FALSE)
	var/static/gen = 1
	if (bump)
		gen++
		var/list/hi = compartment_overflow_storeys_cache()
		if (hi.len)
			hi.Cut()
	return gen

/// Returns the lazy negative cache of oversized non-ground cells ("ref:storey" = TRUE), cleared on topology bump.
/proc/compartment_overflow_storeys_cache()
	var/static/list/hi = list()
	return hi

/// Returns TRUE when (T, storey) is negatively cached as part of an oversized (> COMPARTMENT_MAX_TILES) open region.
/proc/compartment_is_overflow(turf/T, storey = 0)
	if (!storey)
		return T.compartment_overflow_gen == compartment_topology_gen()
	var/list/hi = compartment_overflow_storeys_cache()
	return hi.len ? !!hi["\ref[T]:[storey]"] : FALSE

/// Marks all cells visited by an oversized compartment search so repeated queries return null in O(1).
/proc/compartment_mark_overflow(datum/compartment_side/side, turf/start, start_storey = 0)
	var/gen = compartment_topology_gen()
	var/list/hi = null
	if (!start_storey)
		start.compartment_overflow_gen = gen
	else
		hi = compartment_overflow_storeys_cache()
		hi["\ref[start]:[start_storey]"] = TRUE
	if (!side)
		return
	for (var/i in 1 to side.turfs.len)
		var/turf/OT = side.turfs[i]
		var/os = side.storeys[i]
		if (!os)
			OT.compartment_overflow_gen = gen
		else
			if (!hi)
				hi = compartment_overflow_storeys_cache()
			hi["\ref[OT]:[os]"] = TRUE

/// Returns perimeter turfs of sealed pressurized compartments suitable for barren meteorite strikes (preferring intact printed windows, then printed walls).
/proc/compartment_barren_strike_targets()
	var/list/windows = list()
	var/list/walls = list()
	var/list/seen = list()
	for (var/datum/compartment/R in compartment_rooms())
		if (!R || R.gone || R.breaches || !R.held_air || !R.turfs.len)
			continue
		for (var/i in 1 to R.turfs.len)
			if (R.storeys[i] != 0)
				continue
			var/turf/T = R.turfs[i]
			if (!istype(T))
				continue
			for (var/d in cardinal)
				var/turf/N = get_step(T, d)
				if (!N || seen[N])
					continue
				seen[N] = TRUE
				if (storey_locate_at(/obj/structure/window/printed, N, 0))
					windows += N
				else if (istype(N, /turf/wall/printed))
					walls += N
	return windows.len ? windows : walls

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
	return barren_open_ground() // barren_world.dm

/// Returns TRUE when a roof coming or going over this turf decides whether it is vacuum (a printed floor, landing_party/loom_room.dm).
/turf/proc/compartment_needs_roof()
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

// What air meets on a tile, for every storey at once, as bits of COMPARTMENT_STOREY_BIT.
#define SCAN_FLOORS 1 // storeys with a floor or wall on this tile (the ground always)
#define SCAN_OPEN 2 // storeys whose cell holds air
#define SCAN_VACUUM 3 // storeys whose cell is open vacuum
#define SCAN_WINDOWS 4 // null, or for each direction the storeys with a thin window on that edge

/// Returns turf T's scan (SCAN_ indexes), kept in scans for the length of one search when given.
/proc/compartment_scan(turf/T, list/scans = null)
	if (scans)
		. = scans[T]
		if (.)
			return
	var/ground = COMPARTMENT_STOREY_BIT(0)
	var/floors = ground
	var/walls = T.density ? ground : 0
	var/vacuum = 0
	var/sealed = 0
	var/list/windows = null
	for (var/obj/O in T) // any storey: each one is noted on its own
		if (istype(O, /obj/structure/loft) && !QDELETED(O))
			var/obj/structure/loft/L = O
			var/bit = COMPARTMENT_STOREY_BIT(L.storey)
			floors |= bit
			if (L.blocks)
				walls |= bit
			else if (L.compartment_vacuum())
				vacuum |= bit
			else
				vacuum &= ~bit
		if (!O.density)
			continue
		if (compartment_seals(O))
			sealed |= COMPARTMENT_STOREY_BIT(O.storey_fitting)
		else if (istype(O, /obj/structure/window))
			if (!windows)
				windows = new /list(WEST)
			windows[O.dir] |= COMPARTMENT_STOREY_BIT(O.storey_fitting)
	vacuum &= ~walls
	if (T.compartment_vacuum())
		vacuum |= ground
	. = list(floors, floors & ~(walls | vacuum | sealed), vacuum, windows)
	if (scans)
		scans[T] = .

/// Returns the storey air entering a tile on storey comes to rest on: down through each storey with no floor there.
/proc/compartment_landing_in(list/scan, storey)
	var/floors = scan[SCAN_FLOORS]
	while (storey > 0 && !(floors & COMPARTMENT_STOREY_BIT(storey)))
		storey--
	return storey

/// Returns the highest storey the air of a cell on storey reaches up its tile: through each storey with no floor over it.
/// Below ground the floorboards overhead close a crawlspace off.
/proc/compartment_top_in(list/scan, storey)
	. = storey
	if (storey < 0 || !length(loft_pieces))
		return
	var/floors = scan[SCAN_FLOORS]
	while (. < COMPARTMENT_TOP_STOREY && !(floors & COMPARTMENT_STOREY_BIT(. + 1)))
		.++

/// Returns the storey air entering turf T on storey comes to rest on.
/proc/compartment_landing(turf/T, storey)
	return compartment_landing_in(compartment_scan(T), storey)

/// Returns TRUE when the cell of turf T on storey is open vacuum: open space on the ground, a rooftop in the open above it.
/proc/compartment_cell_vacuum(turf/T, storey = 0)
	if (!T)
		return FALSE
	var/list/scan = compartment_scan(T)
	return !!(scan[SCAN_VACUUM] & COMPARTMENT_STOREY_BIT(storey))

/// Returns TRUE when air cannot stand on turf T's storey at all: a wall, vacuum, no floor up there or a sealing object.
/proc/compartment_tile_closed(turf/T, storey = 0)
	if (!T)
		return TRUE
	var/list/scan = compartment_scan(T)
	return !(scan[SCAN_OPEN] & COMPARTMENT_STOREY_BIT(storey))

/// Adds the cells that share air with the cell of turf T on storey to turfs and storeys (a cell may be added that was reached before).
/// Returns how many vacuum cells it meets: each one vents it.
/proc/compartment_spread(turf/T, storey, list/scans, list/turfs, list/storeys)
	. = 0
	var/list/here = compartment_scan(T, scans)
	// The storeys whose air this cell meets sideways: its own, and each one
	// up an open stairwell or hole over it (nothing between them).
	var/top = compartment_top_in(here, storey)
	var/list/here_windows = here[SCAN_WINDOWS]
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (!N)
			continue
		var/list/there = compartment_scan(N, scans)
		var/list/there_windows = there[SCAN_WINDOWS]
		var/shut = (here_windows ? here_windows[d] : 0) | (there_windows ? there_windows[turn(d, 180)] : 0)
		var/met = 0
		for (var/level = storey to top)
			var/bit = COMPARTMENT_STOREY_BIT(level)
			if (shut & bit)
				continue
			// Into a hole on that storey: the air drops to the floor under it.
			var/landing = level
			if (!(there[SCAN_FLOORS] & bit))
				if (met && !shut)
					continue // the same cell the storey under this one dropped to
				landing = compartment_landing_in(there, level)
				bit = COMPARTMENT_STOREY_BIT(landing)
			if (met & bit)
				continue
			met |= bit
			if (there[SCAN_VACUUM] & bit)
				.++
			else if (there[SCAN_OPEN] & bit)
				turfs += N
				storeys += landing

// ---------------------------------------------------------------- finding rooms

/// Returns the room turf T belongs to on storey, finding it first when needed, or null for none (walls, vacuum, open ground, maps without rooms).
/proc/compartment_at(turf/T, storey = 0)
	if (!istype(T))
		return null
	var/datum/compartment/R = compartment_get(T, storey)
	if (R && !R.gone)
		return R
	if (!compartments_enabled() || compartment_is_overflow(T, storey) || compartment_tile_closed(T, storey))
		return null
	return compartment_fill(T, storey)

/// Returns the room atom A is in, on its own storey, or null.
/proc/compartment_of(atom/A)
	return compartment_at(get_turf(A), storey_of(A))

/// Finds every room on level z that has not been found yet, with its life support units.
/proc/compartments_find_all(z = 1)
	if (!compartments_enabled())
		return
	var/has_storeys = length(loft_pieces) > 0
	var/low_s = has_storeys ? COMPARTMENT_BOTTOM_STOREY : 0
	var/high_s = has_storeys ? COMPARTMENT_TOP_STOREY : 0
	var/datum/compartment_search/S = new(list())
	for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
		var/list/scan = compartment_scan(T, S.scans)
		if (!scan[SCAN_OPEN])
			continue
		for (var/storey = low_s to high_s)
			if ((scan[SCAN_OPEN] & COMPARTMENT_STOREY_BIT(storey)) && !compartment_get(T, storey) && !S.side_at(T, storey))
				var/datum/compartment/R = compartment_fill(T, storey, S)
				R?.room_machines()

/// Finds the room around start on storey and gives it fresh air, or vacuum when it is open to space or rooms start empty here.
/// Several rooms found in one go share a search S.
/// Returns the room, or null when it is too big to be a room.
/proc/compartment_fill(turf/start, start_storey = 0, datum/compartment_search/S = null)
	var/alone = !S
	if (alone)
		S = new(list())
	var/datum/compartment_side/side = S.start(start, start_storey)
	while (!side.complete())
		S.expand(side)
		if (alone && side.turfs.len > COMPARTMENT_MAX_TILES)
			compartment_mark_overflow(side, start, start_storey)
			return null
	if (side.turfs.len > COMPARTMENT_MAX_TILES)
		compartment_mark_overflow(side, start, start_storey)
		return null
	// A tile of a room found before, reached past a change nobody reported: that room is gone.
	for (var/datum/compartment/old in side.olds)
		old.dissolve()
	var/datum/compartment/R = new(side.turfs, side.storeys, side.vents)
	if (R.breaches || !compartments_start_aired())
		R.air.oxygen = 0
		R.air.co2 = 0
		R.air.inert = 0
		R.air.temperature = compartment_outside_c()
	else
		R.held_air = TRUE
		R.alarm_ready = TRUE
		R.air.oxygen = COMPARTMENT_FRESH_OXYGEN * R.turfs.len
		R.air.inert = COMPARTMENT_FRESH_INERT * R.turfs.len
	R.air.clamp_contents()
	if (R.breaches)
		compartment_shutter_wake(R) // airlocks.dm
	return R

/// Returns TRUE when its air is still what a room like it is found with (compartment_fill), to a hundredth of a kPa and a tenth of a degree.
/datum/compartment/proc/air_as_found()
	var/slack = 0.01 * turfs.len
	if (breaches || !compartments_start_aired())
		return air.oxygen + air.co2 + air.inert < slack
	return abs(air.oxygen - COMPARTMENT_FRESH_OXYGEN * turfs.len) < slack && abs(air.inert - COMPARTMENT_FRESH_INERT * turfs.len) < slack && air.co2 < slack && abs(air.temperature - initial(air.temperature)) < 0.1

/// cells: the turfs and the storey of each. vents: list(turf, storey, vacuum cells beside it) for each cell that meets vacuum.
/datum/compartment/New(list/cell_turfs = list(), list/cell_storeys = list(), list/cell_vents = list())
	settled_at = world.time
	turfs = cell_turfs
	storeys = cell_storeys
	vents = cell_vents
	for (var/list/vent in vents)
		breaches += vent[3]
	air = new /datum/habitat_ledger(turfs.len)
	for (var/n in 1 to turfs.len)
		compartment_put(turfs[n], storeys[n], src)
	var/list/rooms = compartment_rooms()
	rooms += src

/// Gives a room found again its cells' shares of the air their old rooms held.
/// A cell that only now holds air (a wall knocked through) brings none, so the air spreads into it; a cell no room was found for yet brings fresh air, where rooms start with it.
/datum/compartment/proc/take_air(datum/compartment_side/side)
	var/held = side.unfound
	var/fresh = compartments_start_aired()
	air.oxygen = fresh ? COMPARTMENT_FRESH_OXYGEN * held : 0
	air.co2 = 0
	air.inert = fresh ? COMPARTMENT_FRESH_INERT * held : 0
	var/heat = (fresh ? air.temperature : compartment_outside_c()) * held
	held_air = fresh && held > 0
	alarm_ready = fresh && held > 0
	machines = list()
	for (var/datum/compartment/old in side.olds)
		if (!old.air)
			continue
		var/cells = side.olds[old]
		var/share = min(1, cells / max(1, old.air.volume - old.squeezed))
		air.oxygen += old.air.oxygen * share
		air.co2 += old.air.co2 * share
		air.inert += old.air.inert * share
		heat += old.air.temperature * cells
		held += cells
		if (old.held_air)
			held_air = TRUE
		take_alarm(old) // air_alarms.dm
		// room_machines() drops the units of its cells that went to another room.
		if (machines && old.machines)
			machines |= old.machines
		else
			machines = null
	if (side.unfound || side.fresh_cells)
		machines = null
	// A room none of whose tiles held air before (a deck just laid) is found as at the start.
	if (held)
		air.temperature = heat / held
	else if (breaches || !fresh)
		air.temperature = compartment_outside_c()
	else
		held_air = TRUE
		alarm_ready = TRUE
		air.oxygen = COMPARTMENT_FRESH_OXYGEN * turfs.len
		air.inert = COMPARTMENT_FRESH_INERT * turfs.len
	air.clamp_contents()

// One side of a change: the cells reached from it so far. Sides that meet become one.
/datum/compartment_side
	// Cells reached; those before next have been searched around.
	var/list/turfs = list()
	var/list/storeys = list()
	var/next = 1
	// Cells searched around that meet vacuum: list(turf, storey, vacuum cells beside it).
	var/list/vents = list()
	// Rooms these cells were in = how many of these cells each held.
	var/list/olds = list()
	// Cells that were open but in no room yet, and cells that only now hold air.
	var/unfound = 0
	var/fresh_cells = 0
	// The side this one was joined to.
	var/datum/compartment_side/joined

/// Returns TRUE when every cell this side reaches is known.
/datum/compartment_side/proc/complete()
	return next > turfs.len

// One search for rooms, from one or more sides.
/datum/compartment_search
	var/list/scans
	// For each storey (offset like COMPARTMENT_STOREY_BIT, plus one), turf = the side that reached it.
	var/list/reached
	// The same, turf = TRUE once the cell was searched around.
	var/list/searched
	var/list/sides = list()
	// Turfs whose barriers changed: a cell there that was in no room holds no air yet.
	var/list/changed

/datum/compartment_search/New(list/found_scans, list/changed_turfs = null)
	scans = found_scans
	changed = changed_turfs
	reached = new /list(COMPARTMENT_TOP_STOREY - COMPARTMENT_BOTTOM_STOREY + 1)
	searched = new /list(COMPARTMENT_TOP_STOREY - COMPARTMENT_BOTTOM_STOREY + 1)

/// Returns TRUE when the cell of turf T on storey was searched around.
/datum/compartment_search/proc/searched_at(turf/T, storey)
	var/list/cells = searched[storey - COMPARTMENT_BOTTOM_STOREY + 1]
	return cells && cells[T]

/// Returns TRUE when the cell of turf T on storey was looked at and holds no air.
/datum/compartment_search/proc/closed_now(turf/T, storey)
	var/list/scan = scans[T]
	return scan && !(scan[SCAN_OPEN] & COMPARTMENT_STOREY_BIT(storey))

/// Returns TRUE when the cell of turf T on storey was looked at and is closed by a wall, a door or the like, not open to vacuum.
/datum/compartment_search/proc/filled_now(turf/T, storey)
	var/list/scan = scans[T]
	return closed_now(T, storey) && !(scan[SCAN_VACUUM] & COMPARTMENT_STOREY_BIT(storey))

/// Returns the side that reached turf T on storey, or null.
/datum/compartment_search/proc/side_at(turf/T, storey)
	var/list/cells = reached[storey - COMPARTMENT_BOTTOM_STOREY + 1]
	var/datum/compartment_side/side = cells ? cells[T] : null
	while (side?.joined)
		side = side.joined
	return side

/// Counts the cell of turf T on storey as reached by side.
/datum/compartment_search/proc/reach(datum/compartment_side/side, turf/T, storey)
	var/index = storey - COMPARTMENT_BOTTOM_STOREY + 1
	if (!reached[index])
		reached[index] = list()
		searched[index] = list()
	var/list/cells = reached[index]
	cells[T] = side
	side.turfs += T
	side.storeys += storey
	var/datum/compartment/old = compartment_get(T, storey)
	if (old && !old.gone)
		side.olds[old]++
	else if (changed && changed[T])
		side.fresh_cells++
	else
		side.unfound++

/// Starts a side at the open cell of turf T on storey, unless a side has reached it. Returns its side.
/datum/compartment_search/proc/start(turf/T, storey)
	. = side_at(T, storey)
	if (.)
		return
	var/datum/compartment_side/side = new
	sides += side
	reach(side, T, storey)
	return side

/// Searches around side's next cell. Returns the side it is part of afterwards.
/datum/compartment_search/proc/expand(datum/compartment_side/side)
	var/n = side.next++
	return search_cell(side, side.turfs[n], side.storeys[n])

/// Searches around the cell of turf T on storey, which side reached, unless that was done. Returns the side it is part of afterwards.
/datum/compartment_search/proc/search_cell(datum/compartment_side/side, turf/T, storey)
	var/list/done = searched[storey - COMPARTMENT_BOTTOM_STOREY + 1]
	if (done[T])
		return side
	done[T] = TRUE
	var/list/found = list()
	var/list/found_storeys = list()
	var/vacuum = compartment_spread(T, storey, scans, found, found_storeys)
	if (vacuum)
		side.vents[++side.vents.len] = list(T, storey, vacuum)
	for (var/n in 1 to found.len)
		var/datum/compartment_side/other = side_at(found[n], found_storeys[n])
		if (!other)
			reach(side, found[n], found_storeys[n])
		else if (other != side)
			side = join(side, other)
	return side

/// Joins two sides that met. Returns the one that stays.
/datum/compartment_search/proc/join(datum/compartment_side/side, datum/compartment_side/other)
	if (other.turfs.len > side.turfs.len)
		var/datum/compartment_side/bigger = other
		other = side
		side = bigger
	other.joined = side
	sides -= other
	// Searched cells first, then those still to search.
	side.turfs.Insert(side.next, other.turfs.Copy(1, other.next))
	side.storeys.Insert(side.next, other.storeys.Copy(1, other.next))
	side.next += other.next - 1
	side.turfs += other.turfs.Copy(other.next)
	side.storeys += other.storeys.Copy(other.next)
	side.vents += other.vents
	for (var/datum/compartment/old in other.olds)
		side.olds[old] += other.olds[old]
	side.unfound += other.unfound
	side.fresh_cells += other.fresh_cells
	return side

/// Searches until each old room has at most one side left that is not complete: that side keeps whatever is left of the room.
/// A side that reached a cell in no room yet is searched to its end. Returns the old rooms = their side with more to search, or null for none.
/datum/compartment_search/proc/finish()
	while (TRUE)
		var/list/unfinished = list()
		var/list/shared = list()
		for (var/datum/compartment_side/side in sides)
			for (var/datum/compartment/old in side.olds)
				if (side.complete())
					continue
				if (unfinished[old])
					shared[old] = TRUE
				unfinished[old] = side
		var/list/work = list()
		for (var/datum/compartment_side/side in sides)
			if (side.complete() || side.turfs.len > COMPARTMENT_MAX_TILES)
				continue
			if (side.unfound)
				work += side
				continue
			for (var/datum/compartment/old in side.olds)
				if (shared[old])
					work += side
					break
		if (!work.len)
			return unfinished
		for (var/datum/compartment_side/side in work)
			for (var/n in 1 to COMPARTMENT_SEARCH_STEP)
				if (side.joined || side.complete())
					break
				side = expand(side)

/// Forgets this room: its tiles are asked again next time, and any pending shutter timer is cancelled.
/// Pass keep_state = TRUE when compartment_flush() will transfer its air via take_air() before calling release_retired().
/datum/compartment/proc/dissolve(keep_state = FALSE)
	if (gone)
		return
	gone = TRUE
	if (shutter_timer)
		deltimer(shutter_timer)
		shutter_timer = null
	for (var/n in 1 to turfs.len)
		var/turf/T = turfs[n]
		if (compartment_get(T, storeys[n]) == src)
			compartment_put(T, storeys[n], null)
	turfs = list()
	storeys = list()
	vents = list()
	var/list/rooms = compartment_rooms()
	rooms -= src
	if (!keep_state)
		release_retired()

/// Releases air and machine references of a dissolved compartment once its air has been transferred.
/datum/compartment/proc/release_retired()
	machines = null
	QDEL_NULL(air)

// ---------------------------------------------------------------- barriers

// Called from power_point_barrier_changed (power_points.dm) whenever a
// barrier on T changes, and when a storey's floor or wall piece comes or goes
// there (loft_register in loft_storeys.dm). Changes are gathered and settled
// next tick, so a whole explosion is one pass.
/// Notes that a barrier changed on turf T so the rooms there are found again.
/// storey, when given, is the only storey it changed on, and it was no floor (a door, a window, a wall on the ground).
/proc/compartment_barrier_changed(turf/T, storey = null)
	if (!istype(T))
		return
	if (core_hooks().env_sim_enabled(T.z))
		env_atmos_barrier_changed(T, storey)
	if (!compartments_enabled())
		return
	// Any barrier change can turn an oversized open area into a bounded room.
	compartment_topology_gen(TRUE)
	// No room found yet anywhere: they are all found fresh when first asked.
	if (!length(compartment_rooms()))
		return
	var/list/dirty = compartment_dirty_turfs()
	if (!dirty.len)
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(compartment_flush)), 1)
	dirty[T] |= isnull(storey) ? COMPARTMENT_ALL_STOREYS : COMPARTMENT_STOREY_BIT(storey)

/// Settles every barrier change since the last flush: pools the air of the rooms touched and shares it among the rooms found again.
/proc/compartment_flush()
	var/list/dirty = compartment_dirty_turfs()
	if (!dirty.len)
		return
	compartment_topology_gen(TRUE)
	var/list/changed = dirty.Copy()
	dirty.Cut()
	var/has_storeys = length(loft_pieces) > 0
	var/low_s = has_storeys ? COMPARTMENT_BOTTOM_STOREY : 0
	var/high_s = has_storeys ? COMPARTMENT_TOP_STOREY : 0
	var/list/scans = list()
	var/datum/compartment_search/S = new(scans, changed)
	// Rooms at a change, whether or not their cell there still holds air.
	var/list/touched = list()
	// Turfs at and beside a change = the storeys whose cells there it can touch.
	var/list/near = list()
	var/list/start_turfs = list()
	var/list/start_storeys = list()
	for (var/turf/T in changed)
		var/list/scan = compartment_scan(T, scans)
		// The storeys of T's column the change is felt on: its own, and those its air reaches up a hole over it.
		var/levels = changed[T]
		if (levels != COMPARTMENT_ALL_STOREYS && has_storeys)
			for (var/storey = low_s to high_s)
				if (changed[T] & COMPARTMENT_STOREY_BIT(storey))
					var/lowest = compartment_landing_in(scan, storey)
					for (var/level = lowest to compartment_top_in(scan, lowest))
						levels |= COMPARTMENT_STOREY_BIT(level)
		for (var/d in list(0) + cardinal)
			var/turf/N = d ? get_step(T, d) : T
			if (!N)
				continue
			// The cells there the change can touch: the ones air on those storeys comes to rest in.
			var/list/there = compartment_scan(N, scans)
			var/cells = near[N]
			if (levels == COMPARTMENT_ALL_STOREYS)
				cells = COMPARTMENT_ALL_STOREYS
			else if (!has_storeys)
				cells |= COMPARTMENT_STOREY_BIT(0)
			else
				for (var/level = low_s to high_s)
					if (levels & COMPARTMENT_STOREY_BIT(level))
						cells |= COMPARTMENT_STOREY_BIT(level) | COMPARTMENT_STOREY_BIT(compartment_landing_in(there, level))
			near[N] = cells
	for (var/turf/T in changed)
		if (T.compartment && S.filled_now(T, 0))
			T.compartment.squeezed++
		for (var/key in T.compartment_storeys)
			if (S.filled_now(T, text2num(key)))
				var/datum/compartment/R = T.compartment_storeys[key]
				R.squeezed++
	for (var/turf/N in near)
		var/cells = near[N]
		var/list/there = compartment_scan(N, scans)
		var/open = there[SCAN_OPEN] & cells
		if (N.compartment && !N.compartment.gone && (cells & COMPARTMENT_STOREY_BIT(0)))
			touched[N.compartment] = TRUE
		for (var/key in N.compartment_storeys)
			var/datum/compartment/R = N.compartment_storeys[key]
			if (!R.gone && (cells & COMPARTMENT_STOREY_BIT(text2num(key))))
				touched[R] = TRUE
		if (!open)
			continue
		for (var/storey = low_s to high_s)
			if (open & COMPARTMENT_STOREY_BIT(storey))
				start_turfs += N
				start_storeys += storey
	// Nobody asked about these rooms yet: they are found fresh when first asked.
	if (!touched.len)
		return
	// Every cell beside a change is searched around, so what it meets now is known.
	for (var/n in 1 to start_turfs.len)
		S.search_cell(S.start(start_turfs[n], start_storeys[n]), start_turfs[n], start_storeys[n])
	var/list/keeps = S.finish()
	// A side may have reached a room past a change nobody reported.
	for (var/datum/compartment_side/side in S.sides)
		for (var/datum/compartment/old in side.olds)
			touched[old] = TRUE
	// What is left of each old room goes to its side with more to search.
	for (var/datum/compartment/old in touched)
		old.settle()
		var/datum/compartment_side/side = keeps[old]
		if (!side)
			continue
		for (var/n in 1 to old.turfs.len)
			var/turf/T = old.turfs[n]
			var/storey = old.storeys[n]
			if (S.side_at(T, storey))
				continue
			if (S.closed_now(T, storey))
				continue
			side.turfs += T
			side.storeys += storey
			side.olds[old]++
		for (var/list/vent in old.vents)
			// A cell searched around was counted as it is now.
			if (!S.searched_at(vent[1], vent[2]) && !S.closed_now(vent[1], vent[2]))
				side.vents[++side.vents.len] = vent
	for (var/datum/compartment/old in touched)
		old.dissolve(TRUE)
	for (var/datum/compartment_side/side in S.sides)
		if (side.turfs.len > COMPARTMENT_MAX_TILES)
			if (side.turfs.len)
				compartment_mark_overflow(side, side.turfs[1], side.storeys[1])
			continue // too big to be a room
		var/datum/compartment/R = new(side.turfs, side.storeys, side.vents)
		R.take_air(side)
		if (R.breaches)
			compartment_shutter_wake(R) // airlocks.dm
		R.alarm_check() // air_alarms.dm
	for (var/datum/compartment/old in touched)
		old.release_retired()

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
			return compartment_outside_c()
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
	if (!R.alarmed)
		R.alarm_check() // air_alarms.dm
	return TRUE

#undef COMPARTMENT_MAX_TILES
#undef COMPARTMENT_SEARCH_STEP
#undef COMPARTMENT_BOTTOM_STOREY
#undef COMPARTMENT_ALL_STOREYS
#undef SCAN_FLOORS
#undef SCAN_OPEN
#undef SCAN_VACUUM
#undef SCAN_WINDOWS
#undef COMPARTMENT_TOP_STOREY
#undef COMPARTMENT_STOREY_BIT
#undef COMPARTMENT_LEAK_RATE
#undef COMPARTMENT_HEAT_RATE
#undef COMPARTMENT_SEALED_HEAT_RATE
#undef COMPARTMENT_COLD_SNAP_HEAT_MULT
#undef COMPARTMENT_PLANT_RATE
#undef COMPARTMENT_BREATH
#undef COMPARTMENT_E
#undef COMPARTMENT_MACHINE_STEP
#undef COMPARTMENT_MACHINE_STEPS
#undef COMPARTMENT_FRESH_OXYGEN
#undef COMPARTMENT_FRESH_INERT
