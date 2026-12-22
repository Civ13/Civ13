// Homing pigeons that fly home from another land (docs/pigeon-post.md).
// A bird keeps its home loft when its keeper takes it to another land. Let go
// there with a letter it is written down as one record in the land's saved
// state, flies for a while, and then goes to its home land as one payload of
// kind "freight" with route "pigeon". It lands at its loft with the letter.
//
// Nothing is lost or doubled:
// - a record is only sent once a completed save holds it, so a world that
//   reloads always finds the record that a replayed departure takes out;
// - the relay sends it only after the record is gone from here (the same two
//   steps as safehouse_forwarding.dm), and arrivals use the freight journal.
// A bird bound for a sleeping land stays on the wing here until that land
// wakes, because the relay carries one transfer to a land at a time and a
// waiting letter would hold up travellers.

#define PIGEON_FLIGHT_RANGE 8.5 // chart tiles: a bird reaches the lands next to its own, not across the world
#define PIGEON_FLIGHT_MINIMUM (1 MINUTE)
#define PIGEON_FLIGHT_PER_TILE (30 SECONDS)
#define PIGEON_FLIGHT_LETTER_MAX 60000 // characters of letter one bird carries
#define PIGEON_FLIGHT_PAYLOAD_MAX 70000
#define PIGEON_FLIGHT_MAX 60 // birds on the wing from one land
#define PIGEON_FLIGHT_LANDING 4 // tiles from a lost or covered loft a bird looks for clear ground

// The land this world is, as birds remember it. Null outside a group of lands.
/proc/pigeon_flight_region()
	return shard_group && shard_group.enabled ? shard_group.region : null

// ---------------------------------------------------------------- the bird's home

/// Returns list(region, loft id, x, y, z) for a trained bird, or null when it has no home to remember.
/mob/living/simple_animal/pigeon/proc/pigeon_home_record()
	var/list/home = list(pigeon_home_region || pigeon_flight_region(), pigeon_home_id, pigeon_home_x, pigeon_home_y, pigeon_home_z)
	return pigeon_home_valid(home) ? home : null

/// Returns TRUE when home is a well formed home record.
/proc/pigeon_home_valid(list/home)
	if (!islist(home) || home.len != 5 || !region_id_valid(home[1]))
		return FALSE
	if (!istext(home[2]) || !length(home[2]) || length(home[2]) > 64)
		return FALSE
	for (var/i in 3 to 5)
		var/n = home[i]
		if (!isnum(n) || n != round(n) || n < 1 || n > 10000)
			return FALSE
	return TRUE

/// Gives the bird the home in a valid record.
/mob/living/simple_animal/pigeon/proc/pigeon_home_apply(list/home)
	if (!pigeon_home_valid(home))
		return FALSE
	pigeon_home_region = home[1]
	pigeon_home_id = home[2]
	pigeon_home_x = home[3]
	pigeon_home_y = home[4]
	pigeon_home_z = home[5]
	return TRUE

/// Returns the other land this bird calls home, or null when its home is here or it has none.
/mob/living/simple_animal/pigeon/proc/pigeon_home_abroad()
	var/here = pigeon_flight_region()
	if (!here || !pigeon_home_id || !pigeon_home_region || pigeon_home_region == here)
		return null
	return pigeon_home_region

// A land running an older build cannot read a bird's home or its letter. One
// that is not up wakes on the current build.
/// Returns TRUE when the land id can take homing pigeons.
/proc/pigeon_flight_peer_ready(id)
	var/list/peer = shard_group.peers[id]
	return islist(peer) && (peer["state"] != "UP" || peer["pigeon_post"])

/// Returns the chart distance between two lands, or null when either has no place on the chart.
/proc/pigeon_flight_distance(start, home)
	var/list/A = continent_place(start)
	var/list/B = continent_place(home)
	if (!A || !B)
		return null
	return sqrt((A[1] - B[1]) ** 2 + (A[2] - B[2]) ** 2)

/// Returns why the bird cannot fly home to the land id from here, or null when it can.
/proc/pigeon_flight_refusal(id)
	var/distance = pigeon_flight_distance(pigeon_flight_region(), id)
	if (!transfer_bridge || !transfer_bridge.enabled() || !(id in shard_group.peers))
		return "The pigeon cannot find its way home from here."
	if (isnull(distance) || distance > PIGEON_FLIGHT_RANGE)
		return "The pigeon's home loft in [shard_group.region_name(id)] is too far away. Pigeons only fly home from neighboring lands."
	if (!transfer_bridge.pigeon_route || !pigeon_flight_peer_ready(id))
		return "The pigeon will not leave right now. Try again later."
	if (persistence_sleep_transfer_blocked())
		return "The world is saving. Try again in a moment."
	if (length(pigeon_flights()) >= PIGEON_FLIGHT_MAX)
		return "Too many pigeons are already on the wing. Try again later."
	return null

// ---------------------------------------------------------------- letting go

// Birds on the wing, saved with the map: list("id", "to", "due", "saved", "payload").
// "saved" is the last completed save when the bird left.
/// Returns the saved list of pigeons flying to other lands.
/proc/pigeon_flights()
	if (!map)
		return list()
	var/list/S = map.recruitment_state()
	if (!islist(S["pigeon_flights"]))
		S["pigeon_flights"] = list()
	return S["pigeon_flights"]

/// Returns the generation of the last completed save, or null.
/proc/pigeon_flight_last_save()
	// Otherwise a world that just loaded would take the save it loaded for a newer one.
	persistence_last_save_refresh()
	return persistence_last_save ? persistence_last_save["generation"] : null

/// Sends the letter I held by H with this pigeon to its loft in another land. Returns null, or why it stayed.
/mob/living/simple_animal/pigeon/proc/pigeon_flight_leave(mob/living/human/H, obj/item/I)
	var/land = pigeon_home_abroad()
	if (!land || !pigeon_post_handler(H) || !pigeon_post_open_ground(loc) || !pigeon_post_letter(I) || !H.item_is_in_hands(I) || I.loc != H || I.nodrop || I.nodrop_special_check())
		return "The pigeon couldn't take the letter."
	var/refusal = pigeon_flight_refusal(land)
	if (refusal)
		return refusal
	var/letter = region_travel_generic_kind(I)
	if (!letter || length(letter) > PIGEON_FLIGHT_LETTER_MAX)
		return "That letter is too much for a pigeon to carry so far."
	var/id = new_extraction_item_id()
	var/list/bird = list("[type]", region_edge_animal_label(src), clamp(round(health), 1, maxHealth), pigeon_home_record())
	var/payload = json_encode(list("v" = 1, "kind" = "freight", "route" = "pigeon", "id" = id, "from" = pigeon_flight_region(), "at" = list(x, y, z), "bird" = bird, "letter" = letter))
	// The home land reads it with the same rules, so never send what it would drop.
	if (!pigeon_flight_decode(payload))
		return "The pigeon couldn't take the letter."
	if (!H.transfer_held_item_to(I, loc))
		return "The pigeon couldn't take the letter."
	var/list/flights = pigeon_flights()
	flights += list(list("id" = id, "to" = land, "due" = world.realtime + PIGEON_FLIGHT_MINIMUM + PIGEON_FLIGHT_PER_TILE * pigeon_flight_distance(pigeon_flight_region(), land), "saved" = pigeon_flight_last_save(), "payload" = payload))
	H.stop_pulling()
	log_game("Pigeon post: [key_name(H)] sent a letter ([id]) to the loft at [pigeon_home_x],[pigeon_home_y],[pigeon_home_z] in [land].")
	qdel(I)
	qdel(src)
	shard_group.request_save_soon()
	return null

/// Returns the decoded payload of a pigeon's flight, or null when it is not a well formed one.
/proc/pigeon_flight_decode(payload)
	if (!istext(payload) || length(payload) > PIGEON_FLIGHT_PAYLOAD_MAX || !findtextEx(payload, "\"route\":\"pigeon\""))
		return null
	var/list/P
	try
		P = json_decode(payload)
	catch
		return null
	if (!islist(P) || P["v"] != 1 || P["kind"] != "freight" || P["route"] != "pigeon")
		return null
	for (var/key in P)
		if (!(key in list("v", "kind", "route", "id", "from", "at", "bird", "letter")))
			return null
	if (!istext(P["id"]) || !length(P["id"]) || length(P["id"]) > 64 || !istext(P["from"]) || length(P["from"]) > 32)
		return null
	var/list/at = P["at"]
	if (!islist(at) || at.len != 3)
		return null
	for (var/n in at)
		if (!isnum(n) || n != round(n) || n < 1 || n > 10000)
			return null
	var/list/bird = P["bird"]
	if (!region_edge_mount_valid(bird, TRUE) || bird.len != 4)
		return null
	var/list/letter = region_travel_generic_record(P["letter"])
	var/path = letter ? text2path(letter["t"]) : null
	if (!ispath(path, /obj/item/weapon/paper) && !ispath(path, /obj/item/weapon/storage/envelope))
		return null
	return P

// ---------------------------------------------------------------- the flight

// Called with every arrival poll. Hands over at most one bird for each land.
/// Sends the pigeons whose flight is over to their home lands.
/proc/pigeon_flight_poll(datum/transfer_bridge/bridge)
	// An older agent cannot repeat a receipt whose reply was lost, so birds wait for a newer one.
	if (!bridge.pigeon_route)
		return
	var/list/tried = list()
	var/list/flights = pigeon_flights()
	for (var/list/flight in flights.Copy())
		var/land = flight["to"]
		if ((land in tried) || flight["due"] > world.realtime || flight["saved"] == pigeon_flight_last_save())
			continue
		if (!pigeon_flight_decode(flight["payload"]))
			flights -= list(flight)
			message_admins("Pigeon post: an unreadable flight to [land] was dropped.")
			log_game("Pigeon post: an unreadable flight to [land] was dropped: [copytext("[flight["payload"]]", 1, 2000)]")
			continue
		var/list/peer = shard_group.peers[land]
		if (!islist(peer))
			// The land is gone from the group: the bird comes back where it was let go.
			flights -= list(flight)
			pigeon_flight_arrive(flight["payload"], FALSE)
			continue
		if (peer["state"] != "UP" || !peer["pigeon_post"])
			continue
		tried += land
		var/list/result = bridge.begin_escrow(land, list(flight["payload"]))
		if (!result)
			continue
		// Recorded: the bird leaves this land's sky now, without sleeping.
		pigeon_flight_remove(flight["id"])
		var/list/answer = bridge.request("/freight/safehouse/dispatch", list("effect_id" = result["effect_id"]))
		var/list/sent = answer ? answer["result"] : null
		if (!islist(sent) || !sent["dispatched"])
			// The next save here sends it instead.
			shard_group.request_save_soon()

/// Takes the flight id out of the saved list. Returns TRUE when it was there.
/proc/pigeon_flight_remove(id)
	var/list/flights = pigeon_flights()
	for (var/i = flights.len, i >= 1, i--)
		var/list/flight = flights[i]
		if (flight["id"] == id)
			flights.Cut(i, i + 1)
			return TRUE
	return FALSE

// ---------------------------------------------------------------- landing

/// Returns where a bird lands: its loft, clear ground beside it, or the usual arrival point.
/proc/pigeon_flight_landing(list/P, incoming)
	var/list/bird = P["bird"]
	var/list/home = bird[4]
	var/list/at = P["at"]
	var/turf/T = incoming ? locate(home[3], home[4], home[5]) : locate(at[1], at[2], at[3])
	if (!T)
		return region_travel_arrival_turf() || locate(1, 1, 1)
	if (pigeon_post_open_ground(T))
		return T
	for (var/distance in 1 to PIGEON_FLIGHT_LANDING)
		for (var/turf/N in orange(distance, T))
			if (pigeon_post_open_ground(N))
				return N
	return region_travel_arrival_turf() || T

// Called by orbit_freight_arrive for each payload.
/// Lands a pigeon and its letter. Returns TRUE when payload was a pigeon's flight.
/proc/pigeon_flight_arrive(payload, incoming)
	var/list/P = pigeon_flight_decode(payload)
	if (!P)
		return FALSE
	var/turf/T = pigeon_flight_landing(P, incoming)
	var/mob/living/simple_animal/pigeon/bird = region_edge_mount_build(P["bird"], T, TRUE)
	var/obj/item/letter = region_travel_make_generic(P["letter"], T)
	if (!letter)
		message_admins("Pigeon post: the letter [P["id"]] could not be rebuilt.")
		log_game("Pigeon post: the letter [P["id"]] could not be rebuilt: [copytext(payload, 1, 2000)]")
	if (bird)
		bird.visible_message(SPAN_NOTICE("A homing pigeon lands with a letter."))
	log_game("Pigeon post: [P["id"]] from [P["from"]] [incoming ? "landed" : "came back"] at [T.x],[T.y],[T.z].")
	return TRUE

/// Takes a departed bird out of a reloaded save. Returns TRUE when payload was a pigeon's flight.
/proc/pigeon_flight_replay_departure(payload)
	var/list/P = pigeon_flight_decode(payload)
	if (!P)
		return FALSE
	if (pigeon_flight_remove(P["id"]))
		log_game("Pigeon post: replayed the departure of [P["id"]].")
	return TRUE

#undef PIGEON_FLIGHT_RANGE
#undef PIGEON_FLIGHT_MINIMUM
#undef PIGEON_FLIGHT_PER_TILE
#undef PIGEON_FLIGHT_LETTER_MAX
#undef PIGEON_FLIGHT_PAYLOAD_MAX
#undef PIGEON_FLIGHT_MAX
#undef PIGEON_FLIGHT_LANDING
