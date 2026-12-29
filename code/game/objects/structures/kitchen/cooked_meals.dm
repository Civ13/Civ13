// Original Civ13 recipes; PS13's shared meal mood event inspired the bounded tiers.
/obj/structure/pot
	var/meal_portions = 0
	var/meal_quality = 0
	var/meal_has_meat = FALSE
	var/tmp/meal_cooking = FALSE
	var/ingredient_cap = 15 // most ingredients the pot takes

// Portions one cooking of count ingredients makes; bigger kettles override it.
/// Returns how many portions a meal batch makes.
/obj/structure/pot/proc/meal_batch(count)
	return 3

/obj/structure/pot/persistence_runtime_var(key)
	return key == "meal_cooking" || ..()

/// Returns TRUE when an oven next to the pot is hot enough to cook.
/obj/structure/pot/proc/meal_heat()
	if (!get_turf(src))
		return FALSE
	for (var/obj/structure/oven/O in range(1, src))
		if (O.on && !storey_out_of_reach(src, O))
			return TRUE
	return FALSE

/// Returns which fires cook in this pot, and names a lit fire beside it that does not.
/obj/structure/pot/proc/meal_heat_hint()
	. = "It needs a lit campfire, fire pit, stove or oven within one tile. A campfire or fire pit keeps burning, but a stove or oven goes out after each firing."
	for (var/obj/structure/S in range(1, src))
		if ((istype(S, /obj/structure/brazier) || istype(S, /obj/structure/heatsource)) && S.vars["on"] && !storey_out_of_reach(src, S))
			return "\The [S] beside it can't heat a pot this big. [.]"

// Only substantial, intact ingredients count. Duplicate vegetables add food,
// but never a second variety. No arbitrary chemical mixture earns meal quality.
/// Returns the meal the pot's contents make, or null.
/obj/structure/pot/proc/meal_recipe()
	var/starch = FALSE
	var/protein = FALSE
	var/list/vegetables = list()
	var/volume = reagents.total_volume
	var/nutrition = 0
	if (!contents.len || contents.len > ingredient_cap)
		return 0
	for (var/obj/item/I in contents)
		if (!istype(I, /obj/item/weapon/reagent_containers/food/snacks))
			return 0
		var/obj/item/weapon/reagent_containers/food/snacks/F = I
		if (F.rotten || !F.reagents)
			return 0
		var/food = F.reagents.get_reagent_amount("nutriment") + F.reagents.get_reagent_amount("protein")
		if (food < 1)
			return 0
		volume += F.reagents.total_volume
		nutrition += food
		if (istype(F, /obj/item/weapon/reagent_containers/food/snacks/grown/potato) || istype(F, /obj/item/weapon/reagent_containers/food/snacks/grown/corn))
			starch = TRUE
		else if (istype(F, /obj/item/weapon/reagent_containers/food/snacks/meat) || istype(F, /obj/item/weapon/reagent_containers/food/snacks/grown/beans))
			protein = TRUE
		else if (istype(F, /obj/item/weapon/reagent_containers/food/snacks/grown/carrot))
			vegetables |= "carrot"
		else if (istype(F, /obj/item/weapon/reagent_containers/food/snacks/grown/cabbage))
			vegetables |= "cabbage"
		else if (istype(F, /obj/item/weapon/reagent_containers/food/snacks/grown/tomato))
			vegetables |= "tomato"
		else
			return 0
	if (!starch || !vegetables.len || nutrition < 4 || volume > reagents.maximum_volume)
		return 0
	// Seasoning is salt added to fresh water. Any salt water in the pot makes
	// the dish salty instead, and adding more salt can't fix that.
	var/salt = reagents.get_reagent_amount("sodiumchloride")
	if (protein && vegetables.len >= 2 && salt >= 0.5 && !salt_water && !reagents_are_brine(reagents, fullness))
		return 3
	return protein ? 2 : 1

/// Returns TRUE when the pot is ready for H to start cooking a meal.
/obj/structure/pot/proc/meal_ready(mob/living/human/H)
	return istype(H) && H.stat == CONSCIOUS && H.loc && get_turf(src) && H.z == z && within_reach(H, src) && fullness == 100 && (state == STATE_WATER || state == STATE_BOILING) && !meal_portions && meal_heat() && meal_recipe()

/// Waits briefly while this human tends pot P. Returns TRUE if they were not interrupted.
/mob/living/human/proc/meal_cooking_wait(obj/structure/pot/P)
	return do_after(src, 10, P)

/obj/structure/pot/verb/prepare_meal()
	set src in oview(1)
	set name = "Prepare meal"
	set category = null
	cook_meal(usr)

/// Starts cooking a meal in the pot for H. Returns FALSE when it is not ready.
/obj/structure/pot/proc/cook_meal(mob/living/human/H)
	if (!meal_cooking && meal_recipe() && !meal_heat())
		to_chat(H, SPAN_WARNING("\The [src] isn't being heated. [meal_heat_hint()]"))
		return FALSE
	if (meal_cooking || !meal_ready(H))
		to_chat(H, "Fill the pot with water, add potato or corn and carrot, cabbage or tomato, and light a fire beside it. Ingredients must fit, be substantial and not rotten.")
		return FALSE
	meal_cooking = TRUE
	var/list/ingredients = contents.Copy()
	for (var/i in 1 to 6)
		if (!H.meal_cooking_wait(src) || !meal_ready(H) || contents.len != ingredients.len)
			meal_cooking = FALSE
			return FALSE
		for (var/obj/item/I in ingredients)
			if (I.loc != src)
				meal_cooking = FALSE
				return FALSE
	meal_quality = meal_recipe()
	meal_has_meat = FALSE
	for (var/obj/item/weapon/reagent_containers/food/snacks/F in ingredients)
		meal_has_meat = meal_has_meat || F.non_vegetarian
		F.reagents.trans_to_holder(reagents, F.reagents.total_volume)
		qdel(F)
	clean_boiled_reagents(reagents)
	meal_portions = meal_batch(ingredients.len)
	state = STATE_STEWING
	fullness = 0 // Cooking water is spent; no nutrition or hydration is created.
	meal_cooking = FALSE
	update_icon()
	visible_message("[H] finishes preparing [meal_portions] portions of [meal_quality == 3 ? "seasoned hearty stew" : (meal_quality == 2 ? "hearty stew" : "vegetable potage")].")
	return TRUE

/// Serves a portion of the cooked meal into bowl I held by H. Returns TRUE when served.
/obj/structure/pot/proc/serve_meal(obj/item/I, mob/living/human/H)
	if (!meal_portions || meal_cooking || !H || H.stat != CONSCIOUS || H.z != z || !within_reach(H, src) || !get_turf(src))
		return FALSE
	if (!is_stew_bowl(I) || (H.l_hand != I && H.r_hand != I))
		to_chat(H, SPAN_NOTICE(STEW_SERVING_HINT))
		return FALSE
	if (!stew_bowl_empty(I, H))
		return FALSE
	var/slot = H.l_hand == I ? slot_l_hand : slot_r_hand
	var/obj/item/weapon/reagent_containers/food/snacks/prepared_meal/M = new(get_turf(src))
	M.meal_quality = meal_quality
	M.non_vegetarian = meal_has_meat
	M.name = meal_quality == 3 ? "seasoned hearty stew" : (meal_quality == 2 ? "hearty stew" : "vegetable potage")
	M.take_serving_dish(I) // clean_tableware.dm
	M.icon_state = stew_bowl_icon_state(I)
	// Divide the remaining pool, then debit it. The final bowl gets the remainder.
	reagents.trans_to_holder(M.reagents, reagents.total_volume / meal_portions)
	M.meal_reward_food = M.reagents.get_reagent_amount("nutriment") + M.reagents.get_reagent_amount("protein")
	H.remove_from_mob(I)
	qdel(I)
	H.equip_to_slot(M, slot)
	meal_portions--
	if (!meal_portions)
		state = STATE_EMPTY
		food_toxin_origin = null
		salt_water = FALSE
		meal_quality = 0
		meal_has_meat = FALSE
		stew_ticks = 0
	update_icon()
	return TRUE

/obj/item/weapon/reagent_containers/food/snacks/prepared_meal
	name = "prepared meal"
	desc = "A properly cooked meal. Eat four units of food to enjoy its bounded mood benefit."
	icon_state = "stew_wood"
	trash = /obj/item/kitchen/wood_bowl
	nutriment_amt = 0
	volume = 100
	satisfaction = 0
	bitesize = 3
	var/meal_quality = 0
	var/meal_reward_food = 0 // Finite paid credit; refilling a bowl cannot renew quality.

/obj/item/weapon/reagent_containers/food/snacks/prepared_meal/examine(mob/user)
	..()
	to_chat(user, "Meal quality: [meal_quality]/3. A substantial helping can lift mood to [50 + 5 * clamp(meal_quality, 0, 3)]; repeated bites do not stack above that level.")

/mob/living/human
	var/meal_food_credit = 0
	var/meal_credit_quality = 0

// Durable bounded progress, no action references, timers or hunger multipliers.
/// Credits this human with preparing food of the given quality, for meal skill progress.
/mob/living/human/proc/credit_prepared_meal(quality, food)
	quality = clamp(round(quality), 0, 3)
	if (!quality || food <= 0)
		return
	if (meal_credit_quality != quality)
		meal_food_credit = 0
	meal_credit_quality = quality
	meal_food_credit = clamp(meal_food_credit, 0, 4) + min(food, 100)
	if (meal_food_credit >= 4)
		meal_food_credit = 0
		var/floor_mood = 50 + 5 * quality
		if (mood < floor_mood)
			set_mood(floor_mood, "a properly prepared meal")
			to_chat(src, "The properly prepared meal lifts your spirits.")
		need_note_meal()
		if (locate(/obj/structure/table) in range(1, src))
			mood_leisure("a meal at a table", 3, 6000)

/// Has H take a bite of amount from the food and credits its nutrition and flavours.
/obj/item/weapon/reagent_containers/food/snacks/proc/take_food_bite(mob/living/human/H, amount)
	var/before = reagents.get_reagent_amount("nutriment") + reagents.get_reagent_amount("protein")
	var/list/diet_flavours = diet_lineage_shares(reagents)
	var/value_before = nutriments_value()
	var/meal_nutrients = ishuman(H) ? H.diet_food_summary(src) : ""
	if (ishuman(H))
		amount = H.dental_bite(src, amount) // dentistry.dm: plaque and chewing
	reagents.trans_to_mob(H, amount, CHEM_INGEST)
	if (ishuman(H))
		H.note_meal(name, value_before - nutriments_value(), meal_nutrients) // diet/calories.dm, for Body Status
	var/food_eaten = max(0, before - reagents.get_reagent_amount("nutriment") - reagents.get_reagent_amount("protein"))
	if (istype(src, /obj/item/weapon/reagent_containers/food/snacks/prepared_meal))
		var/obj/item/weapon/reagent_containers/food/snacks/prepared_meal/M = src
		var/paid_credit = min(food_eaten, max(0, M.meal_reward_food))
		M.meal_reward_food = max(0, M.meal_reward_food - food_eaten)
		if (!rotten)
			H.credit_prepared_meal(M.meal_quality, paid_credit)
			H.diet_credit_dish(M.meal_quality, paid_credit, diet_flavours)
	else
		dish_bite_credit(H, food_eaten, diet_flavours) // cooked_dishes.dm
