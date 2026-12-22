// Aerodynamics (aircraft_aero.dm): wing loading and drag from the airframe,
// flaps, gliding without power, the drop out of a stall, a twin flying on one
// engine. Runs on the x 11-20 strip and removes what it builds.

/proc/aircraft_aero_clear(obj/structure/vehicleparts/axis/aircraft/A)
	A.set_flight_state(AIRCRAFT_GROUND)
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		for (var/obj/O in get_turf(F)) // any storey: clears the fixture's tiles
			if (O != A && !istype(O, /obj/covers))
				qdel(O)
	qdel(A)

// Up at that height, rolling at full throttle with her tanks filled.
/proc/aircraft_aero_fly(obj/structure/vehicleparts/axis/aircraft/A, height)
	for (var/obj/structure/engine/internal/E in A.wing_engines() + list(A.engine))
		E.fueltank.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
		E.on = TRUE
	A.set_flight_state(AIRCRAFT_LOW)
	A.altitude = height
	A.target_altitude = height
	A.moving = TRUE
	A.currentspeed = A.speeds
	A.vehicle_m_delay = A.get_speed()

/proc/aircraft_aero_checks()
	// The sums.
	aircraft_check(aircraft_wing_loading(720, 3) == 1 && aircraft_stall_shift(1) == 0 && aircraft_stall_shift(1.9) == 1 && aircraft_stall_shift(0.6) == -1, "aero: weight on few wings stalls sooner, on many later")
	aircraft_check(aircraft_drag(12, 3, 4) > aircraft_drag(12, 3) && aircraft_drag(12, 3, 0, TRUE) > aircraft_drag(12, 3, 4), "aero: stores and flaps drag")
	aircraft_check(aircraft_thrust_pace(700, 11) == 1 && aircraft_thrust_pace(200, 11) > 1.2 && aircraft_thrust_pace(3000, 11) < 0.9, "aero: too little power is slow, plenty is fast")

	// Every hangar plane with its normal load flies by its own model's figures.
	for (var/model in aircraft_models())
		var/obj/structure/vehicleparts/axis/aircraft/M = build_aircraft_model(model, locate(12, 20, 1))
		if (!M || !M.flies_on_wings())
			if (M)
				aircraft_aero_clear(M)
			continue
		M.aircraft_load(TRUE)
		for (var/obj/structure/engine/internal/E in M.wing_engines() + list(M.engine))
			E.on = TRUE
		var/roll = M.aero_roll_factor()
		var/pace = M.aero_pace_factor()
		aircraft_check(M.stall_gear == initial(M.stall_gear) && M.landing_gear == initial(M.landing_gear) && roll <= 1.1 && pace == 1 && M.aero_glide_ratio() >= 2, "aero: the [lowertext(model)] flies as listed (loading [M.wing_loading], roll [roll], pace [pace], glides [M.aero_glide_ratio()])")
		aircraft_aero_clear(M)

	// Flaps.
	var/obj/structure/vehicleparts/axis/aircraft/A = build_light_plane(locate(12, 40, 1))
	aircraft_check(istext(A.set_flaps(TRUE)) && !A.flaps_down, "aero: a plane without a kit has no flaps")
	new /obj/item/aircraft_flaps(A.nose_frame())
	var/roll = A.takeoff_distance(TRUE)
	aircraft_check(isnull(A.set_flaps(TRUE)) && A.stall_gear == 1 && A.landing_gear == 3 && A.takeoff_distance(TRUE) < roll && A.top_gear() == A.speeds, "aero: flaps down she stalls slower, lands faster and lifts off in [A.takeoff_distance(TRUE)] tiles, not [roll]")
	aircraft_aero_fly(A, 12)
	aircraft_check(A.top_gear() == 3, "aero: in the air the flaps hold her to third gear")
	A.set_flaps(FALSE)
	A.currentspeed = 5
	aircraft_check(istext(A.set_flaps(TRUE)) && !A.flaps_down && A.stall_gear == 2, "aero: she is too fast to lower them at full throttle")

	// Gliding: she sinks as she flies, can't climb, and comes down.
	A.engine.on = FALSE
	var/top = A.altitude
	var/ratio = A.aero_glide_ratio()
	for (var/i in 1 to ratio * 2)
		aircraft_step(A)
	aircraft_check(A.airborne() && A.gliding && A.altitude < top && A.altitude >= top - 3, "aero: without power she glides, [top] to [A.altitude] in [ratio * 2] tiles")
	aircraft_check(!A.climb(null) && !A.losing_lift(), "aero: gliding she can't climb and doesn't stall")
	A.engine.on = TRUE
	aircraft_step(A)
	aircraft_check(!A.gliding, "aero: with the engine back she flies on")
	A.engine.on = FALSE
	A.altitude = 2
	A.target_altitude = 2
	for (var/i in 1 to 12)
		if (!A.airborne())
			break
		aircraft_step(A)
	aircraft_check(!A.airborne() && !A.gliding, "aero: a glide ends on the ground")
	aircraft_aero_clear(A)

	// The stall.
	A = build_light_plane(locate(12, 40, 1))
	aircraft_aero_fly(A, 12)
	A.currentspeed = 1
	for (var/i in 1 to 3)
		A.flight_watch_tick()
	aircraft_check(A.airborne() && A.altitude <= 8 && A.currentspeed >= A.stall_gear && A.stall_seconds == 0, "aero: up high a stall costs height and gives speed back (height [A.altitude], gear [A.currentspeed])")
	aircraft_aero_clear(A)

	// A twin on one engine.
	A = build_aircraft_model("Twin-engine plane", locate(12, 40, 1))
	aircraft_aero_fly(A, 12)
	aircraft_check(A.flight_power() && !A.gliding, "aero: a twin flies on both engines")
	var/obj/structure/engine/internal/first = A.engine
	first.fueltank.reagents.clear_reagents()
	A.flight_power()
	aircraft_check(A.engine != first && A.engine.on && !first.on && !A.gliding && A.running_power() == A.engine.maxpower, "aero: with one tank dry the other engine carries her")
	A.engine.fueltank.reagents.clear_reagents()
	A.flight_power()
	aircraft_check(A.gliding, "aero: with both dry she glides")
	aircraft_aero_clear(A)
