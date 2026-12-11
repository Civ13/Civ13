// Native husbandry feeding probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/1713/husbandry_feeding.dm.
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
/obj/map_metadata/husbandry_probe/New()
	map = src
/mob/living/simple_animal/cattle/cow/feed_tester/crush()
	return
var/hf_failures = 0
var/hf_runtime_error = FALSE
/proc/hf_check(condition, label)
	if (!condition)
		hf_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	hf_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/husbandry_probe
		husbandry_checks()
		poultry_life_checks()
	catch(var/exception/e)
		hf_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = hf_failures, "runtime_error" = hf_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/hf_refill(mob/living/simple_animal/cattle/cow/C, hunger)
	C.simplehunger = hunger
	C.udder.clear_reagents()
	var/total = 0
	for (var/i in 1 to 20)
		C.udder.clear_reagents()
		C.udder.add_reagent("milk", 10)
		total += C.udder.get_reagent_amount("milk")
	return total

/proc/husbandry_checks()
	var/mob/living/simple_animal/cattle/cow/feed_tester/C = new(locate(5, 5, 1))
	hf_check(istype(C.udder, /datum/reagents/udder), "cow udders use the fed-scaled holder")
	hf_check(hf_refill(C, 1000) == 200, "a well-fed cow fills at the full rate")
	hf_check(hf_refill(C, 300) == 100, "a hungry cow fills at half the rate")
	hf_check(hf_refill(C, 100) == 0, "a starving cow gives no milk")
	C.simplehunger = 1000
	C.udder.clear_reagents()
	C.udder.add_reagent("water", 10)
	C.simplehunger = 0
	C.udder.add_reagent("water", 10)
	hf_check(C.udder.get_reagent_amount("water") == 20, "only milk is scaled")
	var/mob/living/simple_animal/goat/female/G = new(locate(7, 5, 1))
	hf_check(istype(G.udder, /datum/reagents/udder), "goat udders use the fed-scaled holder")
	var/mob/living/simple_animal/bison/B = new(locate(9, 5, 1))
	hf_check(istype(B.udder, /datum/reagents/udder), "bison udders use the fed-scaled holder")
	// Eggs: the same thresholds on each 120-tick laying cycle.
	var/mob/living/simple_animal/chicken/H = new(locate(11, 5, 1))
	var/list/rates = list()
	for (var/hunger in list(1000, 300, 100))
		H.simplehunger = hunger
		var/laid = 0
		for (var/i in 1 to 400)
			laid += animal_product_roll(H)
		rates += laid
	hf_check(rates[1] == 400, "a well-fed hen lays every cycle")
	hf_check(rates[2] > 140 && rates[2] < 260, "a hungry hen lays about half the cycles ([rates[2]]/400)")
	hf_check(rates[3] == 0, "a starving hen stops laying")
	hf_check(animal_product_factor(null) == 1, "non-animal holders are not scaled")

/proc/poultry_life_checks()
	var/turf/nest = locate(3, 3, 1)
	var/mob/living/simple_animal/chicken/H = new(nest)
	var/mob/living/simple_animal/turkey_f/T = new(nest)
	H.stop_automated_movement = TRUE
	T.stop_automated_movement = TRUE
	H.simplehunger = 1000
	T.simplehunger = 1000
	H.egg_timer = H.livestock_lay_interval(120) - 2
	T.egg_timer = 118
	H.Life()
	T.Life()
	hf_check(H.eggsleft == 5 && T.eggsleft == 5 && !locate(/obj/item/weapon/reagent_containers/food/snacks/egg) in nest && !locate(/obj/item/weapon/reagent_containers/food/snacks/turkeyegg) in nest, "neither hen lays before the end of a cycle")
	H.Life()
	T.Life()
	hf_check(H.eggsleft == 4 && !H.egg_timer && (locate(/obj/item/weapon/reagent_containers/food/snacks/egg) in get_turf(H)), "a well-fed chicken lays one egg at the end of its cycle")
	hf_check(T.eggsleft == 4 && !T.egg_timer && (locate(/obj/item/weapon/reagent_containers/food/snacks/turkeyegg) in get_turf(T)), "a well-fed turkey lays one egg at the end of its cycle")
	H.simplehunger = 100
	T.simplehunger = 100
	H.egg_timer = H.livestock_lay_interval(120) - 1
	T.egg_timer = 119
	H.Life()
	T.Life()
	hf_check(H.eggsleft == 4 && !H.egg_timer && T.eggsleft == 4 && !T.egg_timer, "both starving hens skip a laying cycle")

	var/turf/perch = locate(17, 17, 1)
	var/mob/living/simple_animal/chick/C = new(perch)
	var/mob/living/simple_animal/turkeychick/P = new(perch)
	C.stop_automated_movement = TRUE
	P.stop_automated_movement = TRUE
	C.amount_grown = 248
	P.amount_grown = 248
	C.Life()
	P.Life()
	hf_check(!QDELETED(C) && C.amount_grown == 249 && !QDELETED(P) && P.amount_grown == 249, "both chicks grow by one tick before maturity")
	C.Life()
	P.Life()
	hf_check(QDELETED(C) && (locate(/mob/living/simple_animal/chicken) in perch), "a chicken chick matures at 250 ticks")
	hf_check(QDELETED(P) && ((locate(/mob/living/simple_animal/turkey_m) in perch) || (locate(/mob/living/simple_animal/turkey_f) in perch)), "a turkey chick matures at 250 ticks")

	C = new(perch)
	P = new(perch)
	C.amount_grown = 249
	P.amount_grown = 249
	C.adjustBruteLoss(100)
	P.adjustBruteLoss(100)
	C.death()
	P.death()
	C.Life()
	P.Life()
	hf_check(C.stat == DEAD && P.stat == DEAD && C.amount_grown == 249 && P.amount_grown == 249, "dead chicks do not mature")
