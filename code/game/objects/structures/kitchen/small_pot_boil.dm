// Boiling a small pot over a fire.
//
// An oven, stove or campfire boils the pots on it once per cooking cycle
// (oven.dm). Braziers, the potbelly stove and the iron furnace have no cooking
// cycle, so a pot set on one counts its own seconds over the lit fire. The pot
// stands on the fire's tile, as on an oven, and can be picked up at any time.

#define SMALL_POT_BOIL_SECONDS 30 // as long as a campfire takes

/obj/item/weapon/reagent_containers/glass/small_pot
	var/fire_seconds = 0 // seconds over a lit brazier or iron furnace since it was set there

/// Sets the held small pot W on this fire for user. Returns TRUE when W is a small pot, so the click ends here.
/obj/structure/proc/set_small_pot(obj/item/W, mob/living/human/user)
	if (!istype(W, /obj/item/weapon/reagent_containers/glass/small_pot) || !ishuman(user) || !isturf(loc))
		return FALSE
	var/obj/item/weapon/reagent_containers/glass/small_pot/P = W
	if (!user.transfer_held_item_to(P, loc))
		return TRUE
	P.on_stove = TRUE
	P.fire_seconds = 0
	to_chat(user, SPAN_NOTICE("You place \the [P] on top of \the [src]."))
	return TRUE

/// Heats the small pots standing on this lit fire by one second. Returns TRUE while any is still to boil.
/obj/structure/proc/heat_small_pots()
	. = FALSE
	for (var/obj/item/weapon/reagent_containers/glass/small_pot/P in storey_contents(get_turf(src), src))
		if (!P.on_stove)
			continue
		if (++P.fire_seconds < SMALL_POT_BOIL_SECONDS)
			. = TRUE
			continue
		P.on_stove = FALSE
		P.fire_seconds = 0
		finish_small_pot(P) // oven.dm

/// Refuses to burn or melt a drink or vessel W that still holds something. Returns TRUE when it was refused.
/obj/structure/proc/keep_filled_vessel(obj/item/W, mob/user)
	if (!istype(W, /obj/item/weapon/reagent_containers/glass) && !istype(W, /obj/item/weapon/reagent_containers/food/drinks))
		return FALSE
	if (istype(W, /obj/item/weapon/reagent_containers/glass/rag) || !W.reagents || !W.reagents.total_volume)
		return FALSE
	to_chat(user, SPAN_NOTICE("\The [W] isn't empty. Use a small pot to boil what is in it."))
	return TRUE

#undef SMALL_POT_BOIL_SECONDS
