// Field kitchen: a big cooking kettle on wheels with its own firebox.
//
// It works like the cooking pot (pot.dm, cooked_meals.dm): fill it with water,
// add the ingredients and use Prepare meal. It differs in three ways:
// - it takes up to FIELD_KITCHEN_INGREDIENTS ingredients and serves three
//   portions for every five of them (up to FIELD_KITCHEN_PORTIONS), so one
//   cook can feed a company; the portions still only share the food put in;
// - it needs no fire beside it: wood or coal in its firebox, lit with a
//   flame, heats the kettle;
// - it stands on wheels, so it can be pulled along with an army or a
//   caravan (a wrench sets the brake).
// Unlocked by Trench Warfare (1903), when such kitchens followed armies into
// the field.

#define FIELD_KITCHEN_INGREDIENTS 45
#define FIELD_KITCHEN_PORTIONS 27
#define FIELD_KITCHEN_VOLUME 300

/obj/structure/pot/field_kitchen
	name = "field kitchen"
	desc = "A big riveted kettle on a two-wheeled cart, with a firebox under it and a chimney. Fill it with water and enough food for a company, put wood or coal in the firebox and light it, then prepare the meal."
	icon = 'icons/obj/structures/field_kitchen.dmi'
	icon_state = "empty_field_kitchen"
	base_state = "_field_kitchen"
	anchored = FALSE
	ingredient_cap = FIELD_KITCHEN_INGREDIENTS
	var/fuel = 0 // minutes of fire left in the firebox
	var/burning = FALSE
	var/tmp/last_burn = 0

/obj/structure/pot/field_kitchen/New()
	..()
	reagents.maximum_volume = FIELD_KITCHEN_VOLUME

// A lit firebox burns fuel and has to notice when it goes out.
/obj/structure/pot/field_kitchen/pot_busy()
	return burning || ..()

// Three portions for every five ingredients.
/obj/structure/pot/field_kitchen/meal_batch(count)
	return clamp(round(count / 5) * 3, 3, FIELD_KITCHEN_PORTIONS)

// Its own firebox heats it; a fire beside it does too.
/obj/structure/pot/field_kitchen/meal_heat()
	return (burning && fuel > 0) || ..()

/obj/structure/pot/field_kitchen/meal_heat_hint()
	return "Put wood or coal in its firebox and light it with a flame."

/obj/structure/pot/field_kitchen/update_icon()
	..()
	overlays.Cut()
	if (burning)
		overlays += image(icon, "field_kitchen_fire")

/obj/structure/pot/field_kitchen/after_load()
	..()
	// The saved fuel is the remaining burn, not a charge for this world's uptime.
	last_burn = world.time
	update_icon()

/obj/structure/pot/field_kitchen/process()
	if (burning)
		fuel -= max(0, world.time - last_burn) / 600
		last_burn = world.time
		if (fuel <= 0)
			fuel = 0
			burning = FALSE
			visible_message(SPAN_NOTICE("The fire under \the [src] burns out."))
			update_icon()
	..()

/obj/structure/pot/field_kitchen/attackby(obj/item/I, mob/living/human/H)
	if (!istype(H))
		return
	var/wood = solid_fuel_value(I, hearth_fuel_rates)
	if (wood)
		fuel += wood
		to_chat(H, SPAN_NOTICE("You put \the [I] in the firebox of \the [src]."))
		qdel(I)
		return TRUE
	if (isflamesource(I) && !burning)
		if (fuel <= 0)
			to_chat(H, SPAN_WARNING("The firebox is empty. Put wood or coal in it first."))
			return TRUE
		burning = TRUE
		last_burn = world.time
		H.visible_message("[H] lights the firebox of \the [src].", SPAN_NOTICE("You light the firebox of \the [src]."))
		update_icon()
		return TRUE
	return ..()

/obj/structure/pot/field_kitchen/verb/douse_fire()
	set src in range(1)
	set name = "Put Out Firebox"
	set category = null
	if (loft_reach_refused(usr, src))
		return
	if (!burning || !ishuman(usr) || usr.stat)
		return
	burning = FALSE
	usr.visible_message("[usr] rakes out the firebox of \the [src].")
	update_icon()

/obj/structure/pot/field_kitchen/examine(mob/user)
	..(user)
	to_chat(user, "It takes up to [FIELD_KITCHEN_INGREDIENTS] ingredients and serves three portions for every five, up to [FIELD_KITCHEN_PORTIONS].")
	if (burning)
		to_chat(user, "The firebox is lit, with about [max(1, round(fuel))] minute\s of fuel left.")
	else
		to_chat(user, fuel > 0 ? "The firebox holds about [max(1, round(fuel))] minute\s of fuel, unlit." : "The firebox is empty.")
	to_chat(user, anchored ? "Its brake is set." : "Its brake is off: it can be pulled. Set it with a wrench.")

#undef FIELD_KITCHEN_INGREDIENTS
#undef FIELD_KITCHEN_PORTIONS
#undef FIELD_KITCHEN_VOLUME
