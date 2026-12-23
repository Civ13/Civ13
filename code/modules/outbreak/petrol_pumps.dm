// The pumps in front of garages and filling stations. Nobody takes money for
// the fuel any more, but the pump has to have power, from the mains or from a
// generator close by, and what is in the tank under it is all there is.

/// Litres in the tank of a pump, and the most that runs into a can at a time.
#define PUMP_LEAST 60
#define PUMP_MOST 600
#define PUMP_LITRES 5
#define PUMP_TIME (1 SECOND)

/obj/structure/fuelpump/outbreak
	name = "petrol pump"
	desc = "A pump of a filling station."
	icon_state = "oilpump3"
	density = TRUE
	customcolor = "#b4413c"
	fueltype = "gasoline"
	maxvol = PUMP_MOST
	owner = null

/obj/structure/fuelpump/outbreak/New()
	..()
	if (!restoring)
		var/seed = streamed_ground?.source?.seed || 0
		vol = PUMP_LEAST + ground_hash(seed, x, y, 170) % (PUMP_MOST - PUMP_LEAST)
		if (ground_hash(seed, x, y, 171) % 4 == 0)
			fueltype = "diesel"
	if (fueltype == "diesel")
		name = "diesel pump"
		customcolor = "#4a6a8c"
	do_color()

/obj/structure/fuelpump/outbreak/updatedesc()
	return

/obj/structure/fuelpump/outbreak/examine(mob/user)
	. = ..()
	if (outbreak_powered(src))
		to_chat(user, "The display shows [round(vol)] litres in the tank.")
	else
		to_chat(user, "The display is dark. It needs power.")

/obj/structure/fuelpump/outbreak/Manage()
	set hidden = TRUE
	return

/obj/structure/fuelpump/outbreak/open_till()
	set hidden = TRUE
	return

/obj/structure/fuelpump/outbreak/attack_hand(mob/living/human/user)
	to_chat(user, SPAN_NOTICE("Use a can or another open container on the pump to fill it."))

/obj/structure/fuelpump/outbreak/attackby(obj/item/W, mob/living/human/user)
	var/obj/item/weapon/reagent_containers/glass/vessel = W
	if (!istype(vessel) || !vessel.reagents)
		if (istype(W, /obj/item/stack/money))
			to_chat(user, SPAN_NOTICE("There is no need to pay."))
			return TRUE
		return ..()
	if (!outbreak_powered(src))
		to_chat(user, SPAN_WARNING("Nothing happens. The pump has no power."))
		return TRUE
	if (vol < 1)
		to_chat(user, SPAN_WARNING("The pump sucks air. The tank under it is dry."))
		return TRUE
	var/datum/reagents/inside = vessel.reagents
	if (inside.total_volume >= 1 && inside.get_master_reagent_id() != fueltype)
		to_chat(user, SPAN_WARNING("\The [vessel] holds something else."))
		return TRUE
	if (inside.maximum_volume - inside.total_volume < 1)
		to_chat(user, SPAN_NOTICE("\The [vessel] is full."))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] holds the nozzle of \the [src] in \the [vessel]."), SPAN_NOTICE("You hold the nozzle in \the [vessel]."))
	playsound(loc, 'sound/effects/refill.ogg', 40, TRUE)
	while (vol >= 1 && inside.total_volume < inside.maximum_volume)
		if (!do_after(user, PUMP_TIME, src) || QDELETED(vessel) || user.get_active_hand() != vessel || !outbreak_powered(src))
			break
		var/litres = min(PUMP_LITRES, vol, inside.maximum_volume - inside.total_volume)
		inside.add_reagent(fueltype, litres)
		vol -= litres
	to_chat(user, SPAN_NOTICE("\The [vessel] holds [round(inside.total_volume)] litres now."))
	return TRUE

/// Puts pumps on the forecourt of garage D.
/datum/zombie_city_generator/block/proc/place_pumps(datum/zombie_city_building/D)
	for (var/far in list(5, 4, 3))
		var/y = D.facing == NORTH ? D.y2 + far : D.y1 - far
		if (y < 1 || y > h)
			continue
		var/list/spots = list()
		for (var/x = D.x1 + 2, x <= D.x2 - 2 && spots.len < 4, x += 4)
			if (cell(x, y) == ZC_PARKING && (!props[index(x, y)] || ispath(props[index(x, y)], /obj/structure/props/car_wreck)))
				spots += x
		if (spots.len < 2)
			continue
		for (var/x in spots)
			set_prop(x, y, /obj/structure/fuelpump/outbreak)
		return

#undef PUMP_LEAST
#undef PUMP_MOST
#undef PUMP_LITRES
#undef PUMP_TIME
