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
	var/turf/T = locate(5, 5, 1)
	var/mob/living/human/H = new(locate(5, 6, 1))
	var/obj/structure/bakelizer/B = new(T)
	B.setting = "polymer_pellets"
	B.volume = 15
	map.persistence = TRUE
	map.recipe_books = TRUE
	map.book_research = TRUE
	map.ordinal_age = 8
	recipe_calendar_check(!B.bakelizer_setting_allowed(B.setting, H), "later epoch does not grant the Industrial Plastics chapter")
	H.known_recipe_nodes = list("industrial_plastics")
	map.ordinal_age = 5
	recipe_calendar_check(B.bakelizer_setting_allowed(B.setting, H), "known Industrial Plastics allows pellets before WW2")
	recipe_calendar_check(B.bakelizer_refine_batch() && B.volume == 10 && B.polymer_pellets == 1, "batch completes at the earlier epoch at normal input and yield")
	recipe_calendar_check(!B.bakelizer_setting_allowed("photopolymer", H), "other resin settings keep their existing restriction")
	map.persistence = FALSE
	recipe_calendar_check(!B.bakelizer_setting_allowed(B.setting, H) && !B.bakelizer_refine_batch() && B.volume == 10 && B.polymer_pellets == 1, "other modes retain the date gate and refuse without consuming feed")
