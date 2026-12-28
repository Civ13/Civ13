// Planter boxes: a wooden box of earth that grows vegetables where no field can
// be ploughed, such as a roof, a balcony or a yard of concrete. It is a
// hydroponics tray (hydroponics.dm) that needs earth, rain or a watering can,
// and the sky over it instead of power. A glass roof lets the light in and
// keeps tender crops growing through the winter.

/// Seconds of growing weather for one of the six stages.
#define PLANTER_CYCLE 1500
#define PLANTER_WATER 2
#define PLANTER_FOOD 0.5
#define PLANTER_ROOM 40
/// Piles of earth it takes to fill one.
#define PLANTER_EARTH 2

/obj/structure/hydroponics_tray/planter
	name = "planter box"
	desc = "A wooden box for growing vegetables where there is no soil."
	icon = 'icons/obj/planter_box.dmi'
	icon_state = "box"
	flammable = TRUE
	powerneeded = 0
	tilt_icon = 'icons/effects/tilt_furnaces.dmi'
	tilt_state = "*"
	/// Piles of earth in it.
	var/earth = 0

/// A box somebody filled and has looked after.
/obj/structure/hydroponics_tray/planter/filled
	earth = PLANTER_EARTH
	nutrient_units = 4

/obj/structure/hydroponics_tray/planter/crops()
	return list("potato", "carrot", "cabbage", "tomato", "beans", "turnip", "corn", "pumpkin", "wheat")

/obj/structure/hydroponics_tray/planter/smart_kind()
	return null

/obj/structure/hydroponics_tray/planter/reservoir_free()
	return max(0, PLANTER_ROOM - water_units - nutrient_units)

/obj/structure/hydroponics_tray/planter/can_pay_cycle()
	return water_units >= PLANTER_WATER

/// Returns TRUE when nothing but the sky or a glass roof is over it.
/obj/structure/hydroponics_tray/planter/proc/has_light()
	var/turf/T = get_turf(src)
	if (greenhouse_has_crop_light(T))
		return TRUE
	var/area/A = get_area(T)
	return A && A.location == AREA_OUTSIDE && !(locate(/obj/roof) in T) && !storey_covered(src)

/// Returns TRUE when what is planted in it grows at this time of year where it stands.
/obj/structure/hydroponics_tray/planter/proc/in_season()
	if (!(crop in list("tomato", "corn", "wheat", "pumpkin")) || greenhouse_glass_over(get_turf(src)))
		return TRUE
	return season != SEASON_WINTER && (crop == "wheat" || season != SEASON_FALL)

/obj/structure/hydroponics_tray/planter/advance(elapsed)
	var/exposure = weather_exposure()
	if (exposure)
		kill_crop(exposure)
		return PROCESS_KILL
	if (ready() || !isturf(loc))
		return
	// Rain fills it, when it can get at it.
	if (water_units < PLANTER_ROOM / 2 && has_light() && !greenhouse_glass_over(loc) && findtext(weather_look_at(src), "rain"))
		water_units = PLANTER_ROOM / 2
	if (!can_pay_cycle() || !has_light() || !in_season())
		return
	// Poor earth feeds a crop too, at half the pace.
	cycle_progress += nutrient_units >= PLANTER_FOOD ? elapsed : elapsed / 2
	if (cycle_progress < PLANTER_CYCLE)
		return
	water_units -= PLANTER_WATER
	nutrient_units = max(0, nutrient_units - PLANTER_FOOD)
	cycle_progress = 0
	stage++
	if (ready())
		visible_message(SPAN_NOTICE("The [crop] in \the [src] is ripe."))
	update_icon()

/obj/structure/hydroponics_tray/planter/update_icon()
	icon_state = earth >= PLANTER_EARTH ? "box_full" : (earth ? "box_half" : "box")
	..()

// In the 2.5D view it is a solid box (tests/sprites/create_furnace_models.py) with its crop standing in the earth.
/obj/structure/hydroponics_tray/planter/tilt_look()
	return icon_state

/obj/structure/hydroponics_tray/planter/tilt_grown()
	. = list()
	for (var/growing in overlays)
		var/image/I = new
		I.appearance = growing
		I.pixel_x = 0
		I.pixel_y = 0
		I.pixel_w = 8 // these two stay put when the screen turns
		I.pixel_z = 20
		. += I

/obj/structure/hydroponics_tray/planter/plant_seed(mob/user, obj/item/stack/farming/seeds/S)
	if (earth < PLANTER_EARTH)
		to_chat(user, SPAN_WARNING("Fill \the [src] with earth first."))
		return FALSE
	if (!crop && !(S.plant in crops()))
		to_chat(user, SPAN_WARNING("Only vegetables, beans and grain grow in \the [src]."))
		return FALSE
	return ..()

/obj/structure/hydroponics_tray/planter/attackby(obj/item/W, mob/living/human/H)
	if (istype(W, /obj/item/weapon/barrier) && !istype(W, /obj/item/weapon/barrier/sandbag))
		if (earth >= PLANTER_EARTH)
			to_chat(H, SPAN_WARNING("\The [src] is full of earth."))
			return TRUE
		H.drop_from_inventory(W)
		qdel(W)
		earth++
		nutrient_units = min(PLANTER_ROOM / 2, nutrient_units + 1)
		update_icon()
		to_chat(H, SPAN_NOTICE(earth >= PLANTER_EARTH ? "You fill \the [src] to the rim. It is ready for seeds." : "You tip the earth into \the [src]. It needs one more pile."))
		return TRUE
	if (istype(W, /obj/item/stack/cable_coil) || is_tool(W, TOOL_WRENCH))
		return TRUE
	if (is_tool(W, TOOL_HAMMER) && !crop)
		hammer_action(H, W, 80, list(/obj/item/stack/material/wood), list(3))
		return TRUE
	return ..()

/obj/structure/hydroponics_tray/planter/tell_state(mob/user)
	if (earth < PLANTER_EARTH)
		to_chat(user, SPAN_NOTICE("It needs [PLANTER_EARTH - earth] pile\s of earth dug with a shovel."))
		return
	to_chat(user, SPAN_NOTICE("The earth is [water_units >= PLANTER_ROOM / 4 ? "moist" : (water_units >= PLANTER_WATER ? "drying out" : "dry")] and [nutrient_units >= PLANTER_FOOD ? "rich" : "poor"]."))
	if (!crop)
		to_chat(user, SPAN_NOTICE("Nothing is planted in it."))
		return
	if (dead())
		to_chat(user, SPAN_WARNING("The [crop] is dead. Clear it with a knife, hatchet or scythe."))
		return
	if (ready())
		to_chat(user, SPAN_NOTICE("The [crop] is ripe."))
		return
	to_chat(user, SPAN_NOTICE("The [crop] is [stage <= 2 ? "sprouting" : (stage <= 4 ? "half grown" : "nearly ripe")]."))
	if (!has_light())
		to_chat(user, SPAN_WARNING("It gets no daylight here. It needs the open sky or a glass roof over it."))
	else if (!in_season())
		to_chat(user, SPAN_WARNING("It is too cold for it now. Under a glass roof it would go on growing."))
	else if (!can_pay_cycle())
		to_chat(user, SPAN_WARNING("It stands still for lack of water."))

#undef PLANTER_CYCLE
#undef PLANTER_WATER
#undef PLANTER_FOOD
#undef PLANTER_ROOM
#undef PLANTER_EARTH
