// Food carriers: cheap, era-appropriate containers for carrying a meal.
// Each holds only food, drink and eating utensils, and slows how fast the
// food inside goes off compared with a pocket or backpack (step 300).
// Steps: wrapped 250, lidded 200, airtight 150, insulated 125. They never
// beat standing storage (jars 150, fridges 75), only what you carry.

#define FOOD_CARRIER_CARRIED_STEP 300

/obj/item/weapon/storage/food_carrier
	name = "food carrier"
	desc = "Something to carry a meal in."
	icon = 'icons/obj/food_carriers.dmi'
	icon_state = "cloth_bundle"
	item_state = "gerkit"
	w_class = ITEM_SIZE_SMALL
	max_w_class = ITEM_SIZE_SMALL
	max_storage_space = 6
	use_sound = "rustle"
	food_keeping = 250
	can_hold = new/list(
	/obj/item/weapon/reagent_containers/food/snacks,
	/obj/item/weapon/reagent_containers/food/drinks,
	/obj/item/weapon/reagent_containers/food/condiment,
	/obj/item/weapon/material/kitchen/utensil,
	/obj/item/kitchen/snack_bowl,
	/obj/item/kitchen/wood_bowl
	)

/// The decay step a carrier gives food directly inside it, or 0 when where is not a food carrier.
/proc/food_carrier_step(atom/where)
	var/obj/item/weapon/storage/S = where
	if (!istype(S))
		return 0
	return S.food_keeping

/obj/item/weapon/storage/food_carrier/examine(mob/user, distance = -1)
	..()
	to_chat(user, SPAN_NOTICE(food_carrier_keeping_text(food_keeping)))

/// Player text for how much longer food keeps at step than when simply carried.
/proc/food_carrier_keeping_text(step)
	if (step <= 0 || step >= FOOD_CARRIER_CARRIED_STEP)
		return "Food inside keeps no longer than in a pocket."
	var/times = round(FOOD_CARRIER_CARRIED_STEP / step, 0.1)
	return "Food inside keeps about [times] times as long as in a pocket or pack."

// Stone age: a meal wrapped in a big leaf and tied.
/obj/item/weapon/storage/food_carrier/leaf_wrap
	name = "leaf food wrap"
	desc = "A big leaf folded around a meal and tied with a strip of bark. Cheap and quick to make."
	icon_state = "leaf_wrap"
	w_class = ITEM_SIZE_TINY
	max_storage_space = 3
	use_sound = null

// Stone age: a square of cloth knotted around food, carried by the knot.
/obj/item/weapon/storage/food_carrier/cloth_bundle
	name = "cloth food bundle"
	desc = "A square of cloth knotted around a meal, carried by the knot."
	icon_state = "cloth_bundle"
	item_state = "plasticbag"
	max_storage_space = 5

// Stone age onward: a small lidded basket woven for a day's food.
/obj/item/weapon/storage/food_carrier/lunch_basket
	name = "lidded lunch basket"
	desc = "A small woven basket with a lid, sized for a day's food."
	icon_state = "lunch_basket"
	item_state = "bucket"
	w_class = ITEM_SIZE_NORMAL
	max_storage_space = 8

// Ancient and medieval: a bentwood or bamboo box with a snug lid.
/obj/item/weapon/storage/food_carrier/bento
	name = "bento box"
	desc = "A shallow box of thin bent wood or bamboo with a snug lid, divided for rice and side dishes."
	icon_state = "bento"
	food_keeping = 200
	max_storage_space = 6

// Medieval onward: stacked metal tiers clipped together under one handle.
/obj/item/weapon/storage/food_carrier/tiffin
	name = "tiffin carrier"
	desc = "Three stacked metal pots clipped together under one carrying handle, each with its own dish."
	icon_state = "tiffin"
	item_state = "steel_bucket"
	food_keeping = 200
	w_class = ITEM_SIZE_NORMAL
	max_storage_space = 9

// Industrial: a brown paper bag. The cheapest carrier, but it wears out.
/obj/item/weapon/storage/food_carrier/paper_bag
	name = "paper lunch bag"
	desc = "A flat-bottomed brown paper bag. Cheap to make, but it tears after enough use."
	icon_state = "paper_bag"
	item_state = "deliverypackage"
	w_class = ITEM_SIZE_TINY
	max_storage_space = 5
	food_keeping = 275
	var/uses_left = 20

/obj/item/weapon/storage/food_carrier/paper_bag/examine(mob/user, distance = -1)
	..()
	if (uses_left <= 5)
		to_chat(user, SPAN_WARNING("It is crumpled and close to tearing."))

/obj/item/weapon/storage/food_carrier/paper_bag/handle_item_insertion(obj/item/W, prevent_warning = FALSE)
	. = ..()
	if (!.)
		return
	uses_left--
	if (uses_left > 0)
		return
	var/turf/T = get_turf(src)
	if (T)
		visible_message(SPAN_WARNING("\The [src] tears open and spills what it held."))
		for (var/obj/item/I in contents)
			remove_from_storage(I, T)
	qdel(src)

/obj/item/weapon/storage/food_carrier/paper_bag/fire_act(temperature)
	var/turf/T = get_turf(src)
	if (T)
		for (var/obj/item/I in contents)
			remove_from_storage(I, T)
	qdel(src)

// Industrial: a round tin pail with a lid and a bail handle.
/obj/item/weapon/storage/food_carrier/lunch_pail
	name = "tin lunch pail"
	desc = "A round tin pail with a pressed lid and a wire bail handle, the working man's lunch carrier."
	icon_state = "lunch_pail"
	item_state = "steel_bucket"
	food_keeping = 200
	w_class = ITEM_SIZE_NORMAL
	max_storage_space = 8

// Modern: a moulded plastic box whose lid snaps airtight.
/obj/item/weapon/storage/food_carrier/plastic_box
	name = "plastic lunch box"
	desc = "A moulded plastic box with a lid that snaps shut airtight."
	icon_state = "plastic_box"
	food_keeping = 150
	max_storage_space = 6

// Late modern: a padded, lined bag that holds the cold in.
/obj/item/weapon/storage/food_carrier/cooler_bag
	name = "insulated lunch bag"
	desc = "A zippered bag of synthetic fabric with a padded, foil-lined inside that holds the cold in."
	icon_state = "cooler_bag"
	item_state = "toolbox_blue"
	food_keeping = 125
	w_class = ITEM_SIZE_NORMAL
	max_storage_space = 9

#undef FOOD_CARRIER_CARRIED_STEP
