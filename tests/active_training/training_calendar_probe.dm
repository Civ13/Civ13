// Isolated recipe and normal use admission for post-epoch gym equipment.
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
	var/obj/item/weapon/lifting_weight/barbell/B = new(H)
	var/obj/structure/treadwheel/treadmill/T = new(locate(5, 5, 1))
	H.r_hand = B
	map.persistence = TRUE
	map.recipe_books = TRUE
	map.book_research = TRUE
	map.ordinal_age = 8
	recipe_calendar_check(!exercise_can_build(H, B.type) && !exercise_can_build(H, T.type), "a late epoch alone does not teach Factories")
	H.known_recipe_nodes = list("factories")
	map.ordinal_age = 6
	recipe_calendar_check(exercise_can_build(H, B.type) && exercise_can_build(H, T.type), "Factories unlocks modern gym equipment before the Modern epoch")
	recipe_calendar_check(!B.lift_refusal(H) && !T.step_in_refusal(H), "existing equipment can be used in an earlier Persistence epoch")
	H.test_crafting = 20
	recipe_calendar_check(!exercise_can_build(H, B.type) && !exercise_can_build(H, T.type), "normal crafting skill requirements remain")
	map.persistence = FALSE
	recipe_calendar_check(!exercise_recipe_era(B.type) && !exercise_recipe_era(T.type) && B.lift_refusal(H) && T.step_in_refusal(H), "other modes retain existing early construction and use refusals")
	map.ordinal_age = 8
	recipe_calendar_check(exercise_recipe_era(B.type) && exercise_recipe_era(T.type) && !B.lift_refusal(H) && !T.step_in_refusal(H), "other modes still allow use in the Modern era")
