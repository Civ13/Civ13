// Pack food normally, then exercise the production expiration callback.
/world
	hub = ""
	visibility = 0
	maxx = 12
	maxy = 10
	maxz = 1
	fps = 20
	turf = /turf/floor/plating
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/can_expiry_probe/New()
	map = src

var/can_expiry_failures = 0
var/can_expiry_runtime_error = FALSE

/world/Error(exception/e)
	can_expiry_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/can_expiry_check(condition, label)
	if (!condition)
		can_expiry_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/can_expiry_pack(obj/item/weapon/can/can, mob/living/human/cook)
	var/obj/item/weapon/reagent_containers/food/snacks/grown/tomato/tomato = new
	cook.put_in_r_hand(tomato)
	can.attackby(tomato, cook)
	return tomato

/proc/can_expiry_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	new /obj/map_metadata/can_expiry_probe
	initialize_chemical_reactions()

	var/turf/site = locate(4, 4, 1)
	var/mob/living/human/cook = new(site)
	cook.stat = CONSCIOUS
	cook.hand = 0
	var/obj/item/weapon/can/small/packed = new(site)
	var/obj/item/weapon/reagent_containers/food/snacks/grown/tomato/first = can_expiry_pack(packed, cook)
	var/obj/item/weapon/reagent_containers/food/snacks/grown/tomato/expired = can_expiry_pack(packed, cook)
	var/obj/item/weapon/reagent_containers/food/snacks/grown/tomato/last = can_expiry_pack(packed, cook)
	can_expiry_check(first.loc == packed && expired.loc == packed && last.loc == packed && packed.stored.len == 3, "three real pack actions fill the small can")
	expired.expire_food()
	can_expiry_check(QDELETED(expired) && (first in packed.stored) && (last in packed.stored) && packed.stored.len == 2, "expiry releases one slot and the two other servings stay registered")
	var/obj/item/weapon/reagent_containers/food/snacks/grown/tomato/fresh = can_expiry_pack(packed, cook)
	can_expiry_check(fresh.loc == packed && fresh in packed.stored, "the normal packing action can use the freed slot")
	if (fresh.loc == cook)
		cook.drop_from_inventory(fresh)

	var/obj/item/weapon/can/solo = new(site)
	var/obj/item/weapon/reagent_containers/food/snacks/grown/tomato/only = can_expiry_pack(solo, cook)
	can_expiry_check(only.loc == solo && solo.stored.len == 1, "the second can holds one serving before expiry")
	only.expire_food()
	can_expiry_check(QDELETED(only) && !solo.stored.len && solo.icon_state == "can_empty" && solo.name == "empty can", "the last expiry restores the open can's empty state")

	var/obj/item/weapon/reagent_containers/food/snacks/grown/tomato/loose = new(site)
	loose.expire_food()
	can_expiry_check(QDELETED(loose), "loose food still expires normally")

/world/New()
	OpenPort("none")
	can_expiry_check(!world.port, "fixture has no listening port")
	try
		can_expiry_run()
	catch (var/exception/e)
		can_expiry_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = can_expiry_failures, "runtime_error" = can_expiry_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
