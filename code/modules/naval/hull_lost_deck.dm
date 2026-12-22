// What stood on a ship's planks goes into the sea with them.
//
// A shot, a blast or a fire that breaks the last floor of a deck tile over deep
// water takes the guns, anchors, nets, rails and crates on it too. A floor
// taken up by hand leaves them where they are. Masts, the tiller, walls and
// ladders are held by the hull itself and stay.

/// Drops everything on this ship's floor into the sea, before the floor itself is broken away. Returns what was lost.
/obj/covers/proc/spill_deck()
	. = list()
	var/turf/floor/beach/water/deep/T = loc
	if (wall || !istype(T) || !ship_plank())
		return
	for (var/obj/covers/C in storey_contents(T, src))
		if (C != src && hull_floor_plank(C, T))
			return // another floor still lies under it all
	var/datum/craft/ship = craft_at(T)
	if (ship?.ledger?.dived || ship?.sea_dived())
		return
	for (var/obj/O in storey_contents(T, src))
		if (O.loc == T && O != src && !QDELETED(O) && O.falls_overboard())
			. += O
	if (!length(.))
		return
	var/list/names = list()
	for (var/obj/O in .)
		names |= "\the [O.name]"
	T.visible_message(SPAN_WARNING("[capitalize(english_list(names))] [names.len > 1 ? "go" : "goes"] into the sea with the planks!"))
	playsound(T, 'sound/effects/watersplash.ogg', 80, TRUE)
	for (var/obj/O in .)
		O.fall_overboard(T)

/// Returns TRUE when this floor is part of a ship's deck.
/obj/covers/proc/ship_plank()
	return afloat || istype(src, /obj/covers/repairedfloor/ship) || istype(src, /obj/covers/wood_ship)

/// Returns TRUE when this goes into the sea with the planks under it, and FALSE when the hull itself holds it.
/obj/proc/falls_overboard()
	return FALSE

/obj/item/falls_overboard()
	return sinkable

/obj/machinery/falls_overboard()
	return sinkable

/obj/structure/falls_overboard()
	return sinkable && !held_by_hull()

/// Returns TRUE when the frame of a ship carries this, not the planks of one deck tile.
/obj/structure/proc/held_by_hull()
	// Walls, doors, bulkheads and armour.
	if (istype(src, /obj/structure/barricade) || istype(src, /obj/structure/simple_door) || istype(src, /obj/structure/hull_bulkhead) || istype(src, /obj/structure/hull_armour))
		return TRUE
	// Other decks, their ladders and stairs, and what lies below the waterline.
	if (istype(src, /obj/structure/loft) || istype(src, /obj/structure/loft_stairs) || istype(src, /obj/structure/multiz) || istype(src, /obj/structure/hull_ballast) || istype(src, /obj/structure/hull_breach) || istype(src, /obj/structure/hull_sub_bay))
		return TRUE
	// The helm, the masts, and craft carried whole (their other tiles still stand on deck).
	if (istype(src, /obj/structure/hull_tiller) || istype(src, /obj/structure/vessel_helm) || istype(src, /obj/structure/vessel_mast) || istype(src, /obj/structure/vehicle) || istype(src, /obj/structure/vehicleparts))
		return TRUE
	// Cables run through the hull.
	return istype(src, /obj/structure/cable) || istype(src, /obj/structure/degaussing_coil)

/// Sinks this at T: it lies on the bottom where the sea has one to dive to, and is lost otherwise. Whoever was in or on it is left swimming.
/obj/proc/fall_overboard(turf/T)
	unbuckle_mob()
	for (var/mob/living/L in contents)
		L.forceMove(T)
	new /obj/effect/sinking_away(T, src)
	if (!sea_storey_sinks_to_bottom(src, T))
		qdel(src)

/// The last sight of something as it goes under.
/obj/effect/sinking_away
	mouse_opacity = 0
	anchored = TRUE
	sinkable = FALSE

/obj/effect/sinking_away/New(newloc, obj/what)
	..()
	if (!what)
		qdel(src)
		return
	appearance = what.appearance
	mouse_opacity = 0
	density = FALSE
	animate(src, alpha = 0, color = "#5f8fb0", transform = matrix(transform, 0.7, MATRIX_SCALE), time = 9, easing = SINE_EASING | EASE_IN)
	QDEL_IN(src, 9)
