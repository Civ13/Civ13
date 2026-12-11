// Headless production furnace charging and tapping.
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
/obj/map_metadata/maraging_era_fixture/New()
	return

var/maraging_era_failures = 0
var/maraging_era_runtime = FALSE
/world/Error(exception/e)
	maraging_era_runtime = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/proc/maraging_era_check(value, label)
	if (!value)
		maraging_era_failures++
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
		map = new /obj/map_metadata/maraging_era_fixture
		build_research_tree()
		if (!all_species.len)
			makeDatumRefLists()
		run_maraging_era_checks()
	catch (var/exception/e)
		maraging_era_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = maraging_era_failures, "runtime_error" = maraging_era_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/run_maraging_era_checks()
	var/turf/T = locate(5, 5, 1)
	var/obj/structure/steel_works/arc_furnace/F = new(T)
	var/mob/living/human/H = new(locate(5, 6, 1))
	var/obj/item/stack/ore/cobalt/source = new(H, 3)
	map.persistence = FALSE
	map.ordinal_age = 6
	var/refusal = F.addition_refusal("cobalt", H)
	maraging_era_check(findtext(refusal, "Cold War era"), "WW2 furnace reports the maraging era gate")
	F.examine(H, 1)
	F.load_addition(source, H)
	maraging_era_check(source.amount == 3 && !F.additions["cobalt"], "WW2 refusal consumes no cobalt")
	map.ordinal_age = 7
	maraging_era_check(!F.addition_refusal("cobalt", H), "the same furnace unlocks maraging at Cold War")
	F.examine(H, 1)
	F.load_addition(source, H)
	maraging_era_check(F.additions["cobalt"] == 3, "the Cold War furnace accepts that cobalt")

	F.additions.Cut()
	map.persistence = TRUE
	map.book_research = TRUE
	map.recipe_books = TRUE
	map.ordinal_age = 7
	var/obj/item/stack/ore/cobalt/unknown = new(H, 3)
	maraging_era_check(findtext(F.addition_refusal("cobalt", H), "Learn Alloys"), "Cold War Persistence does not grant Alloys")
	F.load_addition(unknown, H)
	maraging_era_check(unknown.amount == 3 && !F.additions["cobalt"], "untaught player loses no ore")
	H.known_recipe_nodes = list("alloys")
	map.ordinal_age = 6
	maraging_era_check(!F.addition_refusal("cobalt", H), "Alloys unlocks the recipe in WW2 Persistence")
	var/obj/item/stack/ore/cobalt/belt_cobalt = new(T, 1)
	var/obj/item/stack/ore/nickel/belt_nickel = new(T, 1)
	maraging_era_check(!F.factory_insert(belt_cobalt) && belt_cobalt.amount == 1, "an actorless loader cannot authorize cobalt")
	maraging_era_check(F.factory_insert(belt_nickel) == 1, "automation can still load nickel")
	F.load_addition(unknown, H)
	maraging_era_check(F.additions["cobalt"] == 3, "a trained player can charge cobalt during WW2")
	map.ordinal_age = 5
	maraging_era_check(F.alloy_output(T, 2) == 2 && (locate(/obj/item/stack/material/steel/maraging_soft) in T), "charged furnace produces maraging after a regional epoch drop")
