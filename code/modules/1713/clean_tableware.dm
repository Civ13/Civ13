// Clean tableware (docs/hygiene.md).
//
// Bowls (a fired clay bowl too), plates, trays and eating cutlery (forks,
// spoons, chopsticks) get dirty from a meal: a dish comes back dirty when the food on it is finished,
// and cutlery is dirty once it has scooped from a piece of food. Any wash
// cleans them: a sink, tap, washbasin, dishwasher, or fresh water with help
// intent.
//
// - Eating with clean cutlery from food served in a clean dish lifts mood by
//   CLEAN_MEAL_MOOD, at most once every CLEAN_MEAL_WAIT, and the bites never
//   touch your hands, so dirty hands carry no germs to them.
// - Food served in a dish dirty from an earlier meal, or eaten with cutlery
//   dirty from another meal, rolls once per meal for food poisoning at
//   DIRTY_DISH_POISON_CHANCE, scaled like the dirty-hands roll.
// - Any snack that needs no slicing and is not raw can be put on an empty
//   plate, tray or bowl by clicking it with the dish. The dish comes back when
//   the food is eaten.

#define CLEAN_MEAL_MOOD 3
#define CLEAN_MEAL_WAIT 12000
#define DIRTY_DISH_POISON_CHANCE 5
#define TABLEWARE_WATER_WASH_TIME 20
#define MEAL_BITE_NONE 0
#define MEAL_BITE_CLEAN 1
#define MEAL_BITE_DIRTY 2

// Saved: a dish or piece of cutlery left dirty after a meal.
/obj/item/var/dirty_dish = FALSE

/// Returns TRUE when this item is a dish or eating cutlery that gets dirty from meals.
/obj/item/proc/is_tableware()
	return FALSE

/obj/item/kitchen/is_tableware()
	return TRUE

/obj/item/trash/tray/is_tableware()
	return TRUE

/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl/is_tableware()
	return TRUE

/obj/item/weapon/material/kitchen/utensil/is_tableware()
	return scoop_food

/// Returns TRUE when path is a dish that food can be served in.
/proc/serving_dish_path(path)
	return ispath(path, /obj/item/kitchen) || ispath(path, /obj/item/trash/tray) || ispath(path, /obj/item/weapon/reagent_containers/food/drinks/clay/claybowl)

/obj/item/kitchen/clean_blood()
	. = ..()
	dirty_dish = FALSE

/obj/item/trash/tray/clean_blood()
	. = ..()
	dirty_dish = FALSE

/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl/clean_blood()
	. = ..()
	dirty_dish = FALSE

/obj/item/weapon/material/kitchen/utensil/clean_blood()
	. = ..()
	dirty_dish = FALSE
	dirty_from = null

/// Tells user whether the dish or cutlery is dirty.
/obj/item/proc/tableware_examine(mob/user)
	if (dirty_dish && is_tableware())
		to_chat(user, SPAN_WARNING("It is dirty from a meal. Wash it before you eat with it again."))

/obj/item/kitchen/examine(mob/user)
	. = ..()
	tableware_examine(user)

/obj/item/trash/tray/examine(mob/user)
	. = ..()
	tableware_examine(user)

/obj/item/weapon/reagent_containers/food/drinks/clay/claybowl/examine(mob/user)
	. = ..()
	tableware_examine(user)

/obj/item/weapon/material/kitchen/utensil/examine(mob/user)
	. = ..()
	tableware_examine(user)

// ---- serving food in a dish --------------------------------------------------

// Saved: the food sits in a dish that was dirty from an earlier meal.
/obj/item/weapon/reagent_containers/food/snacks/var/served_dirty = FALSE
/obj/item/weapon/reagent_containers/food/snacks/var/tmp/dish_rolled = FALSE
/obj/item/weapon/reagent_containers/food/snacks/var/tmp/meal_id = null

/// Returns an id for this piece of food that is never reused by later food.
/obj/item/weapon/reagent_containers/food/snacks/proc/meal_key()
	if (!meal_id)
		meal_id = "\ref[src]-[rand(1, 999999)]-[rand(1, 999999)]"
	return meal_id

/// Returns TRUE when the food sits in a dish.
/obj/item/weapon/reagent_containers/food/snacks/proc/served_in_dish()
	return serving_dish_path(trash)

/// Records dish I as the dish this food is served in.
/obj/item/weapon/reagent_containers/food/snacks/proc/take_serving_dish(obj/item/I)
	trash = I.type
	served_dirty = I.dirty_dish

/// Puts this food on the empty dish W held by user. Returns TRUE when the click was handled.
/obj/item/weapon/reagent_containers/food/snacks/proc/serve_on_dish(obj/item/W, mob/living/user)
	if (!istype(W) || !serving_dish_path(W.type) || !user || user.a_intent == I_HARM)
		return FALSE
	if (loc != user && !isturf(loc))
		return FALSE
	if (W.reagents && W.reagents.total_volume) // a clay bowl with something in it is not an empty dish
		return FALSE
	if (trash)
		to_chat(user, SPAN_WARNING("\The [src] is already served."))
		return TRUE
	if (raw)
		to_chat(user, SPAN_WARNING("Cook \the [src] before you serve it."))
		return TRUE
	if (is_sliceable())
		to_chat(user, SPAN_WARNING("Slice \the [src] before you serve it."))
		return TRUE
	take_serving_dish(W)
	to_chat(user, SPAN_NOTICE("You put \the [src] on \the [W]."))
	user.remove_from_mob(W)
	qdel(W)
	return TRUE

/// Marks the dish left over from finished food as dirty.
/obj/item/weapon/reagent_containers/food/snacks/proc/dirty_returned_dish(obj/item/dish)
	if (istype(dish) && dish.is_tableware())
		dish.dirty_dish = TRUE

/// Tells user whether the dish this food is served in is clean (called from snacks examine).
/obj/item/weapon/reagent_containers/food/snacks/proc/served_dish_examine(mob/user)
	if (served_in_dish())
		to_chat(user, served_dirty ? SPAN_WARNING("It is served in a dirty dish.") : "It is served in a clean dish.")

// ---- eating -------------------------------------------------------------------

/obj/item/weapon/material/kitchen/utensil/var/tmp/dirty_from = null // meal_key() of the food that dirtied it
/obj/item/weapon/material/kitchen/utensil/var/tmp/bite_state = MEAL_BITE_NONE
/obj/item/weapon/material/kitchen/utensil/var/tmp/bite_meal = null

/// Records whether the bite U just scooped from this food is clean, and dirties U.
/obj/item/weapon/reagent_containers/food/snacks/proc/utensil_scooped(obj/item/weapon/material/kitchen/utensil/U)
	var/meal = meal_key()
	var/utensil_clean = !U.dirty_dish || U.dirty_from == meal
	if (!utensil_clean || served_dirty)
		U.bite_state = MEAL_BITE_DIRTY
	else if (served_in_dish())
		U.bite_state = MEAL_BITE_CLEAN
	else
		U.bite_state = MEAL_BITE_NONE
	U.bite_meal = meal
	U.dirty_dish = TRUE
	U.dirty_from = meal

/mob/living/human/var/tmp/clean_meal_at = -CLEAN_MEAL_WAIT
/mob/living/human/var/tmp/dirty_dish_meal = null

/mob/living/human/persistence_runtime_var(key)
	return key == "clean_meal_at" || key == "dirty_dish_meal" || ..()

/// Applies what the bite on this cutlery means for H once it is eaten.
/obj/item/weapon/material/kitchen/utensil/proc/meal_bite_eaten(mob/living/human/H)
	var/state = bite_state
	bite_state = MEAL_BITE_NONE
	if (!ishuman(H))
		return
	if (state == MEAL_BITE_CLEAN)
		H.clean_meal_reward()
	else if (state == MEAL_BITE_DIRTY && H.dirty_dish_meal != bite_meal)
		H.dirty_dish_meal = bite_meal
		H.dirty_dish_bite(src)

/// Lifts mood for a meal eaten from clean dishes, at most once every CLEAN_MEAL_WAIT.
/mob/living/human/proc/clean_meal_reward()
	if (world.time - clean_meal_at < CLEAN_MEAL_WAIT)
		return FALSE
	clean_meal_at = world.time
	adjust_mood(CLEAN_MEAL_MOOD, "eating from clean dishes")
	to_chat(src, SPAN_NOTICE("Eating from a clean dish with clean cutlery lifts your mood."))
	return TRUE

/// Rolls food poisoning for eating from a dirty dish or with dirty cutlery.
/mob/living/human/proc/dirty_dish_bite(atom/source)
	if (prob(DIRTY_DISH_POISON_CHANCE * infection_chance_scale("food_poisoning")))
		reagents.add_reagent("food_poisoning", 1)
		log_food_toxin(src, source, list("food_poisoning" = 1), "first bite from a dirty dish or with dirty cutlery ([DIRTY_DISH_POISON_CHANCE]% roll)", "dirty-dish roll")
		return TRUE
	return FALSE

/// Rolls once per piece of food eaten by hand from a dirty dish.
/obj/item/weapon/reagent_containers/food/snacks/proc/dirty_dish_hand_bite(mob/living/human/H)
	if (!ishuman(H) || !served_dirty || dish_rolled)
		return
	dish_rolled = TRUE
	H.dirty_dish_bite(src)

// ---- washing in fresh water ---------------------------------------------------

/// Washes dirty tableware I in fresh water T on help intent. Returns TRUE when handled.
/proc/wash_tableware_in_water(obj/item/I, mob/living/human/H, turf/floor/beach/water/T)
	if (!istype(I) || !I.dirty_dish || !I.is_tableware() || !ishuman(H) || H.a_intent != I_HELP)
		return FALSE
	if (T.salty || istype(T, /turf/floor/beach/water/ice) || !T.Adjacent(H))
		return FALSE
	to_chat(H, SPAN_NOTICE("You start washing \the [I] in \the [T]."))
	if (!do_after(H, TABLEWARE_WATER_WASH_TIME, T) || QDELETED(I) || (H.l_hand != I && H.r_hand != I))
		return TRUE
	I.clean_blood()
	playsound(H.loc, 'sound/effects/watersplash.ogg', 30, TRUE)
	to_chat(H, SPAN_NOTICE("You wash \the [I]."))
	return TRUE

#undef CLEAN_MEAL_MOOD
#undef CLEAN_MEAL_WAIT
#undef DIRTY_DISH_POISON_CHANCE
#undef TABLEWARE_WATER_WASH_TIME
#undef MEAL_BITE_NONE
#undef MEAL_BITE_CLEAN
#undef MEAL_BITE_DIRTY
