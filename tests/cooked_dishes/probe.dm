// Native cooked dishes probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/game/objects/structures/kitchen/cooked_dishes.dm
// and its hooks in oven.dm, snacks.dm, cooked_meals.dm and preserves.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/dish_probe/New()
	map = src
/mob/living/human/dish_probe/New()
	icon_update = FALSE
	return
var/dish_failures = 0
var/dish_grid_power = FALSE
// Stands in for a live cable grid.
/obj/structure/oven/griddle/draw_cable_power()
	return dish_grid_power
var/dish_runtime_error = FALSE
/proc/dish_check(condition, label)
	if (!condition)
		dish_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	dish_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/dish_probe
		initialize_chemical_reactions()
		season = "SUMMER"
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		dish_station_checks()
		dish_electric_checks()
		dish_season_checks()
		dish_credit_checks()
	catch(var/exception/e)
		dish_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = dish_failures, "runtime_error" = dish_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// Cook one item at a fresh station and return what came out (or null).
/proc/dish_cook(station_type, obj/item/I, x)
	var/turf/T = locate(x, 10, 1)
	for (var/obj/item/O in T)
		qdel(O)
	var/obj/structure/oven/O = new station_type(T)
	I.loc = O
	O.process()
	. = null
	for (var/obj/item/weapon/reagent_containers/food/F in T)
		. = F
	qdel(O)

/proc/dish_station_checks()
	var/obj/item/weapon/reagent_containers/food/snacks/R
	R = dish_cook(/obj/structure/oven/grill, new /obj/item/weapon/reagent_containers/food/snacks/meat, 2)
	dish_check(istype(R, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/grilled_steak), "a grill turns raw meat into grilled steak")
	dish_check(R && R.reagents.get_reagent_amount("protein") == 15 && R.non_vegetarian && R.roasted, "the steak keeps the roasted meat's protein and is meat")
	R = dish_cook(/obj/structure/oven/fireplace, new /obj/item/weapon/reagent_containers/food/snacks/meat, 4)
	dish_check(R && R.type == /obj/item/weapon/reagent_containers/food/snacks/meat && R.roasted, "a campfire still roasts plain meat")
	R = dish_cook(/obj/structure/oven/grill, new /obj/item/weapon/reagent_containers/food/snacks/meat/human, 6)
	dish_check(R && R.type == /obj/item/weapon/reagent_containers/food/snacks/meat/human && R.roasted, "a meat subtype roasts under its own name")
	var/obj/item/weapon/reagent_containers/food/snacks/meat/rotten = new
	rotten.rot()
	R = dish_cook(/obj/structure/oven/grill, rotten, 8)
	dish_check(R && !istype(R, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish), "rotten meat is not made into a dish")
	R = dish_cook(/obj/structure/oven/griddle, new /obj/item/weapon/reagent_containers/food/snacks/egg, 10)
	dish_check(istype(R, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/fried_egg), "a griddle fries an egg")
	R = dish_cook(/obj/structure/oven/grill, new /obj/item/weapon/reagent_containers/food/snacks/egg, 12)
	dish_check(R && R.type == /obj/item/weapon/reagent_containers/food/snacks/egg, "a grill does not make a fried egg")
	var/obj/item/weapon/reagent_containers/food/snacks/chicken/wing/W = new
	R = dish_cook(/obj/structure/oven/fryer, W, 14)
	dish_check(R && R.type == /obj/item/weapon/reagent_containers/food/snacks/chicken/wing, "an uncrumbed wing only roasts in the fryer")
	W = new
	W.icon_state = "chicken_wing_crumbed"
	R = dish_cook(/obj/structure/oven/fryer, W, 16)
	dish_check(istype(R, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/fried_wing), "a crumbed wing fries")
	R = dish_cook(/obj/structure/oven/griddle, new /obj/item/weapon/reagent_containers/food/snacks/rawschnitzel, 24)
	dish_check(istype(R, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/schnitzel), "a griddle pan-fries a schnitzel")
	R = dish_cook(/obj/structure/oven/griddle, new /obj/item/weapon/reagent_containers/food/snacks/rawcrab, 26)
	dish_check(istype(R, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/griddled_crab) && !R.reagents.get_reagent_amount("food_poisoning"), "a griddle sears crab meat and kills its food poisoning")
	var/obj/item/weapon/reagent_containers/food/snacks/chicken/breast/B = new
	B.icon_state = "chicken_breast_flat_crumbed"
	R = dish_cook(/obj/structure/oven/fryer, B, 28)
	dish_check(istype(R, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/chicken_katsu), "a fryer turns a crumbed breast into katsu")
	B = new
	B.icon_state = "chicken_breast_flat_crumbed"
	R = dish_cook(/obj/structure/oven/griddle, B, 29)
	dish_check(istype(R, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/chicken_milanesa), "a griddle still makes milanesa from a crumbed breast")
	R = dish_cook(/obj/structure/oven, new /obj/item/weapon/reagent_containers/food/snacks/grown/potato, 18)
	dish_check(istype(R, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/baked_potato), "an oven bakes a potato")
	var/obj/item/weapon/reagent_containers/food/snacks/meat/salted = new
	salted.mark_salted_meat()
	R = dish_cook(/obj/structure/oven/grill, salted, 20)
	dish_check(R && R.dish_quality() == 1 && (R.dish_seasoning_flags() & DISH_SALT), "a steak from salted meat is already salted")
	var/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/fried_fish/F = new
	R = dish_cook(/obj/structure/oven/grill, F, 22)
	dish_check(istype(R, /obj/item/weapon/reagent_containers/food/snacks/badrecipe), "cooking a dish again burns it")

/proc/dish_season_checks()
	var/turf/T = locate(5, 20, 1)
	var/mob/living/human/dish_probe/H = new(T)
	var/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/grilled_steak/S = new(T)
	S.reagents.add_reagent("protein", 15)
	dish_check(S.dish_quality() == 0, "a fresh steak has quality 0")
	var/obj/item/weapon/reagent_containers/food/condiment/saltpile/salt = new(T)
	dish_check(S.dish_attackby(salt, H) && S.dish_quality() == 1 && S.reagents.get_reagent_amount("sodiumchloride") == 1 && salt.reagents.get_reagent_amount("sodiumchloride") == 9, "salt seasons the steak with one unit")
	dish_check(S.name == "seasoned grilled steak" && S.satisfaction == 12, "a seasoned dish is named and tastes better")
	dish_check(!S.dish_attackby(salt, H) && salt.reagents.get_reagent_amount("sodiumchloride") == 9, "a second pinch of salt is left to the usual salting")
	var/obj/item/weapon/reagent_containers/food/condiment/peppermill/pepper = new(T)
	dish_check(S.dish_attackby(pepper, H) && S.dish_quality() == 2, "pepper is a second seasoning")
	var/obj/item/weapon/reagent_containers/glass/preserve_jar/vinegar = new(T)
	vinegar.reagents.add_reagent("vinegar", 10)
	dish_check(S.dish_attackby(vinegar, H) && S.dish_quality() == 2, "a third seasoning does not raise quality past two")
	var/obj/item/weapon/reagent_containers/food/snacks/pickle/P = new(T)
	dish_check(S.dish_attackby(P, H) && S.dish_quality() == 3 && S.dish_garnish == "pickles" && QDELETED(P), "a pickle garnishes the dish and is used up")
	var/obj/item/weapon/reagent_containers/food/snacks/grown/mint/M = new(T)
	dish_check(S.dish_attackby(M, H) && !QDELETED(M) && S.dish_garnish == "pickles", "a dish takes one garnish")

	var/obj/item/weapon/reagent_containers/food/snacks/meat/raw = new(T)
	dish_check(!raw.dish_attackby(salt, H), "raw meat is left to the salting route")
	var/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/fried_egg/E = new(T)
	var/obj/item/weapon/reagent_containers/glass/preserve_jar/sea = new(T)
	sea.reagents.add_reagent("water", 15)
	sea.reagents.add_reagent("sodiumchloride", 1)
	dish_check(!E.dish_attackby(sea, H) && E.dish_quality() == 0, "salty water does not season")
	var/obj/item/weapon/reagent_containers/glass/preserve_jar/jam = new(T)
	jam.reagents.add_reagent("jam", 5)
	dish_check(E.dish_attackby(jam, H) && E.dish_garnish == "jam" && jam.reagents.get_reagent_amount("jam") == 3, "jam garnishes with two units")
	var/obj/item/weapon/reagent_containers/food/snacks/grown/sunflower_seeds/seeds = new(T)
	var/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/baked_potato/B = new(T)
	dish_check(!B.dish_attackby(seeds, H) && !QDELETED(seeds), "raw seeds are not a garnish")
	seeds.roasted = TRUE
	dish_check(B.dish_attackby(seeds, H) && B.dish_garnish == "roasted seeds", "roasted seeds garnish")
	var/obj/item/weapon/reagent_containers/food/snacks/grown/carrot/C = new(T)
	pickle_food(C)
	var/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/carrot_fries/CF = new(T)
	dish_check(CF.dish_attackby(C, H) && CF.dish_garnish == "pickles", "a crock-pickled vegetable garnishes")
	var/obj/item/weapon/reagent_containers/food/snacks/grown/dried_mint/DM = new(T)
	dish_check(CF.dish_attackby(DM, H) && (CF.dish_seasoning & DISH_HERBS), "dried mint is a dried-herb seasoning")
	var/obj/item/weapon/reagent_containers/food/snacks/grown/redpepper/RP = new(T)
	dish_check(CF.dish_attackby(RP, H) && (CF.dish_seasoning & DISH_PEPPER) && CF.reagents.get_reagent_amount("capsaicin") == 1 && QDELETED(RP), "a fresh red pepper seasons with one unit of capsaicin")
	var/obj/item/weapon/reagent_containers/food/snacks/grown/redpepper/rotten_pepper = new(T)
	rotten_pepper.rotten = TRUE
	var/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/baked_potato/BP2 = new(T)
	dish_check(!BP2.dish_attackby(rotten_pepper, H) && !QDELETED(rotten_pepper) && BP2.dish_quality() == 0, "a rotten red pepper does not season")
	var/obj/item/weapon/reagent_containers/food/snacks/grown/redpepper/pickled_pepper = new(T)
	pickle_food(pickled_pepper)
	dish_check(BP2.dish_attackby(pickled_pepper, H) && BP2.dish_garnish == "pickles" && !(BP2.dish_seasoning & DISH_PEPPER) && BP2.reagents.get_reagent_amount("vinegar") == 1 && QDELETED(pickled_pepper), "a pickled red pepper garnishes and keeps its brine vinegar")
	var/obj/item/weapon/reagent_containers/glass/mortar/mortar = new(T)
	var/obj/item/weapon/reagent_containers/food/snacks/grown/redpepper/grind_pepper = new(T)
	dish_check(mortar_grind_result(grind_pepper) ~= list("paprika" = 5), "a red pepper grinds into five paprika in a mortar")
	mortar.reagents.add_reagent("paprika", 5)
	dish_check(BP2.dish_attackby(mortar, H) && (BP2.dish_seasoning & DISH_PEPPER) && BP2.dish_quality() == 2 && BP2.reagents.get_reagent_amount("paprika") == 1 && mortar.reagents.get_reagent_amount("paprika") == 4, "paprika from a mortar seasons the dish with one unit")
	var/obj/item/weapon/reagent_containers/food/snacks/grown/potato/plain = new(T)
	dish_check(!plain.dish_attackby(pepper, H), "uncooked produce cannot be seasoned")

/proc/dish_credit_checks()
	var/mob/living/human/dish_probe/H = new(locate(8, 20, 1))
	var/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/grilled_steak/S = new(locate(8, 20, 1))
	S.dish_seasoning = DISH_SALT | DISH_PEPPER
	S.dish_garnish = "parsley"
	H.mood = 50
	S.dish_bite_credit(H, 4, list())
	dish_check(H.mood == 65, "four units of a quality 3 dish lift mood to 65")
	H.mood = 50
	var/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/grilled_steak/plain = new(locate(8, 20, 1))
	plain.dish_bite_credit(H, 4, list())
	dish_check(H.mood == 50, "an unseasoned dish gives no meal floor")
	S.rot()
	H.mood = 50
	S.dish_bite_credit(H, 4, list())
	dish_check(H.mood == 50, "a rotten dish gives no meal floor")

/proc/dish_electric_checks()
	var/turf/T = locate(5, 25, 1)
	var/obj/structure/oven/griddle/G = new(T)
	G.fuel = 0
	var/mob/living/human/dish_probe/H = new(locate(6, 25, 1))
	dish_check(G.electric_cooker && G.powerneeded > 0, "the griddle is an electric cooker")
	dish_check(!G.electric_cooker_charge(H) && G.fuel == 0, "an unwired griddle gets no heat from the grid")
	G.attack_hand(H)
	dish_check(!G.on, "an unwired, unfuelled griddle does not switch on")
	dish_grid_power = TRUE
	G.anchored = FALSE
	dish_check(!G.electric_cooker_charge(H), "a loose griddle draws no power")
	G.anchored = TRUE
	G.attack_hand(H)
	dish_check(G.on && G.fuel == 0, "a powered griddle switches on and spends one cycle of grid heat")
	dish_grid_power = FALSE
	var/obj/structure/oven/stove/old/S = new(locate(8, 25, 1))
	dish_check(!S.electric_cooker, "the old gas stove stays fuel-only")
	qdel(G)
	qdel(S)
	qdel(H)
