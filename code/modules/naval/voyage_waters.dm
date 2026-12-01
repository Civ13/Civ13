// ============================================================
// The waters a voyage sails through (docs/ship-voyage.md "The waters off each edge")
// ------------------------------------------------------------
// A voyage plotted at the chart station sails out over one edge of the map,
// and what lies that way shapes the voyage:
//
// - The sea: what the world links put beyond that stretch of that edge
//   (world_sea_links in world_links.dm): an ocean, the Mediterranean, or
//   coastal waters where the edge meets another land. An island land inside an
//   ocean (world_insets) is in that ocean on every side; a land across the sea
//   has no links and goes by the chart alone.
// - The climate: the world chart is warm in its middle rows and cold at the
//   top and bottom (tools/transfer_storage/world_chart.py biome_at), so the
//   water half way along her course is icy, temperate or tropical. The Arctic
//   and the Southern Ocean are always icy.
//
// Together they give her waters: how likely a hazard is and which ones (a
// squall, a cyclone, ice, a fog bank, a calm), how the winds take a ship under
// sail, how often the lookout sights something, and how much the crew eat.
// The crew read it at the chart station when they plot the course.
// Appearance and timing only: nothing here is saved.
// ============================================================

#define VOYAGE_WATERS_ICY 0.3      // Chart warmth below this is icy water.
#define VOYAGE_WATERS_TROPIC 0.7   // And at or above this, tropical.
#define VOYAGE_WATERS_COLD_EAT 1.5 // Rations a crew member eats a chart tile in icy water.

// The sea beyond side of region at fraction f along it (0 west/south, 1
// east/north): an ocean id, "mediterranean", "coastal", or null when the
// links do not say.
/// Returns the sea beyond the given side of region, or null when none is known.
/proc/voyage_waters_sea_beyond(region, side, f)
	if (!istext(region) || !istext(side))
		return null
	var/ocean = sea_edge_inset_ocean(region)
	if (ocean)
		return ocean
	var/list/sides = world_sea_links[region]
	var/list/stretches = islist(sides) ? sides[side] : null
	if (islist(stretches))
		for (var/dest in stretches)
			var/list/S = stretches[dest]
			if (!islist(S) || f < S[1] || f > S[2])
				continue
			if (world_oceans[dest] || dest == "mediterranean")
				return dest
			// Another land: the Mediterranean's own shores are still its sea.
			return region == "mediterranean" ? "mediterranean" : "coastal"
	if (world_oceans[region])
		return region
	return null

// How warm the chart is at row y: 1 in the middle rows, 0 at the top and bottom.
/// Returns the warmth of chart row y from 0 to 1, warmest at the middle.
/proc/voyage_waters_warmth(y)
	var/height = world_chart["height"]
	if (!isnum(height) || height < 2 || !isnum(y))
		return 0.5
	var/half = (height - 1) / 2
	return clamp(1 - abs(y - half) / half, 0, 1)

/// Returns the climate band, icy, temperate or tropic, for the given warmth and sea.
/proc/voyage_waters_band(warmth, sea = null)
	if (sea == "arctic" || sea == "southern" || warmth < VOYAGE_WATERS_ICY)
		return "icy"
	return warmth >= VOYAGE_WATERS_TROPIC ? "tropic" : "temperate"

// The waters of a sea in a climate band: list(sea, band, name, storm, sight,
// sail, eat, hazards, cyclone). storm and sight multiply the chance of a
// hazard and a sighting each chart tile; sail multiplies a chart tile's time
// under sail (engines are not driven by the wind); eat is rations a crew
// member eats a tile.
/// Returns the waters description list for sea and band, with its hazard modifiers.
/proc/voyage_waters(sea, band)
	if (!(band in list("icy", "temperate", "tropic")))
		band = "temperate"
	var/list/W = list("sea" = sea, "band" = band, "storm" = 1, "sight" = 1, "sail" = 1, "eat" = 1, "cyclone" = "cyclone")
	var/list/hazards
	switch (band)
		if ("icy")
			W["eat"] = VOYAGE_WATERS_COLD_EAT
			W["sail"] = 1.2 // ice and slack ice-bound winds
			hazards = list("ice", "ice", "fog", "storm")
		if ("tropic")
			hazards = list("storm", "cyclone", "calm")
		else
			hazards = list("storm", "storm", "fog")
	switch (sea)
		if ("southern")
			W["storm"] = 2     // the roaring forties
			W["sail"] = 0.8    // and the westerlies that drive her
			W["sight"] = 0.5
			hazards = list("ice", "storm", "storm")
		if ("arctic")
			W["storm"] = 0.75
			W["sight"] = 0.5
		if ("atlantic")
			W["storm"] = 1.25
			W["cyclone"] = "hurricane"
		if ("pacific")
			W["sight"] = 1.5   // islands scattered over it
			W["cyclone"] = "typhoon"
		if ("indian")
			W["sail"] = W["sail"] * 0.85 // the monsoon winds
		if ("mediterranean")
			W["storm"] = 0.5
			W["sight"] = 1.5
			hazards -= "cyclone"
			hazards -= "ice"
			if (!length(hazards))
				hazards = list("storm")
		if ("coastal")
			W["storm"] = 0.75
			W["sight"] = 2     // a coast in sight most of the way
	W["hazards"] = hazards
	W["name"] = voyage_waters_name(sea, band)
	return W

/// Returns the display name of the waters for sea and band.
/proc/voyage_waters_name(sea, band)
	var/list/O = sea ? world_oceans[sea] : null
	if (islist(O) && istext(O[3]))
		if (sea == "arctic" || sea == "southern" || band == "temperate")
			return "the [O[3]]"
		return "the [band == "icy" ? "icy" : "tropical"] [O[3]]"
	if (sea == "mediterranean")
		return "the Mediterranean"
	if (sea == "coastal")
		return band == "icy" ? "icy coastal waters" : (band == "tropic" ? "warm coastal waters" : "coastal waters")
	return band == "icy" ? "icy waters" : (band == "tropic" ? "tropical waters" : "the open sea")

/// Returns the display name of a hazard of the given kind in waters W.
/proc/voyage_waters_hazard_name(kind, list/W)
	switch (kind)
		if ("storm") return "squalls"
		if ("cyclone") return "a [W && W["cyclone"] ? W["cyclone"] : "cyclone"]"
		if ("ice") return "ice"
		if ("fog") return "fog banks"
		if ("calm") return "calms"
	return kind

// What the crew read at the chart station about the waters that way.
/// Returns the description text of waters W, including ration needs for the given crew and tiles.
/proc/voyage_waters_text(list/W, crew = 0, tiles = 0)
	if (!islist(W))
		return ""
	var/list/parts = list("Waters that way: [W["name"]].")
	if (W["eat"] > 1)
		parts += "Cold: the crew eat half as much again[crew && tiles ? " ([voyage_rations_needed(crew, tiles, W)] ration\s for this course)" : ""]."
	if (W["storm"] >= 1.5)
		parts += "Rough: hazards are far more likely."
	else if (W["storm"] > 1)
		parts += "Hazards are a little more likely."
	else if (W["storm"] < 1)
		parts += "Mostly kind weather."
	if (W["sail"] < 1)
		parts += "Fair winds carry her faster under sail."
	else if (W["sail"] > 1)
		parts += "A ship under sail goes slower."
	if (W["sight"] > 1)
		parts += "The lookout sights more."
	else if (W["sight"] < 1)
		parts += "Little to sight."
	var/list/names = list()
	for (var/kind in W["hazards"])
		names |= voyage_waters_hazard_name(kind, W)
	if (length(names))
		parts += "Watch for [english_list(names)]."
	return jointext(parts, " ")

// Rations crew eat over tiles chart tiles in waters W (rounded up).
/// Returns the rations needed for crew over tiles of voyage in waters W, rounded up.
/proc/voyage_rations_needed(crew, tiles, list/W = null)
	var/eat = islist(W) && isnum(W["eat"]) ? W["eat"] : 1
	return -round(-crew * tiles * eat)

// Something said aboard now and then as she sails, or null.
/// Returns a flavour line for the waters W, or null when W is invalid.
/proc/voyage_waters_line(list/W)
	if (!islist(W))
		return null
	var/list/lines
	switch (W["band"])
		if ("icy")
			lines = list("Spray freezes on her rails.", "Growlers of old ice drift by, grey in the swell.", "The wind comes off the ice, raw and bitter.")
		if ("tropic")
			lines = list("Flying fish skitter away from her bow.", "The sun beats down on her deck.", "Warm rain sweeps over her and is gone.")
		else
			lines = list("A long grey swell lifts her and lets her down.", "Gulls follow in her wake.", "The wind holds steady in her quarter.")
	switch (W["sea"])
		if ("southern")
			lines += "Great seas roll up from the west, one after another."
		if ("pacific")
			lines += "Far off, a whale blows."
		if ("atlantic")
			lines += "The sky darkens and clears again in the west."
		if ("indian")
			lines += "The monsoon wind fills her canvas."
		if ("mediterranean")
			lines += "A headland shows blue on the horizon."
		if ("coastal")
			lines += "The coast runs low along the horizon."
	return pick(lines)

// The waters she would sail through out over the heading edge, for the chart
// tile target, from where her hull lies now.
/// Works out the waters reached by sailing toward heading from the voyage origin, filling target.
/obj/structure/hull_tiller/proc/voyage_waters_toward(heading, list/target)
	var/list/origin = voyage_origin()
	var/side = heading ? lowertext(dir2text(heading)) : null
	var/sea = null
	if (side && shard_group && istext(shard_group.region) && !expedition_land_key())
		var/datum/craft_body/built/B = body()
		var/list/box = istype(B) ? B.sea_edge_bounds() : null
		var/f = 0.5
		if (box)
			f = sea_edge_along(side, (box[1] + box[3]) / 2, (box[2] + box[4]) / 2)
		sea = voyage_waters_sea_beyond(shard_group.region, side, f)
	var/y = null
	if (origin && islist(target) && isnum(target[2]))
		y = (origin[2] + target[2]) / 2
	else if (origin)
		y = origin[2]
	return voyage_waters(sea, voyage_waters_band(voyage_waters_warmth(y), sea))

#undef VOYAGE_WATERS_ICY
#undef VOYAGE_WATERS_TROPIC
#undef VOYAGE_WATERS_COLD_EAT
