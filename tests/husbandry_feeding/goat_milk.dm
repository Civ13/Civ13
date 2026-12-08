// Run: python3 tests/ecology_spawning/run_linux.py . tests/husbandry_feeding/goat_milk.dm 150
// Drive real goat production ticks and milk the goats through held-bucket clicks.
/world
	hub = ""
	hub_password = ""
	maxx = 9
	maxy = 9
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/goat_milk_probe/New()
	map = src

var/goat_milk_checks = 0
var/goat_milk_failures = 0
var/goat_milk_runtime_error = FALSE

/proc/goat_milk_check(condition, label)
	goat_milk_checks++
	if (!condition)
		goat_milk_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	goat_milk_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/goat_milk_production(mob/living/simple_animal/goat/female/goat)
	goat.stop_automated_movement = TRUE
	goat.speak_chance = 0
	goat.overpopulationCountdown = 1000
	rand_seed(41744)
	for (var/tick in 1 to 80)
		goat.simplehunger = 1000
		goat.Life()

/proc/goat_milk_actions()
	var/mob/living/simple_animal/goat/female/kid = new(locate(4, 4, 1))
	kid.lamb = TRUE
	kid.simplehunger = 1000
	var/mob/living/simple_animal/goat/female/adult = new(locate(6, 4, 1))
	var/mob/living/human/worker = new(locate(4, 3, 1))
	worker.hand = 0
	worker.a_intent = I_HELP
	var/obj/item/weapon/reagent_containers/glass/bucket/bucket = new
	goat_milk_check(worker.put_in_r_hand(bucket) && worker.Adjacent(kid), "the worker holds the open bucket next to the kid")
	sleep(3)
	goat_milk_check(kid.lamb && kid.icon_living == "goat_lamb" && !kid.udder.total_volume, "the juvenile starts in the kid state with a dry udder")

	goat_milk_production(kid)
	goat_milk_check(kid.lamb && !kid.udder.total_volume, "a fed kid does not produce milk during its Life ticks ([kid.udder.total_volume] units)")
	bucket.resolve_attackby(kid, worker)
	goat_milk_check(!bucket.reagents.total_volume, "a held-bucket click on the kid collects no milk ([bucket.reagents.total_volume] units)")

	// Older saved goat kids may still carry milk from the old refill rule.
	bucket.reagents.clear_reagents()
	kid.udder.clear_reagents()
	kid.udder.add_reagent("milk", 4)
	bucket.resolve_attackby(kid, worker)
	goat_milk_check(!bucket.reagents.total_volume && kid.udder.get_reagent_amount("milk") == 4, "a kid with legacy milk cannot be milked before maturity")

	goat_milk_production(adult)
	var/adult_milk = adult.udder.get_reagent_amount("milk")
	goat_milk_check(!adult.lamb && adult_milk >= 3, "the fed adult still refills its udder during Life ticks ([adult_milk] units)")
	worker.forceMove(locate(6, 3, 1))
	bucket.reagents.clear_reagents()
	bucket.reagents.add_reagent("water", bucket.reagents.maximum_volume - 3)
	bucket.resolve_attackby(adult, worker)
	goat_milk_check(bucket.reagents.get_reagent_amount("milk") == 3 && adult.udder.get_reagent_amount("milk") == adult_milk - 3, "the held bucket collects just the three units that fit from the adult")

	worker.drop_from_inventory(bucket)
	var/obj/item/weapon/reagent_containers/glass/crock/crock = new
	goat_milk_check(worker.put_in_r_hand(crock), "the worker holds a lidded clay crock")
	if (crock.is_open_container())
		crock.attack_self(worker)
	goat_milk_check(!crock.is_open_container(), "the crock is closed through its lid action")
	adult.udder.clear_reagents()
	adult.udder.add_reagent("milk", 5)
	var/datum/agent_character/capture = new
	capture.body = worker
	agent_characters[worker] = capture
	crock.resolve_attackby(adult, worker)
	var/lid_warning = FALSE
	for (var/list/message in capture.messages)
		if (findtext(message["text"], "before milking"))
			lid_warning = TRUE
	goat_milk_check(lid_warning && !crock.reagents.total_volume && adult.udder.get_reagent_amount("milk") == 5, "a sealed crock gives a clear milking refusal and leaves the milk in the udder")
	crock.attack_self(worker)
	crock.resolve_attackby(adult, worker)
	goat_milk_check(crock.is_open_container() && crock.reagents.get_reagent_amount("milk") == 5 && !adult.udder.total_volume, "opening the same crock lets the ordinary click collect the milk")
	agent_characters -= worker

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
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/goat_milk_probe
		goat_milk_actions()
	catch(var/exception/e)
		goat_milk_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = goat_milk_checks, "failures" = goat_milk_failures, "runtime_error" = goat_milk_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
