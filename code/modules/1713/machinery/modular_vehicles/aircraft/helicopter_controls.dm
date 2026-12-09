// Helicopter flight controls: collective, cyclic and pedals.
//
// A helicopter (helicopter.dm) is flown with three controls, each mapped onto
// what a tile-based vehicle can do:
//
// - The collective sets the vertical rate. It has five notches: a fast sink,
//   a sink, the hover, a climb and a fast climb. Each second aloft it sets the
//   height she makes for (apply_collective), so at the hover notch she holds
//   her height whether she is moving or not. Climb and Descend, the HUD's
//   collective buttons and the panel's up and down buttons all move it one
//   notch. Raised on the ground it spools the rotor up and lifts her off;
//   down at the bottom of a hover, just off the ground and slow, she settles
//   onto her skids where the ground takes them.
// - The cyclic tilts the rotor: forward speed is the gear, as on any vehicle;
//   in reverse she backs up, but no faster than HELICOPTER_REVERSE_GEAR; and
//   in a hover or at a walk the side-slip buttons move her one tile to her
//   left or right without turning, once a second.
// - The pedals turn her: the left and right keys, on the spot in a hover
//   (the cyclic's turndir in helicopter.dm).
//
// A fast climb with a heavy load pulls the rotor below its flying speed: the
// climb is only one level a second and the panel's rotor lamp comes on.
//
// Everything the instrument panel shows comes from helicopter_panel_reading().
// All the state here is runtime only. Nothing here sleeps.

// Fastest gear she backs up at.
#define HELICOPTER_REVERSE_GEAR 2
// Fastest gear at which the side-slip buttons work.
#define HELICOPTER_SLIDE_GEAR 1
#define HELICOPTER_SLIDE_DELAY (1 SECOND)
// Levels a second at each collective notch; the fast climb is the load's climb rate.
#define HELICOPTER_CLIMB_SLOW 1
#define HELICOPTER_SINK_SLOW 1
#define HELICOPTER_SINK_FAST 2
// Fuel share under which the low fuel lamp lights.
#define HELICOPTER_LOW_FUEL 0.15

/obj/structure/vehicleparts/axis/aircraft/helicopter
	// -2 to 2: the collective's notch. 0 holds a hover.
	var/tmp/collective = 0
	// Rotor speed in percent while airborne (rotor_reading() covers the ground).
	var/tmp/rotor_rpm = 0
	// Levels gained (or lost, below 0) over the last second, for the panel.
	var/tmp/vertical_speed = 0
	var/tmp/last_altitude = 0
	var/tmp/slide_ready_at = 0 // world.time the next side-slip is allowed
	var/tmp/settle_warned = FALSE

// Words for a collective notch.
/// Returns the text name of a helicopter collective setting.
/proc/helicopter_collective_name(notch)
	switch (notch)
		if (-2)
			return "full down, sinking fast"
		if (-1)
			return "down, sinking"
		if (0)
			return "in the middle, holding a hover"
		if (1)
			return "up, climbing"
	return "full up, climbing fast"

/// Sets the collective to the given notch, telling user what changed. Returns FALSE if it is already there.
/obj/structure/vehicleparts/axis/aircraft/helicopter/proc/set_collective(notch, mob/user)
	notch = clamp(round(notch), -HELICOPTER_COLLECTIVE_MAX, HELICOPTER_COLLECTIVE_MAX)
	if (notch == collective)
		if (user)
			to_chat(user, SPAN_WARNING("The collective is already [helicopter_collective_name(notch)]."))
		return FALSE
	var/raising = notch > collective
	collective = notch
	settle_warned = FALSE
	if (user)
		to_chat(user, SPAN_NOTICE("You [raising ? "raise" : "lower"] the collective: [helicopter_collective_name(notch)]."))
		if (collective > 0 && target_altitude >= AIRCRAFT_MAX_ALTITUDE && altitude >= AIRCRAFT_MAX_ALTITUDE)
			to_chat(user, SPAN_WARNING("She is already as high as she goes."))
	return TRUE

// Whether a heavy load at a fast climb pulls the rotor below flying speed.
/// Returns TRUE when the collective is at maximum but the helicopter can barely climb.
/obj/structure/vehicleparts/axis/aircraft/helicopter/proc/rotor_droops()
	return collective >= HELICOPTER_COLLECTIVE_MAX && aircraft_climb_rate() <= HELICOPTER_CLIMB_SLOW

// Levels a second the collective moves her: above 0 up, below 0 down.
/// Returns the climb or sink rate that the current collective setting asks for.
/obj/structure/vehicleparts/axis/aircraft/helicopter/proc/collective_rate()
	switch (collective)
		if (-2)
			return -HELICOPTER_SINK_FAST
		if (-1)
			return -HELICOPTER_SINK_SLOW
		if (0)
			return 0
		if (1)
			return HELICOPTER_CLIMB_SLOW
	return max(HELICOPTER_CLIMB_SLOW, aircraft_climb_rate())

// One second of the collective: the height she makes for until the next.
/// Sets the target altitude from the current altitude and collective rate.
/obj/structure/vehicleparts/axis/aircraft/helicopter/proc/apply_collective()
	var/ground = ground_level()
	target_altitude = clamp(altitude + collective_rate(), ground + 1, AIRCRAFT_MAX_ALTITUDE)

// Just off the ground with the collective down and slow enough, she settles
// onto her skids where the ground below takes them. TRUE once she is down.
/// Sets the helicopter down on the level below when it is low, slow and has its collective lowered. Returns FALSE if it does not.
/obj/structure/vehicleparts/axis/aircraft/helicopter/proc/settle_if_down()
	if (collective >= 0 || flight_state != AIRCRAFT_LOW || clearance() > 1)
		return FALSE
	if (moving && currentspeed > landing_gear)
		return FALSE
	var/down = landing_level()
	if (!down)
		return FALSE
	var/hit = clear_at_level(down)
	if (hit || !rough_ground_below(down))
		if (!settle_warned)
			settle_warned = TRUE
			pilot_message(SPAN_WARNING("She hangs just off the ground: [hit ? "[hit] is in the way below" : "there is no dry, fairly level ground under the skids"]. Move her to clear ground to set down."))
		return FALSE
	return vertical_landing(down)

/// Records the change in altitude since the last check as the vertical speed.
/obj/structure/vehicleparts/axis/aircraft/helicopter/proc/note_vertical_speed()
	vertical_speed = airborne() ? altitude - last_altitude : 0
	last_altitude = altitude

// Backing up is slow: the cyclic can't push her back faster than this.
/// Limits the current speed to the reverse gear limit. Returns TRUE if it had to slow the helicopter.
/obj/structure/vehicleparts/axis/aircraft/helicopter/proc/cap_reverse_speed()
	if (!reverse || currentspeed <= HELICOPTER_REVERSE_GEAR)
		return FALSE
	currentspeed = HELICOPTER_REVERSE_GEAR
	vehicle_m_delay = get_speed()
	pilot_message(SPAN_NOTICE("She backs up no faster than gear [HELICOPTER_REVERSE_GEAR]."))
	return TRUE

// The cyclic to one side: she slips a tile to her left (side -1) or right
// (side 1) without turning. TRUE when she moved.
/// Slips the hovering helicopter sideways in direction side if speed and cooldown allow. Returns FALSE if it cannot.
/obj/structure/vehicleparts/axis/aircraft/helicopter/proc/cyclic_slide(side, mob/user)
	if (!hovering())
		if (user)
			to_chat(user, SPAN_WARNING(airborne() ? "Without the engine the rotor can't carry her sideways." : "She has to be in the air to slip sideways."))
		return FALSE
	if (moving && currentspeed > HELICOPTER_SLIDE_GEAR)
		if (user)
			to_chat(user, SPAN_WARNING("Slow to gear [HELICOPTER_SLIDE_GEAR] or a hover to slip sideways."))
		return FALSE
	if (world.time < slide_ready_at)
		return FALSE
	slide_ready_at = world.time + HELICOPTER_SLIDE_DELAY
	var/d = side < 0 ? TURN_LEFT(dir) : TURN_RIGHT(dir)
	var/dx = (d & EAST) ? 1 : ((d & WEST) ? -1 : 0)
	var/dy = (d & NORTH) ? 1 : ((d & SOUTH) ? -1 : 0)
	var/z = flight_z()
	// On the surface level only the ground's height is in her way (below).
	var/hit = aloft_on_surface() ? null : clear_at_level(z, dx, dy)
	if (!hit && flight_state == AIRCRAFT_LOW)
		var/ground = ground_z()
		for (var/obj/structure/vehicleparts/frame/F in frames())
			var/turf/G = locate(F.x + dx, F.y + dy, ground)
			if (!G)
				hit = "the edge of the world"
				break
			if (aircraft_ground_top(G) >= altitude)
				hit = aircraft_ground_obstacle_name(G)
				break
	if (hit)
		if (user)
			to_chat(user, SPAN_WARNING("You can't slip that way: [hit]."))
		return FALSE
	if (!aircraft_shift(z, dx, dy))
		return FALSE
	update_flight_visuals()
	settle_warned = FALSE
	return TRUE

// ---- The instrument panel's reading ----

// Rotor speed in percent: idling on the ground, spooling up, or in the air.
/// Returns the rotor speed shown on the gauge, depending on flight, engine and spool-up state.
/obj/structure/vehicleparts/axis/aircraft/helicopter/proc/rotor_reading()
	if (airborne())
		return rotor_rpm
	if (!engine || !engine.on)
		return 0
	if (spooling)
		var/share = clamp((world.time - spool_started_at) / HELICOPTER_SPOOL_TIME, 0, 1)
		return round(HELICOPTER_ROTOR_IDLE + (HELICOPTER_ROTOR_FLIGHT - HELICOPTER_ROTOR_IDLE) * share)
	return HELICOPTER_ROTOR_IDLE

// The share of the tank still full, 0 to 1, or null with no tank.
/// Returns the fuel tank fill level from 0 to 1, or null if there is no tank.
/obj/structure/vehicleparts/axis/aircraft/helicopter/proc/fuel_share()
	if (!engine || !engine.fueltank || !engine.fueltank.reagents || engine.fueltank.reagents.maximum_volume <= 0)
		return null
	return clamp(engine.fueltank.reagents.total_volume / engine.fueltank.reagents.maximum_volume, 0, 1)

// Ground ahead in low flight that reaches her height.
/// Returns TRUE when flying low and moving toward ground at or above the current altitude.
/obj/structure/vehicleparts/axis/aircraft/helicopter/proc/terrain_ahead()
	if (flight_state != AIRCRAFT_LOW || !moving || currentspeed <= 0)
		return FALSE
	return highest_ground_ahead(reverse ? OPPOSITE_DIR(dir) : dir) >= altitude

// Everything the pilot's instrument panel shows, as one list.
/// Returns a list of the readings shown on the helicopter instrument panel.
/obj/structure/vehicleparts/axis/aircraft/helicopter/proc/helicopter_panel_reading()
	var/list/R = list()
	var/engine_on = engine && engine.on
	R["airborne"] = airborne()
	R["engine"] = engine_on
	R["spooling"] = spooling
	R["collective"] = collective
	R["rpm"] = rotor_reading()
	R["altitude"] = airborne() ? altitude : 0
	R["clearance"] = airborne() ? clearance() : 0
	R["vs"] = airborne() ? vertical_speed : 0
	R["fuel"] = fuel_share()
	R["heading"] = dir
	R["speed"] = moving ? currentspeed : 0
	R["reverse"] = reverse
	R["lamp_eng"] = airborne() && !check_engine()
	R["lamp_rpm"] = airborne() && R["rpm"] < HELICOPTER_ROTOR_FLIGHT
	R["lamp_fuel"] = !isnull(R["fuel"]) && R["fuel"] < HELICOPTER_LOW_FUEL
	R["lamp_terr"] = airborne() && terrain_ahead()
	return R

#undef HELICOPTER_REVERSE_GEAR
#undef HELICOPTER_SLIDE_GEAR
#undef HELICOPTER_SLIDE_DELAY
#undef HELICOPTER_CLIMB_SLOW
#undef HELICOPTER_SINK_SLOW
#undef HELICOPTER_SINK_FAST
#undef HELICOPTER_LOW_FUEL
