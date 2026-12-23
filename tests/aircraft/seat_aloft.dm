// In the air the keys must not walk a strapped-in pilot off the seat, and
// leaving the seat must not switch the engine off (aircraft_surface_flight.dm
// aloft_step, wheels.dm user_unbuckle_mob). Reported of the Huey: the turn keys
// walked the pilot out of reach of the cyclic, and unbuckling crashed her.

// Nobody has a client here: says when a player is near, so she flies by pixels.
var/aircraft_seat_watched = FALSE
/datum/vehicle_offset/axis/watched()
	return aircraft_seat_watched || ..()

// Walks as a player does: only strapped in does a step of theirs count as a whole tile's.
/mob/living/human/aircraft_seat_walker/vehicle_offset_moved_square()
	return !step_x && !step_y && !!buckled

/proc/aircraft_seat_on_frame(mob/M, obj/structure/vehicleparts/axis/aircraft/A)
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		if (F.loc == M.loc)
			return TRUE
	return FALSE

/proc/aircraft_seat_clear(obj/structure/vehicleparts/axis/aircraft/A, list/people)
	for (var/mob/M in people)
		qdel(M)
	aircraft_models_clear(A)

/proc/aircraft_seat_aloft_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			for (var/obj/O in locate(x, y, 1)) // any storey: clears the fixture's tiles
				qdel(O)
	// ---- A helicopter ----
	var/obj/structure/vehicleparts/axis/aircraft/helicopter/A = build_huey(locate(6, 26, 1))
	var/obj/structure/engine/internal/E = A.engine
	E.fueltank.reagents.add_reagent(E.fuels[1], 200, safety = TRUE)
	E.on = TRUE
	var/obj/structure/bed/chair/drivers/seat = A.wheel.drivingchair
	var/mob/living/human/pilot = aircraft_bailout_human(get_turf(seat))
	seat.buckle_mob(pilot)
	seat.user_unbuckle_mob(pilot)
	aircraft_check(!E.on, "leaving the seat on the ground still switches the engine off")
	E.on = TRUE
	seat.buckle_mob(pilot)
	var/mob/living/human/crewman = new /mob/living/human/aircraft_seat_walker(get_step(get_turf(seat), EAST))
	aircraft_check(huey_lift(A, pilot) && huey_climb_to(A, 5) && A.driver == pilot, "the Huey hovers with her pilot strapped in")
	var/faced = pilot.dir
	for (var/way in cardinal)
		aircraft_check(!pilot.aloft_step(way) && pilot.loc == seat.loc && pilot.dir == faced, "a movement key ([dir2text(way)]) leaves a strapped-in pilot in the seat, facing as before")
	aircraft_check(A.wheel.loc == pilot, "and the cyclic stays in hand")
	aircraft_check(crewman.aloft_step(NORTH), "crew who are not strapped in still walk about the cabin")
	// Under way by pixels: a step across the cabin ends on the tile it went to.
	aircraft_seat_watched = TRUE
	A.moving = TRUE
	A.currentspeed = 1
	var/strayed = 0
	var/walked = 0
	for (var/i = 1 to 120)
		A.movement_processes = 0
		A.movementloop()
		var/turf/seat_at = seat.loc
		var/way = (i % 2) ? EAST : WEST
		if (!A.offset_mover?.oy || !crewman.aloft_step(way))
			continue
		walked++
		var/off_x = crewman.x - seat_at.x
		var/off_y = crewman.y - seat_at.y
		A.movement_processes = 0
		A.movementloop()
		if (crewman.x - seat.x != off_x || crewman.y - seat.y != off_y || !aircraft_seat_on_frame(crewman, A) || !crewman.aloft_in)
			strayed++
	aircraft_check(walked > 5 && !strayed, "crew walking the cabin of a moving helicopter stay on the tile they stepped to ([strayed] of [walked] strayed)")
	var/height = A.altitude
	seat.user_unbuckle_mob(pilot)
	aircraft_check(E.on && !A.moving && A.collective == 0 && !A.driver, "leaving the seat in the air leaves the engine running and the controls at a hover")
	for (var/i = 1 to 8)
		A.movement_processes = 0
		A.movementloop()
		A.flight_watch_tick()
	aircraft_check(A.airborne() && A.altitude == height && A.stall_seconds == 0 && !A.airframe_damage, "with nobody at the controls she hangs where she was ([A.altitude] of [height])")
	seat.buckle_mob(pilot)
	aircraft_check(A.driver == pilot && A.wheel.loc == pilot && A.hovering(), "and the pilot takes the controls again")
	aircraft_seat_watched = FALSE
	aircraft_seat_clear(A, list(pilot, crewman))

	// ---- A plane ----
	var/obj/structure/vehicleparts/axis/aircraft/P = build_light_plane(locate(6, 40, 1))
	var/obj/structure/engine/internal/PE = P.engine
	PE.fueltank.reagents.add_reagent(PE.fuels[1], 200, safety = TRUE)
	PE.on = TRUE
	seat = P.wheel.drivingchair
	pilot = aircraft_bailout_human(get_turf(seat))
	seat.buckle_mob(pilot)
	P.set_flight_state(AIRCRAFT_CRUISE)
	P.altitude = AIRCRAFT_SURFACE_CEILING + 1
	P.target_altitude = P.altitude
	P.moving = TRUE
	P.currentspeed = P.speeds
	var/held = TRUE
	for (var/way in cardinal)
		if (pilot.aloft_step(way) || pilot.loc != seat.loc)
			held = FALSE
	aircraft_check(held, "a plane's pilot stays in the seat too")
	seat.user_unbuckle_mob(pilot)
	var/from_y = aircraft_front_y(P)
	aircraft_step(P)
	P.flight_watch_tick()
	aircraft_check(PE.on && P.moving && P.airborne() && P.stall_seconds == 0 && aircraft_front_y(P) != from_y, "leaving the seat of a plane in the air leaves her flying straight on")
	seat.buckle_mob(pilot)
	var/obj/structure/vehicleparts/frame/car/aircraft/section = locate() in pilot.loc
	aircraft_check(section.bail_out(pilot, TRUE) && !pilot.buckled && !P.driver && !pilot.aloft_in, "bailing out takes the pilot out of the straps")
	aircraft_seat_clear(P, list(pilot))
