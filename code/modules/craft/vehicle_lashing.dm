// ============================================================
// Lashing vehicles down on a carrier (Space Engineers-style vehicle plan,
// wave 4: carrying vehicles on vehicles)
// ------------------------------------------------------------
// A car, cart or light vehicle parked wholly on a ship's deck or a train's
// flatcar rides along as cargo: the carrier moves every part of it at once
// (craft_cargo.dm, train_platforms.dm). Lashing straps tie it down: a lashed
// vehicle cannot drive until it is cast off, and it rides out the carrier's
// turns. One left free on a deck that comes about slides and scrapes its
// wheels. Only a stopped vehicle with its engine off and nobody driving is
// lashed. The lashing is saved with the vehicle (lashed); the straps come back
// when it is cast off.
// ============================================================

#define LASHING_TIME 60
#define LASHING_SLIDE_WEAR 0.1 // share of a new wheel's condition scraped off by one slide

/obj/structure/vehicleparts/axis
	var/lashed = FALSE // tied down to the carrier under it; saved

/obj/item/vehicle_lashing
	name = "lashing straps"
	desc = "Ropes with hooks to tie a parked vehicle down to a ship's deck. Use them on a stopped vehicle standing wholly on the deck; a lashed vehicle cannot drive until someone casts the lashings off."
	icon = 'icons/obj/materials.dmi'
	icon_state = "rope_4"
	w_class = ITEM_SIZE_NORMAL

/// Returns the carrier under this vehicle: a ship (datum/craft) or a flatcar (a train car), or null when it does not stand wholly on one.
/obj/structure/vehicleparts/axis/proc/lashing_carrier()
	var/datum/craft/C = null
	var/train = FALSE
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/turf/T = get_turf(F)
		if (!T)
			return null
		var/datum/craft/here = craft_at(T)
		var/on_train = !!storey_locate(/obj/structure/trains, T, src) || !!storey_locate(/obj/structure/train_part, T, src)
		if (here && !(craft && here == craft))
			if (C && C != here)
				return null
			C = here
		else if (on_train)
			train = TRUE
		else
			return null
	if (C && train)
		return null
	return C || (train ? "train" : null)

/// Returns why this vehicle cannot be lashed down now, or null.
/obj/structure/vehicleparts/axis/proc/lashing_refusal()
	if (lashed)
		return "\The [src] is already lashed down"
	if (driver || moving || currentspeed || (engine && engine.on))
		return "Stop \the [src], switch its engine off and get out of it first"
	if (tow_in || tow_out)
		return "Cast off \the [src]'s tow first"
	if (!lashing_carrier())
		return "\The [src] must stand wholly on a ship's deck to be lashed down"
	return null

/// Lashes this frame's vehicle down with straps L in H's hand.
/obj/structure/vehicleparts/frame/proc/lash_down(obj/item/vehicle_lashing/L, mob/living/human/H)
	var/obj/structure/vehicleparts/axis/A = axis
	var/why = A.lashing_refusal()
	if (why)
		to_chat(H, SPAN_WARNING("[why]."))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] starts lashing \the [A] down..."))
	if (!do_after(H, LASHING_TIME, src) || QDELETED(A) || QDELETED(L) || L.loc != H)
		return FALSE
	why = A.lashing_refusal()
	if (why)
		to_chat(H, SPAN_WARNING("[why]."))
		return FALSE
	H.drop_from_inventory(L)
	qdel(L)
	A.lashed = TRUE
	A.lashing_verbs()
	log_game("[key_name(H)] lashed [A] down at [x],[y],[z].")
	H.visible_message(SPAN_NOTICE("[H] lashes \the [A] down. It rides with the ship and cannot drive until the lashings are cast off."))
	return TRUE

/// Adds or removes the cast off verb on every frame of the vehicle to match lashed.
/obj/structure/vehicleparts/axis/proc/lashing_verbs()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (lashed)
			F.verbs |= /obj/structure/vehicleparts/frame/proc/cast_off_lashings
		else
			F.verbs -= /obj/structure/vehicleparts/frame/proc/cast_off_lashings

/// Casts the lashings off, dropping the straps at T. Returns TRUE when it was lashed.
/obj/structure/vehicleparts/axis/proc/unlash(turf/T)
	if (!lashed)
		return FALSE
	lashed = FALSE
	lashing_verbs()
	if (T)
		new /obj/item/vehicle_lashing(T)
	return TRUE

/// Verb letting the user cast off the lashings holding this vehicle down.
/obj/structure/vehicleparts/frame/proc/cast_off_lashings()
	set name = "Cast Off Lashings"
	set category = null
	set src in view(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.incapacitated() || !in_range(src, H) || !axis)
		return
	if (!axis.lashed)
		verbs -= /obj/structure/vehicleparts/frame/proc/cast_off_lashings
		return
	H.visible_message(SPAN_NOTICE("[H] starts casting off the lashings of \the [axis]..."))
	if (!do_after(H, LASHING_TIME / 2, src) || !axis || !axis.lashed)
		return
	axis.unlash(get_turf(H))
	log_game("[key_name(H)] cast off the lashings of [axis] at [x],[y],[z].")
	H.visible_message(SPAN_NOTICE("[H] casts off the lashings of \the [axis]."))

/// Returns the reason this vehicle may not drive because it is lashed down, or null.
/obj/structure/vehicleparts/axis/proc/lashed_drive_refusal()
	return lashed ? "\The [src] is lashed down. Cast off the lashings before driving it." : null

/// Called when a ship turns with vehicles on her deck: the ones not lashed down slide and scrape their wheels.
/datum/craft/proc/slide_loose_vehicles()
	if (!body)
		return
	var/list/seen = list()
	for (var/obj/structure/vehicleparts/frame/F in body.aboard())
		var/obj/structure/vehicleparts/axis/A = F.axis
		if (!A || QDELETED(A) || seen[A] || A.lashed || A.craft == src)
			continue
		seen[A] = TRUE
		for (var/obj/structure/vehicleparts/movement/W in A.wheels)
			if (!W.broken)
				W.condition = max(0, W.condition - initial(W.condition) * LASHING_SLIDE_WEAR)
				if (W.condition <= 0)
					W.give_out()
		A.visible_message(SPAN_WARNING("\The [A] slides across the deck as she comes about, scraping its wheels. Lash it down to stop it."))

#undef LASHING_TIME
#undef LASHING_SLIDE_WEAR
