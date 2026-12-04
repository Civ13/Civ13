// Ladle ordinary stew through held-bowl clicks on both types of kettle.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/stew_serving_probe/New()
	map = src

var/stew_serving_checks = 0
var/stew_serving_failures = 0
var/stew_serving_runtime_error = FALSE

/proc/stew_serving_check(condition, label)
	stew_serving_checks++
	if (!condition)
		stew_serving_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	stew_serving_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/check_stew_serving(obj/structure/pot/pot, mob/living/human/cook)
	var/vessel_name = pot.name
	stew_serving_check(cook.Adjacent(pot) && pot.state == STATE_EMPTY, "[vessel_name]: cook starts beside an empty vessel")
	pot.state = STATE_BOILING
	pot.fullness = 100
	pot.stew_ticks = 25
	pot.reagents.add_reagent("sodiumchloride", 6)
	var/obj/item/weapon/reagent_containers/food/snacks/boiledrice/rice = new(pot)
	rice.boiled = TRUE
	pot.process()
	stew_serving_check(pot.state == STATE_STEWING && pot.name == "pot of stew" && pot.bowls == 3, "[vessel_name]: normal cooking produces a named batch of three servings")

	for (var/serving in 1 to 3)
		var/obj/item/kitchen/snack_bowl/bowl = new
		stew_serving_check(cook.put_in_r_hand(bowl), "[vessel_name]: cook holds bowl [serving]")
		bowl.resolve_attackby(pot, cook)
		var/obj/item/weapon/reagent_containers/food/snacks/stew_wood/stew = cook.r_hand
		stew_serving_check(istype(stew) && pot.bowls == 3 - serving, "[vessel_name]: held-bowl click dispenses serving [serving]")
		if (cook.r_hand)
			cook.drop_from_inventory(cook.r_hand)
		if (serving < 3)
			stew_serving_check(pot.state == STATE_STEWING && pot.name == "pot of stew", "[vessel_name]: still displays stew while servings remain")

	stew_serving_check(pot.state == STATE_EMPTY && !pot.fullness && !pot.reagents.total_volume && pot.icon_state == "[STATE_EMPTY][pot.base_state]", "[vessel_name]: final serving empties the liquid and updates the icon")
	stew_serving_check(pot.name == vessel_name, "[vessel_name]: final serving restores the empty vessel's name")

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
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
		new /obj/map_metadata/stew_serving_probe
		var/mob/living/human/cook = new(locate(3, 2, 1))
		cook.hand = 0
		cook.a_intent = I_HELP
		check_stew_serving(new /obj/structure/pot(locate(3, 3, 1)), cook)
		check_stew_serving(new /obj/structure/pot/field_kitchen(locate(4, 2, 1)), cook)
	catch(var/exception/e)
		stew_serving_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = stew_serving_checks, "failures" = stew_serving_failures, "runtime_error" = stew_serving_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
