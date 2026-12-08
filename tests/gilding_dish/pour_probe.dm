// Run: python3 tests/ecology_spawning/run_linux.py . tests/gilding_dish/pour_probe.dm
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 3
	maxy = 2
	maxz = 1
	turf = /turf
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/mob/living/human/gilding_pour_probe/New()
	icon_update = FALSE
	return

var/gilding_pour_failures = 0
var/gilding_pour_runtime_error = FALSE

/proc/gilding_pour_check(condition, label)
	if (!condition)
		gilding_pour_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	gilding_pour_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		initialize_chemical_reactions()
		var/turf/spot = locate(1, 1, 1)
		var/mob/living/human/gilding_pour_probe/H = new(spot)
		var/obj/structure/gilding_dish/D = new(locate(2, 1, 1))
		var/obj/item/weapon/reagent_containers/glass/barrel/B = new(spot)
		B.amount_per_transfer_from_this = 10
		B.reagents.add_reagent("grapejuice", 25)
		B.reagents.add_reagent("water", 5)
		if (B.is_open_container())
			B.attack_self(H)
		gilding_pour_check(!B.is_open_container(), "the barrel is sealed with its real lid action")
		D.attackby(B, H)
		gilding_pour_check(D.juice() == 0 && B.reagents.get_reagent_amount("grapejuice") == 25, "no juice moves through the sealed lid")

		// Use a separate batch so the open-source controls don't depend on the refusal.
		var/obj/structure/gilding_dish/open_dish = new(locate(2, 2, 1))
		var/obj/item/weapon/reagent_containers/glass/barrel/open_barrel = new(spot)
		open_barrel.amount_per_transfer_from_this = 10
		open_barrel.reagents.add_reagent("grapejuice", 25)
		open_barrel.reagents.add_reagent("water", 5)
		if (!open_barrel.is_open_container())
			open_barrel.attack_self(H)
		open_dish.attackby(open_barrel, H)
		gilding_pour_check(open_dish.juice() == 10 && open_barrel.reagents.get_reagent_amount("grapejuice") == 15, "an open barrel pours the selected ten units")
		gilding_pour_check(open_barrel.reagents.get_reagent_amount("water") == 5 && !open_dish.reagents.get_reagent_amount("water"), "juice is drawn without consuming the other reagent")
		open_dish.reagents.add_reagent("grapejuice", 17)
		open_dish.attackby(open_barrel, H)
		gilding_pour_check(open_dish.juice() == 30 && open_barrel.reagents.get_reagent_amount("grapejuice") == 12, "a nearly full dish only takes the three units it can hold")
		open_dish.attackby(open_barrel, H)
		gilding_pour_check(open_dish.juice() == 30 && open_barrel.reagents.get_reagent_amount("grapejuice") == 12, "a full dish consumes nothing")
	catch(var/exception/e)
		gilding_pour_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("failures" = gilding_pour_failures, "runtime_error" = gilding_pour_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
