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

	// A second load of unaged steel tops up the first instead of vanishing.
	var/turf/KT = locate(9, 9, 1)
	var/obj/structure/furnace/kiln/K = new(KT)
	var/obj/item/stack/material/steel/maraging_soft/first = new(locate(9, 10, 1), 5, FALSE)
	first.amount = 5
	var/obj/item/stack/material/steel/maraging_soft/second = new(locate(10, 10, 1), 7, FALSE)
	second.amount = 7
	K.accept_aging_steel(first, H)
	K.accept_aging_steel(second, H)
	var/held = 0
	for (var/obj/item/stack/material/steel/maraging_soft/A in K)
		held += A.amount
	maraging_era_check(held == 12, "two loads of unaged maraging steel both stay in the kiln ([held] of 12)")
	K.age_steel()
	var/aged = 0
	for (var/obj/item/stack/material/steel/maraging/A in KT)
		aged += A.amount
	maraging_era_check(aged == 12, "the kiln ages every loaded bar ([aged] of 12)")

	// A full arc charge (40 scrap, 38 bars) needs 19 nickel and 19 cobalt.
	F.additions.Cut()
	var/obj/item/stack/ore/nickel/full_nickel = new(H, 19)
	full_nickel.amount = 19
	var/obj/item/stack/ore/cobalt/full_cobalt = new(H, 19)
	full_cobalt.amount = 19
	F.load_addition(full_nickel, H)
	F.load_addition(full_cobalt, H)
	maraging_era_check(F.additions["nickel"] == 19 && F.additions["cobalt"] == 19, "the arc furnace holds alloy ore for a full charge of maraging steel")
	var/turf/FT = locate(12, 12, 1)
	maraging_era_check(F.alloy_output(FT, 38) == 38 && !F.additions_total(), "a full charge comes out as 38 bars of unaged maraging steel")
	var/obj/item/stack/material/steel/maraging_soft/full_load = locate() in FT
	var/turf/KT2 = locate(13, 13, 1)
	var/obj/structure/furnace/kiln/K2 = new(KT2)
	K2.accept_aging_steel(full_load, H)
	K2.age_steel()
	var/aged_full = 0
	for (var/obj/item/stack/material/steel/maraging/A in KT2)
		aged_full += A.amount
	maraging_era_check(aged_full == 38, "one kiln firing ages a full furnace load ([aged_full] of 38)")
