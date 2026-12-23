// Boil a small pot on every brazier and on the iron furnace through the normal clicks.
/world
	hub = ""
	visibility = 0
	maxx = 20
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

/obj/map_metadata/brazier_boil_probe/New()
	map = src

var/brazier_boil_failures = 0
var/brazier_boil_runtime_error = FALSE

/world/Error(exception/e)
	brazier_boil_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/brazier_boil_check(condition, label)
	if (!condition)
		brazier_boil_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/brazier_boil_pot(mob/living/human/cook)
	var/obj/item/weapon/reagent_containers/glass/small_pot/clay/pot = new
	pot.reagents.add_reagent("water", 20)
	pot.reagents.add_reagent("food_poisoning", 2)
	cook.put_in_r_hand(pot)
	return pot

/proc/brazier_boil_test(fire_type, turf/site)
	var/obj/structure/fire = new fire_type(site)
	var/mob/living/human/cook = new(get_step(site, SOUTH))
	cook.a_intent = I_HELP
	fire.vars["fuel"] = 200
	var/unlit = fire.icon_state
	var/obj/item/weapon/reagent_containers/glass/small_pot/pot = brazier_boil_pot(cook)
	fire.attackby(pot, cook)
	brazier_boil_check(pot.loc == site && pot.on_stove && !cook.r_hand, "[fire_type] takes the pot while unlit")
	sleep(25)
	brazier_boil_check(!pot.fire_seconds, "[fire_type] does not heat the pot while unlit")
	fire.attack_hand(cook)
	brazier_boil_check(fire.vars["on"] && fire.icon_state != unlit, "[fire_type] lights and shows it")
	sleep(200)
	brazier_boil_check(pot.on_stove && pot.reagents.has_reagent("food_poisoning"), "[fire_type] has not finished after 20 seconds")
	var/deadline = world.time + 200
	while (pot.on_stove && world.time < deadline)
		sleep(1)
	brazier_boil_check(!pot.on_stove && pot.loc == site && !fire.vars["pot_set"], "[fire_type] finishes boiling the pot")
	brazier_boil_check(!pot.reagents.has_reagent("food_poisoning") && pot.reagents.get_reagent_amount("water") == 20, "[fire_type] leaves clean water")
	qdel(pot)

	// Onto a fire that is already lit: the pot used to melt. Taken off, it does not boil.
	pot = brazier_boil_pot(cook)
	fire.attackby(pot, cook)
	brazier_boil_check(!QDELETED(pot) && pot.loc == site && pot.on_stove, "[fire_type] takes a pot while lit without melting it")
	pot.forceMove(cook.loc)
	sleep(25)
	brazier_boil_check(!fire.vars["pot_set"] && pot.reagents.has_reagent("food_poisoning"), "[fire_type] stops heating a pot that was taken off")
	qdel(pot)

	var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/wood/mug = new
	mug.reagents.add_reagent("water", 10)
	cook.put_in_r_hand(mug)
	fire.attackby(mug, cook)
	brazier_boil_check(!QDELETED(mug) && mug.loc == cook && mug.reagents.get_reagent_amount("water") == 10, "[fire_type] does not burn a mug of water")
	mug.reagents.clear_reagents()
	var/before = fire.vars["fuel"]
	fire.attackby(mug, cook)
	brazier_boil_check(QDELETED(mug) && (!mug.flammable || fire.vars["fuel"] > before), "[fire_type] still burns an empty mug")

	fire.vars["fuel"] = 1
	sleep(25)
	brazier_boil_check(!fire.vars["on"] && fire.icon_state == unlit, "[fire_type] burns out and shows it")
	brazier_boil_done++

var/brazier_boil_done = 0

/proc/brazier_boil_run()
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
	new /obj/map_metadata/brazier_boil_probe
	initialize_chemical_reactions()
	season = SEASON_SUMMER

	var/list/fires = list(/obj/structure/brazier, /obj/structure/brazier/stone, /obj/structure/brazier/sandstone, /obj/structure/brazier/obsidian, /obj/structure/brazier/marble, /obj/structure/brazier/potbellystove, /obj/structure/heatsource)
	for (var/i in 1 to fires.len) // side by side, so the run takes one boil and not seven
		spawn(0)
			brazier_boil_test(fires[i], locate(2 * i + 1, 6, 1))
	var/deadline = world.time + 900
	while (brazier_boil_done < fires.len && world.time < deadline)
		sleep(5)
	brazier_boil_check(brazier_boil_done == fires.len, "every fire finished its checks ([brazier_boil_done]/[fires.len])")

/world/New()
	OpenPort("none")
	brazier_boil_check(!world.port, "fixture has no listening port")
	try
		brazier_boil_run()
	catch (var/exception/e)
		brazier_boil_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = brazier_boil_failures, "runtime_error" = brazier_boil_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
