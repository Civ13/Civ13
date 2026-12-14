/*
 * Extreme weather gear: a polar expedition suit with mittens and boots for
 * the deep cold, an aluminized fire proximity suit and hood for working close
 * to fire, and a cooling vest with ice packs for extreme heat.
 * Art is drawn by tests/sprites/create_extreme_weather_gear.py.
 *
 * Hooks: human_life.dm passes the cold protection through
 * polar_cold_protection() and the felt temperature through
 * extreme_gear_felt_c().
 */

#define POLAR_GAIN 0.9 // share of the remaining heat loss a full polar set stops
#define POLAR_SHELL_DRY 0.8 // share of the wetness penalty a full polar shell keeps off
#define POLAR_TRAP_START_C 5 // above this the suit starts trapping body heat
#define POLAR_TRAP_MAX_C 12
#define PROXIMITY_MAX_HEAT 80000 // above the hottest burning (fire_burn_temperature)
#define COOLING_VEST_MAX 1800 // seconds of cooling from a full set of ice packs
#define COOLING_VEST_SNOW 600
#define COOLING_VEST_START_C 27
#define COOLING_VEST_FLOOR_C 24
#define COOLING_VEST_DROP_C 12

/obj/item/clothing
	var/polar_grade = FALSE // insulated, wind- and waterproof extreme cold gear

// ---- polar expedition gear ----------------------------------------------------

/obj/item/clothing/suit/storage/polar_suit
	name = "polar expedition suit"
	desc = "A one-piece insulated suit of quilted nylon with a fur-ruffed hood. It keeps out the deep cold, wind and wet snow of the polar regions, but it gets far too hot to wear in warm weather."
	icon = 'icons/obj/clothing/extreme_weather.dmi'
	icon_override = 'icons/mob/extreme_weather.dmi'
	icon_state = "polar_suit"
	item_state = "polar_suit"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_extreme_weather.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_extreme_weather.dmi',
		)
	w_class = ITEM_SIZE_LARGE
	body_parts_covered = HEAD|UPPER_TORSO|LOWER_TORSO|LEGS|ARMS
	cold_protection = HEAD|UPPER_TORSO|LOWER_TORSO|LEGS|ARMS
	min_cold_protection_temperature = SHOE_MIN_COLD_PROTECTION_TEMPERATURE
	flags_inv = HIDEJUMPSUIT|HIDETAIL|BLOCKHAIR
	polar_grade = TRUE
	wind_resist = 95
	rain_resist = 85
	slowdown = 0.1
	flammable = TRUE

/obj/item/clothing/suit/storage/polar_suit/equipped(mob/user, slot)
	..()
	var/mob/living/human/H = user
	if (istype(H) && slot == slot_wear_suit)
		H.update_hair() // the hood covers it

/obj/item/clothing/gloves/polar_mittens
	name = "polar mittens"
	desc = "Thick insulated overmitts on wrist cords. Fingers stay warm in them even in the deepest cold."
	icon = 'icons/obj/clothing/extreme_weather.dmi'
	icon_override = 'icons/mob/extreme_weather.dmi'
	icon_state = "polar_mittens"
	item_state = "polar_mittens"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_extreme_weather.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_extreme_weather.dmi',
		)
	body_parts_covered = HANDS
	cold_protection = HANDS
	min_cold_protection_temperature = SHOE_MIN_COLD_PROTECTION_TEMPERATURE
	polar_grade = TRUE

/obj/item/clothing/shoes/polar_boots
	name = "insulated polar boots"
	desc = "Fat white rubber boots with a sealed layer of air and felt inside. Feet stay warm and dry on ice and snow."
	icon = 'icons/obj/clothing/extreme_weather.dmi'
	icon_override = 'icons/mob/extreme_weather.dmi'
	icon_state = "polar_boots"
	item_state = "polar_boots"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_extreme_weather.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_extreme_weather.dmi',
		)
	body_parts_covered = FEET
	cold_protection = FEET
	min_cold_protection_temperature = SHOE_MIN_COLD_PROTECTION_TEMPERATURE
	polar_grade = TRUE

/// Returns the body weight (0 to 1) covered by worn polar gear.
/mob/living/human/proc/polar_coverage()
	var/covered = 0
	for (var/obj/item/clothing/C in list(head, wear_suit, w_uniform, shoes, gloves, wear_mask))
		if (C.polar_grade)
			covered |= C.get_cold_coverage()
	return get_thermal_protection(covered)

// Ordinary clothing stops at most 90% of the heat loss and a soaking halves
// it. Polar gear keeps most of the wet out and stops most of what is left,
// so a full set reaches 99%.
/// Returns cold protection (0 to 1) after worn polar gear improves protection from get_cold_protection().
/mob/living/human/proc/polar_cold_protection(protection)
	var/polar = polar_coverage()
	if (polar <= 0 || cold_protection_disabled_timer > 0)
		return protection
	if (cold_wetness > 0)
		protection = protection / (1 - 0.5 * cold_wetness) * (1 - 0.5 * cold_wetness * (1 - POLAR_SHELL_DRY * polar))
	return min(1, protection + (1 - protection) * POLAR_GAIN * polar)

// ---- fire proximity gear --------------------------------------------------------

/obj/item/clothing/suit/fire_proximity
	name = "fire proximity suit"
	desc = "A long coat of aluminized fabric that throws back the heat of a blaze. Worn with its hood it lets a firefighter walk right up to the flames."
	icon = 'icons/obj/clothing/extreme_weather.dmi'
	icon_override = 'icons/mob/extreme_weather.dmi'
	icon_state = "proximity_suit"
	item_state = "proximity_suit"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_extreme_weather.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_extreme_weather.dmi',
		)
	w_class = ITEM_SIZE_LARGE
	body_parts_covered = UPPER_TORSO|LOWER_TORSO|LEGS|ARMS
	heat_protection = UPPER_TORSO|LOWER_TORSO|LEGS|ARMS
	max_heat_protection_temperature = PROXIMITY_MAX_HEAT
	flags_inv = HIDEJUMPSUIT|HIDETAIL
	sun_shade = 60
	slowdown = 0.1
	flammable = FALSE

/obj/item/clothing/head/fire_proximity_hood
	name = "fire proximity hood"
	desc = "An aluminized hood that drapes over the shoulders, with a gold-tinted visor that reflects the glare and heat of a fire."
	icon = 'icons/obj/clothing/extreme_weather.dmi'
	icon_override = 'icons/mob/extreme_weather.dmi'
	icon_state = "proximity_hood"
	item_state = "proximity_hood"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_extreme_weather.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_extreme_weather.dmi',
		)
	body_parts_covered = HEAD|FACE|EYES
	heat_protection = HEAD
	max_heat_protection_temperature = PROXIMITY_MAX_HEAT
	flags_inv = BLOCKHAIR|HIDEMASK|HIDEEARS|HIDEEYES|HIDEFACE
	sun_shade = 100
	flammable = FALSE

// ---- cooling vest ---------------------------------------------------------------

// Pockets of ice packs on a nylon vest, worn over the uniform. It soaks up
// body heat until the packs have thawed; ice or packed snow refills them.
/obj/item/clothing/accessory/cooling_vest
	name = "cooling vest"
	desc = "A light nylon vest lined with pockets of ice packs. In fierce heat it keeps the wearer cool until the packs thaw. Pack it with a block of ice or a snow pile to refill it."
	icon = 'icons/obj/clothing/extreme_weather.dmi'
	icon_override = 'icons/mob/extreme_weather.dmi'
	icon_state = "cooling_vest"
	item_state = "cooling_vest"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_extreme_weather.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_extreme_weather.dmi',
		)
	slot = "overcloth"
	w_class = ITEM_SIZE_NORMAL
	var/cold_left = COOLING_VEST_MAX // seconds of cooling left in the packs

/obj/item/clothing/accessory/cooling_vest/examine(mob/user)
	..()
	if (cold_left <= 0)
		to_chat(user, SPAN_WARNING("The ice packs have thawed. Pack it with ice or snow."))
	else if (cold_left < COOLING_VEST_MAX / 4)
		to_chat(user, SPAN_NOTICE("The ice packs are nearly thawed."))
	else if (cold_left < COOLING_VEST_MAX * 3 / 4)
		to_chat(user, SPAN_NOTICE("The ice packs are half thawed."))
	else
		to_chat(user, SPAN_NOTICE("The ice packs are frozen hard."))

/obj/item/clothing/accessory/cooling_vest/attackby(obj/item/I, mob/user)
	if (try_refill(I, user))
		return
	return ..()

/// Refills the vest's packs from a block of ice or a snow pile, using it up.
/obj/item/clothing/accessory/cooling_vest/proc/try_refill(obj/item/I, mob/user)
	var/gain = 0
	if (istype(I, /obj/item/weapon/ice_block))
		gain = COOLING_VEST_MAX
	else if (istype(I, /obj/item/weapon/snowwall))
		gain = COOLING_VEST_SNOW
	if (!gain)
		return FALSE
	if (cold_left >= COOLING_VEST_MAX)
		to_chat(user, SPAN_NOTICE("The ice packs are already frozen hard."))
		return TRUE
	cold_left = min(COOLING_VEST_MAX, cold_left + gain)
	to_chat(user, SPAN_NOTICE("You pack \the [I] into the pockets of \the [src]."))
	qdel(I)
	return TRUE

/// Returns the worn cooling vest with the most cold left, or null.
/mob/living/human/proc/worn_cooling_vest()
	var/obj/item/clothing/accessory/cooling_vest/best = null
	for (var/obj/item/clothing/C in list(w_uniform, wear_suit))
		for (var/obj/item/clothing/accessory/cooling_vest/V in C.accessories)
			if (!best || V.cold_left > best.cold_left)
				best = V
	return best

// ---- felt temperature -----------------------------------------------------------

/// Returns the temperature this human feels at felt_c C once extreme gear has trapped or drawn off heat.
/mob/living/human/proc/extreme_gear_felt_c(felt_c)
	var/obj/item/clothing/suit/storage/polar_suit/P = wear_suit
	if (istype(P) && felt_c > POLAR_TRAP_START_C)
		felt_c += min(POLAR_TRAP_MAX_C, felt_c - POLAR_TRAP_START_C)
		if (felt_c >= 30 && prob(2))
			to_chat(src, SPAN_WARNING("You are sweating inside \the [P]. It is far too warm to wear here."))
	var/obj/item/clothing/accessory/cooling_vest/V = worn_cooling_vest()
	if (!V)
		return felt_c
	if (felt_c < 0)
		// Frost refreezes the packs slowly.
		V.cold_left = min(COOLING_VEST_MAX, V.cold_left + 2)
		return felt_c
	if (felt_c <= COOLING_VEST_START_C || V.cold_left <= 0)
		return felt_c
	V.cold_left--
	if (V.cold_left <= 0)
		to_chat(src, SPAN_WARNING("The ice packs in \the [V] have thawed."))
	return max(COOLING_VEST_FLOOR_C, felt_c - COOLING_VEST_DROP_C)

#undef POLAR_GAIN
#undef POLAR_SHELL_DRY
#undef POLAR_TRAP_START_C
#undef POLAR_TRAP_MAX_C
#undef PROXIMITY_MAX_HEAT
#undef COOLING_VEST_MAX
#undef COOLING_VEST_SNOW
#undef COOLING_VEST_START_C
#undef COOLING_VEST_FLOOR_C
#undef COOLING_VEST_DROP_C
