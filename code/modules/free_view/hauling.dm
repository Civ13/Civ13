// The shafts of dumbwaiters on a tilted screen (multiz/storey_chutes.dm).
//
// A hatch is a box like other furniture. With another hatch over it, two guide posts and the ropes go on from its back to the
// floor above, and while the rope runs the car is seen going up or down between them. It is drawn with the lowest hatch on its
// way that the player sees, behind the box, so it comes out of the one and goes into the other. Where it passes a floor it fades
// out under it and in over it, and it is only seen on the storeys that the player sees.

#define SHAFT_WIDE 7 // pixels from the middle of the car to a post
#define SHAFT_POST 2 // how thick a post is
#define SHAFT_CAR_WIDE 12
#define SHAFT_CAR_DEEP 9
#define SHAFT_CAR_TALL 12
#define SHAFT_CAR_UP 4 // pixels from the floor to the car, when it stands at a hatch
#define SHAFT_FADE 6 // pixels before and after a floor in which the car fades

/image/free_view_picture
	var/datum/dumbwaiter_trip/trip = null // for a picture of a dumbwaiter's car on its way: that way,
	var/trip_part = 0 // its place in the order of its tile (tilt_layer()),
	var/trip_over = 0 // and how many storeys over the lower hatch the one is that it is drawn with

/// Returns how high over the floor of dumbwaiter hatch A its shaft goes on up, or 0 when no hatch is over it.
/proc/tilt_shaft(obj/structure/closet/crate/dumbwaiter/A)
	for (var/obj/structure/closet/crate/dumbwaiter/D in A.dumbwaiter_stations())
		if (D.storey_fitting > A.storey_fitting)
			return TILT_STOREY
	return 0

/// Returns the trip whose car is drawn with hatch A, or null. A player upstairs does not see the hatch where it starts, but one that it passes.
/datum/free_view/proc/tilt_trip(obj/structure/closet/crate/dumbwaiter/A)
	var/datum/dumbwaiter_trip/trip = A.dumbwaiter_trip
	var/list/stations = A.dumbwaiter_stations()
	for (var/obj/structure/closet/crate/dumbwaiter/D in stations)
		trip = trip || D.dumbwaiter_trip
	if (!trip || A.storey_fitting < trip.low || A.storey_fitting > trip.low + max(trip.from, trip.to_))
		return null
	for (var/obj/structure/closet/crate/dumbwaiter/D in stations)
		if (D.storey_fitting >= trip.low && D.storey_fitting < A.storey_fitting && way_drawn(D, TRUE))
			return null
	return trip

/// Returns what the pieces of dumbwaiter hatch A go by besides those of a box.
/datum/free_view/proc/shaft_key(obj/structure/closet/crate/dumbwaiter/A)
	return ",[tilt_shaft(A)],\ref[tilt_trip(A)]"

/// Returns the pieces of the shaft over dumbwaiter hatch A, which faces front, and of the car in it. The box is top pixels tall, with its middle y pixels off the tile's when it faces south, and deep.
/datum/free_view/proc/shaft_pieces(obj/structure/closet/crate/dumbwaiter/A, front, seen, lift, storey, y, deep, top)
	. = list()
	var/up = tilt_shaft(A)
	var/datum/dumbwaiter_trip/trip = tilt_trip(A)
	if (!up && !trip)
		return
	var/turned = (dir2angle(SOUTH) - dir2angle(front) + 360) % 360 // anticlockwise
	var/list/middle = free_view_screen_offset(0, y + deep / 2 - SHAFT_CAR_DEEP / 2 - 1, turned)
	var/list/across = free_view_screen_offset(1, 0, turned)
	// Two posts, each as thick from the front as from the side, and the ropes, which are as wide from either.
	for (var/hand in list(-1, 1))
		var/x = middle[1] + across[1] * SHAFT_WIDE * hand
		var/z = middle[2] + across[2] * SHAFT_WIDE * hand
		var/list/off = free_view_screen_offset(across[1] * hand, across[2] * hand, quarter)
		for (var/way in cardinal)
			if (!(seen & way))
				continue
			var/list/out = free_view_screen_offset(0, -1, (dir2angle(SOUTH) - dir2angle(way) + 360) % 360)
			. += list(solid_piece(A, 'icons/effects/effects.dmi', "white", way & (front | turn(front, 180)) ? "#754530" : "#5a3525", upright_place(x + out[1] * SHAFT_POST / 2, z + out[2] * SHAFT_POST / 2, -out[2] * SHAFT_POST / 32, out[1] * SHAFT_POST / 32), lift + top, TILT_STOREY - top, storey, off[2] < 0 ? -0.005 : -0.015))
	var/running = trip ? (trip.to_ > trip.from ? "_up" : "_down") : ""
	for (var/list/along in list(across, list(-across[2], across[1])))
		. += list(solid_piece(A, A.icon, "dumbwaiter_line[running]", null, upright_place(middle[1], middle[2], along[1], along[2]), lift + top, TILT_STOREY - top, storey, -0.013))
	if (!trip)
		return
	var/list/car = list()
	var/list/art = tilt_art(A.icon, "dumbwaiter_car", SOUTH)
	var/lengthways = front & (EAST | WEST)
	car += list(solid_piece(A, 'icons/effects/effects.dmi', "white", side_view_blend(art[6], "#ffffff", 0.08), flat_place(middle[1], middle[2], (lengthways ? SHAFT_CAR_DEEP : SHAFT_CAR_WIDE) / 32, (lengthways ? SHAFT_CAR_WIDE : SHAFT_CAR_DEEP) / 32), lift + SHAFT_CAR_UP + SHAFT_CAR_TALL, 0, storey, -0.009))
	for (var/way in cardinal)
		if (!(seen & way))
			continue
		var/list/out = free_view_screen_offset(0, -1, (dir2angle(SOUTH) - dir2angle(way) + 360) % 360)
		if (way & (front | turn(front, 180))) // its picture is as wide as the tile, and is open on both sides
			car += list(solid_piece(A, A.icon, "dumbwaiter_car", null, upright_place(middle[1] + out[1] * SHAFT_CAR_DEEP / 2, middle[2] + out[2] * SHAFT_CAR_DEEP / 2, -out[2], out[1]), lift + SHAFT_CAR_UP, 32, storey, -0.01))
		else
			var/broad = SHAFT_CAR_DEEP / 32
			car += list(solid_piece(A, art[5], "", "#9e9e9e", upright_place(middle[1] + out[1] * SHAFT_CAR_WIDE / 2, middle[2] + out[2] * SHAFT_CAR_WIDE / 2, -out[2] * broad, out[1] * broad), lift + SHAFT_CAR_UP, SHAFT_CAR_TALL, storey, -0.01))
	for (var/list/piece in car)
		var/image/free_view_picture/I = piece[1]
		I.trip = trip
		I.trip_part = piece[5]
		I.trip_over = A.storey_fitting - trip.low
	. += car

/// Returns the storey over the lower hatch that the car of trip is on later deciseconds from now, and how opaque it is there, as list(storey, alpha).
/proc/tilt_trip_seen(datum/dumbwaiter_trip/trip, later)
	var/middle = trip.at(later) + (SHAFT_CAR_UP + SHAFT_CAR_TALL / 2) / TILT_STOREY
	var/s = round(middle + 0.0001)
	var/off = min(middle - s, s + 1 - middle) * TILT_STOREY
	// It is inside a hatch where it starts and ends.
	return list(s, round(255 * clamp(off / SHAFT_FADE, 0, 1)))

/// Returns the times between the moments still to come at which the car of trip fades, passes a floor or arrives, as leg_each() returns them.
/proc/tilt_trip_steps(datum/dumbwaiter_trip/trip)
	var/gone = world.time - trip.started
	var/list/moments = list()
	var/pace = (trip.to_ - trip.from) / trip.time // storeys a decisecond
	if (pace)
		var/car = (SHAFT_CAR_UP + SHAFT_CAR_TALL / 2) / TILT_STOREY
		for (var/s = 1 to max(trip.from, trip.to_) + 1)
			for (var/off in list(-SHAFT_FADE / TILT_STOREY, -0.002, 0.002, SHAFT_FADE / TILT_STOREY))
				moments += min((s + off - car - trip.from) / pace, trip.time) - gone
	moments += trip.time - gone
	return free_view_steps(moments)

/// Runs picture I of a dumbwaiter's car through its matrices, one for each of angles, which are for where it is at the hatch it is drawn with.
/datum/free_view/proc/run_trip(image/free_view_picture/I, list/matrices, list/angles, each)
	var/datum/dumbwaiter_trip/trip = I.trip
	var/turf/T = get_turf(I.loc)
	I.layer = tilt_layer(I.loc, trip.low, I.trip_part)
	var/list/turned = null
	if (matrices.len == 1)
		each = tilt_trip_steps(trip)
	else
		turned = order_layers(I, angles, each)
	var/list/M = list()
	var/list/lags = list()
	var/list/layers = list()
	var/list/alphas = list()
	for (var/k = 1 to (matrices.len == 1 ? length(each) + 1 : matrices.len))
		var/later = free_view_step_at(each, k - 1)
		var/list/look = tilt_trip_seen(trip, later)
		lags += list(list(0, 0, (trip.at(later) - I.trip_over) * TILT_STOREY))
		layers += (turned ? turned[k] : I.layer) + look[1] * TILT_LEVEL
		alphas += climb_sees(T, trip.low + look[1]) ? look[2] : 0
	M = risen_matrices(I, matrices, angles, lags)
	if (M.len == 1)
		I.transform = M[1]
		I.layer = layers[1]
		I.alpha = alphas[1]
		return
	free_view_run(I, M, each, alphas, null, layers)

#undef SHAFT_WIDE
#undef SHAFT_POST
#undef SHAFT_CAR_WIDE
#undef SHAFT_CAR_DEEP
#undef SHAFT_CAR_TALL
#undef SHAFT_CAR_UP
#undef SHAFT_FADE
