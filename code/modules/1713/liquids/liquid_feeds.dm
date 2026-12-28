// ============================================================
// Where loose water and lava come from (docs/loose-liquids.md)
// ------------------------------------------------------------
// - A dry trench dug beside a crater's lava fills with it, as far as lava runs.
// - A canal that reaches the head of cellar or rock steps pours down them.
// - A gallery dug into a flooded cavern passage lets its water run in, until
//   it stands level on both sides (storey_rock_floods.dm).
// - A gallery dug beside molten cave rock lets some of it run in
//   (storey_rock_caverns.dm).
// - A crater that erupts pours lava over its rim (crater_eruptions.dm).
//
// Every one starts with something somebody did: water and works that already
// stood when this came in stay as they were.
// ============================================================

// Units a feed or a cave gives on one turn.
#define LIQUID_FEED_UNITS 7
// Units of passage water (ROCK_FLOOD_TILE, 400, fills a tile) in one loose unit.
#define LIQUID_PASSAGE_UNITS (400 / LIQUID_FULL)
// Units one pool tile of molten cave rock lets go in all.
#define LIQUID_CAVE_LAVA_UNITS 12
// How high molten cave rock presses, in units.
#define LIQUID_CAVE_LAVA_HEIGHT 4
#define LIQUID_FEED_LAVA_PACE 8

/// Returns "lava" or "water" when the trench at T should be fed by the crater beside it or pour down the steps under it, or null.
/proc/liquid_feed_kind(turf/T)
	if (!istype(T, /turf/floor/trench))
		return null
	if (is_open_water(T))
		return liquid_fall(T, 0) ? LIQUID_WATER : null
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (istype(N, /turf/floor/lava) && liquid_ground(N) >= liquid_ground(T))
			return LIQUID_LAVA
	return null

/// Returns the feed on T, or null.
/proc/liquid_feed_at(turf/T)
	for (var/obj/structure/liquid_feed/F in T) // any storey: feeds lie in the ground
		if (!QDELETED(F))
			return F
	return null

/// Makes, or stirs, the feed on T when it should have one.
/proc/liquid_feed_check(turf/T)
	var/kind = liquid_feed_kind(T)
	if (!kind)
		return
	var/obj/structure/liquid_feed/F = liquid_feed_at(T)
	if (!F)
		F = new(T)
	F.kind = kind
	liquid_wake(F)

// Marks a trench tile that lava or water keeps running into; nobody sees it.
/obj/structure/liquid_feed
	name = "inflow"
	icon = null
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	invisibility = 101
	mouse_opacity = 0
	not_movable = TRUE
	not_disassemblable = TRUE
	var/kind = LIQUID_LAVA

/obj/structure/liquid_feed/New()
	..()
	liquid_feed_register()

/obj/structure/liquid_feed/after_load()
	..()
	liquid_feed_register()

// Every feed; runtime only, made on first use.
var/global/list/liquid_feeds

/// Lists this feed and has it run.
/obj/structure/liquid_feed/proc/liquid_feed_register()
	LAZYINITLIST(liquid_feeds)
	liquid_feeds[src] = TRUE
	liquid_wake(src)

/obj/structure/liquid_feed/Destroy()
	if (liquid_feeds)
		liquid_feeds -= src
	liquid_rest(src)
	return ..()

/obj/structure/liquid_feed/ex_act(severity)
	return

/obj/structure/liquid_feed/liquid_turn(turn)
	var/turf/T = loc
	if (kind == LIQUID_LAVA && turn % LIQUID_FEED_LAVA_PACE)
		return
	if (liquid_feed_kind(T) != kind)
		qdel(src)
		return
	var/given = 0
	if (kind == LIQUID_LAVA)
		given = liquid_push(LIQUID_LAVA, T, 0, LIQUID_FEED_UNITS, liquid_ground(T) + LIQUID_FULL)
	else
		var/list/fall = liquid_fall(T, 0)
		given = liquid_push(LIQUID_WATER, fall[1], fall[2], LIQUID_FEED_UNITS, LIQUID_FULL)
	// Full: it looks again with the next round.
	if (!given)
		liquid_rest(src)

// ---------------------------------------------------------------- flooded caverns

/obj/structure/cave_floodwater
	// Whether a gallery dug beside it lets it out. Water that stood in an open cavern before this, and in buried places, stays put.
	var/runs_out = FALSE

/obj/structure/cave_floodwater/lets_out_liquid()
	return runs_out

/obj/structure/cave_floodwater/liquid_turn(turn)
	var/turf/T = loc
	var/storey = storey_fitting
	var/level = rock_flood_share(T, storey) * LIQUID_FULL
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (!liquid_dug_gallery(N, storey) || rock_flood_at(N, storey) || !liquid_open(N, storey))
			continue
		var/obj/structure/loose_liquid/L = liquid_at(N, storey)
		var/there = L && L.kind == LIQUID_WATER ? L.depth : 0
		if (level - there < 1)
			continue
		// Taken from the whole passage at once, so its level falls everywhere.
		var/given = liquid_push(LIQUID_WATER, N, storey, LIQUID_FEED_UNITS, round(level))
		if (given)
			rock_flood_take(passage, given * LIQUID_PASSAGE_UNITS)
			return
	liquid_rest(src)

/// Returns TRUE when someone dug storey of T out, so it is a gallery and not a natural cavern.
/proc/liquid_dug_gallery(turf/T, storey)
	var/obj/structure/loft/cellar/rock/R = loft_at(T, storey)
	return istype(R) && !istype(R, /obj/structure/loft/cellar/rock/cavern)

// ---------------------------------------------------------------- molten cave rock

/obj/structure/cave_lava
	// Units it still lets go into a gallery dug beside it. Pools laid open before this hold none.
	var/molten_units = 0

/obj/structure/cave_lava/lets_out_liquid()
	return molten_units > 0

/// Fills this pool with the molten rock a gallery beside it can let out.
/obj/structure/cave_lava/proc/molten_fill()
	molten_units = LIQUID_CAVE_LAVA_UNITS

/obj/structure/cave_lava/liquid_turn(turn)
	if (turn % LIQUID_FEED_LAVA_PACE)
		return
	if (molten_units > 0)
		for (var/d in cardinal)
			var/turf/N = get_step(src, d)
			if (!liquid_dug_gallery(N, storey_fitting))
				continue
			var/given = liquid_push(LIQUID_LAVA, N, storey_fitting, min(2, molten_units), LIQUID_CAVE_LAVA_HEIGHT, molten_units)
			if (given)
				molten_units -= given
				return
	liquid_rest(src)

/// Returns TRUE when molten rock, in the open or still in the rock, lies beside T on storey: the face there is hot.
/proc/liquid_lava_behind(turf/T, storey)
	if (!T || !rock_storey(storey))
		return FALSE
	for (var/turf/N in orange(1, T))
		for (var/obj/structure/cave_lava/L in N) // any storey: the storey is checked below
			if (L.storey_fitting == storey)
				return TRUE
		if (!loft_at(N, storey) && rock_cavern_cell(N, storey) && rock_cavern_feature(N, storey) == "lava")
			return TRUE
	return FALSE

// ---------------------------------------------------------------- pumping it out

/// Returns the loose water on the storey of pump P within its reach.
/proc/liquid_water_near(obj/structure/cellar_pump/P)
	. = list()
	if (!length(loose_liquids) || !isturf(P.loc))
		return
	for (var/turf/T in range(P.cellar_reach, P))
		var/obj/structure/loose_liquid/L = liquid_at(T, P.storey_fitting)
		if (L && L.kind == LIQUID_WATER)
			. += L

/// Once a minute: each working cellar pump lifts out the loose water within its reach.
/proc/liquid_pumps_minute()
	if (!length(loose_liquids))
		return
	for (var/obj/structure/cellar_pump/P in cellar_pumps)
		if (QDELETED(P) || P.storey_fitting >= 0)
			continue
		var/list/near = liquid_water_near(P)
		// A pump beside a flooded passage is worked by that passage's own minute.
		if (!near.len || (rock_storey(P.storey_fitting) && length(rock_flood_passages) && length(rock_flood_passages_near(P))))
			continue
		liquid_pump_out(near, P.rock_flood_lift())

/// Takes lift units of pump work, in passage units, out of the loose water in near, the deepest first.
/proc/liquid_pump_out(list/near, lift)
	var/units = round(lift / LIQUID_PASSAGE_UNITS)
	while (units > 0 && near.len)
		var/obj/structure/loose_liquid/deepest = null
		for (var/obj/structure/loose_liquid/L in near)
			if (!deepest || L.depth > deepest.depth)
				deepest = L
		if (!deepest)
			return
		if (deepest.depth <= 1)
			near -= deepest
		deepest.set_depth(deepest.depth - 1)
		units--

#undef LIQUID_FEED_UNITS
#undef LIQUID_PASSAGE_UNITS
#undef LIQUID_CAVE_LAVA_UNITS
#undef LIQUID_CAVE_LAVA_HEIGHT
#undef LIQUID_FEED_LAVA_PACE
