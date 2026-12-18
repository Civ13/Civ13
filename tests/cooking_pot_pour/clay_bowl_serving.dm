// Ladle ordinary stew and a cooked meal into a held fired clay bowl, and get the bowl back.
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

/obj/map_metadata/clay_bowl_probe/New()
	map = src

var/clay_bowl_checks = 0
var/clay_bowl_failures = 0
var/clay_bowl_runtime_error = FALSE

/proc/clay_bowl_check(condition, label)
	clay_bowl_checks++
	if (!condition)
		clay_bowl_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	clay_bowl_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/clay_bowl_held(mob/living/human/cook)
	var/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl/bowl = new
	clay_bowl_check(cook.put_in_r_hand(bowl), "cook holds a clay bowl")
	return bowl

/proc/clay_bowl_clear_hands(mob/living/human/cook)
	if (cook.r_hand)
		qdel(cook.r_hand)
	if (cook.l_hand)
		qdel(cook.l_hand)

/proc/check_clay_bowl_stew(obj/structure/pot/pot, mob/living/human/cook)
	var/clay = /obj/item/weapon/reagent_containers/food/drinks/clay/claybowl
	pot.state = STATE_STEWING
	pot.name = "pot of stew"
	pot.fullness = 100
	pot.bowls = 3
	pot.stew_nutriment = 6

	// A clay bowl with drink in it is refused and nothing is lost.
	var/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl/wet = clay_bowl_held(cook)
	wet.reagents.add_reagent("water", 20)
	wet.resolve_attackby(pot, cook)
	clay_bowl_check(cook.r_hand == wet && !QDELETED(wet) && wet.reagents.get_reagent_amount("water") == 20 && pot.bowls == 3, "a clay bowl holding water takes no stew and keeps its water")
	clay_bowl_check(pot.state == STATE_STEWING && !pot.reagents.get_reagent_amount("water"), "the water is not poured into the finished stew")

	// Emptied, the same bowl takes a serving.
	wet.reagents.clear_reagents()
	wet.resolve_attackby(pot, cook)
	var/obj/item/weapon/reagent_containers/food/snacks/stew_wood/stew = cook.r_hand
	clay_bowl_check(istype(stew) && pot.bowls == 2, "an empty held clay bowl takes a serving of stew")
	if (!istype(stew))
		return
	clay_bowl_check(QDELETED(wet), "the clay bowl goes into the serving")
	clay_bowl_check(stew.trash == clay && stew.served_in_dish() && !stew.served_dirty, "the serving remembers its clean clay bowl")
	clay_bowl_check(stew.icon_state == "stew_clay" && ("stew_clay" in icon_states(stew.icon)), "the serving shows stew in a clay bowl, and the sprite exists")
	clay_bowl_check(stew.reagents.get_reagent_amount("nutriment") == 6, "the serving carries the pot's food")

	// Finishing the stew hands the clay bowl back, dirty from the meal.
	stew.reagents.clear_reagents()
	stew.On_Consume(cook)
	var/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl/back = cook.r_hand
	if (!istype(back))
		back = cook.l_hand
	clay_bowl_check(istype(back) && back.loc == cook, "finishing the stew returns the empty clay bowl to the hand")
	if (!istype(back))
		return
	clay_bowl_check(back.is_tableware() && back.dirty_dish && !back.reagents.total_volume, "the returned clay bowl is empty and dirty from the meal")

	// Reused unwashed, it marks the next serving as dirty; washed, it does not.
	if (cook.r_hand != back)
		cook.drop_from_inventory(back)
		cook.put_in_r_hand(back)
	back.resolve_attackby(pot, cook)
	var/obj/item/weapon/reagent_containers/food/snacks/stew_wood/second = cook.r_hand
	clay_bowl_check(istype(second) && second.served_dirty && pot.bowls == 1, "an unwashed clay bowl gives a serving in a dirty dish")
	clay_bowl_clear_hands(cook)
	var/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl/washed = clay_bowl_held(cook)
	washed.dirty_dish = TRUE
	washed.clean_blood()
	clay_bowl_check(!washed.dirty_dish, "washing a clay bowl clears the dirty mark")
	washed.resolve_attackby(pot, cook)
	var/obj/item/weapon/reagent_containers/food/snacks/stew_wood/last = cook.r_hand
	clay_bowl_check(istype(last) && !last.served_dirty && last.trash == clay, "the last serving goes into the washed clay bowl")
	clay_bowl_check(pot.state == STATE_EMPTY && !pot.fullness && pot.name == initial(pot.name), "the last serving empties the pot")

	// Spoiled on the floor, the bowl stays where the stew was.
	cook.drop_from_inventory(last)
	var/turf/spot = get_turf(last)
	last.expire_food()
	var/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl/left = locate(clay) in spot
	clay_bowl_check(QDELETED(last) && left && left.dirty_dish, "spoiled stew leaves its clay bowl behind")
	if (left)
		qdel(left)
	clay_bowl_clear_hands(cook)

/proc/check_clay_bowl_pour(obj/structure/pot/pot, mob/living/human/cook)
	// Before the stew is done a clay bowl is still a vessel: it pours into the pot.
	pot.state = STATE_BOILING
	pot.fullness = 100
	var/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl/bowl = clay_bowl_held(cook)
	bowl.reagents.add_reagent("beer", 10)
	bowl.resolve_attackby(pot, cook)
	clay_bowl_check(cook.r_hand == bowl && !bowl.reagents.total_volume && pot.reagents.total_volume > 0, "a clay bowl of beer still pours into a boiling pot")
	bowl.resolve_attackby(pot, cook)
	clay_bowl_check(cook.r_hand == bowl && !QDELETED(bowl), "an empty clay bowl takes nothing from a pot that is still boiling")
	pot.discard_pot_liquid()
	clay_bowl_clear_hands(cook)

/proc/check_clay_bowl_meal(obj/structure/pot/pot, mob/living/human/cook)
	var/clay = /obj/item/weapon/reagent_containers/food/drinks/clay/claybowl
	pot.state = STATE_STEWING
	pot.meal_portions = 2
	pot.meal_quality = 2
	pot.reagents.add_reagent("nutriment", 12)

	var/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl/wet = clay_bowl_held(cook)
	wet.reagents.add_reagent("water", 5)
	wet.resolve_attackby(pot, cook)
	clay_bowl_check(cook.r_hand == wet && pot.meal_portions == 2 && wet.reagents.get_reagent_amount("water") == 5, "a clay bowl holding water takes no cooked meal")
	wet.reagents.clear_reagents()
	wet.resolve_attackby(pot, cook)
	var/obj/item/weapon/reagent_containers/food/snacks/prepared_meal/meal = cook.r_hand
	clay_bowl_check(istype(meal) && pot.meal_portions == 1, "an empty held clay bowl takes a cooked meal")
	if (!istype(meal))
		return
	clay_bowl_check(meal.trash == clay && meal.icon_state == "stew_clay" && meal.name == "hearty stew", "the meal is served in the clay bowl")
	clay_bowl_check(meal.reagents.get_reagent_amount("nutriment") == 6, "the meal takes its share of the pot")
	meal.reagents.clear_reagents()
	meal.On_Consume(cook)
	var/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl/back = cook.r_hand
	if (!istype(back))
		back = cook.l_hand
	clay_bowl_check(istype(back) && back.dirty_dish, "finishing the meal returns the clay bowl, dirty")
	clay_bowl_clear_hands(cook)

	// The other bowls still work.
	var/obj/item/kitchen/wood_bowl/wood = new
	cook.put_in_r_hand(wood)
	wood.resolve_attackby(pot, cook)
	var/obj/item/weapon/reagent_containers/food/snacks/prepared_meal/wooden = cook.r_hand
	clay_bowl_check(istype(wooden) && wooden.icon_state == "stew_wood" && wooden.trash == /obj/item/kitchen/wood_bowl && !pot.meal_portions, "a wooden bowl still takes the last meal")
	clay_bowl_clear_hands(cook)

/proc/check_clay_bowl_dish(mob/living/human/cook)
	var/clay = /obj/item/weapon/reagent_containers/food/drinks/clay/claybowl
	var/turf/table = locate(5, 5, 1)
	var/obj/item/weapon/reagent_containers/food/snacks/boiledrice/rice = new(table)
	var/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl/wet = clay_bowl_held(cook)
	wet.reagents.add_reagent("water", 5)
	clay_bowl_check(!rice.serve_on_dish(wet, cook) && !rice.trash && !QDELETED(wet) && cook.r_hand == wet, "a clay bowl holding water is not used as a dish")
	wet.reagents.clear_reagents()
	clay_bowl_check(rice.serve_on_dish(wet, cook) && rice.trash == clay && QDELETED(wet), "an empty clay bowl serves cooked food like any bowl")
	var/obj/item/weapon/reagent_containers/food/drinks/clay/claycup/cup = new
	cook.put_in_r_hand(cup)
	var/obj/item/weapon/reagent_containers/food/snacks/boiledrice/other = new(table)
	clay_bowl_check(!other.serve_on_dish(cup, cook) && !cup.is_tableware() && !is_stew_bowl(cup), "a clay cup is not a bowl")
	clay_bowl_clear_hands(cook)

/proc/check_clay_bowl_sink(mob/living/human/cook)
	// A sink washes a dirty clay bowl first and fills it on the next click.
	var/obj/structure/sink/sink = new(locate(3, 1, 1))
	var/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl/bowl = clay_bowl_held(cook)
	bowl.dirty_dish = TRUE
	sink.attackby(bowl, cook)
	clay_bowl_check(cook.r_hand == bowl && !bowl.dirty_dish && !bowl.reagents.total_volume, "a sink washes a dirty clay bowl instead of filling it")
	sink.attackby(bowl, cook)
	clay_bowl_check(bowl.reagents.total_volume > 0 && !bowl.dirty_dish, "the washed clay bowl fills at the sink on the next click")
	clay_bowl_clear_hands(cook)
	qdel(sink)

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
		new /obj/map_metadata/clay_bowl_probe
		var/mob/living/human/cook = new(locate(3, 2, 1))
		cook.hand = 0
		cook.a_intent = I_HELP
		check_clay_bowl_stew(new /obj/structure/pot(locate(3, 3, 1)), cook)
		check_clay_bowl_stew(new /obj/structure/pot/field_kitchen(locate(4, 2, 1)), cook)
		check_clay_bowl_pour(new /obj/structure/pot(locate(2, 2, 1)), cook)
		check_clay_bowl_meal(new /obj/structure/pot(locate(2, 3, 1)), cook)
		check_clay_bowl_dish(cook)
		check_clay_bowl_sink(cook)
	catch(var/exception/e)
		clay_bowl_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = clay_bowl_checks, "failures" = clay_bowl_failures, "runtime_error" = clay_bowl_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
