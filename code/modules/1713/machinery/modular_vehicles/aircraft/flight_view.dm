// ============================================================
// The flight view: everyone aloft sees further, so pilots and crew can keep
// track of the land, other aircraft and what is coming at them. The view opens
// a stage at a time once off the ground and closes again on landing, through
// the same stages as the captain's view (code/modules/naval/captain_view.dm),
// which also checks this every second and gives the view back to scopes,
// looking into the distance or an admin when they take it over.
//
// Who counts as flying:
// - anyone aboard an airborne aircraft or helicopter: cruising high opens the
//   widest view, flying low a narrower one;
// - anyone on the deck of a built airship off the ground;
// - the rider of a pedal airship that is aloft.
//
// The ground below an upper level is drawn by the open-air view, which costs
// little to send, so a wider view in the air stays cheap. Nothing here is saved.
// ============================================================

#define FLIGHT_VIEW_STAGES_LOW 3     // Stages for low flight and lighter-than-air craft.
#define FLIGHT_VIEW_STAGES_HIGH 5    // Stages for an aircraft cruising high.

/datum/client_preference/flight_view
	description = "Wider view when flying"
	key = "FLIGHT_VIEW"
	enabled_description = "Yes"
	disabled_description = "No"

/// Returns how many stages the view of this mob should widen while it flies, or 0 when it is not aloft.
/mob/proc/flight_view_stages()
	return 0

/mob/living/human/flight_view_stages()
	if (stat)
		return 0
	// A pedal airship's rider.
	if (istype(driver_vehicle, /obj/structure/vehicle/bicycle/airship))
		var/obj/structure/vehicle/bicycle/airship/P = driver_vehicle
		return (P.aloft && P.driver == src) ? FLIGHT_VIEW_STAGES_LOW : 0
	var/turf/T = get_turf(src)
	if (!T)
		return 0
	// Aboard an aircraft: anyone on one of her frames while she is off the ground.
	for (var/obj/structure/vehicleparts/frame/F in T)
		var/obj/structure/vehicleparts/axis/aircraft/A = F.axis
		// In the sky storey only those aboard her, not the ground under her (aircraft_surface_flight.dm).
		if (istype(A) && A.airborne() && (aloft_in == A || !A.aloft_on_surface()))
			return A.flight_state == AIRCRAFT_CRUISE ? FLIGHT_VIEW_STAGES_HIGH : FLIGHT_VIEW_STAGES_LOW
	// On the deck of a built airship that is off the ground.
	var/datum/craft/air/C = craft_at(T)
	if (istype(C) && C.ground_z())
		return FLIGHT_VIEW_STAGES_LOW
	return 0

// Hidden mechanic (heteromorph_flight.dm): keep it out of changelogs and the wiki.
/mob/living/simple_animal/heteromorph_form/flight_view_stages()
	return (heteromorph_flying && !stat) ? FLIGHT_VIEW_STAGES_LOW : 0

#undef FLIGHT_VIEW_STAGES_LOW
#undef FLIGHT_VIEW_STAGES_HIGH
