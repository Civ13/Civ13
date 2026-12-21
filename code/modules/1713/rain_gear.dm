// Rain gear: clothing, capes, umbrellas, waterproofing and drying.
//
// Every rain check goes through rain_on_mob() and rain_gear_wind_at(), so the
// moving weather systems only need to change those two procs.
//
// Rain resistance is a percent of soaking blocked. Worn pieces stack as
// independent layers: 1 - (1 - a)(1 - b)..., capped at RAIN_PROTECTION_CAP.

#define RAIN_PROTECTION_CAP 0.95
#define RAIN_WETTING_BASE 0.01 // wetness per Life tick in steady rain, before gear
#define FIRE_DRYING_RATE 0.03 // wetness lost per Life tick next to a lit fire
#define FIRE_DRYING_RANGE 2
#define WRING_OUT_FLOOR 0.3 // wringing leaves clothes damp, not dry
#define WRING_OUT_TIME 50
#define WET_SLOWDOWN_MAX 0.6 // movement delay added when soaked through
#define UMBRELLA_SHADE_C 6 // sun shade under an open umbrella in hot weather
#define UMBRELLA_SHADE_FLOOR_C 25
#define WATERPROOF_REAGENT_USE 5
#define WATERPROOF_APPLY_TIME 40

/obj/item/clothing
	var/rain_resist = 0 // percent of soaking blocked while worn
	var/waterproof_resist = 0 // percent from a rubbed-in grease or oil finish
	var/waterproof_left = 0 // Life ticks of rain the finish still lasts
	var/cape_wearable = FALSE // can be fastened over a uniform, coat or armor as a cape

// Suits take one cape fastened over them, and one sewn-in fitting.
/obj/item/clothing/suit
	rain_resist = 10
	valid_accessory_slots = list("cape", "fitting") // fitting: a sleeve sheath (worn_tools.dm)
	restricted_accessory_slots = list("cape", "fitting")

/obj/item/clothing/head
	rain_resist = 10

/obj/item/clothing/suit/storage/coat
	rain_resist = 25

// Existing gear that should keep rain off.
/obj/item/clothing/suit/cape
	rain_resist = 35
	cape_wearable = TRUE
/obj/item/clothing/suit/storage/coat/fur
	rain_resist = 40
/obj/item/clothing/suit/prehistoricfurcoat
	rain_resist = 30
/obj/item/clothing/suit/storage/jacket/custom/poncho
	rain_resist = 60
/obj/item/clothing/suit/storage/coat/ww2/japcoat_rain
	rain_resist = 80
/obj/item/clothing/suit/nbcponcho
	rain_resist = 90
/obj/item/clothing/head/hooded_cape
	rain_resist = 35
/obj/item/clothing/head/strawhat
	rain_resist = 30
/obj/item/clothing/head/furhat
	rain_resist = 20
/obj/item/clothing/accessory/custom/cape
	rain_resist = 30

// Effective resistance of one worn piece, including a grease finish.
/// Returns the clothing's rain resistance, higher while its waterproofing lasts.
/obj/item/clothing/proc/get_rain_resist()
	if (waterproof_left > 0)
		return max(rain_resist, waterproof_resist)
	return rain_resist

// A grease finish wears off only while rain is actually falling on it.
/// Uses up one step of the clothing's waterproofing.
/obj/item/clothing/proc/weather_waterproofing()
	if (waterproof_left <= 0)
		return
	waterproof_left--
	if (waterproof_left <= 0)
		waterproof_left = 0
		waterproof_resist = 0
		if (ismob(loc))
			to_chat(loc, SPAN_WARNING("The grease on \the [src] has washed out."))

/// Gives the clothing temporary waterproofing of strength resist lasting ticks. Returns TRUE when applied.
/obj/item/clothing/proc/apply_waterproofing(resist, ticks)
	if (resist <= 0 || ticks <= 0)
		return FALSE
	waterproof_resist = min(resist, 100)
	waterproof_left = ticks
	return TRUE

/// Tells user how well the clothing keeps out rain.
/obj/item/clothing/proc/examine_rain_gear(mob/user)
	var/resist = get_rain_resist()
	if (resist >= 75)
		to_chat(user, SPAN_NOTICE("It keeps the rain out very well."))
	else if (resist >= 40)
		to_chat(user, SPAN_NOTICE("It sheds a good deal of rain."))
	else if (resist >= 25)
		to_chat(user, SPAN_NOTICE("It keeps off some rain."))
	if (waterproof_left > 0)
		to_chat(user, SPAN_NOTICE("It has been rubbed with grease to shed water."))

// Grease or oil that can be rubbed into a garment, by reagent id:
// list(resist percent, rain ticks it lasts).
/// Returns the table of reagents that can waterproof clothing, with their strength and duration.
/proc/waterproofing_reagents()
	var/static/list/sources
	if(!sources)
		sources = list(
			"lard" = list(60, 1800),
			"olive_oil" = list(45, 1200),
			"cornoil" = list(45, 1200))
	return sources

// Rub grease from a held container into this garment. TRUE when handled.
/// Tries to waterproof the clothing with the reagent container I for user. Returns TRUE when handled.
/obj/item/clothing/proc/try_waterproof(obj/item/I, mob/user)
	if (!istype(I, /obj/item/weapon/reagent_containers) || !I.reagents)
		return FALSE
	if (!(istype(src, /obj/item/clothing/suit) || istype(src, /obj/item/clothing/head) || cape_wearable))
		return FALSE
	var/list/sources = waterproofing_reagents()
	var/source_id = null
	for (var/id in sources)
		if (I.reagents.get_reagent_amount(id) >= WATERPROOF_REAGENT_USE)
			source_id = id
			break
	if (!source_id)
		return FALSE
	if (!I.is_open_container())
		to_chat(user, SPAN_WARNING("Open \the [I] before rubbing in the grease."))
		return TRUE
	to_chat(user, SPAN_NOTICE("You start rubbing grease into \the [src]..."))
	if (!do_after(user, WATERPROOF_APPLY_TIME, src) || QDELETED(src) || QDELETED(I) || !I.is_open_container() || !I.reagents)
		return TRUE
	if (I.reagents.get_reagent_amount(source_id) < WATERPROOF_REAGENT_USE || !I.reagents.remove_reagent(source_id, WATERPROOF_REAGENT_USE))
		return TRUE
	var/list/stats = sources[source_id]
	apply_waterproofing(stats[1], stats[2])
	to_chat(user, SPAN_NOTICE("You work the grease into \the [src]. It will shed rain for a while."))
	return TRUE

/*
 * Capes over clothing. A cape_wearable suit fastened onto a uniform, coat or
 * armor rides along as a "cape" accessory that holds the real cape inside it,
 * so taking it off gives back the same item.
 */
/obj/item/clothing/accessory/worn_cape
	name = "cape"
	desc = "A cape fastened over clothing."
	icon = 'icons/obj/clothing/suits.dmi'
	slot = "cape"
	icon_override = 'icons/mob/suit.dmi'
	ripable = FALSE

/// Returns the suit wrapped inside this worn cape, or null.
/obj/item/clothing/accessory/worn_cape/proc/get_cape()
	return locate(/obj/item/clothing/suit) in contents

/// Wraps suit C into this cape accessory, copying its name and appearance.
/obj/item/clothing/accessory/worn_cape/proc/wrap(obj/item/clothing/suit/C)
	C.forceMove(src)
	name = C.name
	desc = C.desc
	icon = C.icon
	icon_state = C.icon_state
	overlay_state = C.item_state ? C.item_state : C.icon_state
	icon_override = (C.item_icons && C.item_icons[slot_wear_suit_str]) ? C.item_icons[slot_wear_suit_str] : 'icons/mob/suit.dmi'
	color = C.color
	cold_protection = C.cold_protection
	min_cold_protection_temperature = C.min_cold_protection_temperature
	body_parts_covered = 0 // a cape does not take the armor's place
	inv_overlay = null
	mob_overlay = null

/obj/item/clothing/accessory/worn_cape/get_mob_overlay()
	. = ..()
	var/image/I = .
	if (I)
		I.color = color

/obj/item/clothing/accessory/worn_cape/get_rain_resist()
	var/obj/item/clothing/suit/C = get_cape()
	return C ? C.get_rain_resist() : 0

/obj/item/clothing/accessory/worn_cape/weather_waterproofing()
	var/obj/item/clothing/suit/C = get_cape()
	if (C)
		C.weather_waterproofing()

/obj/item/clothing/accessory/worn_cape/examine_rain_gear(mob/user)
	var/obj/item/clothing/suit/C = get_cape()
	if (C)
		C.examine_rain_gear(user)

// Unfastening hands back the cape itself; the wrapper goes away.
/obj/item/clothing/accessory/worn_cape/on_removed(mob/user)
	if (!has_suit)
		return
	has_suit.overlays -= get_inv_overlay()
	has_suit = null
	var/obj/item/clothing/suit/C = get_cape()
	if (C)
		if (user)
			C.forceMove(get_turf(user))
			user.put_in_hands(C)
		else
			C.forceMove(get_turf(src))
	qdel(src)

/obj/item/clothing/accessory/worn_cape/Destroy()
	var/obj/item/clothing/suit/C = get_cape()
	if (C && !QDELETED(C))
		C.forceMove(get_turf(src))
	return ..()

// A cape fastened over a garment adds its own cold coverage to it.
/obj/item/clothing/get_cold_coverage()
	. = ..()
	for (var/obj/item/clothing/accessory/worn_cape/W in accessories)
		. |= W.cold_protection

// Fasten a held cape onto this garment. TRUE when handled.
/// Tries to fasten suit C onto this clothing as a cape for user. Returns TRUE on success.
/obj/item/clothing/proc/try_fasten_cape(obj/item/clothing/suit/C, mob/user)
	if (!istype(C) || !C.cape_wearable || C == src || istype(src, /obj/item/clothing/accessory))
		return FALSE
	if (!valid_accessory_slots || !("cape" in valid_accessory_slots))
		return FALSE
	for (var/obj/item/clothing/accessory/A in accessories)
		if (A.slot == "cape")
			to_chat(user, SPAN_WARNING("\The [src] already has a cape over it."))
			return TRUE
	if (C.accessories.len)
		to_chat(user, SPAN_WARNING("Take the accessories off \the [C] first."))
		return TRUE
	if (user && !user.unEquip(C))
		return TRUE
	var/obj/item/clothing/accessory/worn_cape/W = new(src)
	W.wrap(C)
	accessories += W
	W.on_attached(src, user)
	verbs |= /obj/item/clothing/proc/removetie_verb
	update_clothing_icon()
	if (ismob(loc))
		var/mob/M = loc
		M.update_inv_w_uniform()
		M.update_inv_wear_suit()
	return TRUE

/*
 * New rain gear. Art is drawn by tests/sprites/create_rain_gear.py.
 */
/obj/item/clothing/suit/straw_rain_cape
	name = "straw rain cape"
	desc = "Bundles of dried grass tied in overlapping tiers. Rain runs down the straw and drips off the hem. It can be fastened over other clothes."
	icon = 'icons/obj/clothing/rain_gear.dmi'
	icon_state = "straw_rain_cape"
	item_state = "straw_rain_cape"
	item_icons = list(
		slot_wear_suit_str = 'icons/mob/rain_gear.dmi',
		slot_l_hand_str = 'icons/mob/items/lefthand_rain_gear.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_rain_gear.dmi',
		)
	body_parts_covered = UPPER_TORSO|LOWER_TORSO|ARMS
	cold_protection = UPPER_TORSO|ARMS
	min_cold_protection_temperature = 260
	rain_resist = 70
	cape_wearable = TRUE
	flammable = TRUE

/obj/item/clothing/suit/oilskin_coat
	name = "oilskin coat"
	desc = "A long canvas coat soaked in linseed oil until it sheds water. Stiff, yellow and smelling faintly of paint."
	icon = 'icons/obj/clothing/rain_gear.dmi'
	icon_state = "oilskin_coat"
	item_state = "oilskin_coat"
	item_icons = list(
		slot_wear_suit_str = 'icons/mob/rain_gear.dmi',
		slot_l_hand_str = 'icons/mob/items/lefthand_rain_gear.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_rain_gear.dmi',
		)
	body_parts_covered = UPPER_TORSO|LOWER_TORSO|ARMS|LEGS
	cold_protection = UPPER_TORSO|LOWER_TORSO|ARMS|LEGS
	min_cold_protection_temperature = 250
	rain_resist = 85

/obj/item/clothing/head/souwester
	name = "sou'wester"
	desc = "An oilskin rain hat. The long back brim keeps water from running down your collar."
	icon = 'icons/obj/clothing/rain_gear.dmi'
	icon_state = "souwester"
	item_state = "souwester"
	item_icons = list(
		slot_head_str = 'icons/mob/rain_gear.dmi',
		slot_l_hand_str = 'icons/mob/items/lefthand_rain_gear.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_rain_gear.dmi',
		)
	rain_resist = 50

/*
 * Umbrellas: held open in either hand they keep most rain off and give shade
 * in hot sun. A gale can blow one inside out until it is bent back. The held
 * sheets are 32x48, so the open canopy draws above the holder's head while
 * the shaft ends in the fist at hand height.
 */
/obj/item/weapon/umbrella
	name = "umbrella"
	desc = "Open it to keep the rain off. A gale can turn it inside out."
	icon = 'icons/obj/clothing/rain_gear.dmi'
	icon_state = "umbrella_cloth"
	item_state = "umbrella_cloth"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_rain_gear.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_rain_gear.dmi',
		)
	w_class = ITEM_SIZE_NORMAL
	force = 4
	flammable = TRUE
	var/base_state = "umbrella_cloth"
	var/open = FALSE
	var/inside_out = FALSE
	var/rain_resist = 80
	var/wind_flip_chance = 3 // percent per tick in a gale

/obj/item/weapon/umbrella/paper
	name = "oiled paper umbrella"
	desc = "Oiled paper stretched over split bamboo ribs. Light and good at shedding rain, but it tears in a gale."
	icon_state = "umbrella_paper"
	item_state = "umbrella_paper"
	base_state = "umbrella_paper"
	rain_resist = 70
	wind_flip_chance = 5

/obj/item/weapon/umbrella/cloth
	name = "black umbrella"
	desc = "Waxed black cloth on steel ribs, with a crooked wooden handle."

/obj/item/weapon/umbrella/nylon
	name = "folding umbrella"
	desc = "A nylon umbrella that telescopes down small enough for a bag."
	icon_state = "umbrella_nylon"
	item_state = "umbrella_nylon"
	base_state = "umbrella_nylon"
	w_class = ITEM_SIZE_SMALL
	rain_resist = 85
	wind_flip_chance = 2

/// Returns TRUE when the umbrella is open and not blown inside out.
/obj/item/weapon/umbrella/proc/shelters()
	return open && !inside_out

/obj/item/weapon/umbrella/update_icon()
	icon_state = shelters() ? "[base_state]_open" : base_state
	item_state = icon_state
	update_held_icon()

// Seen from behind, an open umbrella is carried in front of the holder: its
// "_shaft" state (north frame only) sits under the body, the canopy over it.
/obj/item/weapon/umbrella/add_held_underlay(image/held, icon_file, state, mob_layer)
	if (!shelters() || !icon_has_state(icon_file, "[state]_shaft"))
		return
	held.overlays += image(icon = icon_file, icon_state = "[state]_shaft", layer = mob_layer - 0.01)

/obj/item/weapon/umbrella/attack_self(mob/user)
	if (inside_out)
		to_chat(user, SPAN_NOTICE("You start bending \the [src] back into shape..."))
		if (do_after(user, 30, src))
			inside_out = FALSE
			open = FALSE
			to_chat(user, SPAN_NOTICE("You fix \the [src]."))
			update_icon()
		return
	open = !open
	to_chat(user, SPAN_NOTICE("You [open ? "open" : "close"] \the [src]."))
	update_icon()

/obj/item/weapon/umbrella/examine(mob/user, distance)
	..(user, distance)
	if (inside_out)
		to_chat(user, SPAN_WARNING("It has been blown inside out. Use it in hand to fix it."))

/// Rolls a chance for strong wind to turn the open umbrella inside out.
/obj/item/weapon/umbrella/proc/wind_step(mob/user, wind)
	if (!shelters() || wind < 3 || !prob(wind_flip_chance))
		return
	inside_out = TRUE
	if (user)
		to_chat(user, SPAN_WARNING("A gust of wind turns \the [src] inside out!"))
	update_icon()

/*
 * Lean-to: branches propped on forked poles and thatched with leaves. It
 * keeps rain off like a canopy (under_canopy() counts it). dir is the open
 * side; the roof draws over whoever shelters inside.
 */
/obj/structure/lean_to
	name = "lean-to"
	desc = "Branches propped on forked poles and thatched with leaves. One side is open. It keeps the rain off whoever sits under it."
	icon = 'icons/obj/rain_shelter.dmi'
	icon_state = "lean_to_frame"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	flammable = TRUE
	not_movable = TRUE
	var/image/roof

/obj/structure/lean_to/New()
	..()
	update_icon()

/obj/structure/lean_to/update_icon()
	overlays -= roof
	roof = image(icon, "lean_to_roof", dir = dir, layer = MOB_LAYER + 1)
	overlays += roof

/obj/structure/lean_to/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_HATCHET) || istype(W, /obj/item/weapon/material/machete))
		to_chat(user, SPAN_NOTICE("You start pulling down \the [src]..."))
		if (do_after(user, 40, src))
			to_chat(user, SPAN_NOTICE("You pull down \the [src]."))
			new /obj/item/stack/material/wood(get_turf(src), 2)
			qdel(src)
		return
	..()

/*
 * Weather reads, per tile: zone weather and moving storms alike (weather_systems.dm).
 */
// Rain intensity falling on this mob's tile: 0 when dry or sheltered, else 1-3.
/// Returns how hard rain is falling on this mob, from 0 when sheltered up to 3.
/mob/living/human/proc/rain_on_mob()
	var/turf/T = get_turf(src)
	if (!T)
		return 0
	// Roofed tiles answer WEATHER_NONE, but not to whoever is up on the rooftop (storey_sky.dm).
	if (weather_at(src) != WEATHER_WET)
		return 0
	if (under_canopy(T, src) || storey_covered(src))
		return 0
	switch (weather_look_at(src))
		if ("rain1")
			return 1
		if ("rain", "rain2")
			return 2
		if ("rain3", "monsoon")
			return 3
	return 0

// Wind strength on a tile, 0-3. Gales come with extreme weather.
/// Returns the wind strength from 0 to 3 that affects umbrellas at T.
/proc/rain_gear_wind_at(turf/T)
	var/class = weather_at(T)
	if (class == WEATHER_NONE)
		return 0
	var/look = weather_look_at(T)
	if (class == WEATHER_EXTREME || look == "monsoon")
		return 3
	if (class == WEATHER_WET && look == "rain3")
		return 2
	return 0

/// Returns the umbrella this mob holds that gives shelter, or null.
/mob/living/human/proc/held_umbrella()
	for (var/obj/item/weapon/umbrella/U in list(l_hand, r_hand))
		if (U.shelters())
			return U
	return null

// Capes fastened over the uniform or suit.
/// Returns the list of capes this mob wears.
/mob/living/human/proc/worn_capes()
	. = list()
	for (var/obj/item/clothing/C in list(w_uniform, wear_suit))
		for (var/obj/item/clothing/accessory/A in C.accessories)
			if (A.slot == "cape")
				. += A

// Fraction (0-0.95) of rain kept off by worn gear and a held umbrella.
/// Returns the share of rain this mob is protected from by clothing and an umbrella, up to a cap.
/mob/living/human/proc/get_rain_protection()
	var/dry = 1
	for (var/obj/item/clothing/C in list(wear_suit, head) + worn_capes())
		dry *= 1 - min(100, max(0, C.get_rain_resist())) / 100
	var/obj/item/weapon/umbrella/U = held_umbrella()
	if (U)
		dry *= 1 - U.rain_resist / 100
	return min(RAIN_PROTECTION_CAP, 1 - dry)

// One Life tick of rain: soak through the gaps in the gear and wear finishes.
/// Soaks this mob's clothes a little according to the rain intensity and their rain protection.
/mob/living/human/proc/rain_soak_step(intensity)
	var/protection = get_rain_protection()
	cold_wetness = min(1, cold_wetness + RAIN_WETTING_BASE * (0.5 + 0.25 * intensity) * (1 - protection))
	for (var/obj/item/clothing/C in list(wear_suit, head) + worn_capes())
		C.weather_waterproofing()
	var/obj/item/weapon/umbrella/U = held_umbrella()
	if (U)
		U.wind_step(src, rain_gear_wind_at(get_turf(src)))

// A lit fire close enough to dry clothes by.
/// Returns TRUE when a lit brazier, heat source or fireplace is near enough to A to dry clothes.
/proc/near_drying_fire(atom/A)
	if (!get_turf(A))
		return FALSE
	for (var/obj/structure/brazier/BR in range(FIRE_DRYING_RANGE, A))
		if (BR.on && storey_heat_reaches(BR, A, FIRE_DRYING_RANGE))
			return TRUE
	for (var/obj/structure/heatsource/HS in range(FIRE_DRYING_RANGE, A))
		if (HS.on && storey_heat_reaches(HS, A, FIRE_DRYING_RANGE))
			return TRUE
	for (var/obj/structure/oven/fireplace/FP in range(FIRE_DRYING_RANGE, A))
		if (FP.on && storey_heat_reaches(FP, A, FIRE_DRYING_RANGE))
			return TRUE
	return FALSE

// Wetness lost this tick when out of the rain.
/// Returns how fast this mob's wet clothes dry at the given temperature.
/mob/living/human/proc/drying_rate(loc_temp_c)
	if (life_near_drying_fire())
		return FIRE_DRYING_RATE
	var/rate = loc_temp_c >= 18 ? 0.01 : 0.002
	var/flue_share = clamp(life_flue_heat() / 2, 0, 1)
	rate += (FIRE_DRYING_RATE - rate) * flue_share
	return (map && map.civilizations && hair_unbound_long()) ? rate * 0.9 : rate

// Open umbrellas shade the wearer from hot sun outdoors.
/// Returns the temperature felt by this mob in the shade of a held umbrella outdoors.
/mob/living/human/proc/umbrella_shade_temperature(loc_temp_c)
	if (loc_temp_c <= UMBRELLA_SHADE_FLOOR_C || !held_umbrella())
		return loc_temp_c
	var/area/A = get_area(src)
	if (!A || A.location != AREA_OUTSIDE)
		return loc_temp_c
	return max(UMBRELLA_SHADE_FLOOR_C, loc_temp_c - UMBRELLA_SHADE_C)

// Wet clothes drag on settlement maps, where wetness and cold matter.
/// Returns the movement slowdown caused by wet clothes.
/mob/living/human/proc/wet_clothes_slowdown()
	if (cold_wetness <= 0 || !map || !map.civilizations)
		return 0
	return WET_SLOWDOWN_MAX * cold_wetness

/// Returns TRUE when this mob stands in water that soaks their clothes.
/mob/living/human/proc/in_soaking_water()
	var/turf/T = get_turf(src)
	if (!T || seabed_diving_rating())
		return FALSE
	var/floor = storey_of(src)
	if (floor == AIRCRAFT_SKY_STOREY || floor == SEA_DIVED_STOREY)
		return FALSE
	if (floor)
		// Only water on this floor can soak someone standing on it.
		// Half full is between knee- and chest-deep in storey_water_text().
		return storey_water_share(T, floor) >= 0.5
	return (is_liquid_water(T) && !T.iscovered()) || flood_soaks(T)

/// Verb that wrings the water out of the player's clothes, reducing wetness.
/mob/living/human/verb/wring_out_clothes()
	set name = "Wring Out Clothes"
	set category = "IC"
	if (stat || restrained())
		return
	if (cold_wetness <= WRING_OUT_FLOOR)
		to_chat(src, SPAN_NOTICE("Your clothes are not wet enough to wring out."))
		return
	if (in_soaking_water())
		to_chat(src, SPAN_WARNING("You need to get out of the water first."))
		return
	visible_message(SPAN_NOTICE("[src] starts wringing water out of their clothes."), SPAN_NOTICE("You start wringing the water out of your clothes..."))
	if (!do_after(src, WRING_OUT_TIME, src))
		return
	if (in_soaking_water())
		to_chat(src, SPAN_WARNING("You need to get out of the water first."))
		return
	cold_wetness = min(cold_wetness, WRING_OUT_FLOOR)
	to_chat(src, SPAN_NOTICE("You wring out your clothes. They are still damp, but much lighter."))

#undef RAIN_PROTECTION_CAP
#undef RAIN_WETTING_BASE
#undef FIRE_DRYING_RATE
#undef FIRE_DRYING_RANGE
#undef WRING_OUT_FLOOR
#undef WRING_OUT_TIME
#undef WET_SLOWDOWN_MAX
#undef UMBRELLA_SHADE_C
#undef UMBRELLA_SHADE_FLOOR_C
#undef WATERPROOF_REAGENT_USE
#undef WATERPROOF_APPLY_TIME
