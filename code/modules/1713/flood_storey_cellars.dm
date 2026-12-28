// Cellars and mines on storeys (docs/river-flood.md, "Cellars on storeys").
//
// On a land with one level, a cellar is a storey dug under the ground of its
// own tiles (multiz/storey_cellars.dm) and a mine is rock storeys under that
// (multiz/storey_rock.dm). Water gets into them two ways, as it did on the old
// dug level (flood_cellars.dm):
//
// - Groundwater seeps into an earth cellar when the river rises close under
//   the bank above it, or the ground above is shallows, swamp or coast water.
//   It stands knee-deep at most. Rock keeps it out.
// - Floodwater standing at the head of a way down (cellar steps, rock steps,
//   a shaft ladder) pours down it. It does not stay at the foot: it runs
//   through the open storey a few tiles a minute (CELLAR_FILL_RATE), filling
//   it to the roof, and on down any steps that lead deeper. Earth and rock
//   nobody dug out stop it, so a cellar with no flooded way down stays dry
//   under a flooded street. When the pouring stops, the water soaks away a
//   tile a minute.
//
// Bailing keeps seepage out of the tiles around you for a while; a working
// cellar pump on the same storey keeps everything within its reach dry.
//
// Like the tunnels, the poured water is worked out at most once a minute,
// when someone asks, and is not saved.

// Flood depth (terrain height levels) that fills a dug storey to its roof.
#define CELLAR_ROOF 1.5
// The share of a storey under water at the shallow edge of poured water.
#define CELLAR_EDGE_SHARE 0.5
// Tiles a pouring way down floods a minute, the most it reaches, the tiles a
// minute it soaks away once the pouring stops, and the most tiles one way
// down can flood.
#define CELLAR_FILL_RATE 3
#define CELLAR_FILL_MAX 30
#define CELLAR_DRAIN_RATE 1
#define CELLAR_FILL_TILES 400
// Floodwater at least this deep (terrain height levels) at the head of a way
// down pours into it; a film of water or a lapping tide's edge does not.
#define CELLAR_POUR_DEPTH 0.25
#define CELLAR_RECHECK 600
#define CELLAR_BAIL_DRY_TIME 6000

// Every loft stairs, so the ways down into dug storeys are found without
// sweeping the map. Null until the first one exists.
var/global/list/loft_stairs_all = null

/obj/structure/loft_stairs/New()
	..()
	LAZYADD(loft_stairs_all, src)

/obj/structure/loft_stairs/Destroy()
	LAZYREMOVE(loft_stairs_all, src)
	return ..()

/datum/river_flood
	// Floodwater poured down into dug storeys, unsaved: each way down that
	// holds water -> how many tiles it reaches from its foot, and
	// "x,y,storey" -> the share of that storey tile under water.
	var/tmp/list/storey_pour_fill = null
	var/tmp/list/storey_pour_water = null
	// "x,y,storey" = TRUE for poured water still fed from above this minute:
	// only that pours on down deeper ways. Water left standing after the
	// pouring stops soaks away where it is and does not run deeper.
	var/tmp/list/storey_pour_fed = null
	var/tmp/storey_pour_checked = 0
	var/tmp/storey_pour_started = FALSE
	// "x,y,storey" -> world.time until which bailing keeps seepage out. Unsaved.
	var/tmp/list/storey_bailed = null

/// Returns TRUE when storey on T is dug ground water can stand in: the floor of a cellar or rock storey, not a wall on it.
/proc/storey_dug_open(turf/T, storey)
	. = FALSE
	if (!T || !length(loft_pieces))
		return
	for (var/obj/structure/loft/P in T)
		if (QDELETED(P) || P.storey != storey)
			continue
		if (P.blocks)
			return FALSE
		if (P.earth_bound)
			. = TRUE

/// Returns the lower end of way down S as list(turf at its foot, storey there, turf at its head, storey there), or null when it does not lead down into a dug storey.
/proc/storey_way_down_ends(obj/structure/loft_stairs/S)
	if (QDELETED(S) || !isturf(S.loc) || S.storey == S.from_storey)
		return null
	var/turf/foot = S.loc
	var/turf/head = S.top_turf()
	var/low = S.from_storey
	var/high = S.storey
	if (S.storey < S.from_storey)
		foot = S.top_turf()
		head = S.loc
		low = S.storey
		high = S.from_storey
	if (low >= 0 || high > 0 || !foot || !head || !storey_dug_open(foot, low))
		return null
	return list(foot, low, head, high)

// Grows the water under pouring ways down and soaks it away under the rest,
// then works out which storey tiles stand flooded. Ways down from the ground
// come first, so what they flood can pour on down deeper steps in the same
// pass. At most once a minute.
/// Updates how far floodwater has spread into dug storeys, at most once per recheck interval.
/datum/river_flood/proc/storey_pour_update()
	if (storey_pour_started && world.time - storey_pour_checked < CELLAR_RECHECK)
		return
	var/minutes = storey_pour_started ? min(10, (world.time - storey_pour_checked) / 600) : 1
	storey_pour_started = TRUE
	storey_pour_checked = world.time
	var/changed = length(storey_pour_water) || length(storey_pour_fill)
	storey_pour_water = null
	storey_pour_fed = null
	if (!length(loft_stairs_all) || (!flooding && !length(storey_pour_fill)))
		storey_pour_fill = null
		if (changed)
			flood_draw_revision++
		return
	// "storey at the head" -> the ways down from it, each with its ends.
	var/list/by_head = list()
	var/list/ends_of = list()
	var/lowest = 0
	for (var/obj/structure/loft_stairs/S in loft_stairs_all)
		if (S.z != z_level)
			continue
		var/list/ends = storey_way_down_ends(S)
		if (!ends)
			continue
		ends_of[S] = ends
		var/high = ends[4]
		var/list/ways = by_head["[high]"]
		if (!ways)
			ways = list()
			by_head["[high]"] = ways
		ways += S
		lowest = min(lowest, high)
	// A way down that is gone, or leads nowhere now, holds no water.
	if (length(storey_pour_fill))
		for (var/gone in storey_pour_fill.Copy())
			if (!ends_of[gone])
				storey_pour_fill -= gone
	for (var/high = 0 to lowest step -1)
		for (var/obj/structure/loft_stairs/S in by_head["[high]"])
			var/list/ends = ends_of[S]
			var/turf/head = ends[3]
			// From the ground: real floodwater at its head. Deeper: water still running in from above.
			var/pouring = high ? !!LAZYACCESS(storey_pour_fed, "[head.x],[head.y],[high]") : river_flood_depth_at(head) >= CELLAR_POUR_DEPTH
			var/reach = LAZYACCESS(storey_pour_fill, S) || 0
			if (pouring)
				reach = min(CELLAR_FILL_MAX, reach + CELLAR_FILL_RATE * minutes)
			else
				reach -= CELLAR_DRAIN_RATE * minutes
			if (reach <= 0)
				LAZYREMOVE(storey_pour_fill, S)
				continue
			LAZYSET(storey_pour_fill, S, reach)
			storey_pour_spread(ends[1], ends[2], reach, pouring)
	if (changed || length(storey_pour_water))
		flood_draw_revision++

// Floods the open storey within reach steps of B, roof-high but for the edge.
/// Spreads poured floodwater through dug storey outward from turf B up to reach. fed: the way down is still pouring, so this water runs on down deeper ways.
/datum/river_flood/proc/storey_pour_spread(turf/B, storey, reach, fed = FALSE)
	LAZYINITLIST(storey_pour_water)
	var/list/dist = list()
	dist[B] = 0
	var/list/queue = list(B)
	var/i = 1
	while (i <= queue.len && dist.len <= CELLAR_FILL_TILES)
		var/turf/T = queue[i++]
		var/d = dist[T]
		var/share = d <= reach - 1 ? 1 : CELLAR_EDGE_SHARE
		var/key = "[T.x],[T.y],[storey]"
		if (storey_pour_water[key] < share)
			storey_pour_water[key] = share
		if (fed)
			LAZYSET(storey_pour_fed, key, TRUE)
		if (d + 1 > reach)
			continue
		for (var/dir in cardinal)
			var/turf/N = get_step(T, dir)
			if (!N || !isnull(dist[N]) || !storey_dug_open(N, storey))
				continue
			dist[N] = d + 1
			queue += N

/// Returns the share (0 to 1) of dug storey on T that floodwater poured down a way down fills.
/datum/river_flood/proc/storey_pour_share(turf/T, storey)
	storey_pour_update()
	return LAZYACCESS(storey_pour_water, "[T.x],[T.y],[storey]") || 0

/// Returns TRUE when a working pump on the same storey keeps dug storey on T dry.
/datum/river_flood/proc/storey_cellar_pumped(turf/T, storey)
	for (var/obj/structure/P in cellar_pumps)
		if (P.z == T.z && P.storey_fitting == storey && get_dist(P, T) <= P.cellar_reach && P.cellar_pumping())
			return TRUE
	return FALSE

/// Returns TRUE while bailing keeps seepage out of dug storey on T.
/datum/river_flood/proc/storey_bailed_dry(turf/T, storey)
	var/until = LAZYACCESS(storey_bailed, "[T.x],[T.y],[storey]")
	return until && until > world.time

// Bailing at T keeps it and the tiles around it dry for a while.
/// Bails the seepage out of dug storey around turf T, keeping it dry for a while.
/datum/river_flood/proc/storey_bail(turf/T, storey)
	if (length(storey_bailed) > 200)
		for (var/key in storey_bailed.Copy())
			if (storey_bailed[key] <= world.time)
				storey_bailed -= key
	for (var/turf/N in range(1, T))
		LAZYSET(storey_bailed, "[N.x],[N.y],[storey]", world.time + CELLAR_BAIL_DRY_TIME)
	flood_draw_revision++

// The water on a dug storey: seepage through the earth and floodwater poured
// down its steps, whichever stands deeper. ignore_pumps: as if nothing kept
// it dry.
/// Returns the share (0 dry to 1 full) of dug storey on T that stands under water, optionally ignoring pumps and bailing.
/datum/river_flood/proc/storey_cellar_share(turf/T, storey, ignore_pumps = FALSE)
	if (!T || T.z != z_level || storey >= 0)
		return 0
	var/pour = storey_pour_share(T, storey)
	// Groundwater comes through earth, not rock.
	var/seep = rock_storey(storey) ? 0 : min(1, ground_seep_under(T) / CELLAR_ROOF)
	if (pour <= 0 && seep <= 0)
		return 0
	if (!ignore_pumps)
		if (storey_cellar_pumped(T, storey))
			return 0
		// A bucket keeps seepage back. Poured floodwater is far too much for one.
		if (seep > 0 && storey_bailed_dry(T, storey))
			seep = 0
	return max(pour, seep)

// Once a minute with the river (river_flood.dm, step_minute): the pumps on dug
// storeys burn the minute they ran, and float switches look at the water. On
// the old dug level drain_hollows() does this (sewers.dm).
/// Runs one minute of every cellar pump standing on a dug storey of the flood level.
/datum/river_flood/proc/storey_cellars_minute()
	for (var/obj/structure/cellar_pump/C in cellar_pumps)
		if (QDELETED(C) || C.z != z_level || C.storey_fitting >= 0 || !storey_dug_open(C.loc, C.storey_fitting))
			continue
		// Beside a flooded rock passage the passage step runs it (multiz/storey_rock_floods.dm).
		if (length(rock_flood_passages) && rock_storey(C.storey_fitting) && length(rock_flood_passages_near(C)))
			continue
		// Beside loose water its own minute runs it (liquids/liquid_feeds.dm).
		if (length(loose_liquids) && length(liquid_water_near(C)))
			continue
		C.cellar_minute()

// Bail out seepage on a dug storey with an open container, used on its floor.
/// Bails seeping water on dug storey piece P into this container for user. Returns TRUE when the action was handled.
/obj/item/weapon/reagent_containers/glass/proc/try_bail_storey(obj/structure/loft/P, mob/user)
	if (!istype(P) || P.blocks || !P.earth_bound || !isturf(P.loc) || !is_open_container() || istype(src, /obj/item/weapon/reagent_containers/glass/fire_extinguisher) || user.a_intent == I_HARM)
		return FALSE
	var/turf/T = P.loc
	var/datum/river_flood/F = map ? map.river_flood() : null
	if (!F || T.z != F.z_level || F.storey_cellar_share(T, P.storey) <= 0)
		return FALSE
	if (F.storey_pour_share(T, P.storey) > 0)
		to_chat(user, SPAN_WARNING("Floodwater is pouring in far too fast to bail out. Pump it, or wait for the flood above to fall."))
		return TRUE
	if (reagents.total_volume >= reagents.maximum_volume)
		to_chat(user, SPAN_WARNING("\The [src] is full. Empty it outside first."))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts bailing water with \the [src]."), SPAN_NOTICE("You start bailing out the water."))
	if (!do_after(user, 20, P) || QDELETED(P) || P.loc != T)
		return TRUE
	reagents.add_reagent("water", min(amount_per_transfer_from_this, reagents.maximum_volume - reagents.total_volume))
	F.storey_bail(T, P.storey)
	playsound(user, 'sound/effects/watersplash.ogg', 60, TRUE)
	user.visible_message(SPAN_NOTICE("[user] bails out the water."), SPAN_NOTICE("You bail the water out around you. It will seep back while the river stays high."))
	return TRUE

/obj/structure/loft/cellar/attackby(obj/item/W, mob/user)
	var/obj/item/weapon/reagent_containers/glass/G = W
	if (istype(G) && G.try_bail_storey(src, user))
		return TRUE
	return ..()

#undef CELLAR_ROOF
#undef CELLAR_EDGE_SHARE
#undef CELLAR_FILL_RATE
#undef CELLAR_FILL_MAX
#undef CELLAR_DRAIN_RATE
#undef CELLAR_FILL_TILES
#undef CELLAR_POUR_DEPTH
#undef CELLAR_RECHECK
#undef CELLAR_BAIL_DRY_TIME
