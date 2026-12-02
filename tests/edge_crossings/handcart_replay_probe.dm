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
		handcart_replay_checks()
	catch(var/exception/e)
		handcart_replay_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = handcart_replay_failures, "runtime_error" = handcart_replay_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/handcart_replay_checks()
	var/turf/start = locate(4, 4, 1)
	var/turf/elsewhere = locate(10, 10, 1)
	var/mob/living/human/H = new(start)
	H.persistence_owner_ckey = "carter"
	H.real_name = "Ada Carter"
	H.age = 30
	var/obj/structure/closet/crate/cart/original = new(elsewhere)
	var/obj/item/weapon/material/kitchen/utensil/fork/load = new(original)
	var/checkpoint_id = original.region_cart_id
	handcart_replay_check(region_edge_bike_id_valid(checkpoint_id) && ("region_cart_id" in original.get_saved_vars()), "the cart already has a saved ID before its first trip")
	var/savefile/checkpoint = new("cart-checkpoint.sav")
	checkpoint["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/saved_ref = map_storage.BuildVarDirectory(checkpoint, original, 1)
	map_storage.clear_bookkeeping()
	original.forceMove(start)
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
	qdel(original)
	original = map_storage.Load_Entry(checkpoint, saved_ref, null, elsewhere)
	if (original)
		original.after_load()
		original.persistence_restore_finished()
	handcart_replay_check(original && original.region_cart_id == checkpoint_id, "the production save entry restores the same cart ID")
	if (!original) return
	load = locate(/obj/item/weapon/material/kitchen/utensil/fork) in original
	handcart_replay_check(load && original.loc == elsewhere, "the checkpoint restores its cargo and earlier location")
	var/obj/structure/closet/crate/cart/other = new(start)
	var/obj/item/weapon/material/kitchen/utensil/fork/other_load = new(other)
	var/obj/item/weapon/material/kitchen/utensil/fork/spare = new(original)
	var/list/legacy = P.Copy()
	legacy -= "cart_id"
	handcart_replay_check(region_travel_decode(json_encode(legacy)), "a legacy arrival still decodes")
	region_edge_replayed(H, legacy)
	handcart_replay_check(!QDELETED(other) && !QDELETED(original), "an unidentified legacy departure retires neither cart")
	var/other_id = other.region_cart_id
	other.region_cart_id = checkpoint_id
	region_edge_replayed(H, P)
	handcart_replay_check(!QDELETED(other) && !QDELETED(original), "two matches leave both carts alone")
	other.region_cart_id = other_id
	handcart_replay_check(P["cart_id"] == checkpoint_id, "the travel payload carries the checkpoint identity")
	region_edge_replayed(H, P)
	handcart_replay_check(!QDELETED(other) && other_load.loc == other && !QDELETED(other_load), "the neighbouring cart and its cargo survive")
	handcart_replay_check(QDELETED(original) && (QDELETED(load) != QDELETED(spare)), "the recorded cart leaves from its checkpoint position")
	var/obj/item/spared = QDELETED(spare) ? load : spare
	handcart_replay_check(spared.loc == elsewhere, "one extra matching cargo item stays on its checkpoint tile")
	region_edge_replayed(H, P)
	handcart_replay_check(!QDELETED(other) && !QDELETED(other_load), "repeating the departure never substitutes the bystander")
	var/obj/structure/closet/crate/arrival = region_edge_cart_build(P["cart"], elsewhere, P["cart_id"])
	handcart_replay_check(arrival && arrival.region_cart_id == checkpoint_id, "a rebuilt cart keeps its ID for its return trip")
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
