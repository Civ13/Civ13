// A real wrench operation must not strand a spoon in a half-finished coat.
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

/obj/map_metadata/gilding_anchor_probe/New()
	map = src

/mob/living/human/gilding_anchor_probe/New()
	icon_update = FALSE
	hand = FALSE

var/gilding_anchor_failures = 0
var/gilding_anchor_checks = 0
var/gilding_anchor_runtime_error = FALSE

/proc/gilding_anchor_check(result, label)
	gilding_anchor_checks++
	if (!result)
		gilding_anchor_failures++
	world.log << "[result ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	gilding_anchor_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		movementMachine = new
		populate_material_list()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		new /obj/map_metadata/gilding_anchor_probe
		gilding_anchor_test()
	catch(var/exception/e)
		gilding_anchor_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = gilding_anchor_checks, "failures" = gilding_anchor_failures, "runtime_error" = gilding_anchor_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/gilding_anchor_test()
	var/turf/site = locate(5, 5, 1)
	var/obj/structure/gilding_dish/dish = new(site)
	var/obj/structure/battery/cell = new(locate(5, 6, 1))
	cell.assembled = TRUE
	cell.commissioned = TRUE
	cell.stored_energy = 200
	var/obj/item/stack/material/silver/sheet = new(site)
	dish.hang_anode(sheet)
	dish.reagents.add_reagent("grapejuice", 12)
	var/mob/living/human/gilding_anchor_probe/H = new(locate(5, 4, 1))
	var/obj/item/weapon/material/kitchen/utensil/spoon/spoon = new(H, "bronze")
	H.r_hand = spoon
	dish.attackby(spoon, H)
	gilding_anchor_check(dish.workpiece() == spoon && (dish in processing_objects), "a placed spoon starts a real coating batch")
	for (var/i in 1 to 3)
		dish.process()
	gilding_anchor_check(dish.progress == 3 && !spoon.plating, "an anchored dish can start the coat")
	var/obj/item/weapon/wrench/wrench = new(H)
	H.r_hand = wrench
	dish.attackby(wrench, H)
	gilding_anchor_check(!dish.anchored, "a real wrench can unfasten the loaded dish")
	if (dish in processing_objects)
		dish.process()
	gilding_anchor_check(dish.workpiece() == spoon && dish.progress == 3 && !(dish in processing_objects) && dish.icon_state == "dish_silver_wait", "an unfastened dish pauses and keeps its spoon and progress")
	dish.attackby(wrench, H)
	gilding_anchor_check(dish.anchored && dish.progress == 3 && (dish in processing_objects) && dish.icon_state == "dish_silver_on", "refastening keeps the three completed steps and restores the bubbling sprite")
	for (var/i in 1 to 7)
		if (!(dish in processing_objects))
			break
		dish.process()
	gilding_anchor_check(spoon.loc == site && spoon.plating == "silver" && dish.juice() == 7 && cell.stored_energy == 150, "the same spoon finishes after seven more steps and uses one batch of supplies")
