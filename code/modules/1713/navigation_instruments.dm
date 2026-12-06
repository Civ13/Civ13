// Navigation instruments (Val, 2026-11-30): finding a ship's place at sea
// from the Medieval age to the Age of Sail.
//
// - Astrolabe (Workshops): a brass ring for the sun's height. Aboard, a ship
//   on a chart voyage sails 5% faster.
// - Sextant (Optics & Instruments): a fine noon sight. Aboard, 10% faster;
//   used in the open by day it tells the latitude.
// - Marine chronometer (Optics & Instruments): ship's time to the second.
//   With a sextant aboard too, 20% faster; used with a sextant in the other
//   hand it gives the longitude as well.
//
// The instruments count anywhere aboard: carried by the crew, on deck or in
// the hold, a few containers deep.

/obj/item/navigation_instrument
	icon = 'icons/obj/navigation_instruments.dmi'
	w_class = ITEM_SIZE_SMALL
	flammable = FALSE
	force = 2
	slot_flags = SLOT_BELT | SLOT_POCKET

/obj/item/navigation_instrument/astrolabe
	name = "mariner's astrolabe"
	desc = "A heavy brass ring with a sighting rule, hung from the thumb to take the height of the sun. Carried aboard, it shortens a voyage."
	icon_state = "astrolabe"

/obj/item/navigation_instrument/sextant
	name = "sextant"
	desc = "A brass arc with mirrors and a small telescope for a precise noon sight. Use it in the open by day to find your latitude; carried aboard, it shortens a voyage."
	icon_state = "sextant"

/obj/item/navigation_instrument/chronometer
	name = "marine chronometer"
	desc = "A gimballed clock in a brass-bound box that keeps home time at sea. With a sextant it gives the longitude, and aboard with a sextant it shortens a voyage a good deal."
	icon_state = "chronometer"

// The share of a voyage's time a ship carrying these instruments needs.
/// Returns the voyage time factor given which of astrolabe, sextant and chronometer are available.
/proc/navigation_voyage_factor(has_astrolabe, has_sextant, has_chronometer)
	if (has_sextant && has_chronometer)
		return 0.8
	if (has_sextant)
		return 0.9
	if (has_astrolabe)
		return 0.95
	return 1

// What the instruments aboard this ship save on a voyage.
/// Returns the voyage navigation factor for the vessel, based on the navigation instruments found aboard.
/obj/structure/hull_tiller/proc/voyage_navigation_factor()
	var/datum/craft_body/built/B = body()
	if (!B)
		return 1
	var/astrolabe = FALSE
	var/sextant = FALSE
	var/chronometer = FALSE
	var/list/open = B.aboard()
	var/depth = 0
	while (length(open) && depth < 4)
		var/list/next = list()
		for (var/atom/movable/M in open)
			if (istype(M, /obj/item/navigation_instrument/astrolabe))
				astrolabe = TRUE
			else if (istype(M, /obj/item/navigation_instrument/sextant))
				sextant = TRUE
			else if (istype(M, /obj/item/navigation_instrument/chronometer) && !machine_timepiece_stopped(M))
				chronometer = TRUE
			else if (length(M.contents))
				next += M.contents
		open = next
		depth++
	return navigation_voyage_factor(astrolabe, sextant, chronometer)

// ---- sights ---------------------------------------------------------------

// Why user cannot take a sight here and now, or null.
/// Returns the reason user cannot take a sun sight right now, or null when they can.
/proc/navigation_sight_problem(mob/user)
	var/turf/T = get_turf(user)
	var/area/A = T ? get_area(T) : null
	if (!A || A.location != AREA_OUTSIDE || (locate(/obj/roof) in T))
		return "You need the open sky to take a sight."
	if (!map || !isnum(map.sun_latitude))
		return "There is no telling the sun's height in this land."
	if (time_of_day == "Night" || time_of_day == "Dark Night")
		return "You need the sun to take a sight. Wait for day."
	return null

/// Returns text such as 12 degrees north, using positive or negative wording by the sign of value.
/proc/navigation_degrees(value, positive, negative)
	return "[round(abs(value))] degrees [value < 0 ? negative : positive]"

/obj/item/navigation_instrument/sextant/attack_self(mob/user)
	var/problem = navigation_sight_problem(user)
	if (problem)
		to_chat(user, SPAN_WARNING(problem))
		return
	to_chat(user, SPAN_NOTICE("You bring the sun down to the horizon in the mirror..."))
	if (!do_after(user, 40, src))
		return
	problem = navigation_sight_problem(user)
	if (problem)
		to_chat(user, SPAN_WARNING(problem))
		return
	var/text = "Your noon sight puts you at [navigation_degrees(map.sun_latitude, "north", "south")]"
	var/hand = user.get_inactive_hand()
	if (istype(hand, /obj/item/navigation_instrument/chronometer) && isnum(map.world_longitude) && !machine_timepiece_stopped(hand))
		text += ", [navigation_degrees(map.world_longitude, "east", "west")] by the chronometer"
	to_chat(user, SPAN_NOTICE("[text]."))

/obj/item/navigation_instrument/chronometer/attack_self(mob/user)
	if (machine_timepiece_stopped(src)) // machine_upkeep.dm
		to_chat(user, SPAN_WARNING("It has stopped. Fit a new part to set it going again."))
		return
	machine_timepiece_read(src)
	if (map && isnum(map.world_longitude))
		to_chat(user, SPAN_NOTICE("It keeps home time: here the sun runs [round(abs(map.world_longitude) / 15, 0.1)] hours [map.world_longitude < 0 ? "behind" : "ahead of"] it. Take a sight with a sextant in your other hand to fix the longitude."))
	else
		to_chat(user, SPAN_NOTICE("It ticks steadily. Take a sight with a sextant in your other hand to fix the longitude."))
