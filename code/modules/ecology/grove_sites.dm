// Grove sites: places a map names where a grove of trees stands (docs/wild-forage.md).
// A fresh map grows the grove when it is seeded. A saved world grows it in
// over a few hours, a tree now and then on open ground nobody is watching,
// so a grove named after a world was made fills in without a new save. The
// forest floor cycle then adds undergrowth beneath it, as in any forest.
// Gaia names its grove in its map metadata; an expedition land gets the one
// its generator chose (tools/procedural_maps/land.py, config/expedition_land.json).

#define GROVE_SITE_DENSITY 0.35 // share of the site's tiles that hold a tree once grown
#define GROVE_SITE_GROW_CHANCE 25 // percent chance per site per flora cycle to try a tree
#define GROVE_SITE_TRIES 8 // tiles tried per attempt
#define GROVE_SITE_VIEW_MARGIN 12 // tiles beyond anyone's view a new tree must be

/obj/map_metadata
	// Each entry is list(x, y, z, radius). Set per map; expedition lands read theirs.
	var/list/grove_sites = null

/// Returns the tree type a grove grows in climate, or null where groves do not grow.
/proc/grove_site_tree_type(climate)
	switch (climate)
		if ("temperate", "savanna")
			return /obj/structure/wild/tree/live_tree
		if ("taiga", "tundra")
			return /obj/structure/wild/tree/live_tree/pine
		if ("jungle")
			return /obj/structure/wild/jungle
		if ("desert", "semiarid")
			return /obj/structure/wild/palm
	return null

/// Returns the centre turf of grove site, or null when the entry is not a site on this map.
/proc/grove_site_center(list/site)
	if (!islist(site) || site.len < 4)
		return null
	if (!isnum(site[1]) || !isnum(site[2]) || !isnum(site[3]) || !isnum(site[4]) || site[4] < 1)
		return null
	return locate(site[1], site[2], site[3])

/// Returns how many trees a grown grove of radius r holds.
/proc/grove_site_target(r)
	return round(3.14 * r * r * GROVE_SITE_DENSITY)

/// Returns the reason T cannot take a grove tree, or null. fresh skips the watched check.
/proc/grove_site_error(turf/T, fresh = FALSE)
	if (!istype(T, /turf/floor) || !(flora_ground(T) & (ECO_GRASS | ECO_DIRT)))
		return "ground"
	if (!grove_site_tree_type(ecology_outdoor_climate(T)))
		return "habitat"
	if ((locate(/obj/roof) in T) || ecology_site_blocked(T) || (locate(/obj/item) in T)) // any storey: nothing wild grows under a building
		return "occupied"
	if (tree_site_crowded(T))
		return "crowded"
	if (flora_near_settlement(T))
		return "settled"
	if (!fresh && ecology_visible_to_players(T, GROVE_SITE_VIEW_MARGIN))
		return "seen"
	return null

/// Picks a tile of the site around C with radius r, thicker towards the middle. Returns it or null.
/proc/grove_site_pick(turf/C, r)
	var/dx = rand(-r, r)
	var/dy = rand(-r, r)
	var/d = sqrt(dx * dx + dy * dy)
	if (d > r)
		return null
	// Ragged edges: the outer ring takes a tree half as often as the middle.
	if (d > r * 0.6 && prob(50))
		return null
	return locate(C.x + dx, C.y + dy, C.z)

/// Grows one tree of the site's climate on T. Returns the tree.
/proc/grove_site_plant(turf/T)
	var/path = grove_site_tree_type(ecology_outdoor_climate(T))
	if (!path)
		return null
	var/obj/structure/wild/W = new path(T)
	if (istype(W, /obj/structure/wild/tree/live_tree))
		var/obj/structure/wild/tree/live_tree/L = W
		L.change_season()
	return W

/// Grows the trees a site still lacks, up to limit. fresh is for a map being seeded. Returns how many grew.
/proc/grove_site_grow(list/site, limit, fresh = FALSE)
	. = 0
	var/turf/C = grove_site_center(site)
	if (!C)
		return 0
	var/r = site[4]
	// range() returns a square, but the site's planting boundary is a circle.
	var/trees = 0
	var/radius_squared = r * r
	for (var/obj/structure/wild/W in range(r, C))
		var/dx = W.x - C.x
		var/dy = W.y - C.y
		if (dx * dx + dy * dy <= radius_squared && tree_clearance_type(W.type))
			trees++
	limit = min(limit, grove_site_target(r) - trees)
	var/tries = limit * GROVE_SITE_TRIES
	while (. < limit && tries-- > 0)
		var/turf/T = grove_site_pick(C, r)
		if (!T || grove_site_error(T, fresh))
			continue
		if (grove_site_plant(T))
			.++

/// Once a minute: each grove site that is not yet grown may gain a tree. Returns how many grew.
/proc/grove_sites_cycle()
	. = 0
	if (!map || !LAZYLEN(map.grove_sites) || season == SEASON_WINTER)
		return 0
	for (var/list/site in map.grove_sites)
		if (prob(GROVE_SITE_GROW_CHANCE))
			. += grove_site_grow(site, 1)

/// Grows every grove site in full on a map being seeded. Returns how many trees grew.
/proc/grove_sites_seed()
	. = 0
	if (!map || !LAZYLEN(map.grove_sites))
		return 0
	for (var/list/site in map.grove_sites)
		. += grove_site_grow(site, 10000, TRUE) // as many as the site lacks

#undef GROVE_SITE_DENSITY
#undef GROVE_SITE_GROW_CHANCE
#undef GROVE_SITE_TRIES
#undef GROVE_SITE_VIEW_MARGIN
