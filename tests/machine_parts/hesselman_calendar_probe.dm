// Standalone engine-maker and retrofit technology policy.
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
	var/hesselman = /obj/structure/engine/internal/hesselman
	map.persistence = TRUE
	map.recipe_books = TRUE
	map.book_research = TRUE
	map.ordinal_age = 8
	recipe_calendar_check(!standalone_engine_build_allowed(H, hesselman), "late Persistence era does not grant Machined Tools for a borrowed maker")
	H.known_recipe_nodes = list("machined_tools")
	map.ordinal_age = 5
	recipe_calendar_check(standalone_engine_build_allowed(H, hesselman), "Machined Tools allows the standalone path before WW2")
	recipe_calendar_check(!engine_age_allowed(hesselman), "unconverted design routes retain their original cutoff")
	H.known_recipe_nodes.Cut()
	recipe_calendar_check(!standalone_engine_build_allowed(H, hesselman), "the same gate rejects lost or absent research at commit")
	map.persistence = FALSE
	recipe_calendar_check(!standalone_engine_build_allowed(H, hesselman), "non-Persistence still refuses before its engine date")
	map.ordinal_age = 6
	recipe_calendar_check(standalone_engine_build_allowed(H, hesselman), "non-Persistence retains its normal unlock without personal research")
