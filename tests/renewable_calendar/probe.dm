// Isolated build admission and live output for ordinary renewable generators.
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 16
	maxy = 16
	maxz = 1
	turf = /turf
	area = /area
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/recipe_calendar_fixture/New()
	return

var/recipe_calendar_failures = 0
var/recipe_calendar_runtime = FALSE
/world/Error(exception/e)
	recipe_calendar_runtime = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/proc/recipe_calendar_check(value, label)
	if (!value)
		recipe_calendar_failures++
	world.log << "[value ? "PASS" : "FAIL"]: [label]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.global_listen_count = list()
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.nanomanager = new
		movementMachine = new
		map = new /obj/map_metadata/recipe_calendar_fixture
		build_research_tree()
		if (!all_species.len)
			makeDatumRefLists()
		run_recipe_calendar_checks()
	catch (var/exception/e)
		recipe_calendar_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = recipe_calendar_failures, "runtime_error" = recipe_calendar_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/mob/living/human/recipe_calendar_fitter
	var/test_crafting = 120
/mob/living/human/recipe_calendar_fitter/getStat(statname)
	if (statname == "crafting")
		return test_crafting
	return ..()

/proc/run_recipe_calendar_checks()
	var/mob/living/human/recipe_calendar_fitter/H = new(locate(5, 6, 1))
	var/list/generator_nodes = list(
		/obj/structure/civ_generator/wind/charger = "electricity",
		/obj/structure/civ_generator/wind/turbine = "digital_computing",
		/obj/structure/civ_generator/waterwheel = "electricity",
		/obj/structure/civ_generator/hydro_turbine = "electricity",
		/obj/structure/civ_generator/solar = "digital_computing",
		/obj/structure/civ_generator/solar/panel = "automation"
	)
	map.persistence = TRUE
	map.recipe_books = TRUE
	map.book_research = TRUE
	for (var/result_type in generator_nodes)
		var/node = generator_nodes[result_type]
		H.known_recipe_nodes = list()
		map.ordinal_age = 8
		recipe_calendar_check(!civ_generation_can_build(H, result_type), "late epoch alone does not grant [result_type]")
		map.ordinal_age = 1
		H.known_recipe_nodes = list(node)
		recipe_calendar_check(get_recipe_node_req("[result_type]") == node && civ_generation_can_build(H, result_type), "known chapter unlocks [result_type] in an early Persistence epoch")
		map.persistence = FALSE
		recipe_calendar_check(!civ_generation_era(result_type), "other modes retain early cutoff for [result_type]")
		map.persistence = TRUE
	recipe_calendar_check(!civ_generation_era(/obj/structure/civ_generator/solar/wing), "orbital wing does not inherit the ordinary solar exception")
	var/obj/structure/civ_generator/wind/charger/G = new(locate(5, 5, 1))
	map.windspeedvar = 3
	G.attack_hand(H)
	recipe_calendar_check(!G.enabled, "uncabled wind charger still will not start")
	var/obj/structure/cable/C = new(G.loc)
	G.powersource = C
	C.connections |= G
	G.attack_hand(H)
	G.settle_generation()
	recipe_calendar_check(G.enabled && G.available_output() > 0, "cabled wind charger starts, settles and delivers power in an early Persistence epoch")
	map.persistence = FALSE
	recipe_calendar_check(!G.available_output(), "early non-Persistence epoch still refuses output")
	map.ordinal_age = 8
	recipe_calendar_check(G.available_output() > 0, "same charger still delivers power in a later non-Persistence epoch")
