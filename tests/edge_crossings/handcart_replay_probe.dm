// Isolated checkpoint replay through the production edge gate.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/edge_crossings/handcart_replay_probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/handcart_replay_probe/New()
	return
var/handcart_replay_failures = 0
var/handcart_replay_runtime_error = FALSE
/proc/handcart_replay_check(condition, label)
	if (!condition)
		handcart_replay_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	handcart_replay_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/handcart_replay_probe
		Master.start_timer_loop()
		handcart_replay_checks(TRUE)
		handcart_replay_checks(FALSE)
	catch(var/exception/e)
		handcart_replay_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = handcart_replay_failures, "runtime_error" = handcart_replay_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/handcart_replay_checks(body_present)
	var/turf/start = locate(4, body_present ? 4 : 9, 1)
	var/turf/elsewhere = locate(10, body_present ? 10 : 4, 1)
	var/obj/structure/closet/crate/cart/original = new(elsewhere)
	var/obj/item/weapon/material/kitchen/utensil/fork/load = new(original)
	var/obj/item/weapon/material/kitchen/utensil/fork/spare = new(original)
	var/checkpoint_id = original.region_cart_id
	handcart_replay_check(region_edge_bike_id_valid(checkpoint_id) && ("region_cart_id" in original.get_saved_vars()), "the cart already has a saved ID before its first trip")
	var/savefile/checkpoint = new("cart-checkpoint-[body_present].sav")
	checkpoint["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/saved_ref = map_storage.BuildVarDirectory(checkpoint, original, 1)
	map_storage.clear_bookkeeping()
	var/load_id = load.region_cart_cargo_id
	var/spare_id = spare.region_cart_cargo_id
	handcart_replay_check(region_edge_bike_id_valid(load_id) && region_edge_bike_id_valid(spare_id) && spare_id != load_id, "the checkpoint assigns two identical tools different IDs")
	spare.forceMove(elsewhere)
	original.forceMove(start)
	var/checkpoint_health = load.health
	var/pristine = json_encode(region_travel_worn_entry(load))
	load.health = max(1, load.health - 3)
	handcart_replay_check(load.health < checkpoint_health && json_encode(region_travel_worn_entry(load)) != pristine, "the traveller packs the same tool after its condition changed")
	var/mob/living/human/H = new(start)
	H.persistence_owner_ckey = body_present ? "carter" : "latecarter"
	H.real_name = "Ada Carter"
	H.age = 30
	var/obj/structure/region_gate/land_edge/gate = new(start)
	gate.crossing = list("east", 0.5, "beta")
	H.pulling = original
	original.pulledby = H
	var/list/packed = gate.travel_extra(H)
	var/list/P = region_travel_decode(H.region_travel_payload(list(), extra = packed))
	handcart_replay_check(P && P["cart"] && original.loc == gate, "the gate captures the actual loaded cart")
	if (!P || !P["cart"]) return
	// The checkpoint predates the walk to the edge. The traveller stands
	// beside somebody else's cart; their own cart is at its earlier position.
	gate.release_cart()
	qdel(load)
	qdel(spare)
	qdel(original)
	original = map_storage.Load_Entry(checkpoint, saved_ref, null, elsewhere)
	if (original)
		original.after_load()
		original.persistence_restore_finished()
	handcart_replay_check(original && original.region_cart_id == checkpoint_id, "the production save entry restores the same cart ID")
	if (!original) return
	load = null
	spare = null
	for (var/obj/item/weapon/material/kitchen/utensil/fork/F in original)
		if (F.region_cart_cargo_id == load_id)
			load = F
		if (F.region_cart_cargo_id == spare_id)
			spare = F
	handcart_replay_check(load && spare && load.health == checkpoint_health && original.loc == elsewhere, "the checkpoint restores both tools, their IDs and the earlier condition")
	if (!load || !spare) return
	var/obj/structure/closet/crate/cart/other = new(start)
	var/obj/item/weapon/material/kitchen/utensil/fork/other_load = new(other)
	var/list/legacy = P.Copy()
	legacy -= "cart_id"
	legacy -= "cart_cargo_ids"
	handcart_replay_check(region_travel_decode(json_encode(legacy)), "a legacy arrival still decodes")
	region_edge_replayed(H, legacy)
	handcart_replay_check(!QDELETED(other) && !QDELETED(original), "an unidentified legacy departure retires neither cart")
	var/other_id = other.region_cart_id
	other.region_cart_id = checkpoint_id
	region_edge_replayed(H, P)
	handcart_replay_check(!QDELETED(other) && !QDELETED(original), "two matches leave both carts alone")
	other.region_cart_id = other_id
	handcart_replay_check(P["cart_id"] == checkpoint_id, "the travel payload carries the checkpoint identity")
	if (!body_present)
		// This checkpoint predates the traveller. Someone else's pull must still win.
		qdel(H)
		var/mob/living/human/bystander = new(elsewhere)
		bystander.persistence_owner_ckey = "neighbour"
		original.pulledby = bystander
		region_travel_replay_departure(list(json_encode(P)))
		handcart_replay_check(!QDELETED(original) && !QDELETED(load) && !QDELETED(bystander), "another character pulling the saved cart keeps it")
		original.pulledby = null
	var/effect_id = "departure-[body_present]"
	var/list/journal = list(list("effect_id" = effect_id, "kind" = "remove", "payloads" = list(json_encode(P))))
	transfer_bridge.replay(journal)
	handcart_replay_check((effect_id in transfer_bridge.applied) && QDELETED(H), "the dispatcher applies the departure (traveller present: [body_present])")
	handcart_replay_check(!QDELETED(other) && other_load.loc == other && !QDELETED(other_load), "the neighbouring cart and its cargo survive")
	handcart_replay_check(QDELETED(original) && QDELETED(load) && !QDELETED(spare), "the recorded cart leaves from its checkpoint position")
	handcart_replay_check(!QDELETED(spare) && spare.loc == elsewhere, "one extra matching cargo item stays on its checkpoint tile")
	transfer_bridge.replay(journal)
	handcart_replay_check(!QDELETED(other) && !QDELETED(other_load), "repeating the departure never substitutes the bystander")
	var/obj/structure/closet/crate/arrival = region_edge_cart_build(P["cart"], elsewhere, P["cart_id"], P["cart_cargo_ids"])
	handcart_replay_check(arrival && arrival.region_cart_id == checkpoint_id, "a rebuilt cart keeps its ID for its return trip")
	var/obj/item/arrived_load = locate(/obj/item/weapon/material/kitchen/utensil/fork) in arrival
	handcart_replay_check(arrived_load && arrived_load.region_cart_cargo_id == P["cart_cargo_ids"][1], "the arrived tool keeps its distinct ID")
	var/obj/structure/closet/crate/travois/sled = new(start)
	sled.region_cart_id = null
	sled.persistence_restore_finished()
	handcart_replay_check(region_edge_bike_id_valid(sled.region_cart_id) && sled.region_cart_id != checkpoint_id, "legacy travois gain a distinct ID when restored")
	var/sled_id = sled.region_cart_id
	sled.persistence_restore_finished()
	handcart_replay_check(sled.region_cart_id == sled_id, "a saved travois ID survives restore completion")
	var/list/malformed = P.Copy()
	malformed["cart_id"] = "bad"
	handcart_replay_check(!region_travel_decode(json_encode(malformed)), "a malformed cart ID is rejected")
	malformed = P.Copy()
	malformed -= "cart"
	handcart_replay_check(!region_travel_decode(json_encode(malformed)), "a cart ID without a cart is rejected")
	malformed = P.Copy()
	malformed["cart_cargo_ids"] = list()
	handcart_replay_check(!region_travel_decode(json_encode(malformed)), "a mismatched cargo ID count is rejected")
	malformed = P.Copy()
	malformed -= "cart_id"
	handcart_replay_check(!region_travel_decode(json_encode(malformed)), "cargo IDs without a cart ID are rejected")
	var/list/record = P["cart"]
	var/list/entries = record[2]
	var/list/two_entries = list(record[1], list(entries[1], entries[1]))
	malformed = P.Copy()
	malformed["cart"] = two_entries
	malformed["cart_cargo_ids"] = list(load_id, load_id)
	handcart_replay_check(!region_travel_decode(json_encode(malformed)), "duplicate cargo IDs are rejected")
