// ============================================================
// Ships nearing a linked sea edge (persistence/edge_approach.dm)
// ------------------------------------------------------------
// Where ships sail over the map edges (ship_edge_crossing.dm), her navigator
// keeps a reckoning ahead along her heading every few hops she makes. With
// an edge or an island's breakers within edge_approach_range() tiles he names
// the land or sea beyond, word is sent ahead so a sleeping land wakes before
// she arrives, and he checks what would stop her there: no way to sail, no
// crew awake, a crew resting after landfall, another land she is bound for,
// or too much aboard to carry. The crew hear his call when that changes, and
// the sea chart shows it. Sailing over the horizon is unchanged.
// ============================================================

// Hops between the navigator's reckonings.
#define SEA_APPROACH_HOPS 3

/datum/craft
	// What lies ahead over the edge, or null: list("place", "state" READY /
	// WAKING / CLOSED, "eta", "why", "tiles", "id").
	var/tmp/list/sea_approach = null
	var/tmp/sea_approach_told = null
	var/tmp/sea_approach_hops = 0
	// list(id, why or null): her load, checked once per land ahead.
	var/tmp/list/sea_approach_load = null

// The tiller she is steered from, or null.
/// Returns the tiller at the craft's origin, or null.
/datum/craft/proc/sea_approach_tiller()
	var/datum/craft_body/built/B = body
	if (!istype(B) || !B.placed())
		return null
	for (var/obj/structure/hull_tiller/T in locate(B.px, B.py, B.z)) // any storey: the helm is found by its craft
		if (T.craft == src)
			return T
	return null

// What lies over the edge ahead of bounds B heading d, within range: list(route,
// tiles), or null. route is sea_edge_link_at()'s.
/// Looks ahead from here along direction d for a place over the horizon within range.
/proc/sea_approach_ahead(here, list/B, d, range)
	var/dx = 0
	var/dy = 0
	switch (d)
		if (NORTH)
			dy = 1
		if (SOUTH)
			dy = -1
		if (EAST)
			dx = 1
		if (WEST)
			dx = -1
	if (!dx && !dy)
		return null
	for (var/k = 0, k <= range, k += 2)
		var/list/route = sea_edge_link_at(here, list(B[1] + dx * k, B[2] + dy * k, B[3] + dx * k, B[4] + dy * k))
		if (islist(route))
			return list(route, k)
	return null

// After each hop: every few hops the navigator reckons what lies ahead.
/// Periodically checks for a place over the horizon ahead and notifies the navigator.
/datum/craft/proc/sea_approach_notice()
	if (sleep_sailing?.sailing || agent_sea_approach)
		return
	if (++sea_approach_hops < SEA_APPROACH_HOPS)
		return
	sea_approach_hops = 0
	var/datum/craft_body/built/B = body
	if (!sea_edge_travel_on() || !istype(B))
		sea_approach = null
		return
	var/obj/structure/hull_tiller/T = sea_approach_tiller()
	// On a voyage, or bound for a land already: that course sends its own word.
	if (!T || T.voyage || T.crossing_hold_current())
		sea_approach = null
		return
	var/list/bounds = B.sea_edge_bounds()
	var/list/ahead = bounds ? sea_approach_ahead(shard_group.region, bounds, B.heading(), edge_approach_range()) : null
	if (!ahead)
		sea_approach = null
		sea_approach_told = null
		return
	var/list/route = ahead[1]
	var/tiles = ahead[2]
	var/id = route[1]
	var/list/S
	if (id == shard_group.region)
		// Round the world into the far side of this same sea: nothing to wake.
		S = list("place" = "the far side of the [sea_edge_place(id)]", "state" = "READY", "eta" = 0, "why" = null)
	else
		edge_approach_warm(id)
		S = edge_approach_state(id)
	S["id"] = id
	S["tiles"] = tiles
	var/why = T.sea_approach_refusal(id)
	if (why && S["state"] != "CLOSED")
		S["state"] = "CLOSED"
		S["why"] = why
	sea_approach = S
	var/told = "[id] [S["state"]] [S["why"]]"
	if (told != sea_approach_told)
		sea_approach_told = told
		crew_message(S["state"] == "CLOSED" ? SPAN_WARNING(sea_approach_call(S)) : SPAN_NOTICE(sea_approach_call(S)))

// The navigator's call for a reckoning S.
/// Returns the navigator's message about the place ahead, given its state S.
/datum/craft/proc/sea_approach_call(list/S)
	var/where = "[S["place"]] lies [S["tiles"]] tile\s ahead, over the horizon"
	switch (S["state"])
		if ("READY")
			return "<b>Navigator:</b> [where]. She can sail on over it: steer for the edge and choose Sail over the horizon at the helm."
		if ("WAKING")
			return "<b>Navigator:</b> [where]. Word is sent ahead[S["eta"] ? ": its harbours should be ready for her in about [S["eta"]] second\s" : ""]."
	return "<b>Navigator:</b> [where], but she cannot sail on: [S["why"]]."

// One line for the sea chart, or null.
/// Returns a one-line description of the place over the horizon, or null.
/datum/craft/proc/sea_approach_line()
	if (!islist(sea_approach))
		return null
	var/list/S = sea_approach
	var/state = S["state"] == "READY" ? "ready for her" : (S["state"] == "WAKING" ? "word sent ahead[S["eta"] ? ", ready in about [S["eta"]] second\s" : ""]" : "closed to her: [S["why"]]")
	return "Over the horizon ahead: [S["place"]], [S["tiles"]] tile\s, [state]."

// What would stop her sailing on to region id, or null. The crossing's own
// checks still run at the edge; her load is weighed once per land ahead.
/// Returns why the ship cannot approach the edge toward region id, or null when she can.
/obj/structure/hull_tiller/proc/sea_approach_refusal(id)
	var/reason = sea_edge_seaworthy_refusal()
	if (reason)
		return edge_approach_clause(reason)
	if (id == shard_group.region)
		return null
	reason = landfall_rest_refusal() || crossing_hold_refusal(id)
	if (reason)
		return edge_approach_clause(reason)
	var/list/L = craft.sea_approach_load
	if (!islist(L) || L[1] != id)
		var/load = sea_crossing_load(src)
		L = list(id, istext(load) ? load : null)
		craft.sea_approach_load = L
	return edge_approach_clause(L[2])

// The lands her navigator can send word ahead to from the helm
// (edge_approach.dm): what lies over the horizon each way she could head,
// from where she lies. label => region id.
/// Returns the lands over the horizon the ship could sail on to, label => id.
/obj/structure/hull_tiller/proc/sea_call_ahead_places()
	. = list()
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!sea_edge_travel_on() || !istype(B))
		return
	var/list/bounds = B.sea_edge_bounds()
	if (!bounds)
		return
	var/range = max(world.maxx, world.maxy)
	for (var/d in list(NORTH, EAST, SOUTH, WEST))
		var/list/ahead = sea_approach_ahead(shard_group.region, bounds, d, range)
		if (!ahead)
			continue
		var/list/route = ahead[1]
		if (route[1] == shard_group.region)
			continue
		.["[sea_edge_place(route[1])], [ahead[2]] tile\s to the [dir2text(d)]"] = route[1]

#undef SEA_APPROACH_HOPS
