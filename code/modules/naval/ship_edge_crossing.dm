// ============================================================
// Ships over linked map edges (docs/ocean-regions.md)
// ------------------------------------------------------------
// In the earth group every sea edge leads to another land or ocean (the world
// links table, docs/world-links.md: world_sea_links). A commissioned ship
// lying off such an edge can sail on over it: her tiller offers "Sail over
// the horizon", and she crosses with her whole crew and cargo as one party
// (ship_crossing.dm cross(), region_travel.dm depart_party()). She comes out
// on the facing edge at the matching place along it, as far along that edge's
// stretch as she left along hers.
//
// Gaia and Greenland are islands set inside the Atlantic (world_insets): a
// ship off any of their edges comes out beside that side of the island's box
// of breakers in the Atlantic, and a ship in the Atlantic that lies against
// the box comes out on the island's edge on that side.
//
// Only a seaworthy ship crosses (a mast or a running engine, and somebody aboard
// and awake to sail her).
// Swimmers and small boats do not: walkers use the walk links (region_edge.dm)
// and the sea edges hold nobody in the water. The whole thing waits for the
// host's group option edge_travel_oceans (shard_group.dm).
// ============================================================

#define SEA_EDGE_BAND 4
// How far along the arrival edge she may be put from the matching place.
#define SEA_EDGE_SEARCH 80
// How far in from the edge (or out from a box) she may be put.
#define SEA_EDGE_DEPTH 40

// TRUE when ships in this world sail over linked map edges.
/// Returns TRUE when edge travel between oceans is enabled for this shard.
/proc/sea_edge_travel_on()
	return shard_group && shard_group.enabled && shard_group.edge_travel_oceans && istext(shard_group.region)

// The ocean a land is set inside, or null.
/// Returns the ocean that has an inset box for the given land, or null.
/proc/sea_edge_inset_ocean(land)
	for (var/ocean in world_insets)
		var/list/boxes = world_insets[ocean]
		if (islist(boxes) && islist(boxes[land]))
			return ocean
	return null

// The fraction along a side of the map that x or y is: 0 at the west or
// south end, 1 at the east or north end.
/// Returns the fraction from 0 to 1 along the map edge of side for x, y.
/proc/sea_edge_along(side, x, y)
	if (side == "north" || side == "south")
		return world.maxx > 1 ? clamp((x - 1) / (world.maxx - 1), 0, 1) : 0
	return world.maxy > 1 ? clamp((y - 1) / (world.maxy - 1), 0, 1) : 0

// list(min x, min y, max x, max y) of her deck, or null.
/// Returns the bounding box of the hull as x1, y1, x2, y2, or null.
/datum/craft_body/built/proc/sea_edge_bounds()
	var/list/B = null
	for (var/turf/T in cells())
		if (!B)
			B = list(T.x, T.y, T.x, T.y)
			continue
		B[1] = min(B[1], T.x)
		B[2] = min(B[2], T.y)
		B[3] = max(B[3], T.x)
		B[4] = max(B[4], T.y)
	return B

// Where sailing on from here leads, or null: list(region, arrival side,
// fraction along the arrival stretch).
/// Returns the link the hull is against at the map edge, or null.
/datum/craft_body/built/proc/sea_edge_link()
	if (!sea_edge_travel_on())
		return null
	var/list/B = sea_edge_bounds()
	if (!B)
		return null
	return sea_edge_link_at(shard_group.region, B)

// The pure part of sea_edge_link(), for a hull with bounds B in region here.
/// Returns the link for a hull box B at the edge of region here, or null.
/proc/sea_edge_link_at(here, list/B)
	var/cx = (B[1] + B[3]) / 2
	var/cy = (B[2] + B[4]) / 2
	// In an ocean: against an island's box of breakers.
	var/list/boxes = world_insets[here]
	if (islist(boxes))
		for (var/land in boxes)
			var/list/X = boxes[land]
			// Use the same approach band as outer edges, including the normal
			// arrival anchorage two tiles clear of the breakers.
			if (B[1] > X[3] + SEA_EDGE_BAND || B[3] < X[1] - SEA_EDGE_BAND || B[2] > X[4] + SEA_EDGE_BAND || B[4] < X[2] - SEA_EDGE_BAND)
				continue
			// The side of the box she lies against: where her middle is furthest out.
			var/dx = (cx - (X[1] + X[3]) / 2) / max(1, (X[3] - X[1]) / 2)
			var/dy = (cy - (X[2] + X[4]) / 2) / max(1, (X[4] - X[2]) / 2)
			if (abs(dx) >= abs(dy))
				return list(land, dx < 0 ? "west" : "east", clamp((cy - X[2]) / max(1, X[4] - X[2]), 0, 1))
			return list(land, dy < 0 ? "south" : "north", clamp((cx - X[1]) / max(1, X[3] - X[1]), 0, 1))
	for (var/side in list("north", "south", "east", "west"))
		var/near = FALSE
		switch (side)
			if ("north") near = B[4] > world.maxy - SEA_EDGE_BAND
			if ("south") near = B[2] <= SEA_EDGE_BAND
			if ("east") near = B[3] > world.maxx - SEA_EDGE_BAND
			if ("west") near = B[1] <= SEA_EDGE_BAND
		if (!near)
			continue
		var/f = sea_edge_along(side, cx, cy)
		// An ocean whose west and east edges join (the Arctic, the Southern
		// Ocean): she sails on round the world into its other side.
		var/list/O = world_oceans[here]
		if ((side == "west" || side == "east") && islist(O) && O.len >= 6 && islist(O[6]) && (("west" in O[6]) || ("east" in O[6])))
			return list(here, region_edge_opposite(side), f)
		// An island land: every edge leads into its ocean, beside that side of its box.
		var/ocean = sea_edge_inset_ocean(here)
		if (ocean)
			return list(ocean, side, f)
		var/list/sides = world_sea_links[here]
		var/list/stretches = islist(sides) ? sides[side] : null
		if (!islist(stretches))
			continue
		for (var/dest in stretches)
			var/list/S = stretches[dest]
			if (f >= S[1] && f <= S[2])
				return list(dest, region_edge_opposite(side), S[2] > S[1] ? (f - S[1]) / (S[2] - S[1]) : 0)
	return null

// The name of a region for the crew.
/// Returns the display name of place id.
/proc/sea_edge_place(id)
	var/list/peer = shard_group && shard_group.peers ? shard_group.peers[id] : null
	if (peer)
		return peer["name"]
	var/list/ocean = world_oceans[id]
	return islist(ocean) ? ocean[3] : id

// ---------------------------------------------------------------- leaving

// One managed actor at the ordinary helm for this particular edge crossing.
// The grant is volatile and expires with the same controller at the source.
/datum/managed_sea_passage
	var/datum/agent_character/controller
	var/obj/structure/hull_tiller/helm
	var/destination
	var/generation
	var/datum/travel_hold/hold

/datum/managed_sea_passage/proc/current()
	var/mob/living/human/H = controller?.body
	if (QDELETED(helm) || controller?.managed_sea != src || helm.managed_passage != src || controller.queue_generation != generation || agent_character_for(H) != controller)
		return FALSE
	if (!hold?.active() || H?.travel_hold != hold || world.time >= controller.managed_home_until)
		return FALSE
	var/owner = agent_control.managed_session_owner(controller.session_agent)
	if (!owner || owner != controller.session_owner || !agent_managed_body_local(H, owner, FALSE, null, hold))
		return FALSE
	if (shard_group.peers[destination]?["state"] != "UP" || !helm.managed_helm_present(H, TRUE))
		return FALSE
	var/list/edge = helm.body()?.sea_edge_link()
	return edge?[1] == destination

/datum/managed_sea_passage/proc/escrow_current()
	agent_control.reload()
	return current()

/obj/structure/hull_tiller/proc/managed_helm_present(mob/living/human/H, crossing_held = FALSE)
	var/datum/craft_body/built/B = body()
	if (!istype(H) || H.client || H.key || H.inducedSSD || H.z != z || !H.Adjacent(src) || !B?.contains(get_turf(H)) || craft.helm_access(H) != CRAFT_HELM_FREE)
		return FALSE
	if (!crossing_held)
		return !H.incapacitated()
	// current() has already matched the ship's own hold. The normal check
	// treats the hold itself as incapacitation, even for an awake sailor.
	return H.stat == CONSCIOUS && !H.paralysis && !H.stunned && !H.weakened && !H.sleeping && !H.resting && !(H.status_flags & FAKEDEATH) && !H.restrained() && !H.buckled

// Why she cannot sail over this edge now, or null.
/// Returns why H cannot sail over the edge of the chart along route, or null.
/obj/structure/hull_tiller/proc/sea_edge_refusal(mob/living/human/H, list/route, datum/agent_sea_crossing/agent_order = null, managed_helm = FALSE)
	if (!islist(route))
		return "Nothing lies beyond this edge of the chart."
	if (voyage)
		return "She is on a voyage. Her crew sail on with it."
	if (route[1] == shard_group.region)
		return sea_edge_seaworthy_refusal(agent_order, managed_helm)
	var/reason = crossing_refusal(H, route[1])
	if (reason)
		return reason
	if (!shard_group.peers[route[1]])
		return "[sea_edge_place(route[1])] is not open to ships yet."
	if (managed_helm && shard_group.peers[route[1]]["state"] != "UP")
		return "[sea_edge_place(route[1])] must be awake before setting out."
	reason = sea_edge_seaworthy_refusal(agent_order, managed_helm)
	if (reason)
		return reason
	var/load = sea_crossing_load(src)
	if (istext(load))
		return load
	return landfall_rest_refusal() || crossing_hold_refusal(route[1])

// Open water is no place for a raft: a mast or a running engine, and a sailor
// aboard and awake (one is enough). Why she cannot put out into it, or null.
/// Returns why the ship is not fit to sail the open sea, or null when she is.
/obj/structure/hull_tiller/proc/sea_edge_seaworthy_refusal(datum/agent_sea_crossing/agent_order = null, managed_helm = FALSE)
	craft.fit_drives()
	if (craft.max_speed() < VESSEL_SPEED_SLOW)
		return "She cannot sail the open sea without a way to sail: rig a mast or fit a running engine."
	if (!managed_helm && !length(voyage_crew()) && !(agent_order?.helm == src && agent_order.can_sail_unattended()))
		return "Somebody must be aboard and awake to sail her."
	return null

// Round the world in an ocean whose west and east edges join: she comes out
// on the other side of this same sea at the matching place. Why she could
// not, or null.
/// Moves the ship to the far side of the chart edge along route. Returns an error string on failure.
/obj/structure/hull_tiller/proc/sea_edge_wrap(list/route)
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B))
		return "She is not afloat."
	var/turf/P = sea_edge_anchorage(B.offsets, list(route[2], route[3]), route[1])
	if (!P)
		return "There is no open water to sail into on the far side."
	if (!B.move_to(P.x, P.y, B.dir))
		return B.last_refusal || "She cannot sail on."
	log_game("Sea edge: the [craft.name] sails round the world into the [route[2]] of [route[1]] at [P.x],[P.y].")
	craft.crew_message(SPAN_NOTICE("The [craft.name] sails on round the world, and the [route[2]] of the [sea_edge_place(route[1])] opens ahead."))
	return null

/// Continues the ship past the edge of the chart for H. Returns a refusal or null.
/obj/structure/hull_tiller/proc/sea_edge_continue(mob/living/human/H, datum/agent_sea_crossing/agent_order)
	var/datum/craft_body/built/B = craft ? craft.body : null
	var/list/route = istype(B) ? B.sea_edge_link() : null
	var/datum/agent_character/controller = agent_handover_in_progress(H)
	var/managed = !!controller?.session_agent
	if (managed && (agent_order || !controller.handover_current(controller.queue_generation) || !managed_helm_present(H) || managed_passage))
		to_chat(H, SPAN_WARNING("The managed character cannot take this helm for the crossing."))
		return "The managed character cannot take this helm for the crossing."
	var/reason = sea_edge_refusal(H, route, agent_order, managed)
	if (reason)
		to_chat(H, SPAN_WARNING(reason))
		return reason
	// Choosing "Sail over the horizon" at the helm already gives the order.
	var/wraps = route[1] == shard_group.region
	var/datum/sleep_sailing/order = craft.sleep_sailing
	if (order?.passage)
		var/why = order.passage_refusal(H, route[1])
		if (why)
			to_chat(H, SPAN_WARNING(why))
			return why
	else
		order = null
	to_chat(H, SPAN_NOTICE("Sailing toward [sea_edge_place(route[1])]."))
	log_game("Sea edge: [key_name(H)] sails the [craft.name] on to [route[1]] ([route[2]], [round(route[3], 0.01)]).")
	var/datum/managed_sea_passage/passage
	if (managed && !wraps)
		passage = new
		passage.controller = controller
		passage.helm = src
		passage.generation = controller.queue_generation
		passage.destination = route[1]
		managed_passage = passage
		controller.managed_sea = passage
	var/result = wraps ? sea_edge_wrap(route) : cross(route[1], H, null, list(route[2], route[3]), order, agent_order)
	if (passage)
		if (managed_passage == passage)
			managed_passage = null
		if (controller.managed_sea == passage)
			controller.managed_sea = null
	if (result)
		to_chat(H, SPAN_WARNING(result))
	return result

// ---------------------------------------------------------------- arriving

// TRUE when a payload's sea edge is absent or well formed.
/// Returns TRUE when the edge crossing in payload P is well formed.
/proc/sea_edge_payload_ok(list/P)
	var/list/E = P["sea_edge"]
	if (isnull(E))
		return TRUE
	return islist(E) && E.len == 2 && !!region_edge_dir(E[1]) && isnum(E[2]) && E[2] >= 0 && E[2] <= 1 && islist(P["ship"])

// Where a ship with these offsets comes out from region from, arriving on
// side at fraction along it (sea_edge_link()). A pivot turf, or null.
/// Finds a spot along the arrival edge for a hull with the given offsets. Returns it or null. A frame ship also needs its footprint clear of loose cargo.
/proc/sea_edge_anchorage(list/offsets, list/E, from, list/hold = null, list/upper = null, frame_ship = FALSE)
	var/side = E[1]
	var/f = E[2]
	var/list/plan = sea_crossing_fit_plan(offsets, hold, upper)
	var/list/pb = plan["bounds"]
	var/list/probes = plan["probes"]
	var/list/O = probes.len ? list(min(0, pb[1]), min(0, pb[2]), max(0, pb[3]), max(0, pb[4])) : list(0, 0, 0, 0)
	var/z = map ? map.edge_crossing_z : 1
	if (!sea_crossing_plan_z_ok(plan, z))
		return null
	// Where along the side, and the line she is put on: the map's edge, or
	// beside an island's box of breakers.
	var/along
	var/line
	var/out = 1 // which way is away from the edge or box, along the line's axis
	var/list/boxes = world_insets[shard_group.region]
	var/list/X = islist(boxes) ? boxes[from] : null
	if (islist(X))
		switch (side)
			if ("north")
				along = X[1] + f * (X[3] - X[1])
				line = X[4] + 2 - O[2]
			if ("south")
				along = X[1] + f * (X[3] - X[1])
				line = X[2] - 2 - O[4]
				out = -1
			if ("east")
				along = X[2] + f * (X[4] - X[2])
				line = X[3] + 2 - O[1]
			else
				along = X[2] + f * (X[4] - X[2])
				line = X[1] - 2 - O[3]
				out = -1
	else
		var/list/sides = world_sea_links[shard_group.region]
		var/list/stretches = islist(sides) ? sides[side] : null
		var/list/S = islist(stretches) && islist(stretches[from]) ? stretches[from] : list(0, 1)
		var/g = S[1] + f * (S[2] - S[1])
		var/span = (side == "north" || side == "south") ? world.maxx : world.maxy
		along = 1 + g * (span - 1)
		switch (side)
			if ("north")
				line = world.maxy - 2 - O[4]
				out = -1
			if ("south")
				line = 3 - O[2]
			if ("east")
				line = world.maxx - 2 - O[3]
				out = -1
			else
				line = 3 - O[1]
	along = round(along)
	// Keep the normal search cheap. If it misses, check the skipped coordinates
	// within the same bounds before an otherwise viable hull is sent to salvage.
	for (var/step = 2, step >= 1, step--)
		for (var/depth = 0, depth <= SEA_EDGE_DEPTH, depth += step)
			for (var/off = 0, off <= SEA_EDGE_SEARCH, off += step)
				if (step == 1 && !(depth % 2) && !(off % 2))
					continue
				for (var/sign in list(1, -1))
					if (!off && sign < 0)
						continue
					var/a = along + off * sign
					var/l = line + depth * out
					var/x = (side == "north" || side == "south") ? a : l
					var/y = (side == "north" || side == "south") ? l : a
					if (x + O[1] < 1 || y + O[2] < 1 || x + O[3] > world.maxx || y + O[4] > world.maxy)
						continue
					var/turf/P = locate(x, y, z)
					if (P && sea_crossing_water(P) && sea_crossing_fits_plan(plan, x, y, z))
						if (!frame_ship || ship_frame_crossing_offsets_clear(offsets, P))
							return P
	return null

#undef SEA_EDGE_BAND
#undef SEA_EDGE_SEARCH
#undef SEA_EDGE_DEPTH
