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
#define SHIP_TURN_PART 2 // Deciseconds in one part of the way ahead that the sea's swing is added up over.
#define SHIP_WIND_LOOK 10 // Deciseconds between looks at the wind while she holds her heading.

/obj/structure/vehicleparts/axis/ship
	var/rudder = 0                      // -2 hard to port to 2 hard to starboard.
	var/tmp/steer_quartering = FALSE    // TRUE while her own free heading makes a quarter turn.
	var/tmp/steer_held_told = null      // world.time her helm was last told she has no room to turn.
	var/tmp/sail_paced = null           // world.time her pace under sail was last taken from the wind.
	var/tmp/sails_luffing = FALSE       // TRUE while her sails luff.
	var/tmp/sails_luff_told = null      // world.time her helm was last told they do.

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
	var/way = steer_helm_way()
	// A Ctrl order to line up with a side, or a spot to head for, is steering too: the sea's swing waits, so it does not cancel the order.
	if (!way && (isnum(steer_align) || steer_goal))
		return 0
	return way + ship_sea_turn()

/// Returns what her turn keys or her rudder alone turn her by, as steer_turn_way().
/obj/structure/vehicleparts/axis/ship/proc/steer_helm_way()
	var/way = 0
	if (driver)
		way = driver.movement_eastwest == EAST ? 1 : driver.movement_eastwest == WEST ? -1 : 0
	return (way || rudder / 2) * max(1, loaded_turntimer()) / SHIP_STEER_QUARTER

// The swell yaws her to and fro and the current changes from tile to tile: both are added up along the way she will go.
/obj/structure/vehicleparts/axis/ship/steer_turns_in(time)
	var/helm = steer_helm_way()
	var/turf/T = get_turf(src)
	if (!T || !sea_motion_on() || (!helm && (isnum(steer_align) || steer_goal)))
		return ..()
	. = 0
	helm *= 90 / max(1, loaded_turntimer())
	var/pace = ship_water_speed()
	var/x = T.x
	var/y = T.y
	var/heading = ship_sail_angle()
	var/parts = max(1, -round(-time / SHIP_TURN_PART))
	var/part = time / parts
	for (var/k = 1 to parts)
		var/turf/at = locate(round(x, 1), round(y, 1), T.z) || T
		var/turned = (helm + sea_yaw_rate(at, heading, pace, part * (k - 0.5)) / 10) * part
		. += turned
		heading += turned
		x += pace / 10 * part * sin(heading)
		y += pace / 10 * part * cos(heading)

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
	if (.)
		steer_held_told = null
	else if (isnull(steer_held_told) || world.time >= steer_held_told + SEA_HELM_TOLD)
		steer_held_told = world.time
		ground_crossing_tell(SPAN_WARNING("There is no room for her to turn any further here. She needs open water all round."))

// Under sail her pace follows the wind as she turns, not only at the next tile: close to the wind a tile can take most of a minute.
/obj/structure/vehicleparts/axis/ship/steer_update()
	. = ..()
	if (moving && currentspeed > 0 && sails_only() && (. || isnull(sail_paced) || world.time >= sail_paced + SHIP_WIND_LOOK))
		sail_pace()

/// Sets her pace under sail from the wind here and how it stands to her bow (naval/points_of_sail.dm).
/obj/structure/vehicleparts/axis/ship/proc/sail_pace()
	sail_paced = world.time
	var/timer = sail_step_time(src, reverse ? OPPOSITE_DIR(dir) : dir, ship_sail_angle())
	vehicle_m_delay = timer
	speedlist[1] = timer
	var/luffing = point_of_sail_angle(ship_sail_angle(), weather_wind_dir_at(src)) == SAIL_POINT_BEATING
	if (luffing == sails_luffing)
		return
	sails_luffing = luffing
	if (!luffing || (!isnull(sails_luff_told) && world.time < sails_luff_told + SEA_HELM_TOLD))
		return
	sails_luff_told = world.time
	ground_crossing_tell(SPAN_WARNING("Her sails start to luff: she points too close to the wind."))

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
#undef SHIP_TURN_PART
#undef SHIP_WIND_LOOK
