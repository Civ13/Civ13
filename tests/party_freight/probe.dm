// Party freight: safe house depots and party trains take goods off the map as
// records in a saved field and rebuild them on recall.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/party_freight_probe/New()
	return
/mob/living/human/party_freight_probe/New()
	return
/datum/transfer_bridge/safehouse_freight_probe
	var/obj/structure/safehouse_depot/holding
	var/obj/structure/safehouse_depot/other_post
	var/mob/living/human/hauler
	var/shipment_text
	var/response = "refuse"
	var/requests = 0
	var/dispatches = 0
	var/list/received_payloads

/datum/transfer_bridge/safehouse_freight_probe/request(path, list/body, list/http_meta)
	if (path == "/freight/safehouse/dispatch")
		dispatches++
		freight_check(body["effect_id"] == "fixture:remove" && !(shipment_text in holding.freight), "the depot confirms dispatch only after removing the local shipment")
		return null // The depot does not need the dispatch reply to finish the action.
	if (path != "/escrow")
		CRASH("unexpected fixture request [path]")
	requests++
	freight_check(!body["fast"], "the depot asks for a tentative receipt before dispatch")
	sleep(1)
	freight_check(!holding.recall_shipment(other_post, shipment_text, "ckey:forwardprobe", hauler), "a different depot cannot recall freight while the relay is answering")
	if (response == "interrupt")
		throw EXCEPTION("fixture interrupted before recording the departure")
	if (response == "refuse")
		return list("ok" = FALSE, "error" = "fixture could not record the departure")
	received_payloads = body["payloads"]
	return list("ok" = TRUE, "result" = list("effect_id" = "fixture:remove"))

var/freight_failures = 0
var/freight_runtime_error = FALSE
/proc/freight_check(condition, label)
	if (!condition)
		freight_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	freight_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/freight_count(atom/A, path)
	. = 0
	for (var/obj/item/I in A)
		if (istype(I, path))
			.++

/proc/freight_amount(atom/A, path)
	. = 0
	for (var/obj/item/stack/S in A)
		if (S.type == path)
			. += S.amount

/proc/freight_checks()
	if (!research_nodes.len)
		build_research_tree()
	freight_check(get_recipe_node_req("/obj/structure/safehouse_depot") == "carts", "Carts research gates the safe house depot (got [get_recipe_node_req("/obj/structure/safehouse_depot")])")
	freight_check(!safehouse_depot_build_allowed(), "A safe house depot cannot be built outside the extraction game mode")
	var/mob/living/human/party_freight_probe/H = new(locate(5, 5, 1))
	H.persistence_owner_ckey = "probeplayer"
	var/party = party_train_party_of(H)
	freight_check(party == "ckey:probeplayer", "a player without a faction is their own party (got [party])")

	// A crate of mixed goods goes to the safe house as one shipment.
	var/obj/structure/safehouse_depot/depot = new(locate(4, 4, 1))
	freight_check("freight" in depot.get_saved_vars(), "the depot's freight is a saved field")
	var/obj/structure/closet/crate/rations/fruits/crate = new(locate(5, 4, 1))
	for (var/obj/item/I in crate.contents.Copy())
		qdel(I)
	new /obj/item/stack/material/wood(crate, 30)
	new /obj/item/stack/material/steel(crate, 12)
	new /obj/item/stack/ore/iron(crate, 7)
	new /obj/item/clothing/shoes/leather(crate)
	new /obj/item/weapon/reagent_containers/food/snacks/hardtack(crate)
	new /obj/item/weapon/crowbar(crate)
	if (crate.opened)
		crate.close()
	freight_check(crate in party_freight_crates(depot), "a closed crate next to the depot can be shipped")

	// Something without a record kind refuses the whole crate and nothing goes.
	var/obj/item/weapon/paper/note = new(crate)
	note.info = "a letter"
	var/refused = party_freight_pack(crate, party, H)
	freight_check(copytext(refused, 1, 2) == "!" && findtext(refused, note.name) && !QDELETED(crate) && crate.contents.len == 7, "a crate holding a letter is refused whole ([refused])")
	qdel(note)

	var/text = party_freight_pack(crate, party, H)
	freight_check(istext(text) && copytext(text, 1, 2) != "!", "the crate is packed ([copytext(text, 1, 60)])")
	freight_check(QDELETED(crate) && !freight_count(locate(5, 4, 1), /obj/item), "the crate and its goods leave the map")
	depot.freight += text
	var/list/shipment = party_freight_shipment(text)
	freight_check(shipment && shipment["party"] == party && shipment["crate"] == "/obj/structure/closet/crate/rations/fruits" && length(shipment["items"]) == 6, "the shipment records the party, the crate and six items")
	var/list/held = safehouse_shipments(party)
	freight_check(held.len == 1 && held[text] == depot, "the safe house lists the shipment")

	// A second depot in the land opens onto the same safe house; others' goods stay hidden.
	var/obj/structure/safehouse_depot/other_depot = new(locate(15, 15, 1))
	var/obj/item/stack/material/wood/outsider_wood = new(null, 5)
	var/outsider_text = party_freight_pack(outsider_wood, "civ:local:Rivals", null)
	other_depot.freight += outsider_text
	freight_check(safehouse_shipments(party).len == 1 && safehouse_shipments("civ:local:Rivals").len == 1, "each party sees only its own shipments in every depot")

	// Tampered records are not rebuilt.
	var/tampered = replacetext(text, "\"amount\":30", "\"amount\":5000")
	freight_check(tampered != text && !party_freight_shipment(tampered), "a record with an impossible stack is refused")

	// The saved field alone rebuilds the shipment in a reloaded depot.
	var/list/saved = depot.freight.Copy()
	qdel(depot)
	var/obj/structure/safehouse_depot/reloaded = new(locate(4, 4, 1))
	reloaded.freight = saved
	reloaded.after_load()
	freight_check(safehouse_shipments(party).len == 1, "a depot rebuilt from its saved field still holds the shipment")
	var/list/built = party_freight_recall(other_depot, reloaded.freight, text, party, H)
	var/turf/feet = get_turf(H)
	var/obj/structure/closet/crate/rations/fruits/back = locate() in feet
	freight_check(istype(back) && !back.opened && built && built.len == 6, "the crate comes back closed beside the player with six items")
	if (istype(back))
		freight_check(freight_amount(back, /obj/item/stack/material/wood) == 30 && freight_amount(back, /obj/item/stack/material/steel) == 12 && freight_amount(back, /obj/item/stack/ore/iron) == 7, "stacks come back with their amounts")
		freight_check(freight_count(back, /obj/item/clothing/shoes/leather) == 1 && freight_count(back, /obj/item/weapon/reagent_containers/food/snacks/hardtack) == 1 && freight_count(back, /obj/item/weapon/crowbar) == 1, "clothing, food and tools come back")
		freight_check(back.contents.len == 6, "a stocked crate kind brings back only the shipped goods ([back.contents.len] items)")
		var/unsaved = 0
		for (var/obj/O in vehicle_storage_objects(back.contents.Copy()))
			if (!O.should_save)
				unsaved++
		freight_check(!unsaved, "every recalled item is saved with the map again")
	freight_check(!safehouse_shipments(party).len && !reloaded.freight.len, "a recalled shipment leaves the safe house")
	freight_check(!party_freight_recall(reloaded, reloaded.freight, text, party, H), "a shipment cannot be recalled twice")
	freight_check(!party_freight_recall(other_depot, other_depot.freight, outsider_text, party, H) && other_depot.freight.len == 1, "a player cannot recall another party's shipment")

	// A held item ships alone; a party train carries its own freight.
	var/obj/structure/region_gate/railway_station/office = new(locate(10, 10, 1))
	freight_check(findtext(office.map_storage_saved_vars, "freight"), "the railway office saves its freight")
	office.party = "civ:local:Haulers"
	var/obj/item/clothing/shoes/leather/boots = new(null)
	var/train_text = party_freight_pack(boots, office.party, null)
	office.freight += train_text
	freight_check(QDELETED(boots) && party_freight_names(office.freight, office.party).len == 1, "boots are loaded onto the train")
	party_train_rename_faction("Haulers", "Freighters")
	freight_check(office.party == "civ:local:Freighters" && party_freight_names(office.freight, "civ:local:Freighters").len == 1 && !party_freight_names(office.freight, "civ:local:Haulers").len, "a renamed faction keeps its train freight")
	party_freight_rename("civ:local:Rivals", "civ:local:Others")
	freight_check(safehouse_shipments("civ:local:Others").len == 1, "a renamed faction keeps its safe house")

// Forwarding to another land (safehouse_forwarding.dm), without a real agent.
/proc/freight_forward_checks()
	var/was_enabled = shard_group.enabled
	var/was_region = shard_group.region
	var/list/was_peers = shard_group.peers
	shard_group.enabled = TRUE
	shard_group.region = "alpha"
	shard_group.peers = list("beta" = list("name" = "Beta Land"), "gamma" = list("name" = "Gamma Land"), "orbit" = list("name" = "Orbit"))
	land_stages = list("alpha" = list("colonies" = list()), "beta" = list("colonies" = list(list("parent" = "civ:alpha:Ash", "name" = "New Ash", "members" = 3, "paused" = FALSE))), "gamma" = list("colonies" = list()))
	var/list/solo = safehouse_forward_destinations("ckey:probeplayer")
	freight_check(solo.len == 2 && solo["beta"] == "ckey:probeplayer" && solo["gamma"] == "ckey:probeplayer", "a player alone can forward to every other land (got [json_encode(solo)])")
	var/list/ash = safehouse_forward_destinations("civ:alpha:Ash")
	freight_check(ash.len == 1 && ash["beta"] == "civ:beta:New Ash", "a faction forwards only to its colonies' lands, under the colony's name (got [json_encode(ash)])")
	var/list/home = safehouse_forward_destinations("civ:gamma:Gorse")
	freight_check(home.len == 1 && home["gamma"] == "civ:gamma:Gorse", "a colony's members forward to the faction's home land (got [json_encode(home)])")

	var/obj/structure/safehouse_depot/depot = new(locate(12, 12, 1))
	var/obj/item/stack/material/wood/W = new(null, 5)
	var/text = party_freight_pack(W, "civ:alpha:Ash", null)
	var/list/shipment = party_freight_shipment(text)
	var/payload = safehouse_forward_payload(text, "civ:beta:New Ash", shipment)
	var/list/P = safehouse_forward_decode(payload)
	freight_check(P && P["party"] == "civ:beta:New Ash" && orbit_freight_payloads(list(payload)), "a forward payload decodes and counts as freight")
	var/odd = json_encode(list("v" = 1, "kind" = "freight", "route" = "safehouse", "id" = "someone-else", "party" = "civ:beta:New Ash", "from" = "alpha", "shipment" = text))
	freight_check(!safehouse_forward_decode(odd), "a payload whose id does not match its shipment is refused")
	freight_check(!orbit_freight_decode(payload) && !safehouse_forward_decode(orbit_freight_payload("x", "ckey:probeplayer", locate(1, 1, 1), list(list("/obj/item/stack/material/wood", 1)), null)), "freighter and safe house payloads never decode as each other")
	orbit_freight_arrive(list(payload), TRUE)
	var/list/arrived = safehouse_shipments("civ:beta:New Ash")
	freight_check(arrived.len == 1 && party_freight_shipment(arrived[1])["id"] == shipment["id"], "an arriving shipment is stored under the party as this land knows it")
	safehouse_forward_replay_departure(payload)
	freight_check(!safehouse_shipments("civ:beta:New Ash").len, "a replayed departure takes the shipment out again by its id")
	orbit_freight_arrive(list(payload), FALSE)
	freight_check(safehouse_shipments("civ:alpha:Ash").len == 1, "a refused shipment comes back under the party it left with")
	safehouse_forward_replay_departure(payload)
	qdel(depot)
	freight_forward_retry_checks()
	shard_group.enabled = was_enabled
	shard_group.region = was_region
	shard_group.peers = was_peers
	land_stages = list()

/proc/freight_forward_retry_checks()
	var/party = "ckey:forwardprobe"
	var/obj/structure/safehouse_depot/source = new(locate(8, 12, 1))
	var/obj/structure/safehouse_depot/holding = new(locate(12, 12, 1))
	var/obj/structure/safehouse_depot/other_post = new(locate(15, 12, 1))
	var/mob/living/human/party_freight_probe/H = new(locate(15, 13, 1))
	H.persistence_owner_ckey = "forwardprobe"
	var/obj/item/stack/material/wood/W = new(null, 5)
	var/text = party_freight_pack(W, party, null)
	var/list/shipment = party_freight_shipment(text)
	holding.freight += text
	var/saved_freight = json_encode(holding.freight)
	var/datum/transfer_bridge/safehouse_freight_probe/relay = new
	relay.port = 1 // request() is the local fixture above, with no network access.
	relay.token = "fixture"
	relay.ledger_base = 0
	relay.holding = holding
	relay.other_post = other_post
	relay.hauler = H
	relay.shipment_text = text

	freight_check(!source.forward_shipment(holding, text, "beta", party, shipment, relay), "a relay that does not accept the forward reports failure")
	freight_check(!source.busy && !holding.busy && holding.freight.Find(text), "an unsuccessful attempt releases both depots and keeps the shipment for a retry")
	relay.response = "interrupt"
	freight_check(!source.forward_shipment(holding, text, "beta", party, shipment, relay), "an interruption before the relay recorded the forward reports failure")
	freight_check(!source.busy && !holding.busy && holding.freight.Find(text), "interruption clears both reservations without removing the freight")
	relay.response = "accept"
	freight_check(source.forward_shipment(holding, text, "beta", party, shipment, relay), "the same shipment can be forwarded after the unsuccessful attempt")
	freight_check(relay.requests == 3 && !holding.freight.Find(text) && !source.busy && !holding.busy, "a successful retry removes the source shipment and releases both depots")
	freight_check(relay.dispatches == 1, "only the successful debit asks for dispatch, even without a reply")
	freight_check(!freight_amount(get_turf(H), /obj/item/stack/material/wood), "no local cargo was unpacked during the attempts")

	// Load the source's prior freight and replay the accepted debit. Then
	// exercise the independent credit replay at a freshly loaded destination.
	holding.freight = json_decode(saved_freight)
	holding.after_load()
	relay.applied = list()
	relay.replay(list(list("effect_id" = "fixture:remove", "kind" = "remove", "payloads" = relay.received_payloads)))
	freight_check(!safehouse_shipments(party).len, "an older depot snapshot loses the same shipment once on debit replay")
	var/list/credit = list(list("effect_id" = "fixture:credit", "kind" = "credit", "payloads" = relay.received_payloads))
	relay.replay(credit)
	relay.replay(credit)
	var/list/delivered = safehouse_shipments(party)
	var/landed_text = delivered.len ? delivered[1] : null
	var/obj/structure/safehouse_depot/landed = landed_text ? delivered[landed_text] : null
	if (landed)
		landed.recall_shipment(other_post, landed_text, party, H)
	freight_check(freight_amount(get_turf(H), /obj/item/stack/material/wood) == 5 && !safehouse_shipments(party).len, "replayed credit yields exactly one original shipment on recall")

/datum/transfer_bridge/freight_credit_probe
	var/list/journaled_credit
	var/list/credit_payloads
	var/imports = 0
	var/saw_applied = FALSE
	var/advance_save = FALSE

/datum/transfer_bridge/freight_credit_probe/request(path, list/body, list/http_meta)
	if (path == "/import")
		imports++
		journaled_credit = list("effect_id" = "credit-fixture:credit", "kind" = "credit", "payloads" = credit_payloads)
		return null // The relay recorded the credit, but the reply never arrived.
	if (path != "/status")
		CRASH("unexpected freight credit request [path]")
	var/list/known = body?["freight_applied"]
	if (islist(known) && ("credit-fixture:credit" in known))
		saw_applied = TRUE
	if (advance_save)
		// The saved world has the shipment, so its acknowledgment forgets the
		// applied id while an older poll response is still on the way back.
		ledger_base++
		applied -= "credit-fixture:credit"
	var/list/state = list("active" = list(), "pending_transfers" = list(), "pending_kinds" = list())
	if (!journaled_credit)
		state["active"] = list(list("transfer_id" = "credit-fixture", "direction" = "in"))
		state["pending_transfers"] = list("credit-fixture")
		state["pending_kinds"] = list("credit-fixture" = list("freight"))
	else
		state["freight_credit"] = journaled_credit
	return list("ok" = TRUE, "result" = state)

/proc/freight_credit_recovery_checks()
	var/party = "ckey:creditprobe"
	var/obj/item/stack/material/wood/W = new(null, 7)
	var/text = party_freight_pack(W, party, null)
	var/datum/transfer_bridge/freight_credit_probe/relay = new
	relay.port = 1 // The fixture overrides request() without opening a listener.
	relay.token = "fixture"
	relay.ledger_base = 0
	relay.credit_payloads = list(safehouse_forward_payload(text, party, party_freight_shipment(text)))
	relay.poll_once()
	freight_check(relay.imports == 1 && !safehouse_shipments(party).len, "a lost credit reply does not unpack the cargo yet")
	relay.poll_once()
	var/list/held = safehouse_shipments(party)
	freight_check(held.len == 1 && ("credit-fixture:credit" in relay.applied), "ordinary polling recovers the unseen freight credit")
	relay.poll_once()
	freight_check(relay.saw_applied && relay.imports == 1, "later polls report the applied credit without importing it again")
	relay.advance_save = TRUE
	relay.poll_once()
	var/arrived = held.len ? held[1] : null
	var/obj/structure/safehouse_depot/D = arrived ? held[arrived] : null
	var/mob/living/human/party_freight_probe/H = new(locate(17, 17, 1))
	if (D)
		party_freight_recall(D, D.freight, arrived, party, H)
	freight_check(freight_amount(get_turf(H), /obj/item/stack/material/wood) == 7 && !safehouse_shipments(party).len, "duplicate and pre-save poll replies do not create another shipment")

/proc/freight_run()
	try
		freight_checks()
		freight_forward_checks()
		freight_credit_recovery_checks()
	catch(var/exception/e)
		freight_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = freight_failures, "runtime_error" = freight_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/party_freight_probe
		freight_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		freight_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		freight_run()
