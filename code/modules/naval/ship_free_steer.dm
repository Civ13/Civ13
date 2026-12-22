// ============================================================
// Frame ships steer at any heading (docs/sea-navigation-coverage.md)
// ------------------------------------------------------------
// A workshop ship sailing by pixels (craft/vehicle_offset_ship.dm) turns her
// heading the way cars do (craft/vehicle_free_steer_frame.dm): her frames stay
// on whole tiles facing the nearest side to her heading, she is drawn turned
// by a third of the angle left over, and past 45 degrees off her facing her
// body makes its quarter turn.
//
// What turns her is the rudder set at her wheel: hard over, part over or
// amidships, either side. A rudder turns her only while she is moving, at
// most a quarter turn in SHIP_STEER_QUARTER deciseconds hard over. Someone
// in a driver's seat aboard steers her with the turn keys at the same rate.
// The rudder stays where it was set until someone moves it.
//
// Under sail her pace comes from the wind on her true heading, not on the
// side she faces (naval/points_of_sail.dm).
//
// With nobody near she squares on her tiles, as cars do, and the tile loop
// sails her on her facing; agents driving without a client keep quarter turns.
// ============================================================

#define SHIP_STEER_QUARTER 60 // Deciseconds for a quarter turn with the rudder hard over.

/obj/structure/vehicleparts/axis/ship
	var/rudder = 0                      // -2 hard to port to 2 hard to starboard.
	var/tmp/steer_quartering = FALSE    // TRUE while her own free heading makes a quarter turn.

// She steers freely whenever she sails by pixels, with or without a driver at the keys.
/obj/structure/vehicleparts/axis/ship/steer_on()
	if (!free_steer || !isturf(loc) || transforming_vehicle)
		return FALSE
	if (steer_agent_driver())
		return FALSE
	return vehicle_offset_drives()

/// Returns TRUE when a driver with no player keeps her on quarter turns.
/obj/structure/vehicleparts/axis/ship/proc/steer_agent_driver()
	return driver && !driver.client && !steer_any_driver

// The turn keys of a driver aboard, else her rudder, at a ship's rate, and the swing of the sea (naval/sea_currents.dm).
/obj/structure/vehicleparts/axis/ship/steer_turn_way()
	var/way = ..()
	if (!way)
		way = rudder / 2
	if (way)
		way *= max(1, loaded_turntimer()) / SHIP_STEER_QUARTER
	// A Ctrl order to line up with a side, or a spot to head for, is steering too: the sea's swing waits, so it does not cancel the order.
	else if (isnum(steer_align) || steer_goal)
		return 0
	return way + ship_sea_turn()

// She rolls faster or slower as the current and the swell take her.
/obj/structure/vehicleparts/axis/ship/steer_roll(speed)
	return ..(speed * ship_sea_speed())

// Squared with nobody near, or for a save, she still has her passage: she takes up its line once she sails by pixels again.
/obj/structure/vehicleparts/axis/ship/steer_square()
	..()
	if (!passage || QDELETED(src))
		return
	if (tow_out || tow_in)
		passage.finish(null)
	else
		passage.aim()

/// Returns TRUE when only her sails drive her: she has masts, and no engine running.
/obj/structure/vehicleparts/axis/ship/proc/sails_only()
	return masts.len && !(engine && engine.on)

/// Returns TRUE when she has no way to lie still but her anchor: under sail, or with no engine.
/obj/structure/vehicleparts/axis/ship/proc/stops_by_anchor()
	return !engine || sails_only()

/// Returns TRUE when something can drive her: a running engine, or her sails, all whole and hoisted.
/obj/structure/vehicleparts/axis/ship/proc/passage_driven()
	if (engine && engine.on)
		return TRUE
	for (var/obj/structure/vehicleparts/movement/sail/M in masts)
		if (M.broken || !M.sails || !M.sails_on)
			return FALSE
	return masts.len > 0

// Her quarter turn goes through now, not held for the next square as a turn ordered at the wheel is.
/obj/structure/vehicleparts/axis/ship/steer_quarter_turn(tdir)
	steer_quartering = TRUE
	. = ..()
	steer_quartering = FALSE

/// Returns how fast her rudder hard over swings her, in degrees a second.
/obj/structure/vehicleparts/axis/ship/proc/ship_turn_rate()
	return 900 / SHIP_STEER_QUARTER

/// Returns how fast she comes round to a heading the helm steers for, in degrees a second (steer_update()): faster than by her rudder.
/obj/structure/vehicleparts/axis/ship/proc/steer_goal_rate()
	return 900 / max(1, loaded_turntimer())

/// Sets the rudder from -2 (hard to port) to 2 (hard to starboard). Returns TRUE when it changed.
/obj/structure/vehicleparts/axis/ship/proc/set_rudder(value)
	value = clamp(round(text2num("[value]")), -2, 2)
	if (value == rudder && !steer_goal)
		return FALSE
	// A rudder order takes the steering back from a Ctrl+clicked spot (craft/vehicle_steer_goal.dm).
	steer_goal_end()
	rudder = value
	return TRUE

/// Returns what the rudder is set to, in words.
/obj/structure/vehicleparts/axis/ship/proc/rudder_text()
	switch (rudder)
		if (-2)
			return "Hard to port"
		if (-1)
			return "To port"
		if (1)
			return "To starboard"
		if (2)
			return "Hard to starboard"
	return "Amidships"

/// Returns the heading her sails take the wind on, in degrees: her free heading, or her facing, turned round when she goes astern.
/obj/structure/vehicleparts/axis/ship/proc/ship_sail_angle()
	var/facing = steer_facing ? steer_side : dir
	var/astern = steer_facing ? steer_was_reverse : reverse
	var/angle = isnum(steer_heading) ? steer_heading : dir2angle(facing)
	return orbit_heading_normal(angle + (astern ? 180 : 0))

// ---- The wheel ---------------------------------------------------------

/// Returns the helm panel's rudder row for a ship that steers freely.
/obj/structure/vehicleparts/shipwheel/proc/rudder_row()
	var/obj/structure/vehicleparts/axis/ship/S = ship
	// Under tow or with an agent at the keys she makes quarter turns, so the turn buttons stay.
	if (!istype(S) || !S.free_steer || S.tow_out || S.tow_in || S.vehicle_offset_has_trailer() || S.steer_agent_driver())
		return null
	var/list/buttons = list()
	var/list/orders = HULL_RUDDER_ORDERS
	for (var/i = 1 to orders.len)
		buttons += list(panel_button(orders[i], "set_rudder", i - 3, selected = S.rudder == i - 3))
	return panel_row("Rudder", S.rudder_text(), buttons = buttons)

/// Sets the rudder from the helm panel for user. Returns TRUE when it changed.
/obj/structure/vehicleparts/shipwheel/proc/wheel_set_rudder(mob/user, value)
	var/obj/structure/vehicleparts/axis/ship/S = ship
	if (!istype(S) || !S.free_steer || S.tow_out || S.tow_in || S.vehicle_offset_has_trailer() || S.steer_agent_driver() || !S.set_rudder(value))
		return FALSE
	to_chat(user, "You put the rudder [lowertext(S.rudder_text())].")
	if (S.rudder && !(S.moving && S.currentspeed > 0))
		to_chat(user, SPAN_NOTICE("She must be moving before the rudder turns her."))
	return TRUE

#undef SHIP_STEER_QUARTER
