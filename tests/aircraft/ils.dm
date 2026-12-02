// ILS approach cases (aircraft_ils.dm), run by probe.dm after the Huey cases
// and before the plane cases. They use the west strip (x 1-10) with open air
// above it and a runway of their own, and remove everything they build.
//
// The localizer stands at the south end of the runway beaming north; planes
// land heading south, toward it. The glide slope antenna stands beside the
// runway 38 tiles up the beam.

// A station powered for the probe: the fixture has no cable grid.
/proc/ils_probe_power(obj/structure/ils/S, on = TRUE)
	S.power_ok = on
	S.powered_until = world.time + 100000
	S.update_icon()

/proc/ils_probe_x(obj/structure/vehicleparts/axis/aircraft/A)
	. = 1000
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		. = min(., F.x)

/proc/aircraft_ils_checks()
	for (var/x = 1, x <= 10, x++)
		for (var/y = 1, y <= 60, y++)
			new /turf/sky/building(locate(x, y, 2))
	var/list/laid = list()
	for (var/y = 1, y <= 55, y++)
		for (var/x = 3, x <= 5, x++)
			laid += new /obj/covers/roads/modern/runway(locate(x, y, 1))

	var/obj/structure/ils/localizer/L = new(locate(4, 2, 1))
	L.set_dir(NORTH)
	var/obj/structure/ils/glideslope/G = new(locate(6, 40, 1))
	aircraft_check((L in ils_stations) && (G in ils_stations), "built ILS stations are listed")
	aircraft_check(L.landing_dir() == SOUTH && L.approach_name() == "ILS 18", "a localizer beaming north serves landings heading south as ILS 18")
	aircraft_check(L.ils_glideslope() == G, "the glide slope antenna beside the runway pairs with the localizer on its course")
	aircraft_check(L.icon_state == "localizer_off" && !L.ils_powered(), "an unwired localizer is dark")
	ils_probe_power(L)
	ils_probe_power(G)
	aircraft_check(L.icon_state == "localizer" && G.icon_state == "glideslope", "powered stations show their lit state")

	var/mob/living/aircraft_probe/pilot = new(locate(4, 58, 1))
	var/obj/structure/vehicleparts/axis/aircraft/A = build_light_plane(locate(2, 56, 1))
	if (!istype(A))
		aircraft_check(FALSE, "the ILS plane builds")
		return
	var/obj/structure/engine/internal/E = A.engine
	E.fueltank.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
	E.on = TRUE
	A.driver = pilot
	aircraft_check(isnull(A.ils_reading()), "with nothing tuned the instrument is blank")
	aircraft_check((L in A.ils_tunable()) && A.ils_tunable().len == 1, "the receiver lists the localizer in range")
	A.ils_tuned_ref = WEAKREF(L)
	var/list/R = A.ils_reading()
	aircraft_check(R && R["signal"] && R["heading_ok"] && R["loc_dev"] == 0, "on the ground at the runway's head, facing down it, the plane is on the localizer")

	// In the air above the approach, 2 tiles east of the centreline, high.
	A.aircraft_shift(2, 2, 0)
	A.set_flight_state(AIRCRAFT_LOW)
	A.altitude = 10
	A.target_altitude = 10
	A.moving = TRUE
	A.currentspeed = A.landing_gear
	A.vehicle_m_delay = A.get_speed()
	R = A.ils_reading()
	aircraft_check(R && R["signal"] && R["loc_dev"] == -2, "two tiles east of the course reads as left of it, looking the way she lands")
	aircraft_check(R && R["gs"] && R["dist"] == 17 && R["gs_path"] == 8 && R["gs_dev"] == 2, "the glide path reads 17 tiles to touchdown, path at height 8, the plane 2 above it")

	// Approach mode: arm, capture, slip back onto the centreline.
	aircraft_check(A.ils_couple(pilot) && A.ils_coupled && !A.ils_captured, "approach mode arms in the beam")
	A.ils_watch_tick()
	aircraft_check(A.ils_captured, "pointing down the approach, it captures the localizer")
	var/x_before = ils_probe_x(A)
	A.ils_watch_tick()
	aircraft_check(ils_probe_x(A) == x_before - 1 && A.airborne() && A.flight_z() == 2, "the autopilot slips the plane one tile back toward the centreline")
	A.ils_slip_at = 0
	A.ils_watch_tick()
	R = A.ils_reading()
	aircraft_check(R["loc_dev"] == 0, "a second slip puts it on the centreline")

	// Down the glide path.
	A.ils_after_move()
	aircraft_check(A.target_altitude == 8 && !A.ils_gs_captured, "above the glide path the autopilot descends to meet it")
	aircraft_check(A.ils_marker == 1, "the outer marker sounds inside 20 tiles")

	// Fly it in, one tile at a time, as the movement loop does.
	var/steps = 0
	for (var/i = 1, i <= 30 && A.ils_coupled && A.airborne(), i++)
		if (!aircraft_step(A))
			break
		steps++
		A.ils_watch_tick()
	R = A.ils_reading()
	aircraft_check(steps >= 10 && !A.ils_coupled && A.airborne(), "the coupled approach flies in and hands back at minimums")
	aircraft_check(A.ils_marker == 2, "the middle marker sounded on the way in")
	aircraft_check(R && R["loc_dev"] == 0 && R["dist"] <= 3, "it hands back on the centreline just short of touchdown")
	aircraft_check(A.clearance() <= AIRCRAFT_LANDING_CLEARANCE, "the glide path brings it low enough to land")
	aircraft_check(A.descend(pilot) && !A.airborne() && A.on_runway(), "Descend lands it on the runway")
	aircraft_check(!A.ils_coupled, "on the ground approach mode is off")

	// The pilot's own Climb disconnects a coupled approach.
	A.aircraft_shift(2, 0, 4)
	A.set_flight_state(AIRCRAFT_LOW)
	A.altitude = 6
	A.target_altitude = 6
	A.ils_couple(pilot)
	A.ils_watch_tick()
	A.ils_after_move()
	aircraft_check(A.ils_captured && A.ils_set_target == A.target_altitude, "re-armed, it captures again and sets the height")
	A.climb(pilot)
	A.ils_watch_tick()
	aircraft_check(!A.ils_coupled, "pressing Climb takes the controls back")

	// Turning away from the approach is out of the beam's heading.
	A.ils_couple(pilot)
	A.ils_watch_tick()
	A.dir = NORTH
	A.ils_watch_tick()
	aircraft_check(!A.ils_coupled, "turning off the approach disconnects it")
	A.dir = SOUTH

	// A dark localizer gives no signal, and approach mode will not arm.
	ils_probe_power(L, FALSE)
	R = A.ils_reading()
	aircraft_check(R && !R["signal"] && !A.ils_couple(pilot), "an unpowered localizer gives no signal and approach mode refuses")
	ils_probe_power(L)
	// Without a glide slope it is a localizer-only approach.
	qdel(G)
	L.paired_checked_at = -100
	R = A.ils_reading()
	aircraft_check(R && R["signal"] && !R["gs"], "without its glide slope antenna the approach gives the course only")
	A.ils_couple(pilot)
	A.ils_watch_tick()
	aircraft_check(A.ils_coupled && A.ils_captured, "the localizer-only approach captures before the station is removed")
	qdel(L)
	aircraft_check(isnull(A.ils_reading()) && isnull(A.ils_tuned_ref) && !(L in (ils_stations || list())), "the cockpit read clears the tuning after its localizer is removed")
	A.ils_watch_tick()
	aircraft_check(!A.ils_coupled && !A.ils_captured, "the flight watch disconnects even when the cockpit already cleared the tuning")

	A.set_flight_state(AIRCRAFT_GROUND)
	for (var/atom/movable/part in A.components.Copy())
		if (part != A)
			qdel(part)
	qdel(A)
	qdel(pilot)
	for (var/obj/O in laid)
		qdel(O)
