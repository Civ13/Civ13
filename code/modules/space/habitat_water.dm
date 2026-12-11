// ============================================================
// Water in habitat modules (underwater bases, step 2)
// ------------------------------------------------------------
// A habitat module unfolded on the seabed (the sea layer, seabed.dm) remembers
// the depth zone it stands in. Under water a breach does not vent the air as
// it does into vacuum: the sea pushes in, the air pocket shrinks and its
// pressure rises, the way a submarine compartment floods
// (submarine/flooding_controller.dm). Each module keeps its water as one
// number on its core, in tiles of floor flooded (0 to its 9 floor tiles), so
// nothing is stored per turf and a whole base still saves as a few numbers.
//
// - A breach (a missing hull panel, or a hatch left open to the sea) lets water
//   in at a rate set by the depth. Water stops rising once the squeezed air
//   pocket matches the sea's pressure, so a shallow module keeps a pocket and
//   a deep one floods almost to the ceiling.
// - A hull rated for a shallower zone than its seabed leaks until it floods.
// - An open hatch between two modules lets their water level out; a shut
//   hatch holds it.
// - A powered bilge pump drains its module; worked by hand it drains slowly.
//   Patch the breach first or the sea keeps coming in.
// - The moon pool is open to the sea below and stays dry only while its air
//   holds the water down. Lose the air and it floods.
// - Under water the electrolyser draws seawater, so it never runs dry, and the
//   cold of the depth zone is what the heater fights.
// - A floor more than half flooded slows anyone wading through it. A flooded
//   module cannot be breathed: a sealed suit with air keeps its wearer alive,
//   anyone else drowns (outside_exposure.dm does the breathing).
//
// Inside is kept at one atmosphere: there is no saturation diving.
// Nothing here stores world.time.
// ============================================================

// Longest step one tick may cover (seconds), and how far from the core a
// diver leaving the moon pool comes out (just past the hull).
#define HABITAT_WATER_MAX_STEP 10
#define HABITAT_WATER_EXIT_RANGE 3
// Sea pressure outside a hull in each zone (kPa).
#define HABITAT_SEA_PRESSURE_SHELF 300
#define HABITAT_SEA_PRESSURE_OPEN 1000
#define HABITAT_SEA_PRESSURE_DEEP 3000
#define HABITAT_SEA_PRESSURE_ABYSS 6000
// Water let in per second by one hole, per depth zone (tiles of floor).
#define HABITAT_FLOOD_PER_HOLE_SECOND 0.05
// A flooded module keeps this fraction of its floor as an air pocket.
#define HABITAT_FLOOD_MIN_POCKET 0.1
// Water fraction past which the module cannot be breathed, and past which
// people wade.
#define HABITAT_FLOODED_FRACTION 0.85
#define HABITAT_WADING_FRACTION 0.5
#define HABITAT_WADING_DELAY 2
// Air pressure (kPa) that holds the water down in a moon pool, and how fast the
// pool's water follows it (tiles per second).
#define HABITAT_MOON_POOL_HOLD_KPA 95
#define HABITAT_MOON_POOL_FLOW_SECOND 0.1
// An open hatch evens this fraction of the water difference per second.
#define HABITAT_WATER_SPREAD_SECOND 0.25
// Bilge pumps (tiles per second powered, tiles per stroke by hand).
#define HABITAT_BILGE_PER_SECOND 0.05
#define HABITAT_HAND_BILGE_TILES 0.5
#define HABITAT_HAND_BILGE_TIME (5 SECONDS)
#define HABITAT_MOON_POOL_DIVE_TIME (3 SECONDS)

// The depth zone (SEA_ZONE_*) the module stands in, or 0 when it is not under
// water. Set when it unfolds, saved with the core.
/obj/structure/habitat_core/var/sea_zone = 0
// The deepest zone the hull is built for. Deep hull plating raises it.
/obj/structure/habitat_core/var/hull_rating = SEA_ZONE_SHELF
// Water on the floor, in tiles flooded.
/obj/structure/habitat_core/var/water = 0
// Last wading state pushed onto the floor turfs; null until the first step.
/obj/structure/habitat_core/var/tmp/wading_applied = null

/// Returns the outside water pressure in kPa for sea depth zone.
/proc/habitat_sea_pressure_kpa(zone)
	switch (zone)
		if (SEA_ZONE_SHELF)
			return HABITAT_SEA_PRESSURE_SHELF
		if (SEA_ZONE_OPEN)
			return HABITAT_SEA_PRESSURE_OPEN
		if (SEA_ZONE_DEEP)
			return HABITAT_SEA_PRESSURE_DEEP
		if (SEA_ZONE_ABYSS)
			return HABITAT_SEA_PRESSURE_ABYSS
	return 0

/// Returns TRUE when the module sits on the seabed.
/obj/structure/habitat_core/proc/submerged()
	return sea_zone > 0

/// Returns the most water the module can hold while keeping a pocket of air.
/obj/structure/habitat_core/proc/max_water()
	return volume() * (1 - HABITAT_FLOOD_MIN_POCKET)

/// Returns the fraction of the floor covered with water, from 0 to 1.
/obj/structure/habitat_core/proc/water_fraction()
	return habitat_clamp(water / volume(), 0, 1)

/// Returns TRUE when the module is flooded.
/obj/structure/habitat_core/proc/flooded()
	return water_fraction() >= HABITAT_FLOODED_FRACTION

// The room left for air: the floor less its water.
/// Returns the volume left for air after the water takes its share.
/obj/structure/habitat_core/proc/pocket_volume()
	return max(volume() * HABITAT_FLOOD_MIN_POCKET, volume() - habitat_clamp(water, 0, max_water()))

// The outside temperature the module cools toward.
/// Returns the outside temperature, from the sea depth or the barren surroundings.
/obj/structure/habitat_core/proc/outside_c()
	return submerged() ? sea_zone_temperature_c(sea_zone) : barren_ambient_c()

// The water level at which the trapped air, squeezed into what is left, holds
// back a sea pushing at outside_kpa. With no air left nothing holds it back.
/// Returns the water level the module's air would settle at under outside_kpa pressure.
/obj/structure/habitat_core/proc/water_equilibrium(outside_kpa)
	var/datum/habitat_ledger/L = air()
	var/gas = L.oxygen + L.co2 + L.inert
	if (outside_kpa <= 0)
		return 0
	return habitat_clamp(volume() - gas / outside_kpa, 0, max_water())

// Holes the sea comes in through: the breaches, plus one for each zone the
// hull is deeper than it is built for.
/// Returns how many leaks let sea water in, from holes and a hull rated too shallow.
/obj/structure/habitat_core/proc/sea_leaks(holes)
	if (!submerged())
		return 0
	return max(0, holes) + max(0, sea_zone - hull_rating)

/// Sets the module's water to amount, within limits, and updates its air and wading.
/obj/structure/habitat_core/proc/set_water(amount)
	water = habitat_clamp(amount, 0, max_water())
	if (ledger)
		ledger.resize(pocket_volume())
	apply_wading()

// Floors more than half flooded slow people down.
/// Slows movement on the module floor while the water is deep enough for wading.
/obj/structure/habitat_core/proc/apply_wading()
	var/wading = water_fraction() >= HABITAT_WADING_FRACTION
	if (wading == wading_applied)
		return
	wading_applied = wading
	// On a water storey its floor pieces slow people down instead (storey_sea_habitats.dm).
	if (storey_fitting)
		habitat_storey_wading(src, wading)
		return
	for (var/turf/floor/habitat/T in interior())
		T.move_delay = wading ? initial(T.move_delay) + HABITAT_WADING_DELAY : initial(T.move_delay)

// One bounded water step: the sea through breaches and overstressed hull,
// the moon pool following its air, then the pumps. Called by step_air.
/// Advances flooding by seconds through the given holes. Returns FALSE when not submerged.
/obj/structure/habitat_core/proc/flood_step(holes, seconds)
	if (!submerged())
		return FALSE
	var/dt = habitat_clamp(seconds, 0, HABITAT_WATER_MAX_STEP)
	if (dt <= 0)
		return FALSE
	var/level = water
	var/leaks = sea_leaks(holes)
	if (leaks > 0)
		var/target = water_equilibrium(habitat_sea_pressure_kpa(sea_zone))
		if (level < target)
			level = min(target, level + HABITAT_FLOOD_PER_HOLE_SECOND * leaks * sea_zone * dt)
	level = moon_pool_step(level, dt)
	for (var/turf/T in interior())
		for (var/obj/structure/life_support/bilge_pump/P in T)
			if (on_module(P))
				level -= P.drain(dt)
	set_water(level)
	return TRUE

// Only the moon pool is open to the sea below.
/// Hook for moon pool water level changes. Returns level unchanged by default.
/obj/structure/habitat_core/proc/moon_pool_step(level, seconds)
	return level

// An open hatch between two flooded modules evens their water.
/// Equalises water between this module and neighbour N over seconds. Returns TRUE when water moved.
/obj/structure/habitat_core/proc/spread_water(obj/structure/habitat_core/N, seconds)
	if (!istype(N) || N == src || !submerged() || !N.submerged())
		return FALSE
	var/diff = water - N.water
	if (abs(diff) < 0.001)
		return FALSE
	var/flow = diff / 2 * min(1, HABITAT_WATER_SPREAD_SECOND * habitat_clamp(seconds, 0, HABITAT_WATER_MAX_STEP))
	set_water(water - flow)
	N.set_water(N.water + flow)
	return TRUE

/// Returns a text report of the module's depth, hull rating and water, or null when not submerged.
/obj/structure/habitat_core/proc/water_report()
	if (!submerged())
		return null
	var/text = "On the seabed in [sea_zone_name(sea_zone)], hull built for [sea_zone_name(hull_rating)]."
	if (water > 0.01)
		text += " Water: [round(water_fraction() * 100)]% of the floor."
	return text

// ---------------------------------------------------------------- moon pool

/obj/structure/habitat_core/moon_pool
	name = "moon pool"
	desc = "An open well in the floor down to the sea below. The air in the module holds the water down; lose the air and it floods. A diver can drop through it to the seabed."
	kind = "moon pool"

/obj/structure/habitat_core/moon_pool/moon_pool_step(level, seconds)
	if (!submerged())
		return level
	var/target = water_equilibrium(HABITAT_MOON_POOL_HOLD_KPA)
	var/step = HABITAT_MOON_POOL_FLOW_SECOND * seconds
	if (level < target)
		return min(target, level + step)
	return max(target, level - step)

// A free seabed tile just outside the hull, for a diver leaving the pool.
/// Returns a free sea turf at the exit range around the moon pool, or null.
/obj/structure/habitat_core/moon_pool/proc/dive_exit()
	return find_dive_exit()

// Craft can restrict the search without changing the first clear exit for swimmers.
/obj/structure/habitat_core/moon_pool/proc/find_dive_exit(max_depth = null)
	var/r = HABITAT_WATER_EXIT_RANGE
	if (storey_fitting)
		return habitat_storey_dive_exit(src, r)
	for (var/turf/T in block(locate(max(1, x - r), max(1, y - r), z), locate(min(world.maxx, x + r), min(world.maxy, y + r), z)))
		if (max(abs(T.x - x), abs(T.y - y)) != r || !sea_layer_cell(T) || T.density)
			continue
		if (!isnull(max_depth) && sea_zone_of(T) > max_depth)
			continue
		var/blocked = FALSE
		for (var/atom/movable/A in T)
			if (A.density)
				blocked = TRUE
				break
		if (!blocked)
			return T
	return null

// A free floor tile inside, for a diver coming up through the pool.
/// Returns a free interior floor turf for a diver entering the moon pool, or null.
/obj/structure/habitat_core/moon_pool/proc/dive_entry()
	if (storey_fitting)
		return habitat_storey_dive_entry(src)
	for (var/turf/floor/habitat/T in interior())
		if (T == get_turf(src))
			continue
		var/blocked = FALSE
		for (var/atom/movable/A in T)
			if (A.density)
				blocked = TRUE
				break
		if (!blocked)
			return T
	return null

/obj/structure/habitat_core/moon_pool/attack_hand(mob/user as mob)
	var/mob/living/human/H = user
	if (!istype(H) || !submerged())
		return ..()
	if (!H.can_walk_seabed())
		to_chat(H, SPAN_WARNING("You need a sealed diving suit with air to go down through the moon pool."))
		return
	var/turf/out = dive_exit()
	if (!out)
		to_chat(H, SPAN_WARNING("There is no clear seabed around the module to swim out to."))
		return
	to_chat(H, SPAN_NOTICE("You lower yourself into the moon pool..."))
	if (!do_after(H, HABITAT_MOON_POOL_DIVE_TIME, src))
		return
	out = dive_exit()
	if (!out || !H.can_walk_seabed() || !in_range(src, H))
		return
	if (storey_fitting)
		habitat_storey_swim_out(src, H, out)
		return
	H.forceMove(out)
	H.visible_message(SPAN_NOTICE("[H] swims out from under the module."))

// A diver outside a moon pool module comes up through its pool by working the
// hull beside it.
/turf/wall/habitat_shell/attack_hand(mob/user as mob)
	var/obj/structure/habitat_core/moon_pool/P = habitat_ring_core(src)
	var/mob/living/human/H = user
	if (!istype(P) || !istype(H) || !P.submerged() || !sea_layer_cell(get_turf(H)))
		return ..()
	if (!H.can_walk_seabed())
		return ..()
	var/turf/in_tile = P.dive_entry()
	if (!in_tile)
		to_chat(H, SPAN_WARNING("The moon pool is blocked from above."))
		return
	to_chat(H, SPAN_NOTICE("You swim under the module and up into its moon pool..."))
	if (!do_after(H, HABITAT_MOON_POOL_DIVE_TIME, src))
		return
	in_tile = P.dive_entry()
	if (!in_tile || !in_range(src, H))
		return
	H.forceMove(in_tile)
	H.visible_message(SPAN_NOTICE("[H] surfaces in the moon pool."))

/obj/item/habitat_kit/moon_pool
	name = "moon pool module kit"
	desc = "A folded wet room with an open well in its floor, for divers to come and go from a base on the seabed. Use it where you stand and it unfolds into a 5x5 module around you."
	kind = "moon pool"
	core_type = /obj/structure/habitat_core/moon_pool

// ---------------------------------------------------------------- hull plating

// Deep hull plating (the submarine part) raises a module's rating one zone.
/// Fits hull plating P from user to the module, raising its depth rating. Always returns TRUE.
/obj/structure/habitat_core/proc/plate_hull(obj/item/sub_hull_plating/P, mob/user)
	if (hull_rating >= SEA_ZONE_ABYSS)
		to_chat(user, SPAN_WARNING("This hull is already built for the abyss."))
		return TRUE
	to_chat(user, SPAN_NOTICE("You start fitting \the [P] to the hull..."))
	if (!do_after(user, 100, src) || QDELETED(P))
		return TRUE
	hull_rating = min(SEA_ZONE_ABYSS, hull_rating + 1)
	to_chat(user, SPAN_NOTICE("The hull is now built for [sea_zone_name(hull_rating)]."))
	qdel(P)
	return TRUE

// ---------------------------------------------------------------- bilge pump

/obj/structure/life_support/bilge_pump
	name = "bilge pump"
	desc = "Pumps water out of a flooded habitat module and back into the sea. Cable it, or work its handle to pump slowly by hand. Patch the breach first."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "smes2"
	powerneeded = 10

/// Returns the module this bilge pump sits in, or null.
/obj/structure/life_support/bilge_pump/proc/core()
	return habitat_core_of(src)

// Water this pump takes out in one powered step (tiles), or 0.
/// Returns how much water the bilge pump drains over seconds, or 0 without power or water.
/obj/structure/life_support/bilge_pump/proc/drain(seconds)
	var/obj/structure/habitat_core/C = core()
	if (!C || C.water <= 0 || !has_power())
		return 0
	return min(C.water, HABITAT_BILGE_PER_SECOND * habitat_clamp(seconds, 0, HABITAT_WATER_MAX_STEP))

/obj/structure/life_support/bilge_pump/attack_hand(mob/user as mob)
	if (!ishuman(user))
		return
	var/obj/structure/habitat_core/C = core()
	if (!C || C.water <= 0.01)
		to_chat(user, SPAN_NOTICE("There is no water here to pump."))
		return
	to_chat(user, SPAN_NOTICE("You work the pump handle..."))
	if (!do_after(user, HABITAT_HAND_BILGE_TIME, src))
		return
	C = core()
	if (!C)
		return
	C.set_water(C.water - HABITAT_HAND_BILGE_TILES)
	to_chat(user, SPAN_NOTICE("The water drops a little ([round(C.water_fraction() * 100)]% of the floor)."))

/obj/structure/life_support/bilge_pump/examine(mob/user)
	..()
	var/obj/structure/habitat_core/C = core()
	if (C && C.submerged())
		to_chat(user, SPAN_NOTICE("Water in this module: [round(C.water_fraction() * 100)]% of the floor."))

// Under water an electrolyser draws the sea it stands in.
/// Returns TRUE when atom A stands in a habitat module that is flooded with seawater.
/proc/habitat_seawater_at(atom/A)
	var/obj/structure/habitat_core/C = habitat_core_of(A)
	return C && C.submerged()

#undef HABITAT_WATER_MAX_STEP
#undef HABITAT_WATER_EXIT_RANGE
#undef HABITAT_FLOOD_MIN_POCKET
#undef HABITAT_FLOODED_FRACTION
#undef HABITAT_SEA_PRESSURE_SHELF
#undef HABITAT_SEA_PRESSURE_OPEN
#undef HABITAT_SEA_PRESSURE_DEEP
#undef HABITAT_SEA_PRESSURE_ABYSS
#undef HABITAT_FLOOD_PER_HOLE_SECOND
#undef HABITAT_WADING_FRACTION
#undef HABITAT_WADING_DELAY
#undef HABITAT_MOON_POOL_HOLD_KPA
#undef HABITAT_MOON_POOL_FLOW_SECOND
#undef HABITAT_WATER_SPREAD_SECOND
#undef HABITAT_BILGE_PER_SECOND
#undef HABITAT_HAND_BILGE_TILES
#undef HABITAT_HAND_BILGE_TIME
#undef HABITAT_MOON_POOL_DIVE_TIME
