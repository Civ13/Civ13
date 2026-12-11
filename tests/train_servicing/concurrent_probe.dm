// Check that simultaneous rail-car work preserves supplies and controls.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/rail_service_probe/New()
	map = src

var/rail_service_checks = 0
var/rail_service_failures = 0
var/rail_service_runtime = FALSE

/proc/rail_service_check(condition, label)
	rail_service_checks++
	if (!condition)
		rail_service_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	rail_service_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		GLOB.dir_set_event = new
		movementMachine = new
		new /obj/map_metadata/rail_service_probe
		rail_service_cases()
	catch(var/exception/e)
		rail_service_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = rail_service_checks, "failures" = rail_service_failures, "runtime_error" = rail_service_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/rail_service_cases()
	var/turf/site = locate(4, 4, 1)
	var/obj/structure/trains/car = new(site)
	var/mob/living/human/first = new(locate(4, 3, 1))
	var/mob/living/human/second = new(locate(3, 4, 1))
	var/obj/item/weapon/reagent_containers/glass/bucket/first_oil = new(get_turf(first))
	var/obj/item/weapon/reagent_containers/glass/bucket/second_oil = new(get_turf(second))
	first_oil.reagents.add_reagent("fat_oil", 10)
	second_oil.reagents.add_reagent("fat_oil", 10)
	car.axle_oil = 5
	rail_service_check(first.put_in_active_hand(first_oil) && second.put_in_active_hand(second_oil), "both mechanics hold open buckets with enough oil")
	spawn(5)
		rail_service_check(!first.may_do_after, "the second mechanic starts while the first is oiling")
		car.attackby(second_oil, second)
	car.attackby(first_oil, first)
	sleep(15)
	rail_service_check(car.axle_oil == 600 && first_oil.reagents.get_reagent_amount("fat_oil") == 5, "the first mechanic pays exactly five units to fill the axle boxes")
	rail_service_check(second_oil.reagents.get_reagent_amount("fat_oil") == 10, "the second mechanic keeps the oil after the boxes have filled")
	first.drop_from_inventory(first_oil)
	second.drop_from_inventory(second_oil)

	var/obj/item/train_brake_shoes/first_shoes = new(get_turf(first))
	var/obj/item/train_brake_shoes/second_shoes = new(get_turf(second))
	car.brake_shoes = 10
	car.handbrake = FALSE
	rail_service_check(first.put_in_active_hand(first_shoes) && second.put_in_active_hand(second_shoes), "both mechanics hold new brake shoes")
	spawn(5)
		rail_service_check(!first.may_do_after, "the second mechanic starts while the first is changing shoes")
		car.attackby(second_shoes, second)
	car.attackby(first_shoes, first)
	sleep(15)
	rail_service_check(car.brake_shoes == 300 && QDELETED(first_shoes) && !first.get_active_hand(), "the first set of shoes fits normally")
	rail_service_check(!QDELETED(second_shoes) && second.get_active_hand() == second_shoes, "the second set is not used up once the shoes are sound")
	if (!QDELETED(second_shoes))
		second.drop_from_inventory(second_shoes)

	var/obj/item/train_brake_shoes/protected_shoes = new(get_turf(second))
	protected_shoes.nodrop = TRUE
	car.brake_shoes = 15
	rail_service_check(second.put_in_active_hand(protected_shoes), "the protected set starts in the mechanic's hand")
	car.attackby(protected_shoes, second)
	rail_service_check(car.brake_shoes == 15 && !QDELETED(protected_shoes) && second.get_active_hand() == protected_shoes, "shoes that cannot leave the hand cannot be fitted")

	// A guard can wind a brake wheel during another person's wrench action.
	var/turf/deck = locate(6, 6, 1)
	var/obj/structure/trains/platform/wagon = new(deck)
	var/obj/structure/train_brake_wheel/wheel = new(deck)
	first.forceMove(deck)
	second.forceMove(get_step(deck, WEST))
	second.swap_hand()
	var/obj/item/weapon/wrench/wrench = new(deck)
	rail_service_check(first.put_in_active_hand(wrench) && !second.get_active_hand() && wheel.brake_car() == wagon && !wagon.handbrake, "the wheel starts bolted to an unbraked wagon")
	spawn(10)
		wheel.attack_hand(second)
		rail_service_check(!first.may_do_after && wagon.handbrake, "the guard winds the brake on during the wrench action")
	wheel.attackby(wrench, first)
	rail_service_check(wagon.handbrake && wheel.anchored && wheel.brake_car() == wagon, "the brake wheel stays bolted down while the brake is on")
