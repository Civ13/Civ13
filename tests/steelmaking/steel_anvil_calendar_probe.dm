// Headless regression for recipe calendar gates and retained research checks.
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


/proc/run_recipe_calendar_checks()
	var/mob/living/human/H = new(locate(5, 6, 1))
	var/datum/craft_guard/skill_gate/cast_steel_anvil/G = new
	map.persistence = TRUE
	map.recipe_books = TRUE
	map.book_research = TRUE
	map.ordinal_age = 8
	recipe_calendar_check(!G.allowed(H, /obj/structure/anvil/steel), "a late age alone does not teach Steelmaking")
	H.known_recipe_nodes = list("steelmaking")
	map.ordinal_age = 2
	recipe_calendar_check(G.allowed(H, /obj/structure/anvil/steel), "known Steelmaking allows a solid steel anvil before Industry")
	map.persistence = FALSE
	recipe_calendar_check(!G.allowed(H, /obj/structure/anvil/steel) && G.allowed(H, /obj/structure/anvil/steel_faced), "other modes keep both the era cutoff and steel-faced alternative")
	map.ordinal_age = 4
	recipe_calendar_check(G.allowed(H, /obj/structure/anvil/steel), "other modes still allow solid steel from Industry")
