// ============================================================
// Airships nearing a linked map edge (persistence/edge_approach.dm)
// ------------------------------------------------------------
// Where airships set out over the map edge (airship_voyage.dm), the helm keeps
// a reckoning along her heading every few tiles she makes under way. With the
// edge within edge_approach_range() tiles it names the land her heading leads
// to, sends word ahead so a sleeping land wakes before she gets there, and
// checks what would stop the voyage: a land that does not take airships, a
// region that cannot save one, too many aboard, or a load that cannot travel.
// The crew hear the call when that changes, and the sea chart shows it
// (sea_approach_line()). Setting out at the helm is unchanged.
// ============================================================

// Hops between the helm's reckonings.
#define AIR_APPROACH_HOPS 3

// The helm she is flown from, or null.
/// Returns the helm of this airship at its position, or null if it is not placed.
/datum/craft/air/proc/air_approach_helm()
	var/datum/craft_body/built/air/B = body
	if (!istype(B) || !B.placed())
		return null
	for (var/obj/structure/airship_helm/H in locate(B.px, B.py, B.z)) // any storey: the helm is found by its craft
		if (H.craft == src)
			return H
	return null

// An airship reckons from her helm, not a tiller (naval/ship_edge_approach.dm).
/datum/craft/air/sea_approach_notice()
	if (++sea_approach_hops < AIR_APPROACH_HOPS)
		return
	sea_approach_hops = 0
	var/datum/craft_body/built/air/B = body
	var/obj/structure/airship_helm/helm = air_approach_helm()
	if (!air_edge_travel_on() || !istype(B) || !helm || B.landed() || helm.voyage_pending)
		sea_approach = null
		return
	var/heading = B.dir
	var/side = air_edge_side(heading)
	var/list/bounds = B.sea_edge_bounds()
	var/tiles = (side && bounds) ? edge_approach_distance(bounds, side) : 1000
	if (tiles > edge_approach_range())
		sea_approach = null
		sea_approach_told = null
		sea_approach_load = null
		return
	var/list/route = helm.airship_voyage_route()
	var/list/S
	if (!islist(route))
		S = list("place" = "The edge", "state" = "CLOSED", "eta" = 0, "why" = edge_approach_clause(route), "id" = null)
	else
		var/id = route[1]
		edge_approach_warm(id)
		S = edge_approach_state(id)
		S["id"] = id
		var/why = helm.air_approach_refusal(route)
		if (why && S["state"] != "CLOSED")
			S["state"] = "CLOSED"
			S["why"] = why
	S["tiles"] = tiles
	sea_approach = S
	var/told = "[S["place"]] [S["state"]] [S["why"]]"
	if (told != sea_approach_told)
		sea_approach_told = told
		crew_message(S["state"] == "CLOSED" ? SPAN_WARNING(air_approach_call(S)) : SPAN_NOTICE(air_approach_call(S)))

// The helmsman's call for a reckoning S.
/// Returns the helm's announcement text for the voyage state S: ready, waking or refused with a reason.
/datum/craft/air/proc/air_approach_call(list/S)
	var/where = "[S["place"]] lies [S["tiles"]] tile\s ahead, over the edge"
	switch (S["state"])
		if ("READY")
			return "<b>Helm:</b> [where]. She can make the voyage: within [airship_voyage_edge_tiles()] tiles of the edge, hold position and choose Set out on a voyage at the helm."
		if ("WAKING")
			return "<b>Helm:</b> [where]. Word is sent ahead[S["eta"] ? ": it should be ready for her in about [S["eta"]] second\s" : ""]."
	return "<b>Helm:</b> [where], but she cannot make the voyage: [S["why"]]."

// What would stop a voyage on route, or null. The helm's own checks still run
// when she sets out; her load is packed once per land ahead.
/// Returns the reason the airship cannot approach the neighbouring land along route, or null if it can.
/obj/structure/airship_helm/proc/air_approach_refusal(list/route)
	var/id = route[1]
	var/list/peer = shard_group.peers[id]
	if (islist(peer) && peer["state"] == "UP" && peer["airship_voyages"] != TRUE)
		return "that land is not ready to receive airships yet"
	if (!map || !map.persistence || config.skip_persistence_saving || !shard_group.save_minutes)
		return "this region cannot save a voyage safely"
	var/datum/craft_body/built/air/B = body()
	var/list/crew = list()
	for (var/turf/T in B.cells())
		for (var/mob/living/human/H in T) // any storey: cargo_rides() leaves out what is not aboard
			if (B.cargo_rides(H))
				crew |= H
	if (crew.len > airship_voyage_max_crew())
		return "too many people are aboard to fly to another land together"
	var/list/L = craft.sea_approach_load
	if (!islist(L) || L[1] != id)
		var/load = crew.len ? airship_voyage_pack(crew, region_edge_dir(route[2]), route[3]) : null
		L = list(id, istext(load) ? edge_approach_clause(load) : null)
		craft.sea_approach_load = L
	return L[2]

#undef AIR_APPROACH_HOPS
