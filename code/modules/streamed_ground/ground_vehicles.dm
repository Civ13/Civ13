// Vehicles in parts on streamed ground (docs/streamed-ground.md).
//
// A car is some thirty things on eight tiles that know each other, which no
// tile record can hold. It is written down whole instead, as a garage keeps it
// (extraction/vehicle_codec.dm), in the file of the square its axis stands on,
// and built again where it stood when that square loads. What lies in it and
// who sits in it belong to the tiles.
//
// The parts of a vehicle are in streamed_ground.aboard, so that the tiles they
// stand on do not count them. That list is made again before each use: a car
// drives off, and bolts come undone. A vehicle no record takes keeps its ground
// in memory, as do the parts one has on the next square.

/// Returns TRUE when AM is a part of a vehicle that is put together, and so no thing of its own.
/proc/ground_vehicle_bound(atom/movable/AM)
	if (!istype(AM, /obj/structure/vehicleparts))
		return FALSE
	if (istype(AM, /obj/structure/vehicleparts/frame))
		return !!AM:axis
	if (istype(AM, /obj/structure/vehicleparts/movement))
		return !!AM:axis
	if (istype(AM, /obj/structure/vehicleparts/axis))
		return !!length(AM:components)
	return FALSE

/// Returns the vehicles whose axis stands on S.
/datum/streamed_ground/proc/cars_on(datum/ground_square/S)
	. = list()
	if (!length(vehicle_frames))
		return
	var/x0 = S.left()
	var/y0 = S.bottom()
	var/x1 = x0 + GROUND_SQUARE
	var/y1 = y0 + GROUND_SQUARE
	for (var/obj/structure/vehicleparts/axis/A as anything in cars_over(S))
		var/turf/T = isturf(A.loc) ? A.loc : get_turf(A)
		if (T && T.x >= x0 && T.x < x1 && T.y >= y0 && T.y < y1)
			. += A

/// Returns the vehicles that have a frame or their axis on S.
/datum/streamed_ground/proc/cars_over(datum/ground_square/S)
	. = list()
	if (!length(vehicle_frames))
		return
	var/x0 = S.left()
	var/y0 = S.bottom()
	var/x1 = x0 + GROUND_SQUARE
	var/y1 = y0 + GROUND_SQUARE
	var/list/seen_axes = null
	for (var/obj/structure/vehicleparts/frame/F as anything in vehicle_frames)
		if (F.z != z)
			continue
		var/obj/structure/vehicleparts/axis/A = F.axis
		if (!A || QDELETED(A) || (seen_axes && seen_axes[A]))
			continue
		var/ax
		var/ay
		if (isturf(A.loc))
			ax = A.x
			ay = A.y
		else
			var/turf/at = get_turf(A)
			if (!at)
				continue
			ax = at.x
			ay = at.y
		if ((F.x >= x0 && F.x < x1 && F.y >= y0 && F.y < y1) || (ax >= x0 && ax < x1 && ay >= y0 && ay < y1))
			if (!seen_axes)
				seen_axes = list()
			seen_axes[A] = TRUE
			. += A

/// Works out again what belongs to the vehicles on S.
/datum/streamed_ground/proc/note_cars(datum/ground_square/S)
	if (cars.len)
		for (var/obj/structure/vehicleparts/axis/A as anything in cars)
			if (QDELETED(A) || !A.components.len || !A.loc)
				forget_car(A)
	if (!length(vehicle_frames))
		return
	for (var/obj/structure/vehicleparts/axis/A as anything in cars_over(S))
		note_car(A)

/// Works out again what belongs to vehicle A. Returns FALSE when no record takes it.
/datum/streamed_ground/proc/note_car(obj/structure/vehicleparts/axis/A)
	forget_car(A)
	var/datum/extraction_vehicle_codec/codec = new
	codec.in_place = TRUE
	var/datum/extraction_vehicle_transfer/transfer = new
	transfer.ignore_ground = TRUE
	transfer.in_place = codec
	if (!transfer.capture(A, TRUE))
		return FALSE
	var/list/parts = transfer.parts.Copy()
	if (isturf(A.loc))
		parts |= A
	cars[A] = parts
	for (var/part in parts)
		aboard[part] = A
	return TRUE

/datum/streamed_ground/proc/forget_car(obj/structure/vehicleparts/axis/A)
	for (var/part in cars[A])
		if (aboard[part] == A)
			aboard -= part
	cars -= A

/// Returns TRUE when the vehicles on S are the ones its making put there.
/datum/streamed_ground/proc/cars_as_made(datum/ground_square/S)
	if (!length(vehicle_frames))
		return !length(S.cars_made)
	var/list/now = cars_on(S)
	return now.len == length(S.cars_made) && length(now & S.cars_made) == now.len

/// Returns what to write down for the vehicles on S, or null with S.held set when S is leaving and one of them has to stay.
/datum/streamed_ground/proc/read_cars(datum/ground_square/S, leaving)
	. = list()
	var/list/standing = cars_on(S)
	for (var/obj/structure/vehicleparts/axis/A as anything in (leaving ? cars_over(S) : standing))
		if (leaving && (!(A in standing) || A.moving || A.driver))
			S.held = "[A.type]"
			return null
		var/turf/at = get_turf(A)
		var/list/record = null
		if (cars[A])
			var/datum/extraction_vehicle_codec/codec = new
			codec.ignore_ground = TRUE
			codec.in_place = TRUE
			record = codec.encode(A)
			if (!record)
				log_game("Streamed ground: \the [A] at [at.x],[at.y] cannot be written: [codec.last_error || "no reason given"].")
		if (record)
			. += list(list(at.x - S.left(), at.y - S.bottom(), record))
			continue
		S.held = "[A.type]"
		if (leaving)
			return null
		// What was last known of it is kept.
		for (var/list/known in S.parked)
			if (known[3]["id"] == A.extraction_vehicle_part_id)
				. += list(known)
	// One that could not be built when S was made is not lost either.
	for (var/list/known in S.parked)
		if (known.len > 3)
			. += list(known)

/// Builds a vehicle written down for S where it stood.
/datum/streamed_ground/proc/restore_car(datum/ground_square/S, list/entry)
	entry.Cut(4)
	var/turf/T = locate(S.left() + entry[1], S.bottom() + entry[2], z)
	var/datum/extraction_vehicle_codec/codec = new
	codec.ignore_ground = TRUE
	codec.in_place = TRUE
	var/obj/structure/vehicleparts/axis/A = codec.decode(entry[3], T)
	if (!A)
		entry.len = 4 // it stays in the record (read_cars())
		log_game("Streamed ground: a vehicle at [T.x],[T.y] could not be built again: [codec.last_error || "something is in the way"].")
		return null
	for (var/obj/O in vehicle_storage_objects(codec.built))
		O.should_save = initial(O.should_save)
	LAZYADD(S.cars_made, A)
	note_car(A)
	return A

/// Takes vehicle A off the map without a trace. Whoever calls this has written it down.
/datum/streamed_ground/proc/take_car(obj/structure/vehicleparts/axis/A)
	var/list/parts = cars[A] || list(A)
	forget_car(A)
	vehicle_put_away(parts)

/// Deletes the parts of a vehicle, and what is in them, as put away: nothing breaks or spills.
/proc/vehicle_put_away(list/parts)
	for (var/obj/O in parts)
		for (var/obj/child in O.contents.Copy())
			if (!istype(child, /atom/movable/lighting_overlay))
				qdel(child)
		if (istype(O, /obj/structure/vehicleparts/frame))
			O:broken = TRUE
		qdel(O)
