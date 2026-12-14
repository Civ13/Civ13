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
