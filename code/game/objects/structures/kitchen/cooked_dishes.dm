// Better cooked dishes: station dishes, seasonings and garnishes.
//
// Station dishes: a grill, griddle, fryer or enclosed oven (the electric
// stove, griddle and fryer are crafted and wired in electric_cookers.dm) turns some raw
// ingredients into their own dish instead of plain "roasted" food. Campfires and
// fireplaces still roast. The dish keeps the ingredient's real food (scaled the
// same way roasting scales it), its germs are killed and its age carries over.
// The Crafting Atlas (scripts/atlas/interactions.py) reads the rows below.
//
// Seasoning: use salt, pepper (including a fresh red pepper or ground paprika),
// vinegar or a cooking oil (a container whose main contents are that seasoning,
// 1 unit) or a dried herb on cooked food. Garnish:
// fresh mint, parsley, a pickle, roasted seeds or jam (2 units). A dish takes
// each seasoning once and one garnish. Food cooked from salted meat is already
// salted.
//
// Dish quality is up to two seasonings plus one for a garnish (0-3). A seasoned
// dish tastes better, and eating four units of its food lifts mood to the same
// bounded floor as a prepared meal of that quality (cooked_meals.dm).

#define DISH_SEASON_UNITS 1
#define DISH_JAM_UNITS 2

/datum/station_dish
	var/station
	var/input
	var/output
	var/crumbed = FALSE // The chicken piece must be crumbed with flour first.

/datum/station_dish/New(_station, _input, _output, _crumbed = FALSE)
	..()
	station = _station
	input = _input
	output = _output
	crumbed = _crumbed

var/global/list/station_dishes = null

/// Returns the cached list of dishes the cooking stations can make, building it on first use.
/proc/station_dish_list()
	if (!station_dishes)
		station_dishes = list(
			new /datum/station_dish("grill", /obj/item/weapon/reagent_containers/food/snacks/meat, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/grilled_steak),
			new /datum/station_dish("grill", /obj/item/weapon/reagent_containers/food/snacks/rawcutlet, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/meat_skewer),
			new /datum/station_dish("grill", /obj/item/weapon/reagent_containers/food/snacks/salmonfillet, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/grilled_salmon),
			new /datum/station_dish("griddle", /obj/item/weapon/reagent_containers/food/snacks/egg, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/fried_egg),
			new /datum/station_dish("griddle", /obj/item/weapon/reagent_containers/food/snacks/chicken/breast, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/chicken_milanesa, TRUE),
			new /datum/station_dish("griddle", /obj/item/weapon/reagent_containers/food/snacks/rawschnitzel, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/schnitzel),
			new /datum/station_dish("griddle", /obj/item/weapon/reagent_containers/food/snacks/rawcrab, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/griddled_crab),
			new /datum/station_dish("fryer", /obj/item/weapon/reagent_containers/food/snacks/fishfillet, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/fried_fish),
			new /datum/station_dish("fryer", /obj/item/weapon/reagent_containers/food/snacks/grown/carrot, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/carrot_fries),
			new /datum/station_dish("fryer", /obj/item/weapon/reagent_containers/food/snacks/chicken/wing, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/fried_wing, TRUE),
			new /datum/station_dish("fryer", /obj/item/weapon/reagent_containers/food/snacks/chicken/drumstick, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/fried_drumstick, TRUE),
			new /datum/station_dish("fryer", /obj/item/weapon/reagent_containers/food/snacks/chicken/breast, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/chicken_katsu, TRUE),
			new /datum/station_dish("oven", /obj/item/weapon/reagent_containers/food/snacks/grown/potato, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/baked_potato),
			new /datum/station_dish("oven", /obj/item/weapon/reagent_containers/food/snacks/rawpretzel, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/pretzel),
		)
	return station_dishes

// Exact types only, so a subtype (human or poison frog meat) still roasts
// under its own name instead of hiding inside a dish.
/// Returns the dish station will make from food S, or null if it makes none.
/proc/station_dish_for(station, obj/item/weapon/reagent_containers/food/snacks/S)
	if (!station || !istype(S) || S.rotten || S.roasted || !S.reagents)
		return null
	for (var/datum/station_dish/D in station_dish_list())
		if (D.station != station || S.type != D.input)
			continue
		if (D.crumbed != (findtext(S.icon_state, "crumbed") > 0))
			continue
		return D
	return null

/obj/structure/oven
	var/dish_station = "oven" // Which station_dish rows this cooker uses; null roasts only.

/obj/structure/oven/fireplace
	dish_station = null

/obj/structure/oven/big
	dish_station = null

/obj/structure/oven/grill
	dish_station = "grill"

/obj/structure/oven/griddle
	dish_station = "griddle"

/obj/structure/oven/fryer
	dish_station = "fryer"

// Called from oven process() before plain roasting. TRUE when the item became a dish.
/// Cooks item I as a station dish in the oven. Returns TRUE when it was cooked.
/obj/structure/oven/proc/cook_station_dish(obj/item/I)
	var/datum/station_dish/row = station_dish_for(dish_station, I)
	if (!row)
		return FALSE
	var/obj/item/weapon/reagent_containers/food/snacks/S = I
	var/path = row.output
	var/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/D = new path(src)
	D.reagents.clear_reagents()
	D.reagents.maximum_volume = max(D.reagents.maximum_volume, S.reagents.total_volume * 5)
	S.reagents.trans_to_holder(D.reagents, S.reagents.total_volume)
	// The same scaling plain roasting gives, so a dish never makes extra food.
	D.reagents.multiply_reagent("nutriment", 5)
	D.reagents.multiply_reagent("protein", 3)
	D.reagents.del_reagent("food_poisoning")
	D.reagents.kill_germs()
	D.non_vegetarian = S.non_vegetarian
	D.radiation = S.radiation
	D.food_toxin_origin = S.food_toxin_origin
	D.salted_meat = S.salted_meat
	if (S.decay > 0 && D.decay > 0)
		D.decaytimer = S.food_age() * D.decay / S.decay
		D.food_decay()
	contents += D
	consume_processed_item(I)
	return TRUE

/////////////////////////////// Dishes ///////////////////////////////

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish
	name = "cooked dish"
	desc = "A properly cooked dish."
	volume = 60
	nutriment_amt = 0
	satisfaction = 10 // Plain roasted meat gives 8.
	roasted = TRUE // Cooked again it burns, like any roasted food.
	decay = 15*600
	rots = TRUE
	rotten_icon_state = "badrecipe"

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/grilled_steak
	name = "grilled steak"
	desc = "A thick slab of meat seared over the coals."
	icon_state = "meatstake"
	rotten_icon_state = "rottenmeat"
	filling_color = "#7A3D11"

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/meat_skewer
	name = "meat skewer"
	desc = "Strips of meat grilled on a skewer."
	icon_state = "kabob"
	rotten_icon_state = "rottenmeat"
	filling_color = "#A85340"

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/grilled_salmon
	name = "grilled salmon"
	desc = "A salmon fillet grilled until it flakes."
	icon_state = "cooked_salmonfillet"
	rotten_icon_state = "rotten_cooked_salmonfillet"
	filling_color = "#FF9E7A"
	decay = 12*600

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/fried_egg
	name = "fried egg"
	desc = "An egg fried on a hot griddle, the yolk still soft."
	icon_state = "friedegg"
	filling_color = "#FFDF78"
	decay = 12*600
	satisfaction = 8 // A plain egg gives 4, roasted 8; the griddle's edge is the soft yolk.

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/chicken_milanesa
	name = "chicken milanesa"
	desc = "A flattened, crumbed chicken breast pan-fried golden on the griddle."
	icon = 'icons/obj/food/chicken.dmi'
	icon_state = "chicken_milanesa"
	rotten_icon_state = "rotten_chicken_breast_flat"
	filling_color = "#D9A441"
	satisfaction = 12

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/schnitzel
	name = "schnitzel"
	desc = "A thin floured cutlet pan-fried crisp on the griddle."
	icon = 'icons/obj/complex_foods.dmi'
	icon_state = "schnitzel-cooked"
	rotten_icon_state = "schnitzel-breaded-rotten"
	filling_color = "#C8862F"
	satisfaction = 12

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/griddled_crab
	name = "griddled crab"
	desc = "Crab meat seared on a hot griddle until sweet and flaky."
	icon_state = "cooked_crabmeat"
	rotten_icon_state = "rotcooked_crabmeat"
	filling_color = "#F2E3D5"
	decay = 12*600

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/fried_fish
	name = "fried fish"
	desc = "Strips of fish fried crisp."
	icon_state = "fishfingers"
	rotten_icon_state = "rottenfillet"
	filling_color = "#FFDEFE"
	decay = 12*600

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/carrot_fries
	name = "carrot fries"
	desc = "Carrot sticks fried soft and sweet."
	icon_state = "carrotfries"
	filling_color = "#FFA500"
	rots = FALSE // Vegetables only spoil away; they do not turn to rotten meat.
	satisfaction = 8

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/fried_wing
	name = "fried chicken wing"
	desc = "A crumbed chicken wing fried crisp."
	icon = 'icons/obj/food/chicken.dmi'
	icon_state = "chicken_wing_fried"
	rotten_icon_state = "rotten_chicken_wing"
	filling_color = "#D9A441"
	satisfaction = 12

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/fried_drumstick
	name = "fried drumstick"
	desc = "A crumbed chicken drumstick fried crisp."
	icon = 'icons/obj/food/chicken.dmi'
	icon_state = "chicken_drumstick_fried"
	rotten_icon_state = "rotten_chicken_drumstick"
	filling_color = "#D9A441"
	satisfaction = 12

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/chicken_katsu
	name = "chicken katsu"
	desc = "A flattened, crumbed chicken breast deep-fried golden and sliced."
	icon_state = "katsu"
	filling_color = "#D9A441"
	satisfaction = 12

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/baked_potato
	name = "baked potato"
	desc = "A potato baked whole in its skin, soft and fluffy inside."
	icon_state = "loadedbakedpotato"
	filling_color = "#9C7A68"
	rots = FALSE
	decay = 20*600
	satisfaction = 8

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/pretzel
	name = "pretzel"
	desc = "A twist of bread with a dark, glossy crust from its dip in lye water."
	icon = 'icons/obj/food/lye_food.dmi'
	icon_state = "pretzel"
	rotten_icon_state = "pretzel" // Goes stale without rotting.
	filling_color = "#7A3E14"
	nutriment_desc = list("pretzel" = 3)
	decay = 35*600
	rots = FALSE

/////////////////////////////// Seasoning and garnish ///////////////////////////////

/obj/item/weapon/reagent_containers/food/snacks
	var/dish_seasoning = 0 // DISH_* bit flags
	var/dish_garnish = null // what garnishes it, as a phrase ("fresh mint")
	var/pickled = FALSE // set by pickle_food() (preserves.dm)

/// Returns TRUE when this food can be seasoned as a dish.
/obj/item/weapon/reagent_containers/food/snacks/proc/dish_can_season()
	if (rotten || raw || !reagents || istype(src, /obj/item/weapon/reagent_containers/food/snacks/prepared_meal))
		return FALSE
	return roasted || istype(src, /obj/item/weapon/reagent_containers/food/snacks/cooked_dish) || istype(src, /obj/item/weapon/reagent_containers/food/snacks/fries)

// Seasoning on the dish, counting salt from salted meat it was cooked from.
/// Returns the flags of the seasonings applied to this dish.
/obj/item/weapon/reagent_containers/food/snacks/proc/dish_seasoning_flags()
	. = dish_seasoning
	if (salted_meat && dish_can_season())
		. |= DISH_SALT

/// Returns how many seasoning flags are set in flags.
/proc/dish_flag_count(flags)
	. = 0
	for (var/bit in list(DISH_SALT, DISH_PEPPER, DISH_HERBS, DISH_VINEGAR, DISH_OIL))
		if (flags & bit)
			.++

/// Returns the dish's quality from its seasonings and garnish.
/obj/item/weapon/reagent_containers/food/snacks/proc/dish_quality()
	if (!dish_can_season())
		return 0
	return min(2, dish_flag_count(dish_seasoning_flags())) + (dish_garnish ? 1 : 0)

/// Returns the name of a seasoning flag.
/proc/dish_seasoning_name(flag)
	switch (flag)
		if (DISH_SALT)
			return "salt"
		if (DISH_PEPPER)
			return "pepper"
		if (DISH_HERBS)
			return "dried herbs"
		if (DISH_VINEGAR)
			return "vinegar"
		if (DISH_OIL)
			return "oil"
	return null

// The seasoning a container gives: its main reagent must be the seasoning, so
// seawater or a soup never counts as salt.
/// Returns the seasoning flag that a reagent id provides, or 0.
/proc/dish_reagent_seasoning(reagent_id)
	switch (reagent_id)
		if ("sodiumchloride")
			return DISH_SALT
		if ("blackpepper", "paprika", "capsaicin")
			return DISH_PEPPER
		if ("vinegar")
			return DISH_VINEGAR
		if ("olive_oil", "sunflower_oil", "cornoil")
			return DISH_OIL
	return 0

/// Returns the seasoning flag that item W provides, or 0.
/proc/dish_item_seasoning(obj/item/W)
	var/obj/item/weapon/reagent_containers/food/snacks/S = W
	if (!istype(S) || S.rotten)
		return 0
	if (istype(S, /obj/item/weapon/reagent_containers/food/snacks/grown/dried_mint))
		return DISH_HERBS
	if (istype(S, /obj/item/weapon/reagent_containers/food/snacks/grown/redpepper) && !S.pickled)
		return DISH_PEPPER
	return 0

/// Returns the garnish name item W provides, or null if it is not a garnish.
/proc/dish_item_garnish(obj/item/W)
	var/obj/item/weapon/reagent_containers/food/snacks/S = W
	if (!istype(S) || S.rotten)
		return null
	if (istype(S, /obj/item/weapon/reagent_containers/food/snacks/grown/mint))
		return "fresh mint"
	if (istype(S, /obj/item/weapon/reagent_containers/food/snacks/grown/parsley))
		return "parsley"
	if (istype(S, /obj/item/weapon/reagent_containers/food/snacks/pickle) || S.pickled)
		return "pickles"
	if (istype(S, /obj/item/weapon/reagent_containers/food/snacks/grown/sunflower_seeds) && S.roasted)
		return "roasted seeds"
	return null

// Called first from snacks attackby(). TRUE when the click seasoned or garnished
// the dish (or explained why not); FALSE leaves the click to the usual handling,
// such as salting raw meat to keep it.
/// Handles item W used on the dish by user, such as seasoning. Returns TRUE when handled.
/obj/item/weapon/reagent_containers/food/snacks/proc/dish_attackby(obj/item/W, mob/user)
	if (!W || !user || W == src || !dish_can_season())
		return FALSE
	var/obj/item/weapon/reagent_containers/RC = W
	var/flag = 0
	var/garnish = null
	var/reagent_id = null
	if (istype(RC, /obj/item/weapon/reagent_containers/food/snacks))
		flag = dish_item_seasoning(W)
		garnish = dish_item_garnish(W)
	else if (istype(RC) && RC.is_open_container())
		if (!RC.reagents || RC.reagents.total_volume <= 0)
			return FALSE
		reagent_id = RC.reagents.get_master_reagent_id()
		flag = dish_reagent_seasoning(reagent_id)
		if (flag && RC.reagents.get_reagent_amount(reagent_id) < DISH_SEASON_UNITS)
			flag = 0
		if (!flag && reagent_id == "jam" && RC.reagents.get_reagent_amount("jam") >= DISH_JAM_UNITS)
			garnish = "jam"
	if (!flag && !garnish)
		return FALSE
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
		to_chat(user, SPAN_WARNING("You cannot do that during persistence operations."))
		return TRUE
	if (flag)
		if (dish_seasoning_flags() & flag)
			return FALSE // Already seasoned with it; salt can still go on to preserve meat.
		dish_seasoning |= flag
	else
		if (dish_garnish)
			to_chat(user, SPAN_WARNING("\The [src] is already garnished with [dish_garnish]."))
			return TRUE
		dish_garnish = garnish
	// The seasoning or garnish goes into the dish: its food is eaten with it.
	if (reagent_id)
		var/units = garnish ? DISH_JAM_UNITS : DISH_SEASON_UNITS
		reagents.maximum_volume = max(reagents.maximum_volume, reagents.total_volume + units)
		var/data = RC.reagents.get_data(reagent_id)
		RC.reagents.remove_reagent(reagent_id, units)
		reagents.add_reagent(reagent_id, units, data)
	else
		var/obj/item/weapon/reagent_containers/food/snacks/S = W
		if (S.reagents && S.reagents.total_volume > 0)
			if (istype(S, /obj/item/weapon/reagent_containers/food/snacks/grown/redpepper) && !S.pickled)
				var/food = S.reagents.get_reagent_amount("nutriment")
				var/spice = min(DISH_SEASON_UNITS, S.reagents.get_reagent_amount("capsaicin"))
				reagents.maximum_volume = max(reagents.maximum_volume, reagents.total_volume + food + spice)
				if (food > 0)
					reagents.add_reagent("nutriment", food, S.reagents.get_data("nutriment"))
				if (spice > 0)
					reagents.add_reagent("capsaicin", spice)
			else
				reagents.maximum_volume = max(reagents.maximum_volume, reagents.total_volume + S.reagents.total_volume)
				S.reagents.trans_to_holder(reagents, S.reagents.total_volume)
		user.drop_from_inventory(S)
		qdel(S)
	if (!disgusting)
		satisfaction += garnish ? 3 : 2
	if (findtext(name, "seasoned ") != 1)
		name = "seasoned [name]"
	if (garnish)
		to_chat(user, SPAN_NOTICE("You garnish \the [src] with [garnish]."))
	else
		to_chat(user, SPAN_NOTICE("You season \the [src] with [dish_seasoning_name(flag)]."))
	return TRUE

/// Shows user the seasonings used on the dish when examined.
/obj/item/weapon/reagent_containers/food/snacks/proc/dish_examine(mob/user)
	if (!dish_can_season())
		return
	var/list/used = list()
	var/flags = dish_seasoning_flags()
	for (var/bit in list(DISH_SALT, DISH_PEPPER, DISH_HERBS, DISH_VINEGAR, DISH_OIL))
		if (flags & bit)
			used += dish_seasoning_name(bit)
	var/quality = dish_quality()
	if (!quality)
		to_chat(user, SPAN_NOTICE("It could be seasoned with salt, pepper, dried herbs, vinegar or oil, and garnished with fresh mint, parsley, pickles, roasted seeds or jam."))
		return
	var/text = used.len ? "Seasoned with [english_list(used)]." : "Not seasoned."
	if (dish_garnish)
		text += " Garnished with [dish_garnish]."
	to_chat(user, SPAN_NOTICE("[text] Dish quality: [quality]/3. A substantial helping can lift mood to [50 + 5 * quality]."))

// Called from take_food_bite() (cooked_meals.dm) with the food the bite took.
/// Credits H for eating a dish of its quality, given the food amount and flavours.
/obj/item/weapon/reagent_containers/food/snacks/proc/dish_bite_credit(mob/living/human/H, food, list/flavours)
	if (!ishuman(H) || food <= 0 || rotten)
		return
	var/quality = dish_quality()
	if (!quality)
		return
	H.credit_prepared_meal(quality, food)
	H.diet_credit_dish(quality, food, flavours)

#undef DISH_SEASON_UNITS
#undef DISH_JAM_UNITS
