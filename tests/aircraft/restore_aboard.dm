// Saved in flight on the surface level: after a load the aircraft is set down,
// and whoever and whatever was aboard comes down with it. The link to the
// carrier (aloft_in) is not saved; its saved twin aloft_saved_aboard is, so
// set_down_after_restore boards those again, and not the ground under it.

/// Builds a light plane at origin as a load leaves one saved in low flight: airborne, its own parts saved as aboard, nothing linked to it and its gathered load forgotten.
/proc/aircraft_restored_in_flight(turf/origin)
	var/obj/structure/vehicleparts/axis/aircraft/A = build_light_plane(origin)
	A.flight_state = AIRCRAFT_LOW
	A.transporting = list()
	for (var/atom/movable/part in A.components)
		part.aloft_saved_aboard = TRUE
	return A

/// Returns TRUE when M stands on one of aircraft A's frames.
/proc/aircraft_restore_on_frame(atom/movable/M, obj/structure/vehicleparts/axis/aircraft/A)
	for (var/obj/structure/vehicleparts/frame/F in get_turf(M))
		if (F.axis == A)
			return TRUE
	return FALSE

/proc/aircraft_restore_aboard_checks()
	// Marking and unmarking keep the saved twin in step.
	var/obj/structure/vehicleparts/axis/aircraft/marker = build_light_plane(locate(2, 32, 1))
	var/obj/item/token = new /obj/item(get_turf(marker.corners[1]))
	aloft_mark(token, marker)
	var/marked = token.aloft_saved_aboard
	aloft_unmark(token)
	aircraft_check(marked && !token.aloft_saved_aboard, "boarding an aircraft in the sky saves the mark, getting off clears it")

	// Clear ground: it comes down where it is, with its crate counted as aboard rather than in the way.
	var/obj/structure/vehicleparts/axis/aircraft/A = aircraft_restored_in_flight(locate(2, 20, 1))
	var/mob/living/aircraft_probe/rider = new(get_turf(A.corners[1]))
	rider.aloft_saved_aboard = TRUE
	var/obj/structure/aircraft_probe_wall/crate = new(get_turf(A.corners[4]))
	crate.anchored = FALSE
	crate.aloft_saved_aboard = TRUE
	var/turf/rider_at = get_turf(rider)
	aircraft_check(A.aloft_over_open_air() && A.airborne() && !rider.aloft_in, "a plane restored in low flight on the surface has nobody linked aboard")
	aircraft_check(A.set_down_after_restore() && !A.airborne() && get_turf(rider) == rider_at && aircraft_restore_on_frame(crate, A), "it comes down where it is: its own crate is cargo, not an obstacle")
	var/intact = TRUE
	for (var/obj/structure/vehicleparts/movement/W in A.wheels)
		intact = intact && !W.broken
	aircraft_check(intact && !rider.aloft_in && !crate.aloft_in && !rider.aloft_saved_aboard && !crate.aloft_saved_aboard, "a clear set-down keeps the wheels and lets everyone off onto the ground storey")

	// Over a wall: it lands hard beside it, the rider and cargo come along and the wall stays.
	var/obj/structure/vehicleparts/axis/aircraft/B = aircraft_restored_in_flight(locate(10, 20, 1))
	var/mob/living/aircraft_probe/passenger = new(get_turf(B.corners[1]))
	passenger.aloft_saved_aboard = TRUE
	var/obj/item/bag = new /obj/item(get_turf(B.corners[4]))
	bag.aloft_saved_aboard = TRUE
	var/mob/living/aircraft_probe/bystander = new(get_turf(B.corners[3]))
	var/turf/passenger_was = get_turf(passenger)
	var/turf/bystander_at = get_turf(bystander)
	var/obj/structure/aircraft_probe_wall/under = new(get_turf(B.corners[2]))
	var/turf/wall_at = get_turf(under)
	aircraft_check(B.set_down_after_restore() && !B.airborne(), "a plane restored over a wall still comes down")
	aircraft_check(get_turf(passenger) != passenger_was && aircraft_restore_on_frame(passenger, B), "its passenger comes down with it beside the wall, not left where it was")
	aircraft_check(aircraft_restore_on_frame(bag, B) && !passenger.aloft_in && !bag.aloft_in, "and so does its loose cargo, back on the ground storey")
	aircraft_check(get_turf(under) == wall_at && get_turf(bystander) == bystander_at, "the wall and the person on the ground under it stay where they were")
	var/wrecked = TRUE
	for (var/obj/structure/vehicleparts/movement/BW in B.wheels)
		wrecked = wrecked && BW.broken
	aircraft_check(wrecked, "and lands hard, breaking its wheels")

	// Leave the fixture as it was for the checks that follow.
	for (var/atom/movable/M in list(marker, token, A, B, rider, crate, passenger, bag, bystander, under))
		if (!QDELETED(M))
			qdel(M)
	for (var/obj/O in world)
		if (O.z == 1 && O.y >= 18 && O.y <= 40 && O.x <= 18 && isturf(O.loc))
			qdel(O)
