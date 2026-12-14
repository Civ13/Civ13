// Native sealed food probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/1713/sealed_food.dm and the
// sealed pack branch of food_decay_step() in reagent_containers/food.dm.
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
/obj/map_metadata/sealed_probe/New()
	map = src
var/sealed_failures = 0
var/sealed_runtime_error = FALSE
/proc/sealed_check(condition, label)
	if (!condition)
		sealed_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sealed_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/sealed_probe
		sealed_keeping_checks()
		sealed_wax_checks()
		sealed_sealer_checks()
	catch(var/exception/e)
		sealed_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sealed_failures, "runtime_error" = sealed_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/sealed_keeping_checks()
	var/turf/T = locate(2, 2, 1)
	var/obj/item/weapon/reagent_containers/food/snacks/meat/M = new(T)
	var/obj/item/sealed_food/vacuum/V = new(T)
	V.seal_around(M)
	sealed_check(M.loc == V && M.food_decay_step() == 150, "vacuum-sealed food on the ground ages at 150, not 600 (got [M.food_decay_step()])")
	sealed_check(findtext(V.name, "vacuum-sealed") == 1, "the pack is named after its seal ([V.name])")
	var/obj/item/weapon/storage/backpack/B = new(T)
	V.forceMove(B)
	sealed_check(M.decay_step == 75, "moving the pack into a backpack rechecks the food at 75 (got [M.decay_step])")
	var/obj/structure/closet/crate/freezer/F = new(T)
	V.forceMove(F)
	sealed_check(M.decay_step == 12, "a vacuum pack in a freezer ages at 12 (got [M.decay_step])")
	var/obj/item/sealed_food/wax/W = new(T)
	var/obj/item/weapon/reagent_containers/food/snacks/meat/M2 = new(T)
	W.seal_around(M2)
	sealed_check(M2.food_decay_step() == 300, "wax-sealed food on the ground ages at 300 (got [M2.food_decay_step()])")
	var/obj/item/weapon/can/C = new(T)
	W.forceMove(C)
	sealed_check(W.sealed_step(0) == 0, "a closed place that stops decay still stops it")
	W.forceMove(T)
	qdel(W)
	sealed_check(M2.loc == T && !QDELETED(M2), "a destroyed pack drops its food")
	qdel(M2)
	qdel(C)
	qdel(F)
	qdel(B)

/proc/sealed_wax_checks()
	var/turf/T = locate(4, 4, 1)
	var/obj/item/weapon/beeswax/B = new(T)
	sealed_check(B.wax_seals_left == 3, "a beeswax cake seals three pieces")
	for (var/i in 1 to 3)
		var/obj/item/weapon/reagent_containers/food/snacks/meat/M = new(T)
		var/obj/item/sealed_food/P = finish_food_seal(M, /obj/item/sealed_food/wax, null, B)
		sealed_check(istype(P, /obj/item/sealed_food/wax) && M.loc == P, "dip [i] gives a wax-sealed pack")
	sealed_check(QDELETED(B), "the third dip uses up the cake")
	var/obj/item/weapon/reagent_containers/food/snacks/meat/R = new(T)
	R.rotten = TRUE
	sealed_check(food_seal_refusal(R), "rotten food is refused")

/obj/structure/vacuum_sealer/probe_power
	var/probe_powered = TRUE

/obj/structure/vacuum_sealer/probe_power/sealer_powered()
	return probe_powered

/proc/sealed_sealer_checks()
	var/turf/T = locate(6, 6, 1)
	var/obj/structure/vacuum_sealer/probe_power/S = new(T)
	var/obj/item/vacuum_bag_roll/R = new(T)
	sealed_check(R.bags == 10, "a roll holds ten bags")
	var/obj/item/weapon/reagent_containers/food/snacks/meat/M = new(T)
	sealed_check(!S.vacuum_seal(M, null), "an empty sealer refuses")
	S.bags = 1
	S.probe_powered = FALSE
	sealed_check(!S.vacuum_seal(M, null), "an unpowered sealer refuses")
	qdel(S)
	qdel(R)
	qdel(M)

// Hold the air at a mild 20 C so the checks see each place's own step
// (food_temperature.dm scales it by temperature).
/obj/item/weapon/reagent_containers/food/food_keeping_temperature()
	return 20
