// Native food carrier probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/1713/food_carriers.dm and the
// carrier branch of food_decay_step() in reagent_containers/food.dm.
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
/obj/map_metadata/carrier_probe/New()
	map = src
var/carrier_failures = 0
var/carrier_runtime_error = FALSE
/proc/carrier_check(condition, label)
	if (!condition)
		carrier_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	carrier_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/carrier_probe
		initialize_chemical_reactions()
		for (var/turf/T in block(locate(1, 1, 1), locate(20, 20, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		carrier_keeping_checks()
		carrier_contents_checks()
		carrier_paper_bag_checks()
	catch(var/exception/e)
		carrier_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = carrier_failures, "runtime_error" = carrier_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/carrier_keeping_checks()
	var/turf/T = locate(2, 2, 1)
	var/obj/item/weapon/reagent_containers/food/snacks/meat/M = new(T)
	carrier_check(M.food_decay_step() == 600, "loose food on the ground ages at 600")
	var/obj/item/weapon/storage/backpack/B = new(T)
	M.forceMove(B)
	carrier_check(M.food_decay_step() == 300, "food in an ordinary backpack ages at 300")
	var/list/expected = list(
		/obj/item/weapon/storage/food_carrier/leaf_wrap = 250,
		/obj/item/weapon/storage/food_carrier/cloth_bundle = 250,
		/obj/item/weapon/storage/food_carrier/lunch_basket = 250,
		/obj/item/weapon/storage/food_carrier/bento = 200,
		/obj/item/weapon/storage/food_carrier/tiffin = 200,
		/obj/item/weapon/storage/food_carrier/paper_bag = 275,
		/obj/item/weapon/storage/food_carrier/lunch_pail = 200,
		/obj/item/weapon/storage/food_carrier/plastic_box = 150,
		/obj/item/weapon/storage/food_carrier/cooler_bag = 125,
		/obj/item/weapon/storage/ww2/slunch = 200)
	for (var/path in expected)
		var/obj/item/weapon/storage/C = new path(T)
		M.forceMove(C)
		carrier_check(M.decay_step == expected[path] && M.food_decay_step() == expected[path], "food in [C.name] ages at [expected[path]]")
		M.forceMove(T)
		qdel(C)
	var/obj/item/weapon/storage/food_carrier/bento/BB = new(T)
	M.forceMove(BB)
	var/before = M.food_age()
	M.decay_since -= 6000 // ten FOOD_DECAY_MINUTEs (file-local define)
	var/after = M.food_age()
	carrier_check(after - before == 2000, "ten minutes in a bento add 2000 age (got [after - before])")
	qdel(M)
	qdel(B)
	qdel(BB)

// What a carrier accepts (can_hold) is covered by test_food_carriers.py: type-level
// list vars come back empty in this harness for every storage, messkits included.
/proc/carrier_contents_checks()
	var/turf/T = locate(4, 4, 1)
	var/obj/item/weapon/storage/food_carrier/bento/BB = new(T)
	var/obj/item/weapon/reagent_containers/food/snacks/meat/M = new(T)
	carrier_check(BB.can_be_inserted(M, TRUE), "a bento takes food")
	qdel(BB)
	qdel(M)

/proc/carrier_paper_bag_checks()
	var/turf/T = locate(6, 6, 1)
	var/obj/item/weapon/storage/food_carrier/paper_bag/P = new(T)
	P.uses_left = 2
	var/obj/item/weapon/reagent_containers/food/snacks/meat/M1 = new(T)
	var/obj/item/weapon/reagent_containers/food/snacks/meat/M2 = new(T)
	P.handle_item_insertion(M1, TRUE)
	carrier_check(!QDELETED(P) && M1.loc == P, "the bag holds food while it has uses left")
	P.handle_item_insertion(M2, TRUE)
	carrier_check(QDELETED(P), "the bag tears on its last use")
	carrier_check(M1.loc == T && M2.loc == T, "a torn bag spills its food on the ground")

// Hold the air at a mild 20 C so the checks see each place's own step
// (food_temperature.dm scales it by temperature).
/obj/item/weapon/reagent_containers/food/food_keeping_temperature()
	return 20
