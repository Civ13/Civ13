// Native clean tableware probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/1713/clean_tableware.dm and its
// hooks in snacks.dm and kitchen.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/tableware_probe/New()
	map = src
/mob/living/human/tableware_probe/New()
	icon_update = FALSE
	return
/mob/living/human/tableware_probe/eater/New()
	..()
	species = new /datum/species/human
	body_build = new /datum/body_build
	ingested = new /datum/reagents/metabolism(500, src, CHEM_INGEST)
	reagents = new /datum/reagents(100, src)
	mind = new("tableware-eater")
	mind.current = src
	mind.diet_ensure_tastes()
	mind.diet_tastes = list("carrot" = 1)
	stats = list("stamina" = list(100, 100))
	a_intent = I_HELP
/mob/living/human/tableware_probe/eater/can_eat(var/food, var/feedback = TRUE)
	return TRUE
var/tableware_failures = 0
var/tableware_runtime_error = FALSE
/proc/tableware_check(condition, label)
	if (!condition)
		tableware_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	tableware_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/tableware_probe
		initialize_chemical_reactions()
		for (var/turf/T in block(locate(1, 1, 1), locate(20, 20, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		tableware_kind_checks()
		tableware_serving_checks()
		tableware_utensil_checks()
		tableware_reward_checks()
		tableware_utensil_bite_checks()
	catch(var/exception/e)
		tableware_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = tableware_failures, "runtime_error" = tableware_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/tableware_kind_checks()
	var/turf/T = locate(2, 2, 1)
	tableware_check((new /obj/item/kitchen/plate(T)).is_tableware(), "a plate is tableware")
	tableware_check((new /obj/item/kitchen/wood_bowl(T)).is_tableware(), "a wood bowl is tableware")
	tableware_check((new /obj/item/trash/tray(T)).is_tableware(), "a tray is tableware")
	tableware_check((new /obj/item/weapon/material/kitchen/utensil/fork(T)).is_tableware(), "a fork is tableware")
	tableware_check(!(new /obj/item/weapon/material/kitchen/utensil/knife(T)).is_tableware(), "a knife does not scoop, so it is not cutlery")
	var/obj/item/kitchen/plate/P = new(T)
	P.dirty_dish = TRUE
	P.clean_blood()
	tableware_check(!P.dirty_dish, "washing a plate cleans it")
	var/obj/item/weapon/material/kitchen/utensil/spoon/S = new(T)
	S.dirty_dish = TRUE
	S.dirty_from = "x"
	S.clean_blood()
	tableware_check(!S.dirty_dish && isnull(S.dirty_from), "washing a spoon cleans it")

/proc/tableware_serving_checks()
	var/turf/T = locate(4, 4, 1)
	var/mob/living/human/tableware_probe/H = new(T)
	var/obj/item/weapon/reagent_containers/food/snacks/hardtack/F = new(T)
	var/obj/item/kitchen/plate/P = new(T)
	tableware_check(F.serve_on_dish(P, H), "a plate click is handled")
	tableware_check(F.trash == /obj/item/kitchen/plate && !F.served_dirty && QDELETED(P), "food goes on a clean plate and takes the plate")
	tableware_check(F.served_in_dish(), "plated food counts as served")
	var/obj/item/kitchen/wood_bowl/B = new(T)
	tableware_check(F.serve_on_dish(B, H) && !QDELETED(B), "already served food keeps the second dish")
	var/obj/item/weapon/reagent_containers/food/snacks/meat/raw = new(T)
	raw.raw = TRUE
	tableware_check(raw.serve_on_dish(B, H) && !raw.trash && !QDELETED(B), "raw food is not served")
	var/obj/item/weapon/reagent_containers/food/snacks/hardtack/D = new(T)
	B.dirty_dish = TRUE
	D.serve_on_dish(B, H)
	tableware_check(D.served_dirty, "food in a dirty bowl remembers the dirt")
	F.return_food_bowl()
	var/obj/item/kitchen/plate/back = locate() in T
	tableware_check(back && back.dirty_dish, "the plate comes back dirty after the meal")

/proc/tableware_utensil_checks()
	var/turf/T = locate(6, 6, 1)
	var/obj/item/weapon/material/kitchen/utensil/fork/U = new(T)
	var/obj/item/weapon/reagent_containers/food/snacks/hardtack/F = new(T)
	var/obj/item/kitchen/plate/P = new(T)
	F.take_serving_dish(P)
	F.utensil_scooped(U)
	tableware_check(U.bite_state == 1 && U.dirty_dish, "a clean fork from a clean plate scoops a clean bite and gets dirty")
	F.utensil_scooped(U)
	tableware_check(U.bite_state == 1, "the same fork stays clean for the rest of that food")
	var/obj/item/weapon/reagent_containers/food/snacks/hardtack/G = new(T)
	var/obj/item/kitchen/plate/P2 = new(T)
	G.take_serving_dish(P2)
	G.utensil_scooped(U)
	tableware_check(U.bite_state == 2, "a fork dirty from another meal makes a dirty bite")
	U.clean_blood()
	var/obj/item/weapon/reagent_containers/food/snacks/hardtack/loose = new(T)
	loose.utensil_scooped(U)
	tableware_check(U.bite_state == 0, "food not in a dish gives no bonus")

/proc/tableware_reward_checks()
	var/turf/T = locate(8, 8, 1)
	var/mob/living/human/tableware_probe/H = new(T)
	var/obj/item/weapon/material/kitchen/utensil/spoon/U = new(T)
	H.mood = 50
	U.bite_state = 1
	U.meal_bite_eaten(H)
	tableware_check(H.mood == 53, "a clean bite lifts mood by 3")
	tableware_check(U.bite_state == 0, "the bite is used up")
	U.bite_state = 1
	U.meal_bite_eaten(H)
	tableware_check(H.mood == 53, "a second clean meal soon after does not stack")
	H.clean_meal_at -= 12000
	U.bite_state = 1
	U.meal_bite_eaten(H)
	tableware_check(H.mood == 56, "after 20 minutes a clean meal lifts mood again")
	H.dirty_dish_meal = "m1"
	U.bite_state = 2
	U.bite_meal = "m1"
	U.meal_bite_eaten(H)
	tableware_check(H.mood == 56 && H.dirty_dish_meal == "m1", "a dirty meal rolls at most once and gives no mood")

/proc/tableware_utensil_bite_checks()
	var/turf/T = locate(10, 10, 1)
	var/mob/living/human/tableware_probe/eater/H = new(T)
	H.stat = CONSCIOUS
	H.nutrition = 0
	var/obj/item/weapon/material/kitchen/utensil/fork/U = new(T)
	tableware_check(!("loaded_satisfaction" in U.get_saved_vars()) && !("loaded_meal_credit" in U.get_saved_vars()) && !("loaded_diet_flavours" in U.get_saved_vars()), "utensil scoop metadata is excluded from saves")

	// Clearing uneaten food resets all cached scoop metadata.
	var/obj/item/weapon/reagent_containers/food/snacks/prepared_meal/wash_meal = new(T)
	wash_meal.meal_quality = 3
	wash_meal.meal_reward_food = 4
	wash_meal.reagents.add_reagent("nutriment", 4, list("carrot" = 1))
	wash_meal.attackby(U, H)
	tableware_check(QDELETED(wash_meal) && U.loaded_is_prepared && U.loaded_meal_credit == 4, "final utensil scoop caches prepared meal metadata before qdel")
	U.reagents.clear_reagents()
	tableware_check(isnull(U.loaded) && !U.loaded_is_prepared && U.loaded_meal_quality == 0 && U.loaded_meal_credit == 0 && isnull(U.loaded_diet_flavours), "emptying an uneaten utensil clears cached bite metadata")

	// Eating a scooped prepared_meal triggers meal credit, note_meal, and diet_credit_dish even after qdel(src).
	var/obj/item/weapon/reagent_containers/food/snacks/prepared_meal/PM = new(T)
	PM.meal_quality = 3
	PM.meal_reward_food = 4
	PM.reagents.add_reagent("nutriment", 4, list("carrot" = 1))
	PM.attackby(U, H)
	tableware_check(QDELETED(PM), "single-scoop prepared meal deletes cleanly after caching metadata")
	H.mood = 50
	H.diet_enjoyment = 0
	U.attack(H, H)
	tableware_check(H.mood == 65 && H.diet_enjoyment > 0 && length(H.recent_meals) == 1, "eating scooped prepared meal applies mood floor, diet dish bonus, and meal note")

	// Eating a positive-satisfaction snack at a table satisfies NEED_EAT_WELL and table leisure.
	map.nomads = TRUE
	var/obj/structure/table/table = new(T)
	H.set_need(NEED_EAT_WELL, 250)
	H.mood = 50
	H.mood_leisure_next = null
	var/obj/item/weapon/reagent_containers/food/snacks/cookie/good_snack = new(T)
	good_snack.satisfaction = 6
	good_snack.biteamount = 2
	good_snack.attackby(U, H)
	U.attack(H, H)
	tableware_check(H.mood == 56 && H.get_need(NEED_EAT_WELL) == NEED_VALUE_MAX, "utensil bite applies satisfaction, table leisure, and eat-well need")

	// Negative-fraction satisfaction (-1 / 3) adjusts mood by -1 (+1 for orc) instead of truncating to 0.
	var/obj/item/weapon/reagent_containers/food/snacks/cookie/sour_snack = new(T)
	sour_snack.satisfaction = -1
	sour_snack.biteamount = 3
	sour_snack.attackby(U, H)
	H.mood = 50
	U.attack(H, H)
	tableware_check(H.mood == 49, "negative-fraction utensil satisfaction lowers mood by 1")
	H.orc = TRUE
	var/obj/item/weapon/reagent_containers/food/snacks/cookie/orc_snack = new(T)
	orc_snack.satisfaction = -1
	orc_snack.biteamount = 3
	orc_snack.attackby(U, H)
	H.mood = 50
	U.attack(H, H)
	tableware_check(H.mood == 51, "negative-fraction utensil satisfaction lifts orc mood by 1")
	H.orc = FALSE
	qdel(table)
	map.nomads = FALSE

	// Eating human meat with a utensil propagates source_type to taboo_on_eat/taboo_feast without runtime errors.
	var/prior_persistence = map.persistence
	map.persistence = TRUE
	H.taboo_nodes = list("hunger_3")
	H.taboo_feast_at = 0
	H.stats["stamina"] = list(50, 100)
	var/obj/item/weapon/reagent_containers/food/snacks/meat/human/long_pork = new(T)
	long_pork.raw = FALSE
	long_pork.attackby(U, H)
	tableware_check(U.loaded_source_type == /obj/item/weapon/reagent_containers/food/snacks/meat/human, "utensil scoop records human meat source_type")
	U.attack(H, H)
	tableware_check(H.taboo_feast_at > world.realtime && H.stats["stamina"][1] > 50, "human meat utensil bite triggers taboo_feast via source_type")
	H.taboo_nodes = null
	H.taboo_feast_at = 0
	H.stats["stamina"] = list(100, 100)
	if (!QDELETED(long_pork))
		qdel(long_pork)
	map.persistence = prior_persistence
