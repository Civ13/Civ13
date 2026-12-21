// ============================================================
// The personal submersible on the water storeys (ocean depths slice 3b;
// docs/rock-storeys.md, "Submarines on the water storeys")
// ------------------------------------------------------------
// Where storey diving is on (sea_storey_diving_on, storey_sea_diving.dm) the
// personal submersible (personal_submersible.dm) dives down the water storeys
// under it (storey_sea_columns.dm). It
// stays on its level as a fitting of the storey it is on (storey_fitting,
// storey_fittings.dm): drawn there, apart from the surface and the other
// storeys, and saved with it.
//
// - Dive takes it one storey down; Deeper and Rise go a storey at a time, and
//   Surface brings it straight up where the water over it is open.
// - It goes no deeper than its hull's rating and keeps off the bottom; a
//   dived submarine's hull (hull_sea_storeys.dm) and anything else on its
//   storey are in its way. It runs under ice; it surfaces only through open
//   water or a hole in the ice.
// - Its crew see its storey from inside it (sea_container_see_level).
// - It docks in a dived submarine's bay at her storey, rides aboard her, and
//   launches back out onto her storey. It docks in a seabed module's moon
//   pool on the module's storey and stays there (storey_sea_habitats.dm).
// ============================================================

// Battery it takes to trim a storey deeper.
#define SUBMERSIBLE_STOREY_COST 5

/// Returns why the submersible cannot lie on storey of its tile, or null. from_surface: diving from the surface, so the water over it must be open.
/obj/structure/submersible/proc/sea_storey_sub_room(storey, from_surface = FALSE)
	var/turf/T = loc
	if (!istype(T))
		return "It is not in the water."
	if (from_surface)
		if (!istype(T, /turf/floor/beach/water) || T.iscovered() || (istype(T, /turf/floor/beach/water/ice) && !(locate(/obj/structure/ice_hole) in T))) // any storey: the ice hole is on the surface
			return "The water is not deep and open enough here."
	if (!sea_storey_is_water(T, storey))
		var/seabed = sea_seabed_storey(T)
		return (seabed && storey < seabed) ? "The bottom lies [-seabed] storey\s down here." : "The water is not deep and open enough here."
	if (sea_zone_for_storey(storey) > depth_rating())
		return "The water there is too deep for the hull."
	if (sea_dived_holds_storey(T, storey))
		return "A submarine's hull lies in the water there."
	for (var/obj/structure/submersible/other in T) // any storey: the target storey is checked below
		if (other != src && other.storey_fitting == storey)
			return "Something lies in the water there."
	return null

/// Puts the submersible on storey of its tile (0 back on the surface) and lets its crew see it.
/obj/structure/submersible/proc/sea_storey_sub_set(storey)
	storey_fitting_put(storey)
	for (var/mob/living/M in crew())
		if (M.client)
			M.update_sight()
	update_icon()

/// Takes the submersible a storey deeper. Returns why not, or null.
/obj/structure/submersible/proc/sea_storey_sub_deeper(mob/user)
	if (storey_fitting >= 0 || docked)
		return "It is not down the water storeys."
	if (busy)
		return "It is busy."
	var/why = sea_storey_sub_room(storey_fitting - 1)
	if (!why && battery <= 0)
		why = "The battery is flat."
	if (why)
		if (user)
			to_chat(user, SPAN_WARNING(why))
		return why
	battery_draw(SUBMERSIBLE_STOREY_COST)
	sea_storey_sub_set(storey_fitting - 1)
	crew_message(SPAN_NOTICE("\The [src] trims down: [-storey_fitting] storey\s under the surface, in [sea_zone_name(water_zone())]."))
	return null

/// Brings the submersible a storey up, or to the surface from one storey down. Returns why not, or null.
/obj/structure/submersible/proc/sea_storey_sub_rise(mob/user)
	if (storey_fitting >= 0 || docked)
		return "It is not down the water storeys."
	if (busy)
		return "It is busy."
	if (storey_fitting == -1)
		return surface(user) ? null : "It cannot surface here."
	var/why = sea_storey_sub_room(storey_fitting + 1)
	if (why)
		if (user)
			to_chat(user, SPAN_WARNING(why))
		return why
	sea_storey_sub_set(storey_fitting + 1)
	crew_message(SPAN_NOTICE("\The [src] trims up: [-storey_fitting] storey\s under the surface."))
	return null

/// Returns its tile when the water over the submersible is open to surface into, or null.
/obj/structure/submersible/proc/sea_storey_sub_surface_turf()
	var/turf/T = loc
	if (!istype(T) || T.iscovered())
		return null
	if (istype(T, /turf/floor/beach/water/ice) && !(locate(/obj/structure/ice_hole) in T)) // any storey: the ice hole is on the surface
		return null
	if (vessel_at(T) || craft_holding(T))
		return null
	for (var/atom/movable/A in T) // any storey: the surface is checked below
		if (A != src && A.density && !storey_of(A))
			return null
	return T

/// Returns TRUE when the submersible down the water storeys may move onto T.
/obj/structure/submersible/proc/sea_storey_sub_can_enter(turf/T)
	return sea_storey_is_water(T, storey_fitting) && sea_zone_for_storey(storey_fitting) <= depth_rating() && !sea_dived_holds_storey(T, storey_fitting) && !habitat_storey_in_way(T, storey_fitting, storey_fitting)

/// Returns why the submersible down the water storeys cannot dock in bay, or null.
/obj/structure/submersible/proc/sea_storey_sub_dock_refusal(obj/bay)
	if (sea_storey_bay_storey(bay) != storey_fitting)
		return "Bring her to the bay's depth first."
	return null

/// Marks the submersible aboard the submarine whose bay it docked in, when she is down the water storeys.
/obj/structure/submersible/proc/sea_storey_sub_docked(obj/bay)
	var/datum/craft/C = craft_holding(get_turf(bay))
	if (C && C.sea_dived())
		aloft_mark(src, C)
	for (var/mob/living/M in crew())
		if (M.client)
			M.update_sight()

/// Returns the storey a submersible docks in bay at: a dived submarine's storey, else 0.
/proc/sea_storey_bay_storey(obj/bay)
	// A module's moon pool down the water storeys (multiz/storey_sea_habitats.dm).
	if (istype(bay, /obj/structure/habitat_core))
		var/obj/structure/habitat_core/C = bay
		return C.storey_fitting < 0 ? C.storey_fitting : 0
	// A moon pool opens under her lowest deck (hull_moon_pool.dm).
	if (istype(bay, /obj/structure/hull_sub_bay/moon_pool))
		var/obj/structure/hull_sub_bay/moon_pool/P = bay
		return P.opens_on_storeys() ? P.pool_storey() : 0
	if (istype(bay, /obj/structure/hull_sub_bay))
		var/obj/structure/hull_sub_bay/B = bay
		var/datum/hull_ledger/L = B.ledger()
		if (L && L.dive_storey < 0)
			return L.dive_storey
	return 0

/// Returns the level mob M sees from inside what holds it: a submersible's storey, or a dived submarine it rides aboard.
/proc/sea_container_see_level(mob/M)
	var/atom/movable/C = M ? M.loc : null
	if (!ismovable(C))
		return 0
	. = 0
	if (isobj(C))
		var/obj/O = C
		if (O.storey_fitting < 0)
			. = storey_hide_level(O.storey_fitting)
	if (C.aloft_in && length(sea_dived_hulls) && sea_dived_hidden(C))
		. = max(., sea_dived_hide_level(C.aloft_in))

/obj/structure/submersible/verb/sub_deeper()
	set name = "Deeper"
	set category = "Submersible"
	set src = usr.loc
	if (crew_verb_ok(usr) && usr == pilot)
		sea_storey_sub_deeper(usr)

/obj/structure/submersible/verb/sub_rise()
	set name = "Rise"
	set category = "Submersible"
	set src = usr.loc
	if (crew_verb_ok(usr) && usr == pilot)
		sea_storey_sub_rise(usr)

#undef SUBMERSIBLE_STOREY_COST
