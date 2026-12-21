// ============================================================
// Submersible bay: a large submarine carries a personal submersible
// (underwater bases plan, step 6)
// ------------------------------------------------------------
// A bay is a cradle fitted to a commissioned hull's deck. While she is dived
// a personal submersible close by on the seabed docks into it the way it
// docks under a moon pool (naval/personal_submersible.dm): it sits on the
// cradle inside her, its hatch opens onto her deck, and it goes where she
// goes. A submersible charger within reach charges it. Launching drops it
// onto the clear seabed beside her, or onto open water beside her when she
// is on the surface.
// ============================================================

// How far from the bay the submersible may be put out.
#define HULL_SUB_BAY_LAUNCH_RANGE 3

/obj/structure/hull_sub_bay
	name = "submersible bay"
	desc = "A cradle, lock-out trunk and handling gear for a personal submersible, built on a submarine's deck. While she is dived, a submersible close by can dock into it and be carried."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "steel_grid"
	layer = 2.1
	anchored = TRUE
	density = FALSE
	not_movable = TRUE
	flammable = FALSE

/// Returns the hull ledger of the craft this bay is aboard, or null.
/obj/structure/hull_sub_bay/proc/ledger()
	var/datum/hull_ledger/L = hull_ledger_at(get_turf(src))
	return (L && L.craft) ? L : null

/// Returns TRUE when the craft carrying this bay is dived.
/obj/structure/hull_sub_bay/proc/dived()
	var/datum/hull_ledger/L = ledger()
	return L && L.dived

// The cradle, while it is on a commissioned hull.
/obj/structure/hull_sub_bay/submersible_dock_site()
	return ledger() ? get_turf(src) : null

// TRUE when a submersible may be put out onto T.
/// Returns TRUE when turf T is a clear launch spot, below the surface when dived.
/obj/structure/hull_sub_bay/proc/launch_clear(turf/T, dived)
	if (!T || T.density || T.iscovered() || craft_at(T))
		return FALSE
	// Down the water storeys: open water at her storey (naval/submersible_storeys.dm).
	var/datum/hull_ledger/L = ledger()
	var/storey = (L && L.dive_storey < 0) ? L.dive_storey : 0
	if (storey)
		if (!sea_storey_is_water(T, storey) || sea_dived_holds_storey(T, storey))
			return FALSE
	else if (dived || !istype(T, /turf/floor/beach/water))
		return FALSE
	for (var/atom/movable/A in T) // any storey: the dive storey is checked below
		if (A.density && storey_of(A) == storey)
			return FALSE
	return TRUE

// The nearest clear sea beside her, or null.
/// Returns a clear launch turf near the bay, or null when none is in range.
/obj/structure/hull_sub_bay/proc/launch_site_near()
	var/turf/here = get_turf(src)
	if (!here || !ledger())
		return null
	var/dived = dived()
	for (var/r in 1 to HULL_SUB_BAY_LAUNCH_RANGE)
		for (var/turf/T in orange(r, here))
			if (get_dist(here, T) == r && launch_clear(T, dived))
				return T
	return null

/obj/structure/hull_sub_bay/submersible_launch_site()
	return launch_site_near()

/obj/structure/hull_sub_bay/examine(mob/user)
	. = ..()
	var/datum/hull_ledger/L = ledger()
	if (!L)
		to_chat(user, SPAN_NOTICE("It serves no hull here. Build it on the deck of a commissioned hull."))
		return
	var/obj/structure/submersible/S = submersible_in_bay(src)
	if (S)
		to_chat(user, SPAN_NOTICE("\The [S] sits in the cradle."))
	else
		to_chat(user, SPAN_NOTICE(empty_text(L)))

/// Returns what examining the empty cradle tells, for hull ledger L.
/obj/structure/hull_sub_bay/proc/empty_text(datum/hull_ledger/L)
	return L.dived ? "The cradle is empty. A submersible close by can dock." : "The cradle is empty. A submersible can dock while she is dived."

#undef HULL_SUB_BAY_LAUNCH_RANGE
