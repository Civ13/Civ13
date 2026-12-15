// ============================================================
// PROTOTYPE: ships at any heading and a view that follows the vehicle
// (plan "Free-rotation ocean navigation", Val 2026-12-15)
// ------------------------------------------------------------
// Off for everybody: nothing in play calls these procs yet. They hold the
// rules the plan settled, so a headless probe (tests/sea_free_heading/) can
// sail a ship through them and render what the crew and the shore would see.
//
// Headings are whole or fractional degrees clockwise from north, as in orbit
// (orbit_drift.dm). Screen angles use the same rule: up the screen is 0,
// right is 90.
//
// Helm: the rudder swings the heading at a rate that grows with the ship's
// way through the water; oars or thrusters (at_rest_turn) can turn her
// standing. The drive pushes her along the heading, water drag slows her,
// and her keel bleeds off most sideways motion, so she carries her way round
// a turn and slips a little to leeward.
//
// View: each player picks which way they see the vehicle face on their
// screen (up, right, down or left). Their world is turned by the vehicle's
// heading minus that pick, so the vehicle is always square and no pick ever
// puts north at the top. Movement keys follow the screen: a key's screen
// angle plus the world angle of screen-up is the bearing it moves along.
// In the ocean, a player who leaves the vehicle keeps the angle they had;
// on land the view goes back to north-up (plan decision D1, recommended).
// ============================================================

#define SEA_HELM_MAX_TURN 9        // Degrees a second at full rudder and full steerage way.
#define SEA_HELM_STEERAGE 24       // Pixels a second of way at which the rudder bites fully.
#define SEA_HELM_DRAG 0.35         // Share of forward way lost a second with no drive.
#define SEA_HELM_KEEL 2.5          // Sideways motion bled off a second (a keel holds her course).

/// Returns heading as degrees from 0 to just under 360.
/proc/sea_heading_normal(heading)
	if (!isnum(heading))
		return 0
	heading = heading - 360 * round(heading / 360)
	return heading >= 360 ? heading - 360 : heading

/// Returns angle folded to -180 (exclusive) to 180.
/proc/sea_heading_fold(angle)
	angle = sea_heading_normal(angle)
	return angle > 180 ? angle - 360 : angle

/// Returns the cardinal direction nearest heading: the way the ship's tile body faces.
/proc/sea_heading_quarter_dir(heading)
	var/q = round(sea_heading_normal(heading + 45) / 90) % 4
	return list(NORTH, EAST, SOUTH, WEST)[q + 1]

/// Returns how far heading lies from its nearest cardinal, -45 to 45 degrees: drawn as a turn for outside viewers.
/proc/sea_heading_leftover(heading)
	return sea_heading_fold(heading - dir2angle(sea_heading_quarter_dir(heading)))

/datum/sea_helm
	var/heading = 0       // Degrees clockwise from north.
	var/vx = 0            // Pixels a second east.
	var/vy = 0            // Pixels a second north.
	var/rudder = 0        // -1 hard to port .. 1 hard to starboard.
	var/drive = 0         // Pixels a second a second of push along the heading.
	var/at_rest_turn = 0  // Degrees a second she turns with no way on (oars, thrusters, a tow).
	var/px = 0            // Distance run, pixels east, for the probe and the offset mover.
	var/py = 0            // Distance run, pixels north.

/// Returns the ship's way along her heading in pixels a second (negative when going astern).
/datum/sea_helm/proc/way()
	return vx * sin(heading) + vy * cos(heading)

/// Returns the turn rate in degrees a second for the current rudder and way.
/datum/sea_helm/proc/turn_rate()
	var/w = abs(way())
	var/bite = min(1, w / SEA_HELM_STEERAGE)
	var/rate = rudder * SEA_HELM_MAX_TURN * bite
	if (w < SEA_HELM_STEERAGE && at_rest_turn)
		rate += rudder * at_rest_turn * (1 - bite)
	return way() < 0 ? -rate : rate

/// Advances the helm by dt seconds: turns, pushes, drags and bleeds off sideways slip.
/datum/sea_helm/proc/advance(dt)
	heading = sea_heading_normal(heading + turn_rate() * dt)
	var/s = sin(heading)
	var/c = cos(heading)
	var/fwd = vx * s + vy * c
	var/side = vx * c - vy * s
	fwd += drive * dt
	fwd -= fwd * min(1, SEA_HELM_DRAG * dt)
	side -= side * min(1, SEA_HELM_KEEL * dt)
	vx = fwd * s + side * c
	vy = fwd * c - side * s
	px += vx * dt
	py += vy * dt

// ---------------------------------------------------------------- the view

/// Returns the world bearing of screen-up for someone seeing a vehicle on heading drawn facing picked (screen degrees).
/proc/sea_view_up_bearing(heading, picked)
	return sea_heading_normal(heading - picked)

/// Returns how far the world is drawn turned, degrees clockwise on screen, for a screen-up bearing.
/proc/sea_view_world_turn(up_bearing)
	return sea_heading_fold(-up_bearing)

/// Returns the part of the world turn done by BYOND's own map rotation, as a client.dir value.
/proc/sea_view_client_dir(up_bearing)
	return sea_heading_quarter_dir(up_bearing)

/// Returns the part of the world turn left for the plane transform, -45 to 45 degrees.
/proc/sea_view_plane_turn(up_bearing)
	return sea_heading_fold(-sea_heading_leftover(up_bearing))

/// Returns the world bearing a movement key moves along: its screen angle turned by the bearing of screen-up.
/proc/sea_view_key_bearing(up_bearing, key_dir)
	return sea_heading_normal(up_bearing + dir2angle(key_dir))

/// Returns list(dx, dy), the pixel steps a movement of speed pixels along bearing makes.
/proc/sea_view_step(bearing, speed)
	return list(speed * sin(bearing), speed * cos(bearing))

/// Returns the screen pick turned a quarter: way 1 turns the vehicle a quarter clockwise on screen, -1 anticlockwise.
/proc/sea_view_pick_turned(picked, way)
	return round(sea_heading_normal(picked + 90 * way))

// What a player's camera follows, per client. Runtime only.
/datum/sea_view
	var/picked = 0          // Screen degrees the vehicle is drawn facing: 0, 90, 180 or 270.
	var/held = null         // Screen-up bearing kept after leaving a vehicle at sea, or null for north-up.

/// Returns the screen-up bearing for a viewer: on_vehicle and its heading, else in_ocean keeps the last one, else north-up (0).
/datum/sea_view/proc/up_bearing(on_vehicle, heading, in_ocean)
	if (on_vehicle)
		held = sea_view_up_bearing(heading, picked)
		return held
	if (in_ocean && !isnull(held))
		return held
	held = null
	return 0

/// Returns TRUE when movement must go by pixel offsets: in the ocean, or whenever screen-up is not a cardinal bearing.
/proc/sea_view_offset_forced(in_ocean, up_bearing)
	return in_ocean || sea_heading_leftover(up_bearing) != 0

// ---------------------------------------------------------------- walking aboard

// A Ctrl+click route to a tile of the vehicle someone stands on is kept in
// the vehicle's own frame, so it still leads to the same deck tile after she
// steps a tile on or makes a quarter turn: tiles along the bow (ahead +) and
// across it (starboard +), counted from her origin tile. Each step of the
// walk turns them back into the world tile under that deck spot now.

/// Returns list(ahead, starboard): the vehicle-frame spot of a tile offset (dx east, dy north) from her origin, for a vehicle facing facing.
/proc/sea_deck_local(dx, dy, facing)
	switch (facing)
		if (NORTH)
			return list(dy, dx)
		if (EAST)
			return list(dx, -dy)
		if (SOUTH)
			return list(-dy, -dx)
		if (WEST)
			return list(-dx, dy)
	return list(dy, dx)

/// Returns list(dx, dy): the world offset from her origin of a vehicle-frame spot, for a vehicle facing facing.
/proc/sea_deck_world(ahead, starboard, facing)
	switch (facing)
		if (NORTH)
			return list(starboard, ahead)
		if (EAST)
			return list(ahead, -starboard)
		if (SOUTH)
			return list(-starboard, -ahead)
		if (WEST)
			return list(-ahead, starboard)
	return list(starboard, ahead)

#undef SEA_HELM_MAX_TURN
#undef SEA_HELM_STEERAGE
#undef SEA_HELM_DRAG
#undef SEA_HELM_KEEL
