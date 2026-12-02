// ============================================================
// Word sent ahead: lands woken before a traveller reaches the edge
// ------------------------------------------------------------
// A plane or a ship crossing a linked map edge (aircraft_edge.dm,
// ship_edge_crossing.dm) used to find out what lies beyond only at the edge,
// and a sleeping land was only woken then, with everyone aboard held still
// while it started. Now a plane's receiver or a ship's navigator looks ahead
// along her heading: once the edge is within edge_approach_range() tiles, the
// land beyond is named, woken through the doorman without waiting for it,
// and checked for arrivals. The crossing itself is unchanged: it finds the
// land already up, or still waking (the doorman's second ask is only a wait).
//
// One ask per land per EDGE_APPROACH_REASK, however many travellers are on
// their way. The ask itself sleeps, so it runs in its own timer callback.
// ============================================================

// How far ahead of the edge a traveller's land is woken, in tiles.
/proc/edge_approach_range()
	return 30

// How long one ask for a land lasts before another may be sent.
#define EDGE_APPROACH_REASK (60 SECONDS)

// What has been asked of each land: id -> list("asked" = world.time,
// "eta" = seconds, "refused" = text, "built_at" = world.time, "problem" = text).
// Null until a traveller first comes near an edge.
var/global/list/edge_approach_lands

// The tiles from bounds B (list(min x, min y, max x, max y)) to the map edge
// on side, along the way she heads.
/proc/edge_approach_distance(list/B, side)
	switch (side)
		if ("north")
			return world.maxy - B[4]
		if ("south")
			return B[2] - 1
		if ("east")
			return world.maxx - B[3]
		if ("west")
			return B[1] - 1
	return 1000

// Sends word ahead to land id, unless word went within EDGE_APPROACH_REASK.
// Does not sleep.
/proc/edge_approach_warm(id)
	if (!shard_group || !shard_group.enabled || !islist(shard_group.peers) || !shard_group.peers[id])
		return
	LAZYINITLIST(edge_approach_lands)
	var/list/E = edge_approach_lands[id]
	if (islist(E) && world.time < E["asked"] + EDGE_APPROACH_REASK)
		return
	E = list("asked" = world.time)
	edge_approach_lands[id] = E
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(edge_approach_ask), id), 1)

// The ask itself: wake the land if it sleeps, and once it answers, check it
// can take arrivals. Sleeps.
/proc/edge_approach_ask(id)
	var/list/E = edge_approach_lands ? edge_approach_lands[id] : null
	if (!islist(E) || !shard_group || !shard_group.peers[id])
		return
	var/list/peer = shard_group.peers[id]
	if (peer["state"] != "UP")
		var/list/asked = shard_group.ask_wake(id)
		switch (asked["result"])
			if ("refused")
				E["refused"] = asked["reason"]
				return
			if ("accepted", "ambiguous")
				E["eta"] = asked["eta"]
				log_game("Edge approach: word sent ahead to [id] (eta [asked["eta"]] s).")
				return
	edge_approach_check_build(id)

// Once a land answers, whether it can take a traveller now. Sleeps.
/proc/edge_approach_check_build(id)
	var/list/E = edge_approach_lands ? edge_approach_lands[id] : null
	if (!islist(E) || !transfer_bridge || !transfer_bridge.ready())
		return
	E["built_at"] = world.time
	E["problem"] = transfer_bridge.travel_build_problem(id)

// What the traveller is told about land id: list("place", "state", "eta",
// "why"). state is READY, WAKING or CLOSED. Does not sleep; a land that has
// come up since word was sent is checked for arrivals in the background.
/proc/edge_approach_state(id)
	var/list/peer = shard_group && islist(shard_group.peers) ? shard_group.peers[id] : null
	. = list("place" = sea_edge_place(id), "state" = "CLOSED", "eta" = 0, "why" = null)
	if (!peer)
		.["why"] = "that land is not open to travellers yet"
		return
	if (shard_group.peer_transfers_held(id))
		.["why"] = "that land is closed to arrivals for now"
		return
	var/list/E = edge_approach_lands ? edge_approach_lands[id] : null
	if (peer["state"] == "UP")
		if (islist(E) && istext(E["problem"]) && world.time < E["built_at"] + EDGE_APPROACH_REASK)
			.["why"] = edge_approach_clause(E["problem"])
			return
		if (islist(E) && (isnull(E["built_at"]) || world.time >= E["built_at"] + EDGE_APPROACH_REASK))
			E["built_at"] = world.time
			addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(edge_approach_check_build), id), 1)
		.["state"] = "READY"
		return
	if (islist(E) && istext(E["refused"]))
		.["why"] = edge_approach_clause(E["refused"])
		return
	if (shard_group.peer_closed(id) || !shard_group.peer_wakeable(id))
		.["why"] = "nobody answers from that land right now"
		return
	.["state"] = "WAKING"
	if (islist(E) && isnum(E["eta"]))
		.["eta"] = max(0, round((E["asked"] + E["eta"] * 10 - world.time) / 10))

// A refusal as a clause: first letter lowered, final full stop dropped.
/proc/edge_approach_clause(text)
	if (!istext(text) || !length(text))
		return text
	text = lowertext(copytext(text, 1, 2)) + copytext(text, 2)
	if (copytext(text, -1) == ".")
		text = copytext(text, 1, -1)
	return text

// One line for a traveller: where, and whether it is ready.
/proc/edge_approach_text(list/S, tiles)
	switch (S["state"])
		if ("READY")
			return "[S["place"]] lies [tiles] tile\s ahead, over the edge, and is ready for you."
		if ("WAKING")
			return "[S["place"]] lies [tiles] tile\s ahead, over the edge. Word is sent ahead[S["eta"] ? ": it should be ready in about [S["eta"]] second\s" : ""]."
	return "[S["place"]] lies [tiles] tile\s ahead, over the edge, but you cannot go on: [S["why"]]."

// ---------------------------------------------------------------- calling ahead
// Word sent ahead before setting out (Val, 2026-12-02): a pilot's radio (the
// ILS menu), a ship's helm and a locomotive's cab can wake the land a journey
// is bound for while the traveller still prepares, through the same ask as the
// look-ahead above (once a minute per land). Waking costs the host a whole
// world, so only a Discord-verified player may call ahead, once per
// EDGE_CALL_AHEAD_COOLDOWN; a land that is up (Gaia never sleeps) is only
// checked for arrivals.

#define EDGE_CALL_AHEAD_COOLDOWN (2 MINUTES)

// ckey -> world.time of that player's last call ahead. Null until the first.
var/global/list/edge_call_ahead_at

/// Returns why user cannot send word ahead now, or null when they can.
/proc/edge_call_ahead_refusal(mob/user)
	if (!shard_group || !shard_group.enabled || !istext(shard_group.region))
		return "No other land answers from here."
	var/client/C = user ? user.client : null
	if (!C || !character_slots_verified(C))
		return "Only a Discord-verified player can send word ahead. Use Verify Discord first."
	var/last = edge_call_ahead_at ? edge_call_ahead_at[C.ckey] : null
	if (isnum(last) && world.time < last + EDGE_CALL_AHEAD_COOLDOWN)
		return "You sent word ahead not long ago. Try again in about [max(1, round((last + EDGE_CALL_AHEAD_COOLDOWN - world.time) / 10))] second\s."
	return null

// What the traveller hears about land id after calling ahead.
/// Returns one line telling the caller whether land state S is ready.
/proc/edge_call_ahead_text(list/S)
	switch (S["state"])
		if ("READY")
			return "[S["place"]] answers: it is ready for you."
		if ("WAKING")
			return "Word is sent ahead to [S["place"]][S["eta"] ? ": it should be ready in about [S["eta"]] second\s" : ", and it is waking"]. Prepare for the journey and set out."
	return "[S["place"]] cannot take you now: [S["why"]]."

/// Has user pick a land from places (label => region id) and sends word ahead to it. Sleeps. Returns the id called, or null.
/proc/edge_call_ahead(mob/user, list/places, title = "Send word ahead")
	var/why = edge_call_ahead_refusal(user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return null
	if (!length(places))
		to_chat(user, SPAN_WARNING("No land you could reach from here lies beyond the edge."))
		return null
	var/choice = places.len == 1 ? places[1] : player_input(user, "Which land do you send word ahead to? A sleeping land wakes for you while you prepare.", title, null, "anything", places, TRUE)
	if (!choice || !(choice in places))
		return null
	// The choice took time: ask again, so two windows make one call.
	why = edge_call_ahead_refusal(user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return null
	var/id = places[choice]
	return edge_call_ahead_send(user, id)

/// Sends word ahead from user to land id and tells them how it answers. Returns id, or null when refused.
/proc/edge_call_ahead_send(mob/user, id)
	if (!istext(id) || !shard_group || !islist(shard_group.peers) || id == shard_group.region)
		return null
	LAZYINITLIST(edge_call_ahead_at)
	if (user && user.client)
		edge_call_ahead_at[user.client.ckey] = world.time
	edge_approach_warm(id)
	log_game("Edge approach: [key_name(user)] sent word ahead to [id].")
	var/list/S = edge_approach_state(id)
	to_chat(user, S["state"] == "CLOSED" ? SPAN_WARNING(edge_call_ahead_text(S)) : SPAN_NOTICE(edge_call_ahead_text(S)))
	if (S["state"] == "WAKING")
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(edge_call_ahead_answer), WEAKREF(user), id), 10 SECONDS)
	return id

// A little later, the answer: how long the land still needs, or that it is up.
/// Tells the caller how land id answered their word.
/proc/edge_call_ahead_answer(datum/weakref/who, id)
	var/mob/user = who ? who.resolve() : null
	if (!user || !user.client)
		return
	var/list/S = edge_approach_state(id)
	to_chat(user, S["state"] == "CLOSED" ? SPAN_WARNING(edge_call_ahead_text(S)) : SPAN_NOTICE(edge_call_ahead_text(S)))

#undef EDGE_CALL_AHEAD_COOLDOWN
#undef EDGE_APPROACH_REASK
