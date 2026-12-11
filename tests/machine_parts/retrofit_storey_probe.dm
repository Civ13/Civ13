// Retrofit a machine in place on overlapping ground and loft tiles.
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
	var/obj/structure/loft/floor = new(T)
	var/obj/structure/engine/internal/diesel/downstairs = new(T)
	downstairs.enginesize = 1100
	var/obj/structure/engine/internal/diesel/D = new(T)
	D.storey_fitting_put(1)
	D.enginesize = 2000
	D.anchored = TRUE
	D.dir = WEST
	machine_set_slot_wear(D, "bearing", 20)
	machine_set_slot_wear(D, "gears", 12)
	machine_set_slot_wear(D, "shaft", 5)
	var/obj/structure/engine/internal/N = engine_retrofit_build(D, /obj/structure/engine/internal/diesel/biodiesel)
	recipe_calendar_check(QDELETED(D) && N.loc == T && storey_of(N) == floor.storey, "rebuilt machine stays on the source storey")
	recipe_calendar_check(downstairs.loc == T && storey_of(downstairs) == 0 && downstairs.enginesize == 1100, "same-XY downstairs engine is unchanged")
	recipe_calendar_check(N.enginesize == 2000 && N.anchored && N.dir == WEST, "rebuilt machine preserves size and placement")
	recipe_calendar_check(machine_slot_wear(N, "bearing") == 20 && machine_slot_wear(N, "gears") == 12 && machine_slot_wear(N, "shaft") == 5, "existing worn parts survive")
	var/obj/structure/engine/internal/plain = engine_retrofit_build(downstairs, /obj/structure/engine/internal/diesel/biodiesel)
	recipe_calendar_check(plain.loc == T && !storey_of(plain), "ordinary ground retrofit stays on ground")
