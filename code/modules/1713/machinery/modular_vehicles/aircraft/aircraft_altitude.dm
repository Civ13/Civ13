// Aircraft altitude over hills.
//
// An airborne aircraft has an altitude on the terrain height scale of the
// ground below it (0-15, code/modules/1713/terrain_height.dm). The airframe
// itself is a storey of the sky over the ground (aircraft_surface_flight.dm),
// so nothing on the ground walks into it or is carried off by it, but up to
// AIRCRAFT_SURFACE_CEILING it flies among the ground's hills: a ridge, tree,
// wall or storey that reaches its altitude is flown into. Only once it climbs
// past the top of that scale does it count as cruising, above them all.
//
// Climb and Descend set a target altitude; the aircraft climbs toward it by
// aircraft_climb_rate() levels for every tile it flies (one to three, by its
// load, aircraft_load.dm) and sinks by AIRCRAFT_CLIMB_RATE. Each step costs a
// handful of turf lookups under the footprint and a short look ahead.

// Levels lost per tile flown; a normal load also climbs this fast.
#define AIRCRAFT_CLIMB_RATE 2
// Altitude above the ground when the wheels leave it, and the target it climbs to.
#define AIRCRAFT_LIFTOFF_CLEARANCE 2
#define AIRCRAFT_TAKEOFF_TARGET 6
// Tiles of ground ahead that the terrain warning watches.
#define AIRCRAFT_TERRAIN_LOOKAHEAD 5
#define AIRCRAFT_TERRAIN_WARNING_COOLDOWN (3 SECONDS)
// A rough landing needs ground within this many levels across the footprint.
#define AIRCRAFT_ROUGH_LANDING_SLOPE 1
// How far above the ground under it things reach: built walls and trees stand
// tall, a rock face is the hill itself, anything else dense is waist high.
#define AIRCRAFT_TALL_OBSTACLE 3
#define AIRCRAFT_LOW_OBSTACLE 1

/obj/structure/vehicleparts/axis/aircraft
	// Altitude on the ground's height scale; 0 on the ground.
	var/altitude = 0
	var/target_altitude = 0
	var/tmp/terrain_warned_at = 0
	var/tmp/ground_hold_warned = FALSE

/obj/structure/vehicleparts/axis/aircraft/persistence_runtime_var(key)
	return (key in list("altitude", "target_altitude", "terrain_warned_at", "ground_hold_warned")) || ..(key)

// How far above its terrain height the tallest thing on ground tile G reaches.
/// Returns the height of the obstacle on ground turf G that aircraft must clear.
/proc/aircraft_obstacle_height(turf/G)
	if (!G)
		return 0
	if (G.density)
		return istype(G, /turf/wall/rockwall) ? AIRCRAFT_LOW_OBSTACLE : AIRCRAFT_TALL_OBSTACLE
	// A barrage balloon's cable stands far above the ground (balloons.dm).
	. = balloon_cable_height(G)
	if (.)
		return
	for (var/obj/O in G) // any storey: the storey is checked below
		// What flies over it is not standing on it (aircraft_surface_flight.dm), nor is what stands on a storey under it.
		if (!O.density || O.aloft_in || O.storey_fitting < 0)
			continue
		if (istype(O, /obj/structure/wild/tree) || istype(O, /obj/covers))
			return AIRCRAFT_TALL_OBSTACLE
		if (istype(O, /obj/structure))
			. = AIRCRAFT_LOW_OBSTACLE

// The highest point on ground tile G, on the altitude scale.
/// Returns the height of the top of turf G, including terrain and obstacles.
/proc/aircraft_ground_top(turf/G)
	if (!G)
		return 0
	// Storeys built on it stand taller than its walls (aircraft_surface_flight.dm).
	return terrain_height_at(G) + max(aircraft_obstacle_height(G), aircraft_storey_height(G))

// What the aircraft would fly into at ground tile G: the hillside itself or
// the thing standing on it.
/// Returns a name for what is on ground turf G, used in aircraft messages.
/proc/aircraft_ground_obstacle_name(turf/G)
	if (!G)
		return "the ground"
	if (G.density)
		return istype(G, /turf/wall/rockwall) ? "the hillside" : "\the [G]"
	for (var/obj/O in G) // any storey: the storey is checked below
		if (O.density && !O.aloft_in && O.storey_fitting >= 0 && (istype(O, /obj/structure) || istype(O, /obj/covers)))
			return "\the [O]"
	return "the hillside"

// Ground tiles straight below the frames.
/// Returns the ground turfs below the aircraft's footprint.
/obj/structure/vehicleparts/axis/aircraft/proc/ground_under_footprint()
	. = list()
	var/ground = ground_z()
	if (!ground)
		return
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/G = locate(F.x, F.y, ground)
		if (G)
			. += G

// The highest terrain under the footprint: what the wheels would touch.
/// Returns the highest terrain height under the aircraft.
/obj/structure/vehicleparts/axis/aircraft/proc/ground_level()
	. = 0
	for (var/turf/G in ground_under_footprint())
		. = max(., terrain_height_at(G))

// Height above the ground under the airframe.
/// Returns the aircraft's height above the ground below.
/obj/structure/vehicleparts/axis/aircraft/proc/clearance()
	return altitude - ground_level()

// Where the altitude goes on the next tile flown.
/// Returns the altitude for the next step, moving toward the target altitude at the climb rate.
/obj/structure/vehicleparts/axis/aircraft/proc/next_altitude(ground = null)
	if (isnull(ground))
		ground = ground_level()
	var/want = max(target_altitude, ground + 1)
	if (altitude < want)
		return min(want, altitude + aircraft_climb_rate())
	if (altitude > want)
		return max(want, altitude - AIRCRAFT_CLIMB_RATE)
	return altitude

// Called on leaving the ground: lift-off just above the ground, climbing on.
/// Sets the starting altitude and target for a takeoff.
/obj/structure/vehicleparts/axis/aircraft/proc/start_altitude()
	var/ground = ground_level()
	altitude = ground + AIRCRAFT_LIFTOFF_CLEARANCE
	target_altitude = max(altitude, ground + AIRCRAFT_TAKEOFF_TARGET)
	ground_hold_warned = FALSE

// In low flight, the first ground tile ahead of the frames (one step in m_dir)
// that reaches the given altitude, or null.
/// Returns what the aircraft would hit on the ground ahead in direction m_dir at the given altitude, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/ground_collision_ahead(m_dir, at_altitude)
	var/ground = ground_z()
	if (!ground)
		return null
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/T = get_step(F.loc, m_dir)
		if (!T)
			continue
		var/turf/G = locate(T.x, T.y, ground)
		if (G && aircraft_ground_top(G) >= at_altitude)
			return G
	return null

// The highest ground top within AIRCRAFT_TERRAIN_LOOKAHEAD tiles ahead.
/// Returns the highest ground ahead of the aircraft in direction m_dir.
/obj/structure/vehicleparts/axis/aircraft/proc/highest_ground_ahead(m_dir)
	. = 0
	var/ground = ground_z()
	if (!ground)
		return
	var/list/seen = list()
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/G = locate(F.x, F.y, ground)
		for (var/i = 1, i <= AIRCRAFT_TERRAIN_LOOKAHEAD && G, i++)
			G = get_step(G, m_dir)
			if (G)
				seen |= G
	for (var/turf/G in seen)
		. = max(., aircraft_ground_top(G))

// The vertical part of a step in the air, after the aircraft has moved.
/// Updates the aircraft's altitude and flight state for the current tick.
/obj/structure/vehicleparts/axis/aircraft/proc/update_altitude()
	if (!airborne())
		return
	// Without power she sinks a level every few tiles (aircraft_aero.dm).
	if (gliding && !glide_sink())
		return
	var/ground = ground_level()
	altitude = next_altitude(ground)
	if (flight_state == AIRCRAFT_LOW && altitude > AIRCRAFT_SURFACE_CEILING)
		set_flight_state(AIRCRAFT_CRUISE)
		pilot_message(SPAN_NOTICE("You climb above the hilltops to cruising height, over the rooftops."))
	else if (flight_state == AIRCRAFT_CRUISE && altitude <= AIRCRAFT_SURFACE_CEILING)
		var/hit = low_flight_blocked()
		if (hit)
			altitude = AIRCRAFT_SURFACE_CEILING + 1
			target_altitude = max(target_altitude, altitude)
			pilot_message(SPAN_WARNING("You can't descend here, [hit] is right below you."))
		else
			set_flight_state(AIRCRAFT_LOW)
			pilot_message(SPAN_NOTICE("You descend below the hilltops into low flight."))
	if (flight_state == AIRCRAFT_LOW)
		if (target_altitude <= ground + 1 && altitude <= ground + 1)
			if (!ground_hold_warned)
				ground_hold_warned = TRUE
				pilot_message(SPAN_NOTICE("You skim just above the ground. Descend again to land."))
		else
			ground_hold_warned = FALSE
		terrain_warning()

// Warns the pilot about ground ahead that reaches the aircraft's altitude.
/// Warns the pilot of high terrain ahead, with a cooldown. Returns TRUE when a warning was given.
/obj/structure/vehicleparts/axis/aircraft/proc/terrain_warning()
	if (terrain_warned_at && world.time < terrain_warned_at + AIRCRAFT_TERRAIN_WARNING_COOLDOWN)
		return FALSE
	var/top = highest_ground_ahead(reverse ? OPPOSITE_DIR(dir) : dir)
	if (top < altitude)
		return FALSE
	terrain_warned_at = world.time
	pilot_message(SPAN_DANGER("Terrain ahead at height [top]! Climb above it (you are at [altitude])."))
	return TRUE

// Why the aircraft can't sink from cruise into low flight here: an upper
// storey on its own level, or ground that reaches the top of the scale.
/// Returns what blocks low flight at the current spot, or null when it is clear.
/obj/structure/vehicleparts/axis/aircraft/proc/low_flight_blocked()
	// On the surface level only the ground's height counts (below).
	var/hit = aloft_on_surface() ? null : clear_at_level(flight_z())
	if (hit)
		return hit
	for (var/turf/G in ground_under_footprint())
		if (aircraft_ground_top(G) >= AIRCRAFT_SURFACE_CEILING)
			return aircraft_ground_obstacle_name(G)
	return null

// Whether the ground across the footprint is level enough to set down on.
/// Returns the range of terrain heights under the footprint at the target level.
/obj/structure/vehicleparts/axis/aircraft/proc/footprint_level(target_z)
	var/low = null
	var/high = null
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/h = terrain_height_at(locate(F.x, F.y, target_z))
		low = isnull(low) ? h : min(low, h)
		high = isnull(high) ? h : max(high, h)
	return isnull(low) || high - low <= AIRCRAFT_ROUGH_LANDING_SLOPE

// The steepest step between neighbouring tiles under the footprint at
// target_z, in levels (built ground counts as level, terrain_step_levels).
/// Returns how uneven the ground under the footprint at the target level is.
/obj/structure/vehicleparts/axis/aircraft/proc/footprint_grade(target_z)
	. = 0
	var/list/tiles = list()
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/T = locate(F.x, F.y, target_z)
		if (T)
			tiles += T
	for (var/turf/T in tiles)
		for (var/d in list(NORTH, EAST))
			var/turf/N = get_step(T, d)
			if (N in tiles)
				. = max(., abs(terrain_step_levels(T, N)))

#undef AIRCRAFT_LOW_OBSTACLE
#undef AIRCRAFT_TALL_OBSTACLE
#undef AIRCRAFT_ROUGH_LANDING_SLOPE
#undef AIRCRAFT_TERRAIN_WARNING_COOLDOWN
#undef AIRCRAFT_TERRAIN_LOOKAHEAD
#undef AIRCRAFT_TAKEOFF_TARGET
#undef AIRCRAFT_LIFTOFF_CLEARANCE
#undef AIRCRAFT_CLIMB_RATE
