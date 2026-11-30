// Radar station cases (code/modules/1713/radar_station.dm), run by probe.dm
// after the ILS cases. The fixture has no cable grid, so the station's power
// is stood in for; the aircraft are bare axes put on the airborne list at
// the open-air level (z2) over the ground the station stands on (z1).

var/radar_probe_power = TRUE

/obj/structure/radar_station/radar_powered()
	return radar_probe_power

/proc/radar_probe_contact(x, y)
	var/obj/structure/vehicleparts/axis/aircraft/A = new(locate(x, y, 2))
	A.flight_state = AIRCRAFT_LOW
	airborne_aircraft |= A
	return A

/proc/aircraft_radar_checks()
	var/obj/structure/radar_station/R = new(locate(10, 10, 1))
	aircraft_check(R.icon_state == "radar_off" && !R.on, "a new radar station is off")

	radar_probe_power = FALSE
	aircraft_check(!R.switch_on(null) && !R.on, "without power the station will not switch on")
	radar_probe_power = TRUE

	var/obj/structure/vehicleparts/axis/aircraft/near = radar_probe_contact(10, 40)
	aircraft_check(R.switch_on(null) && R.on && R.icon_state == "radar_on", "powered, the station switches on and the array turns")
	aircraft_check(R.known_contacts && (near in R.known_contacts), "an aircraft already in range when it is switched on raises no alarm")
	var/list/contacts = R.radar_contacts()
	aircraft_check((near in contacts) && contacts[near] == 30, "an aircraft 30 tiles off shows on the scope")
	aircraft_check(findtext(R.scope_text(null), "30 tiles north"), "the scope reads its distance and bearing")

	var/obj/structure/vehicleparts/axis/aircraft/far = new(locate(10, 10, 2))
	far.flight_state = AIRCRAFT_LOW
	far.forceMove(locate(20, 60, 2))
	airborne_aircraft |= far
	aircraft_check(far in R.radar_contacts(), "a second aircraft in range shows too")
	R.radar_sweep()
	aircraft_check(R.alarm > 0 && R.icon_state == "radar_alert" && (far in R.known_contacts), "a new contact sets off the alarm lamp")
	R.radar_sweep()
	R.radar_sweep()
	aircraft_check(R.alarm == 0 && R.icon_state == "radar_on", "the lamp goes out after two quiet sweeps")

	airborne_aircraft -= near
	airborne_aircraft -= far
	aircraft_check(!R.radar_contacts().len && findtext(R.scope_text(null), "clear"), "with nothing in the air the scope is clear")

	radar_probe_power = FALSE
	R.radar_sweep()
	aircraft_check(!R.on && R.icon_state == "radar_off", "when the power fails the station switches itself off")
	radar_probe_power = TRUE

	// Off the map at once: the fixture has no garbage collector to clear them.
	for (var/atom/movable/AM in list(near, far, R))
		AM.loc = null
		qdel(AM)
