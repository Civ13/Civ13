// ============================================================
// Vehicle offsets, Phase 3: aircraft (docs/vehicle-offset.md)
// ------------------------------------------------------------
// Planes and helicopters taxi and fly by pixels while a player is near, the
// way cars roll (vehicle_offset_frame.dm): every tick the frames, the wheels,
// the engine, the crew and the cargo move by the same few pixels the way she
// heads, at the pace of her tile loop on the ground, in low flight and at
// cruise (aircraft_step_delay). Her checks for the tiles ahead
// (do_vehicle_check: the deck's crash barrier, the edge of the world, what
// she flies into, the hills in low flight) run once, when she starts to
// overlap them, and her tile step (do_move) runs when the offset passes half
// a tile. After each tile step her takeoff roll, altitude, shadows and ground
// view are brought up to date, as after a tile loop step.
//
// Altitude stays on whole tiles: lifting off, landing, crashing and every
// other change of level squares her first (aircraft_shift). In the air a
// refused step holds her course square on her tiles, as the tile loop does,
// and the stall watch decides what happens next. With nobody near, or during
// a save, she squares and the tile loop in aircraft.dm takes over again.
// ============================================================

/obj/structure/vehicleparts/axis/aircraft
	offset_drive = TRUE

// Her movement loop while she moves by pixels. TRUE when it has handled the
// loop; FALSE hands it to the tile loop.
/// Runs the pixel-offset movement loop for the aircraft. Returns TRUE when it handled the loop.
/obj/structure/vehicleparts/axis/aircraft/proc/aircraft_offset_movementloop()
	if (!offset_drive || movement_processes || !(moving || offset_coast > 0))
		return FALSE
	if (!vehicle_offset_drives())
		vehicle_offset_settle()
		if (!moving)
			offset_coast = 0
			return TRUE
		return FALSE
	// The tile loop's glides are not used while she moves by pixels.
	if (glide_was && glide_was.len)
		glide_give_back(glide_was, null)
	// Weighed for her first tile, as the tile loop does before each step.
	if (!offset_mover || !offset_mover.carried.len)
		get_weight()
	// Coming to a stop on the ground stands down a lined-up takeoff.
	if (!moving && !airborne())
		takeoff_armed = FALSE
	movement_processes++
	var/delay = vehicle_offset_tick()
	if (!delay || QDELETED(src))
		movement_processes--
		return TRUE
	addtimer(CALLBACK(src, PROC_REF(vehicle_offset_next)), delay)
	return TRUE

// Her pace for a tile on the ground, in low flight and at cruise.
/obj/structure/vehicleparts/axis/aircraft/vehicle_offset_tile_time()
	return aircraft_step_delay()

// On the ground a broken landing gear stops her, as before each tile step.
/obj/structure/vehicleparts/axis/aircraft/vehicle_offset_tile_ahead()
	offset_quiet_stop = TRUE
	if (airborne())
		return TRUE
	for (var/obj/structure/vehicleparts/movement/W in wheels)
		if (W.broken)
			pilot_message(SPAN_WARNING("The landing gear is broken. Weld any part of the airframe to fix it."))
			moving = FALSE
			stopmovementloop()
			return FALSE
	return TRUE

// Refused at the tiles ahead. On the ground she stops, as the tile loop does
// (no one thrown off: a taxiing plane is slow). In the air she holds her
// course square on her tiles and tries again at her pace; the stall watch
// brings her down if it lasts.
/obj/structure/vehicleparts/axis/aircraft/vehicle_offset_blocked(speed_before, d)
	if (QDELETED(src))
		return 0
	if (airborne() && moving)
		return aircraft_step_delay()
	if (!airborne())
		takeoff_armed = FALSE
	return ..()

// After a tile step: the wheels and her load, then what the tile loop does
// after its own step (takeoff roll, altitude, shadows and ground view).
/obj/structure/vehicleparts/axis/aircraft/vehicle_offset_stepped()
	..()
	get_weight()
	if (!QDELETED(src))
		after_aircraft_move()

/// Resynchronizes the pixel offset mover after a lateral crosswind shift.
/obj/structure/vehicleparts/axis/aircraft/proc/crosswind_sync_offset()
	if (offset_drive && moving && vehicle_offset_drives())
		vehicle_offset_sync()
