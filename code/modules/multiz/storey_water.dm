// ============================================================
// Water on storeys (phase 3 of the multi-storey submarine plan)
// ------------------------------------------------------------
// A storey (loft_storeys.dm) shares its tiles with the floor under it, so it
// does not stand in the water of those tiles. How much water stands on it is
// asked here, the same way for every kind of storey:
//
// - A storey of a hull (hull_storeys.dm, below_deck.dm): under her main deck
//   the water of her compartment there; above it, the water of that room
//   on that storey (naval/sub_storey_water.dm), which runs down open hatches
//   and ladders and rises up them when the deck below is full.
// - A storey of a building on land: a crawlspace fills with any floodwater
//   (full at waist-deep), a loft once the flood stands higher than a storey
//   (STOREY_HEIGHT_LEVELS) for each storey above the ground.
// - A cellar or mine dug into the ground: groundwater seepage and floodwater
//   poured down its steps (1713/flood_storey_cellars.dm), less what bailing
//   and pumps keep out.
//
// The share is 0 (dry) to 1 (filled to the ceiling). Someone on a storey
// wades from STOREY_WATER_WET and runs out of air at STOREY_WATER_FULL.
// ============================================================

// Flood depth (terrain height levels, as flood_depth_at gives it) that fills a crawlspace under the floor.
#define STOREY_WATER_CRAWL_HEIGHT 0.5
#define STOREY_WATER_WARN_DELAY (60 SECONDS)
#define STOREY_WATER_CHOKE_DELAY (10 SECONDS)
#define STOREY_WATER_CHOKE_OXY 4

/mob/living/human/var/tmp/storey_water_warned_at = null

/// Returns the share (0 dry to 1 full) of water standing on storey of turf T. Storey 0 is the floor itself: 0.
/proc/storey_water_share(turf/T, storey)
	if (!T || !storey)
		return 0
	// A flooded passage in the rock (storey_rock_floods.dm).
	if (rock_flood_passages && rock_storey(storey))
		var/flooded = rock_flood_share(T, storey)
		if (flooded > 0)
			return flooded
	// Water let loose there (1713/liquids/loose_liquid.dm).
	if (length(loose_liquids))
		var/loose = liquid_water_share(T, storey)
		if (loose > 0)
			return loose
	var/datum/hull_ledger/L = hull_ledgers.len ? hull_ledger_at(T) : null
	if (L)
		if (storey < 0)
			return below_deck_flood_share(T, storey)
		return L.storey_water_at(T, storey)
	// A cellar or mine dug into the ground takes water only by seepage and down
	// its steps (1713/flood_storey_cellars.dm): the earth round it keeps the
	// flood on the street out.
	if (storey < 0 && map && storey_dug_open(T, storey))
		var/datum/river_flood/F = map.river_flood()
		if (F && T.z == F.z_level)
			return F.storey_cellar_share(T, storey)
	var/depth = flood_depth_at(T)
	if (depth <= 0)
		return 0
	if (storey < 0)
		return clamp(depth / STOREY_WATER_CRAWL_HEIGHT, 0, 1)
	return clamp((depth - storey * STOREY_HEIGHT_LEVELS) / STOREY_HEIGHT_LEVELS, 0, 1)

/// Returns text for how deep water stands at share on a storey, or null when dry.
/proc/storey_water_text(share)
	if (share < 0.05)
		return null
	if (share >= STOREY_WATER_FULL)
		return "Water fills it to the ceiling."
	if (share >= 0.6)
		return "Water stands chest-deep on it."
	if (share >= STOREY_WATER_WET)
		return "Water stands knee-deep on it."
	return "A few inches of water slop about on it."

// Called from the loft tick (loft_storeys.dm) for each person on a storey,
// before the storey's own hook. The deck below a ship's deck floods its
// own way (below_deck.dm).
/// Applies the water standing on H's storey F to H: warnings while wading, choking when it is full.
/proc/storey_water_tick(mob/living/human/H, obj/structure/loft/F)
	if (!H || !F || istype(F, /obj/structure/loft/below_deck))
		return
	var/turf/T = get_turf(H)
	var/share = storey_water_share(T, F.storey)
	if (share < STOREY_WATER_WET)
		return
	if (share >= STOREY_WATER_FULL)
		// On a dived hull her room air answers for the breath (hull_pressure.dm).
		if (!submerged_built_hull_deck(T))
			H.adjustOxyLoss(STOREY_WATER_CHOKE_OXY)
		if (isnull(H.storey_water_warned_at) || world.time >= H.storey_water_warned_at + STOREY_WATER_CHOKE_DELAY)
			H.storey_water_warned_at = world.time
			to_chat(H, SPAN_DANGER("Water fills this storey to the ceiling! Get out by a hatch, ladder or stairs."))
		return
	if (isnull(H.storey_water_warned_at) || world.time >= H.storey_water_warned_at + STOREY_WATER_WARN_DELAY)
		H.storey_water_warned_at = world.time
		to_chat(H, SPAN_WARNING("Water sloshes about your legs here. It runs down an open hatch, or keeps rising."))

/// Tells user how much water stands on this storey piece, if any.
/obj/structure/loft/proc/storey_water_examine(mob/user)
	if (blocks || istype(src, /obj/structure/loft/below_deck))
		return
	var/text = storey_water_text(storey_water_share(get_turf(src), storey))
	if (text)
		to_chat(user, SPAN_NOTICE(text))

#undef STOREY_WATER_CRAWL_HEIGHT
#undef STOREY_WATER_WARN_DELAY
#undef STOREY_WATER_CHOKE_DELAY
#undef STOREY_WATER_CHOKE_OXY
