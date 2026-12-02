// ============================================================
// Trains nearing a linked border (persistence/edge_approach.dm)
// ------------------------------------------------------------
// Where a railway runs on over a map edge (train_edge_crossing.dm), the
// driver looks down the line every few tiles while the train runs forward.
// Once unbroken track runs on to the border within edge_approach_range() tiles,
// the land beyond is named, word is sent ahead so a sleeping land wakes before
// the train arrives, and what would stop it at the border is checked: no line
// meeting this one on the far side, one too short for the train, or someone
// aboard who cannot travel. The driver is told when that changes. Crossing
// at the border is unchanged.
// ============================================================

// Tiles run between the driver's looks down the line.
#define RAIL_APPROACH_STEPS 4

/obj/structure/trains/locomotive
	// What lies over the border ahead, or null: list("place", "state" READY /
	// WAKING / CLOSED, "eta", "why", "tiles", "id").
	var/tmp/list/rail_approach = null
	var/tmp/rail_approach_told = null
	// list(id, why or null): who is aboard, checked once per land ahead.
	var/tmp/list/rail_approach_riders = null

// The border tile that unbroken track from T runs on to along heading, and how
// many tiles away it is, as list(turf, tiles), or null when the track ends or
// the border is beyond range.
/proc/rail_approach_line(turf/T, heading, range)
	if (!istype(T) || !(heading in cardinal))
		return null
	var/tiles = 0
	while (tiles <= range)
		if (!rail_at(T))
			return null
		var/turf/next = get_step(T, heading)
		if (!next)
			return list(T, tiles)
		T = next
		tiles++
	return null

// Every few tiles the train runs forward: what lies over the border ahead.
/obj/structure/trains/locomotive/proc/rail_approach_watch(obj/structure/trains/lead, steps)
	if (steps % RAIL_APPROACH_STEPS)
		return
	if (!lead || QDELETED(lead) || !isturf(lead.loc) || !shard_group || !shard_group.enabled)
		rail_approach = null
		return
	var/heading = lead.train_heading()
	var/list/line = rail_approach_line(lead.loc, heading, edge_approach_range())
	var/list/route = line ? train_edge_route(line[1], heading) : null
	if (!route)
		rail_approach = null
		rail_approach_told = null
		rail_approach_riders = null
		return
	var/id = route[2]
	edge_approach_warm(id)
	var/list/S = edge_approach_state(id)
	S["id"] = id
	S["tiles"] = line[2]
	var/why = rail_approach_refusal(lead, route)
	if (why && S["state"] != "CLOSED")
		S["state"] = "CLOSED"
		S["why"] = why
	rail_approach = S
	var/told = "[id] [S["state"]] [S["why"]]"
	if (told == rail_approach_told)
		return
	rail_approach_told = told
	var/mob/living/human/H = train_edge_driver()
	if (H)
		to_chat(H, S["state"] == "CLOSED" ? SPAN_WARNING(rail_approach_call(S)) : SPAN_NOTICE(rail_approach_call(S)))

// What the driver is told for a look S down the line.
/obj/structure/trains/locomotive/proc/rail_approach_call(list/S)
	var/where = "The line runs on over the border to [S["place"]], [S["tiles"]] tile\s ahead"
	switch (S["state"])
		if ("READY")
			return "[where]. The line beyond is ready: drive on to the border to cross."
		if ("WAKING")
			return "[where]. Word is sent down the line[S["eta"] ? ": it should be ready in about [S["eta"]] second\s" : ""]."
	return "[where], but the train cannot go on: [S["why"]]. Stop before the border."

// What would stop the train at the border on route, or null. The crossing's
// own checks still run there; the riders are checked once per land ahead.
/obj/structure/trains/locomotive/proc/rail_approach_refusal(obj/structure/trains/lead, list/route)
	var/obj/structure/trains/head = lead.train_head()
	if (head != lead)
		return "only a train running forward, its front car first, can drive on over the border"
	var/list/cars = train_consist_list(head)
	var/list/peer = shard_group.peers[route[2]]
	if (islist(peer) && peer["state"] == "UP")
		var/far = train_edge_far_problem(route[2], route[1], route[3], length(cars))
		if (far)
			return edge_approach_clause(far)
	var/list/L = rail_approach_riders
	if (!islist(L) || L[1] != route[2])
		var/problem = null
		for (var/mob/living/human/H in train_edge_aboard(cars))
			problem = train_edge_rider_problem(H)
			if (problem)
				break
		L = list(route[2], problem)
		rail_approach_riders = L
	return L[2]

// The driver can send word down the line before setting out (edge_approach.dm):
// the land the track runs on to, the way the train is set to run.
/// Returns the land the line runs on to from this engine's train, label => id.
/obj/structure/trains/locomotive/proc/rail_call_ahead_places()
	. = list()
	if (!shard_group || !shard_group.enabled)
		return
	var/list/L = cab_lead()
	var/obj/structure/trains/lead = L[1]
	var/heading = L[2]
	if (!lead || !isturf(lead.loc))
		return
	var/list/line = rail_approach_line(lead.loc, heading, max(world.maxx, world.maxy))
	var/list/route = line ? train_edge_route(line[1], heading) : null
	if (!route || route[2] == shard_group.region)
		return
	.["[sea_edge_place(route[2])], [line[2]] tile\s down the line"] = route[2]

/obj/structure/trains/locomotive/verb/send_word_down_the_line()
	set category = null
	set name = "Send Word Down the Line"
	set desc = "Wake the land the line runs on to, so it is ready when the train arrives."
	set src in view(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.incapacitated() || train_edge_driver() != H)
		to_chat(usr, SPAN_WARNING("Only the driver in the cab can send word down the line."))
		return
	var/list/places = rail_call_ahead_places()
	if (!places.len)
		to_chat(H, SPAN_WARNING("The line does not run on over the border the way the train is set to run."))
		return
	edge_call_ahead(H, places, "Send word down the line")

#undef RAIL_APPROACH_STEPS
