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
	var/obj/structure/component_workbench/armor/A = new(T)
	var/obj/structure/component_workbench/toolsmith/foundry/F = new(T)
	var/obj/structure/reaction_bench/B = new(T)
	map.persistence = TRUE
	map.recipe_books = TRUE
	map.book_research = TRUE
	map.ordinal_age = 8
	map.age = "2026"
	var/tablet_type = /obj/structure/chem_master/tablet_press/constructed
	recipe_calendar_check(!A.recipe_available(H, "Aramid panels"), "a late regional era alone does not teach Modern Armor")
	recipe_calendar_check(F.smith_refusal(H), "a late regional era alone does not teach Machined Tools")
	recipe_calendar_check(!B.can_granulate(H), "a late regional era alone does not teach Industrial Plastics")
	recipe_calendar_check(!tablet_press_build_allowed(H, tablet_type), "the year does not grant Pharmacology")
	H.known_recipe_nodes = list("modern_armor", "machined_tools", "industrial_plastics", "pharmacology")
	map.ordinal_age = 2
	map.age = "313 B.C."
	recipe_calendar_check(A.recipe_available(H, "Aramid panels"), "Modern Armor remains usable after the epoch drops")
	recipe_calendar_check(!F.smith_refusal(H), "Machined Tools still lets a founded workshop cast tools")
	recipe_calendar_check(B.can_granulate(H), "Industrial Plastics lets a lab operator granulate without a calendar cutoff")
	recipe_calendar_check(tablet_press_build_allowed(H, tablet_type), "known Pharmacology lets a player build despite the earlier year")
	map.persistence = FALSE
	recipe_calendar_check(!A.recipe_available(H, "Aramid panels"), "other modes keep the existing armor cutoff")
	recipe_calendar_check(findtext(F.smith_refusal(H), "industrial age"), "other modes keep the foundry cutoff")
	recipe_calendar_check(!B.can_granulate(H), "other modes keep the lab cutoff")
	recipe_calendar_check(!tablet_press_year_allowed(), "other modes still reject the early tablet-press year")
