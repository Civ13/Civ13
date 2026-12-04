// Forwarding safe house freight to another land (docs/party-freight.md,
// "Forwarding to another land"). A party's shipment leaves one land's safe
// house and lands in its safe house in another land of the group, where the
// party has a footing:
// - a player shipping alone: any land of the group;
// - a faction: its home land and every land where it has a colony.
// The shipment travels as one payload of kind "freight" with route
// "safehouse". The depot removes the shipment before asking the relay to send
// it. If the first reply is lost, retry the same shipment and land. A save
// confirms the removal if the dispatch request is lost. Arrivals still use
// the freight journal (orbit_freight.dm).
// Arriving, it is stored under the party as that land knows it (the colony's
// local name, or the same player). With no depot in that land it is unpacked
// at the usual arrival point instead, so nothing is lost; a refused delivery
// comes back the same way.
// Nothing here sleeps except the player's own dialogs.

#define SAFEHOUSE_FORWARD_TEXT 200000 // characters of shipment one payload may carry
#define SAFEHOUSE_FORWARD_PAYLOAD 210000

// The identity a party travels as: a colony's members as their parent faction.
/proc/safehouse_forward_owner(mob/living/human/H)
	if (!istype(H))
		return null
	if (H.civilization && H.civilization != "none")
		return colony_faction_id(H)
	return party_train_party_of(H)

// Land id = the party id the shipment is stored under there, for every other
// land of the group this party has a footing in.
/proc/safehouse_forward_destinations(owner)
	. = list()
	if (!shard_group.enabled || !party_train_valid_party(owner) || !islist(land_stages))
		return
	for (var/land in land_stages)
		if (land == shard_group.region || !(land in shard_group.peers))
			continue
		if (findtext(owner, "ckey:") == 1)
			.[land] = owner
			continue
		if (copytext(owner, 5, findtext(owner, ":", 5)) == land)
			.[land] = owner
			continue
		var/list/entry = land_stages[land]
		for (var/list/colony in entry["colonies"])
			if (colony["parent"] == owner && !colony["paused"])
				.[land] = "civ:[land]:[colony["name"]]"
				break

/proc/safehouse_forward_land_name(land)
	var/list/peer = shard_group.peers[land]
	return islist(peer) && istext(peer["name"]) ? peer["name"] : land

/proc/safehouse_forward_payload(text, party, list/shipment)
	return json_encode(list("v" = 1, "kind" = "freight", "route" = "safehouse", "id" = shipment["id"], "party" = party, "from" = shard_group.region, "shipment" = text))

// The decoded payload, or null when it is not a well-formed safe house forward.
/proc/safehouse_forward_decode(payload)
	if (!istext(payload) || length(payload) > SAFEHOUSE_FORWARD_PAYLOAD || !findtextEx(payload, "\"route\":\"safehouse\""))
		return null
	var/list/P
	try
		P = json_decode(payload)
	catch
		return null
	if (!islist(P) || P["v"] != 1 || P["kind"] != "freight" || P["route"] != "safehouse")
		return null
	for (var/key in P)
		if (!(key in list("v", "kind", "route", "id", "party", "from", "shipment")))
			return null
	if (!istext(P["id"]) || !length(P["id"]) || length(P["id"]) > 64 || !party_train_valid_party(P["party"]))
		return null
	if (!isnull(P["from"]) && (!istext(P["from"]) || length(P["from"]) > 32))
		return null
	if (!istext(P["shipment"]) || length(P["shipment"]) > SAFEHOUSE_FORWARD_TEXT)
		return null
	var/list/shipment = party_freight_shipment(P["shipment"])
	if (!shipment || shipment["id"] != P["id"])
		return null
	return P

// Called by orbit_freight_arrive for each payload: TRUE when it was a safe
// house forward and has been handled here.
/proc/safehouse_forward_arrive(payload, incoming)
	var/list/P = safehouse_forward_decode(payload)
	if (!P)
		return FALSE
	var/list/shipment = party_freight_shipment(P["shipment"])
	// Arriving, it belongs to the party as this land knows it; coming back it
	// still names the party it left with.
	if (incoming)
		shipment["party"] = P["party"]
	var/text = json_encode(shipment)
	var/obj/structure/safehouse_depot/D = null
	for (var/obj/structure/safehouse_depot/candidate in safehouse_depots)
		if (!QDELETED(candidate))
			D = candidate
			break
	if (D)
		D.freight += text
		log_game("Party freight: [shipment["name"]] ([P["id"]]) [incoming ? "arrived from [P["from"]]" : "came back"] for [shipment["party"]] into the safe house.")
		return TRUE
	var/turf/T = region_travel_arrival_turf() || locate(1, 1, 1)
	party_freight_unpack(shipment, T)
	log_game("Party freight: [shipment["name"]] ([P["id"]]) [incoming ? "arrived" : "came back"] for [shipment["party"]] with no safe house depot here; unpacked at [T.x],[T.y],[T.z].")
	return TRUE

// A departure replayed after a reload: the save may still hold the shipment.
/proc/safehouse_forward_replay_departure(payload)
	var/list/P = safehouse_forward_decode(payload)
	if (!P)
		return FALSE
	for (var/obj/structure/safehouse_depot/D in safehouse_depots)
		for (var/text in D.freight.Copy())
			var/list/shipment = party_freight_shipment(text)
			if (shipment && shipment["id"] == P["id"])
				D.freight -= text
				log_game("Party freight: replayed the departure of [P["id"]].")
	return TRUE

// "Forward a shipment to another land" on a safe house depot.
/obj/structure/safehouse_depot/proc/forward_menu(datum/party_freight_menu/menu)
	if (!menu || menu.post != src || !menu.current())
		return
	var/mob/living/human/H = menu.user
	var/party = menu.party
	var/datum/transfer_bridge/bridge = transfer_bridge
	if (!bridge || !bridge.enabled())
		to_chat(H, SPAN_WARNING("The other lands cannot be reached from here."))
		return
	var/owner = safehouse_forward_owner(H)
	var/list/destinations = safehouse_forward_destinations(owner)
	if (!destinations.len)
		to_chat(H, SPAN_WARNING("Your party has no footing in another land to send freight to. A faction can send to its home land and to lands where it has a colony; a player alone can send anywhere in the wider world."))
		return
	var/list/held = safehouse_shipments(party)
	var/text = party_freight_pick(src, held, H, "Which shipment should be forwarded?", TRUE)
	var/obj/structure/safehouse_depot/D = text ? held[text] : null
	if (QDELETED(D) || !menu.current() || busy || party_freight_busy() || !(text in D.freight) || safehouse_forward_owner(H) != owner)
		return
	destinations = safehouse_forward_destinations(owner)
	var/list/rows = list()
	for (var/land in destinations)
		rows += list(picker_option("[safehouse_forward_land_name(land)] ([land])", "", /obj/structure/safehouse_depot, value = land))
	var/land = pick_option(H, "To which land's safe house?", name, rows)
	if (!land)
		return
	var/destination_party = destinations[land]
	if (!destination_party)
		return
	if (length(text) > SAFEHOUSE_FORWARD_TEXT)
		to_chat(H, SPAN_WARNING("That shipment is too large to forward. Recall it and ship it in smaller lots."))
		return
	// The dialogs slept: everything must still hold.
	destinations = safehouse_forward_destinations(owner)
	if (!menu.current() || busy || party_freight_busy() || QDELETED(D) || !(text in D.freight) || safehouse_forward_owner(H) != owner || destinations[land] != destination_party)
		return
	if (!bridge || transfer_bridge != bridge || !bridge.enabled())
		return
	var/list/shipment = party_freight_shipment(text)
	if (!shipment || shipment["party"] != party)
		return
	if (D.busy)
		to_chat(H, SPAN_WARNING("That depot is handling another shipment. Try again in a moment."))
		return
	if (!forward_shipment(D, text, land, destinations[land], shipment, bridge))
		to_chat(H, SPAN_WARNING("The other lands cannot be reached right now. Try again later."))
		return
	log_game("Party freight: [key_name(H)] forwarded [shipment["name"]] ([shipment["id"]]) for [party] to [land] as [destinations[land]].")
	to_chat(H, SPAN_NOTICE("[shipment["name"]] is queued for your safe house in [safehouse_forward_land_name(land)]."))

/// Holds both depots while the relay records a forward from the holding depot.
/obj/structure/safehouse_depot/proc/forward_shipment(obj/structure/safehouse_depot/D, text, land, destination_party, list/shipment, datum/transfer_bridge/bridge)
	if (busy || QDELETED(D) || D.busy || !(text in D.freight))
		return FALSE
	// All posts can recall this freight. Keep it at D, but unavailable for
	// recall or another forward until the relay answers and the debit is known.
	busy = TRUE
	D.busy = TRUE
	var/list/result
	try
		result = bridge.begin_escrow(land, list(safehouse_forward_payload(text, destination_party, shipment)))
	catch (var/exception/E)
		log_game("Party freight: forwarding [shipment["id"]] failed: [E].")
	if (!QDELETED(D))
		if (result)
			D.freight -= text
		D.busy = FALSE
	busy = FALSE
	if (result)
		safehouse_forward_dispatch(bridge, result["effect_id"])
	return !!result

/// Gives the relay permission to send a safe-house shipment already removed from the depot.
/proc/safehouse_forward_dispatch(datum/transfer_bridge/bridge, effect_id)
	set waitfor = FALSE
	// On a lost reply or an older relay, the recorded debit still goes out
	// when the next source save reaches the relay.
	bridge.request("/freight/safehouse/dispatch", list("effect_id" = effect_id))

#undef SAFEHOUSE_FORWARD_TEXT
#undef SAFEHOUSE_FORWARD_PAYLOAD
