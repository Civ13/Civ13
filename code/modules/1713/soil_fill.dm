// Filling a hole with soil. A pile of dirt (the spoil a shovel leaves, never a
// sandbag) thrown into a pit latrine or a stone cistern buries it a pile at a
// time. Once enough has gone in, the hole is covered and the structure goes.

#define SOIL_PILES_LATRINE 4
#define SOIL_PILES_CISTERN 6

/// Returns TRUE when I is a pile of loose dirt rather than a sandbag.
/proc/is_soil_pile(obj/item/I)
	return istype(I, /obj/item/weapon/barrier) && !istype(I, /obj/item/weapon/barrier/sandbag)

/// Throws dirt pile I from user into the structure and returns the new count. Returns -1 when nothing was thrown.
/obj/structure/proc/soil_throw_in(obj/item/I, mob/user, filled)
	if (!is_soil_pile(I) || QDELETED(I))
		return -1
	user?.visible_message("[user] throws the dirt into \the [src].", "You throw the dirt into \the [src].")
	qdel(I)
	return filled + 1

/obj/structure/toilet/pit_latrine/proc/soil_fill_latrine(obj/item/I, mob/user)
	var/count = soil_throw_in(I, user, filled)
	if (count < 0)
		return FALSE
	filled = count
	if (filled >= SOIL_PILES_LATRINE)
		visible_message("The pit latrine gets covered.")
		qdel(src)
	else
		to_chat(user, SPAN_NOTICE("The pit is [round(filled * 100 / SOIL_PILES_LATRINE)]% filled in."))
	return TRUE

/obj/structure/reagent_dispensers/cistern
	// Piles of soil thrown into the tank.
	var/soil_piles = 0

/obj/structure/reagent_dispensers/cistern/attackby(obj/item/W as obj, mob/user as mob)
	if (!is_soil_pile(W))
		return ..()
	var/count = soil_throw_in(W, user, soil_piles)
	if (count < 0)
		return TRUE
	soil_piles = count
	if (soil_piles >= SOIL_PILES_CISTERN)
		if (reagents && reagents.total_volume > 0)
			reagents.trans_to_turf(get_turf(src), reagents.total_volume)
		visible_message("The cistern is filled in and buried.")
		qdel(src)
		return TRUE
	// Soil takes up room: the tank holds less, and the water pushed out spills.
	if (reagents)
		reagents.maximum_volume = max_capacity * (SOIL_PILES_CISTERN - soil_piles) / SOIL_PILES_CISTERN
		var/excess = reagents.total_volume - reagents.maximum_volume
		if (excess > 0)
			reagents.trans_to_turf(get_turf(src), excess)
		cistern_update_icon()
	to_chat(user, SPAN_NOTICE("The cistern is [round(soil_piles * 100 / SOIL_PILES_CISTERN)]% filled with soil."))
	return TRUE

#undef SOIL_PILES_LATRINE
#undef SOIL_PILES_CISTERN
