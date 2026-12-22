// Aircraft transponder (Val, 2026-12-14): step 2 of the air traffic control
// radar plan (radar_station.dm, radar_scope.dm).
//
// A small box crafted with Aviation & Rocketry and fitted to any section of a
// plane or helicopter, like a flare dispenser (air_defence.dm). Each radar
// sweep it answers with the aircraft's type, height and ground speed, so the
// scope draws the full data tag and marks the craft as ours or not. An
// aircraft without one is still seen, but only as a bare blip with its track:
// no name, no type, no height and no side.
//
// Nothing runs on its own: the radar asks transponder_reply() once a sweep
// for each contact. The box rides inside its section, so it is saved with the
// airframe and weighs on it (stores_weight() in vehicle_weights.dm).
//
// The same box fits a spacecraft's helm and a module pod
// (space_traffic/spacecraft_transponder.dm).
//
// Art: reuses the radio transmitter sprite until it gets its own.

/obj/item/aircraft_transponder
	name = "aircraft transponder"
	desc = "A small radio box that answers every radar sweep with the craft's name and type and how it flies. Use it on any section of a plane or helicopter, on a spacecraft's helm or on a module pod to fit it. Without one, a radar sees the craft only as a bare blip. Use it in your hand before fitting it to set its IFF code."
	icon = 'icons/obj/device.dmi'
	icon_state = "radio_transmitter"
	w_class = ITEM_SIZE_SMALL
	weight = 2

/// Returns the transponder fitted to the aircraft, or null.
/obj/structure/vehicleparts/axis/aircraft/transponder()
	for (var/obj/structure/vehicleparts/frame/F in frames())
		for (var/obj/item/aircraft_transponder/T in F)
			return T
	return null

// The ground speed as the FLIGHT page reads it (aircraft_mfd.dm).
/// Returns the aircraft's ground speed in tiles a second, 0 when it is not moving.
/obj/structure/vehicleparts/axis/aircraft/proc/transponder_speed()
	return (moving && currentspeed > 0 && vehicle_m_delay > 0) ? round(10 / vehicle_m_delay, 0.1) : 0

// A hangar-built aircraft goes by its model. A hand-built one has airframe
// controls for an axis, so it goes by the shape it was assembled into
// (aircraft_assembly.dm, aircraft_twin.dm, aircraft_jet.dm).
/// Returns the aircraft's type as its transponder reports it.
/obj/structure/vehicleparts/axis/aircraft/proc/transponder_type()
	return initial(name)

/obj/structure/vehicleparts/axis/aircraft/airframe/transponder_type()
	var/list/F = frames()
	if (locate(/obj/structure/vehicleparts/frame/car/aircraft/twin_engine/jet) in F)
		return "jet"
	if (locate(/obj/structure/vehicleparts/frame/car/aircraft/twin_engine) in F)
		return "twin-engine plane"
	return "light plane"

/// Returns what the transponder tells a radar as list(type, height, speed), or null with none fitted.
/obj/structure/vehicleparts/axis/aircraft/transponder_reply()
	if (!transponder())
		return null
	return list(transponder_type(), airborne() ? altitude : 0, transponder_speed())

// What a radar and a tower ask of a contact (space_traffic/traffic_contacts.dm).

/obj/structure/vehicleparts/axis/aircraft/traffic_at()
	return ils_centre()

/obj/structure/vehicleparts/axis/aircraft/traffic_heading()
	return dir

/obj/structure/vehicleparts/axis/aircraft/traffic_high()
	return flight_state == AIRCRAFT_CRUISE

/obj/structure/vehicleparts/axis/aircraft/traffic_name(party = null)
	return sea_contact_name(src, party)

/obj/structure/vehicleparts/axis/aircraft/traffic_side()
	return (craft && !QDELETED(craft) && craft.register) ? craft.register.party : null

// Where she is bound: the runway of her flight plan, or the approach her
// autopilot flies.
/obj/structure/vehicleparts/axis/aircraft/traffic_plan()
	if (flight_plan)
		return flight_plan["to"] == flight_plan_here() ? "[flight_plan["runway"]]" : "[flight_plan["runway"]], [flight_plan["place"]]"
	if (ils_coupled)
		var/datum/ils_approach/P = ils_tuned_approach()
		if (P)
			return P.approach_name()
	return ""

/obj/structure/vehicleparts/axis/aircraft/traffic_doing()
	var/doing = mfd_autopilot_status()
	return doing == "OFF" ? "" : doing

// One per aircraft, in any section (from air_defence_fitting_attackby).
/// Handles fitting transponder W to the frame by H. Returns TRUE when handled.
/obj/structure/vehicleparts/frame/car/aircraft/proc/transponder_fitting_attackby(obj/item/W, mob/living/human/H)
	if (!istype(W, /obj/item/aircraft_transponder))
		return FALSE
	var/obj/structure/vehicleparts/axis/aircraft/A = axis
	if (!istype(A))
		to_chat(H, SPAN_WARNING("Fit it to a finished aircraft."))
		return TRUE
	if (A.transponder())
		to_chat(H, SPAN_WARNING("She already has a transponder."))
		return TRUE
	if (!H.drop_from_inventory(W, src))
		return TRUE
	W.forceMove(src)
	H.visible_message(SPAN_NOTICE("[H] fits \the [W] to \the [src]."), SPAN_NOTICE("You fit \the [W] to \the [src]. Radar now shows her type, height and speed."))
	return TRUE
