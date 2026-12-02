// Boil prepared brine through the normal small-pot and stove interactions.
/world
	hub = ""
	visibility = 0
	maxx = 14
	maxy = 12
	maxz = 1
	fps = 20
	turf = /turf/floor/plating
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/oven_brine_probe/New()
	map = src

var/oven_brine_failures = 0
var/oven_brine_runtime_error = FALSE

/world/Error(exception/e)
	oven_brine_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/oven_brine_check(condition, label)
	if (!condition)
		oven_brine_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/oven_brine_test(turf/site, salt, water, expected_piles, label)
	var/mob/living/human/cook = new(get_step(site, SOUTH))
	var/obj/structure/oven/woodstove/stove = new(site)
	stove.cooking_time = 2
	var/obj/item/weapon/reagent_containers/glass/small_pot/pot = new
	if (water)
		pot.reagents.add_reagent("water", water)
	if (salt)
		pot.reagents.add_reagent("sodiumchloride", salt)
	oven_brine_check(pot.reagents.get_reagent_amount("sodiumchloride") == salt, "[label] starts with the intended salt amount")
	cook.put_in_r_hand(pot)
	stove.attackby(pot, cook)
	oven_brine_check(pot.loc == site && pot.on_stove, "[label] is loaded using the normal stove interaction")
	stove.attack_hand(cook)
	sleep(stove.cooking_time + 2)
	oven_brine_check(!pot.on_stove && !stove.on, "[label] finishes the actual cooking cycle")

	var/salt_recovered = 0
	var/piles = 0
	var/valid_piles = TRUE
	for (var/obj/item/weapon/reagent_containers/food/condiment/saltpile/pile in site)
		var/amount = pile.reagents.get_reagent_amount("sodiumchloride")
		salt_recovered += amount
		piles++
		valid_piles = valid_piles && amount > 0 && amount <= pile.reagents.maximum_volume
	oven_brine_check(piles == expected_piles && valid_piles, "[label] uses [expected_piles] nonempty capacity-limited piles (got [piles])")
	var/remaining_salt = pot.reagents.get_reagent_amount("sodiumchloride")
	var/remaining_water = pot.reagents.get_reagent_amount("water")
	oven_brine_check(abs(salt_recovered + remaining_salt - salt) < 0.001, "[label] conserves [salt] units of salt (recovered [salt_recovered], pot [remaining_salt])")
	if (salt && water)
		oven_brine_check(!remaining_salt && !remaining_water, "[label] leaves the finished brine pot empty")
	else
		oven_brine_check(remaining_salt == salt && remaining_water == water, "[label] keeps the original pot contents")

/proc/oven_brine_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	new /obj/map_metadata/oven_brine_probe
	initialize_chemical_reactions()
	season = SEASON_SUMMER

	oven_brine_test(locate(4, 4, 1), 1.5, 20, 1, "small batch")
	oven_brine_test(locate(7, 4, 1), 10, 20, 1, "exactly one pile")
	oven_brine_test(locate(10, 4, 1), 27, 20, 3, "concentrated batch")
	oven_brine_test(locate(4, 8, 1), 10.005, 20, 2, "small overflow")
	oven_brine_test(locate(7, 8, 1), 0, 20, 0, "plain water")
	oven_brine_test(locate(10, 8, 1), 7, 0, 0, "dry salt")
	var/obj/item/weapon/reagent_containers/food/condiment/saltpile/standard = new(locate(12, 8, 1))
	oven_brine_check(standard.reagents.get_reagent_amount("sodiumchloride") == 10, "ordinary salt piles still start with their usual fill")

/world/New()
	OpenPort("none")
	oven_brine_check(!world.port, "fixture has no listening port")
	try
		oven_brine_run()
	catch (var/exception/e)
		oven_brine_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = oven_brine_failures, "runtime_error" = oven_brine_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
