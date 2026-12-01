// ============================================================
// Map edges between the colonies of a body (docs/connected-regions-plan.md)
// ------------------------------------------------------------
// A body plan, config/space/bodies/<body>.json, lists a body's colonies
// (each its own region) and the map edges joining them; tools/space_bodies
// generates the colonies from it. Here the plans are read once and give
// region_edge_links() the same shape as world_links for a colony's region,
// so walkers, carts, carriages and trains cross between colonies over those
// edges exactly as between the lands of the earth group (region_edge.dm,
// train_edge_crossing.dm). Each link holds both ways. A link counts only
// while the colony beyond is a region of this shard group, so a planned
// colony that does not run yet opens no edge.
// ============================================================

#define SPACE_BODY_DIR "config/space/bodies/"

// Region id = side = list(region beyond = list(from, to)), for every plan.
// Null until first asked.
var/global/list/space_body_links_cache = null

/// Returns the cached table of space body links for all regions, building it on first use.
/proc/space_body_links_all()
	if (islist(space_body_links_cache))
		return space_body_links_cache
	space_body_links_cache = list()
	for (var/name in flist(SPACE_BODY_DIR))
		if (lowertext(copytext(name, -5)) != ".json")
			continue
		var/list/plan = null
		try
			plan = json_decode(file2text(SPACE_BODY_DIR + name))
		catch
			plan = null
		if (!space_body_links_add(space_body_links_cache, plan))
			log_debug("space bodies: [name] has a link that is not well formed; its links are skipped.")
	return space_body_links_cache

/// Returns TRUE when id is a text identifier of 1 to 32 allowed characters.
/proc/space_body_id_ok(id)
	if (!istext(id) || !length(id) || length(id) > 32)
		return FALSE
	for (var/i in 1 to length(id))
		if (!findtextEx("abcdefghijklmnopqrstuvwxyz0123456789_", copytext(id, i, i + 1)))
			return FALSE
	return TRUE

// A stretch of an edge, list(from, to) within 0..1, or null.
/// Returns the offset and scale pair for a link stretch value, defaulting to 0 and 1.
/proc/space_body_stretch(value)
	if (isnull(value))
		return list(0, 1)
	var/list/S = value
	if (!islist(S) || S.len != 2 || !isnum(S[1]) || !isnum(S[2]) || S[1] < 0 || S[2] > 1 || S[1] >= S[2])
		return null
	return list(S[1], S[2])

// Adds one plan's links both ways. FALSE (and nothing added) when any link is bad.
/// Adds the links of colony plan into the list into. Returns FALSE when the plan is malformed.
/proc/space_body_links_add(list/into, list/plan)
	if (!islist(plan) || !islist(plan["links"]) || !islist(plan["colonies"]))
		return FALSE
	var/list/colonies = plan["colonies"]
	var/list/adding = list()
	for (var/entry in plan["links"])
		var/list/L = entry
		if (!islist(L))
			return FALSE
		var/from = L["from"]
		var/beyond_id = L["to"]
		var/side = L["side"]
		if (!space_body_id_ok(from) || !space_body_id_ok(beyond_id) || from == beyond_id || !(from in colonies) || !(beyond_id in colonies) || !region_edge_dir(side))
			return FALSE
		var/list/there = space_body_stretch(L["stretch"])
		var/list/back = space_body_stretch(isnull(L["to_stretch"]) ? L["stretch"] : L["to_stretch"])
		if (!there || !back)
			return FALSE
		adding += list(list(from, side, beyond_id, there), list(beyond_id, region_edge_opposite(side), from, back))
	for (var/list/A in adding)
		var/list/sides = into[A[1]]
		if (!islist(sides))
			sides = list()
			into[A[1]] = sides
		var/list/beyond = sides[A[2]]
		if (!islist(beyond))
			beyond = list()
			sides[A[2]] = beyond
		beyond[A[3]] = A[4]
	return TRUE

// This region's links to colonies that run in this shard group, or null.
/// Returns the links on each side of region, or null when the region has none or no shard peers exist.
/proc/space_body_links(region)
	var/list/sides = istext(region) ? space_body_links_all()[region] : null
	if (!islist(sides) || !shard_group || !shard_group.peers)
		return null
	. = list()
	for (var/side in sides)
		var/list/beyond = sides[side]
		for (var/id in beyond)
			if (!shard_group.peers[id])
				continue
			var/list/kept = .[side]
			if (!islist(kept))
				kept = list()
				.[side] = kept
			kept[id] = beyond[id]
	if (!length(.))
		return null

#undef SPACE_BODY_DIR
