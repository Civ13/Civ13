// ============================================================
// Moving weather systems (docs/weather-systems.md)
// ------------------------------------------------------------
// Random weather is no longer one value for the whole map. A weather system
// is an oval of cloud that forms upwind, crosses the map with the wind and
// dies out. The weather on a tile is what the systems over it make of the
// local climate and season (climate_weather_state), laid over whatever zone
// weather a map script or an admin has pinned with change_weather().
//
// A system is a few numbers. Its place is worked out from the time when it is
// asked for, so nothing loops over tiles and nothing moves on the map. The
// rain itself is drawn by weather_chunks.dm for the players near it.
// Systems are never saved: a restart begins with a clear sky.
// ============================================================

var/global/list/weather_systems = list()
var/global/weather_system_serial = 0
// Storms only, so the per-tile question skips heat when the sky is clear.
var/global/weather_storm_count = 0

/datum/weather_system
	should_save = FALSE
	var/id = 0
	var/kind = WEATHER_SYSTEM_STORM
	var/severe = FALSE // its core is extreme weather: blizzard, monsoon, sandstorm
	var/origin_x = 0
	var/origin_y = 0
	var/origin_time = 0
	var/vel_x = 0 // tiles a decisecond
	var/vel_y = 0
	var/radius_x = 40
	var/radius_y = 40
	var/peak = 1
	var/born = 0
	var/lifetime = 18000
	var/wobble = 0
	var/list/warned = list() // people told it is coming: their ckey, or their body when they play from Discord
	var/list/inside = list() // ckeys under a heat system

/// Returns the current x position of this weather system as it moves.
/datum/weather_system/proc/centre_x()
	return origin_x + vel_x * (world.time - origin_time)

/// Returns the current y position of this weather system as it moves.
/datum/weather_system/proc/centre_y()
	return origin_y + vel_y * (world.time - origin_time)

// Grows for its first minute and fades over its last two.
/// Returns this system's current power, rising as it forms and falling as it dies.
/datum/weather_system/proc/power()
	var/age = world.time - born
	if (age < 0 || age >= lifetime)
		return 0
	return peak * min(1, age / 600, (lifetime - age) / 1200)

// 0 outside the oval, rising to the system's power over its outer 40%.
/// Returns this system's strength at x, y, with a ragged edge.
/datum/weather_system/proc/strength_at(x, y)
	var/offset_x = x - centre_x()
	var/dx = offset_x / radius_x
	if (dx >= 1.1 || dx <= -1.1)
		return 0
	var/offset_y = y - centre_y()
	var/dy = offset_y / radius_y
	var/reach = dx * dx + dy * dy
	if (reach >= 1.21)
		return 0
	// A ragged edge, fixed to the system so it travels with it.
	var/d = sqrt(reach) + 0.08 * sin(offset_x * 9 + offset_y * 5 + wobble)
	if (d >= 1)
		return 0
	return power() * min(1, (1 - d) * 2.5)

// Point the system along a new course without moving it.
/// Changes this system's velocity to new_vel_x, new_vel_y from its current position.
/datum/weather_system/proc/set_course(new_vel_x, new_vel_y)
	origin_x = centre_x()
	origin_y = centre_y()
	origin_time = world.time
	vel_x = new_vel_x
	vel_y = new_vel_y
	weather_sample_time = -1

// TRUE once it has faded or left the map for good.
/// Returns TRUE when this system has expired or moved off the map.
/datum/weather_system/proc/spent()
	if (world.time - born >= lifetime)
		return TRUE
	var/x = centre_x()
	var/y = centre_y()
	if ((x < -radius_x && vel_x <= 0) || (x > weather_map_maxx() + radius_x && vel_x >= 0))
		return TRUE
	if ((y < -radius_y && vel_y <= 0) || (y > weather_map_maxy() + radius_y && vel_y >= 0))
		return TRUE
	return FALSE

/// Ends the weather system S and removes it.
/proc/weather_system_end(datum/weather_system/S)
	if (!S || !(S in weather_systems))
		return
	if (weather_tornado?.parent_storm == S)
		weather_tornado_clear()
	weather_systems -= S
	weather_sample_time = -1
	if (S.kind == WEATHER_SYSTEM_STORM)
		weather_storm_count = max(0, weather_storm_count - 1)
		sync_all_weather_planes()
	qdel(S)

// Break up the weather over a place: storms there fade within two minutes,
// and pinned zone weather lifts.
/// Shortens the storms over A so they pass soon, and clears the weather if it is wet.
/proc/weather_disperse(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return
	var/tx = sparse_atlas_world_x(T)
	var/ty = sparse_atlas_world_y(T)
	for (var/datum/weather_system/S in weather_systems)
		if (S.kind == WEATHER_SYSTEM_STORM && S.strength_at(tx, ty) > 0)
			S.lifetime = min(S.lifetime, (world.time - S.born) + 1200)
			if (weather_tornado?.parent_storm == S)
				weather_tornado_clear()
	weather_sample_time = -1
	if (weather == WEATHER_WET || weather == WEATHER_EXTREME)
		change_weather(WEATHER_NONE)

/// Ends every weather system and tornado.
/proc/weather_systems_clear()
	weather_tornado_clear()
	weather_tornado_cooldown_until = 0
	for (var/datum/weather_system/S in weather_systems.Copy())
		weather_system_end(S)

// ---- wind ---------------------------------------------------

// The compass heading the wind blows from, shared by storms and sailing.
// Saved winds and current selection use the cardinal headings. The parser
// also accepts diagonal headings without changing which winds are selected.
/// Returns the direction the wind blows from for the given direction text, defaulting to west.
/proc/weather_wind_from_dir(direction)
	if (istext(direction))
		var/heading = text2dir(direction)
		if (heading)
			return heading
	return WEST

// The opposite heading, as a grid step, not a normalized speed vector.
// For example, a "North" wind carries a storm south.
/// Returns the map's wind as an x, y vector.
/proc/weather_wind_vector()
	var/from_dir = weather_wind_from_dir(map?.winddirection)
	var/wind_x = 0
	var/wind_y = 0
	if (from_dir & WEST)
		wind_x = 1
	else if (from_dir & EAST)
		wind_x = -1
	if (from_dir & SOUTH)
		wind_y = 1
	else if (from_dir & NORTH)
		wind_y = -1
	return list(wind_x, wind_y)

// Distance backwards along a nonzero wind vector until the whole bounding
// oval is outside one map edge. Choosing the nearer exit avoids overshooting
// the first boundary for diagonal winds; cardinal inputs keep their old starts.
// The vector need not be normalized. Callers supply an aim inside the map.
/// Returns the distance upwind a system must start so it enters the map and reaches the aim point.
/proc/weather_upwind_distance(wind_x, wind_y, aim_x, aim_y, radius_x, radius_y, width, height)
	var/back_x = null
	var/back_y = null
	if (wind_x > 0)
		back_x = (aim_x + radius_x) / wind_x
	else if (wind_x < 0)
		back_x = (width - aim_x + radius_x) / -wind_x
	if (wind_y > 0)
		back_y = (aim_y + radius_y) / wind_y
	else if (wind_y < 0)
		back_y = (height - aim_y + radius_y) / -wind_y
	if (isnull(back_x))
		return isnull(back_y) ? 0 : back_y
	if (isnull(back_y))
		return back_x
	return min(back_x, back_y)

// The map's wind as a unit vector, so a diagonal wind carries storms no
// faster than a straight one.
/// Returns the wind vector scaled to unit length.
/proc/weather_wind_unit()
	var/list/v = weather_wind_vector()
	if (v[1] && v[2])
		return list(v[1] * 0.7071, v[2] * 0.7071)
	return v

// Tiles a decisecond: a tile every 8 seconds in a calm, every 2.5 in a gale.
/// Returns how fast weather systems drift, based on the map's wind speed.
/proc/weather_wind_speed()
	return 0.0125 + 0.007 * (map ? map.windspeedvar : 1)

// The next wind direction: it holds or veers an eighth of a turn, never reverses.
/// Returns the compass direction next to direction, or the same one, to veer the wind a little.
/proc/weather_veer(direction)
	var/static/list/compass
	if(!compass)
		compass = list("North", "Northeast", "East", "Southeast", "South", "Southwest", "West", "Northwest")
	var/at = compass.Find(direction)
	if (!at)
		return pick(compass)
	var/turn = pick(0, 0, 1, -1)
	at += turn
	if (at < 1)
		at = compass.len
	else if (at > compass.len)
		at = 1
	return compass[at]

// Wind strength 0 to 4 at a tile: the local wind (weather_wind.dm), and a
// gale under a storm. Before the air grid exists it is the map's wind.
/// Returns the wind strength level at A, raised in storms.
/proc/weather_wind_at(atom/A)
	. = map ? map.windspeedvar : 1
	var/turf/T = get_turf(A)
	if (T && weather_air)
		weather_wind_sample_raw(T)
		. = weather_wind_strength(sqrt(weather_wind_raw_x * weather_wind_raw_x + weather_wind_raw_y * weather_wind_raw_y))
	if (!T || !weather_storm_count)
		return
	var/strength = weather_storm_strength(sparse_atlas_world_x(T), sparse_atlas_world_y(T))
	if (strength >= WEATHER_BAND_HEAVY)
		. = max(., weather_storm_severe ? 4 : 3)
	else if (strength >= WEATHER_BAND_STEADY)
		. = max(., 2)

// ---- making systems ----------------------------------------

// A new system upwind of the map, set to pass over (aim_x, aim_y), or over a
// random spot when none is given. arrive_in (deciseconds) puts its edge that
// far from the aim, for a storm that is called down rather than rolled.
/// Creates a new weather system of kind. Returns null when the maximum is reached.
/proc/weather_system_spawn(kind = WEATHER_SYSTEM_STORM, severe = FALSE, aim_x, aim_y, arrive_in)
	if (weather_systems.len >= WEATHER_SYSTEM_MAX)
		return null
	var/datum/weather_system/S = new
	S.id = ++weather_system_serial
	S.kind = kind
	S.severe = severe
	var/size = rand(35, 90)
	if (kind == WEATHER_SYSTEM_HEAT)
		size = rand(70, 120)
	S.radius_x = size * (rand(70, 100) / 100)
	S.radius_y = size * (rand(70, 100) / 100)
	S.peak = severe ? 1 : rand(55, 100) / 100
	S.wobble = rand(0, 359)
	S.born = world.time
	S.lifetime = rand(9000, 24000) // 15 to 40 minutes
	var/map_w = weather_map_maxx()
	var/map_h = weather_map_maxy()
	if (isnull(aim_x))
		aim_x = rand(round(map_w * 0.1), max(1, round(map_w * 0.9)))
	if (isnull(aim_y))
		aim_y = rand(round(map_h * 0.1), max(1, round(map_h * 0.9)))
	var/list/wind = weather_wind_unit()
	var/speed = weather_wind_speed()
	S.vel_x = wind[1] * speed
	S.vel_y = wind[2] * speed
	// Back along the wind from the aim until the whole oval is off the map.
	var/back = 0
	if (!isnull(arrive_in))
		back = max(S.radius_x, S.radius_y) + arrive_in * speed
	else
		back = weather_upwind_distance(wind[1], wind[2], aim_x, aim_y, S.radius_x, S.radius_y, map_w, map_h)
	S.origin_x = aim_x - wind[1] * back
	S.origin_y = aim_y - wind[2] * back
	S.origin_time = world.time
	// Long enough to reach the aim and pass over it.
	S.lifetime = max(S.lifetime, round((back + max(S.radius_x, S.radius_y)) / speed) + 1200)
	weather_systems += S
	weather_sample_time = -1
	if (kind == WEATHER_SYSTEM_STORM)
		weather_storm_count++
		sync_all_weather_planes()
	return S

// How many systems the map holds at once, and how much more often the sky is
// rolled than on a small map: one storm covers a battle map, not a region.
/// Returns how many weather systems this map size can hold.
/proc/weather_system_capacity()
	return clamp(round((weather_map_maxx() * weather_map_maxy()) / 40000), 1, WEATHER_STORM_PLACES_MAX)

// One roll of the season's weather pool. A wet or extreme result sends a
// storm across the map; a clear result lifts any zone weather still pinned.
/// Applies a rolled weather result by spawning a storm when the map allows it.
/proc/weather_roll(result)
	if (isnull(result))
		return
	if (result == WEATHER_NONE || result == WEATHER_SMOG)
		if (weather != WEATHER_NONE && result == WEATHER_NONE)
			change_weather(WEATHER_NONE)
		return
	if (map && !(result in map.valid_weather_types))
		return
	var/storms = 0
	for (var/datum/weather_system/S in weather_systems)
		if (S.kind == WEATHER_SYSTEM_STORM)
			storms++
	if (storms >= weather_system_capacity())
		return
	// Regions that share their storms draw them from the shared seed instead (weather_shared.dm).
	if (weather_shared_storms_on())
		return
	if (outbreak_storm(result == WEATHER_EXTREME)) // outbreak/storms.dm
		return
	// The storm forms on a low's front (weather_fronts.dm).
	weather_front_storm(result == WEATHER_EXTREME)

// ---- the weather on a tile ---------------------------------

var/global/weather_storm_severe = FALSE

// The strongest storm over a place, 0 to 1, with more on windward hills and
// less in their rain shadow (weather_precip.dm). Sets weather_storm_severe
// and weather_storm_convective.
/// Returns TRUE when at least one active storm's outer 1.1-radius envelope overlaps x1..x2, y1..y2.
/proc/weather_any_storm_in_box(x1, y1, x2, y2)
	if (!weather_storm_count)
		return FALSE
	var/now = world.time
	for (var/datum/weather_system/S in weather_systems)
		if (S.kind != WEATHER_SYSTEM_STORM || S.peak <= 0)
			continue
		var/age = now - S.born
		if (age < 0 || age >= S.lifetime)
			continue
		var/dt = now - S.origin_time
		var/cx = S.origin_x + S.vel_x * dt
		var/rx = S.radius_x * 1.1
		if (cx + rx <= x1 || cx - rx >= x2)
			continue
		var/cy = S.origin_y + S.vel_y * dt
		var/ry = S.radius_y * 1.1
		if (cy + ry <= y1 || cy - ry >= y2)
			continue
		return TRUE
	return FALSE

/// Returns the strongest storm strength at x, y and records whether it is severe or convective.
/proc/weather_storm_strength(x, y)
	. = 0
	weather_storm_severe = FALSE
	weather_storm_convective = FALSE
	var/now = world.time
	for (var/datum/weather_system/S in weather_systems)
		if (S.kind != WEATHER_SYSTEM_STORM)
			continue
		// Most storms on a big land are far off: pass over them without a call.
		var/dt = now - S.origin_time
		if (abs(x - S.origin_x - S.vel_x * dt) >= S.radius_x * 1.1)
			continue
		if (abs(y - S.origin_y - S.vel_y * dt) >= S.radius_y * 1.1)
			continue
		var/strength = S.strength_at(x, y)
		if (strength > .)
			. = strength
			weather_storm_severe = S.severe
			weather_storm_convective = S.convective
		else if (strength && strength == . && S.severe)
			weather_storm_severe = TRUE
	if (.)
		. = min(1, . * weather_orographic_at(x, y))

// TRUE under a mass of hot dry air: more thirst, thirstier crops, no dew.
/// Returns TRUE when a heat wave covers A.
/proc/weather_heat_at(atom/A)
	if (weather_systems.len == weather_storm_count)
		return FALSE
	var/turf/T = get_turf(A)
	if (!T)
		return FALSE
	var/tx = sparse_atlas_world_x(T)
	var/ty = sparse_atlas_world_y(T)
	for (var/datum/weather_system/S in weather_systems)
		if (S.kind == WEATHER_SYSTEM_HEAT && S.strength_at(tx, ty) >= WEATHER_BAND_LIGHT)
			return TRUE
	return FALSE

var/global/list/weather_state_cache = list()

/// Returns the weather state for climate, class and strength, using a per-season cache.
/proc/weather_state_cached(climate, class, strength)
	var/key = "[season]|[climate]|[class]|[strength]"
	var/list/state = weather_state_cache[key]
	if (!state)
		state = climate_weather_state(climate, class, strength)
		weather_state_cache[key] = state
	return state

// What a storm of this strength is over this climate: list(look, class,
// intensity), or null where it is only cloud.
/// Returns the weather state a storm of strength brings in climate, or null if it is below light rain.
/proc/weather_storm_state(climate, strength, severe)
	if (strength < WEATHER_BAND_LIGHT)
		return null
	var/list/state
	if (strength >= WEATHER_BAND_HEAVY)
		state = weather_state_cached(climate, severe ? WEATHER_EXTREME : WEATHER_WET, 3)
	else if (strength >= WEATHER_BAND_STEADY)
		state = weather_state_cached(climate, WEATHER_WET, 2)
	else
		state = weather_state_cached(climate, WEATHER_WET, 1)
	if (state[2] == WEATHER_NONE || state[2] == WEATHER_SMOG)
		return null
	return state

// The last tile asked about. Most callers ask for class, look and intensity
// in a row, and a mob asks about its own tile several times a tick.
var/global/turf/weather_sample_turf = null
var/global/weather_sample_time = -1
var/global/weather_sample_class = WEATHER_NONE
var/global/weather_sample_look = ""
var/global/weather_sample_intensity = 0
var/global/weather_sample_kind = null // weather_precip.dm: what falls, when a storm settles it
var/global/weather_sample_zone_class = null
var/global/weather_sample_zone_look = null
var/global/weather_sample_zone_intensity = 0
var/global/turf/weather_sample_actor_turf = null
var/global/weather_sample_actor_own = 0
var/global/weather_sample_actor_epoch = -1
var/global/weather_sample_actor_tlen = -1

/// Samples the weather at A and stores the class, look and intensity in the sample variables.
/proc/weather_sample(atom/A)
	var/turf/T = isturf(A) ? A : get_turf(A)
	var/area/place = T ? T.loc : null
	var/has_lofts = length(loft_pieces)
	if (T && (!has_lofts || isturf(A)) && T == weather_sample_turf && world.time == weather_sample_time && istype(place) && place.weather == weather_sample_zone_class && place.icon_state == weather_sample_zone_look && place.weather_intensity == weather_sample_zone_intensity)
		return
	var/actor_cacheable = FALSE
	var/actor_own = 0
	if (has_lofts && A && !isturf(A) && !isarea(A))
		var/mob/M = A
		if (istype(M))
			if (!istype(M.loft_floor, /obj/structure/loft/built/roof_top))
				actor_cacheable = TRUE
				actor_own = storey_of(M)
		else
			actor_own = storey_of(A)
			if (actor_own <= 0)
				actor_cacheable = TRUE
		if (actor_cacheable && T && T == weather_sample_actor_turf && actor_own == weather_sample_actor_own && world.time == weather_sample_time && storey_plan_epoch == weather_sample_actor_epoch && T.contents.len == weather_sample_actor_tlen && istype(place) && place.weather == weather_sample_zone_class && place.icon_state == weather_sample_zone_look && place.weather_intensity == weather_sample_zone_intensity)
			return
	// A loft overhead keeps it off (loft_storeys.dm); the tile's cached answer stays for those not under it.
	if (storey_covered(A))
		weather_sample_turf = null
		weather_sample_class = WEATHER_NONE
		weather_sample_look = ""
		weather_sample_intensity = 0
		weather_sample_kind = null
		if (actor_cacheable && T && istype(place))
			weather_sample_actor_turf = T
			weather_sample_actor_own = actor_own
			weather_sample_actor_epoch = storey_plan_epoch
			weather_sample_actor_tlen = T.contents.len
			weather_sample_time = world.time
			weather_sample_zone_class = place.weather
			weather_sample_zone_look = place.icon_state
			weather_sample_zone_intensity = place.weather_intensity
		else
			weather_sample_actor_turf = null
		return
	// Up on a rooftop the sky is the area the roof was laid in (storey_sky.dm); the roofed tile's cached answer stays for those under it.
	var/area/rooftop_sky = storey_rooftop_sky(A)
	if (rooftop_sky)
		place = rooftop_sky
	// The zone's own weather is part of the key: a script may repaint it mid-tick.
	else if (T && T == weather_sample_turf && world.time == weather_sample_time && istype(place) && place.weather == weather_sample_zone_class && place.icon_state == weather_sample_zone_look && place.weather_intensity == weather_sample_zone_intensity)
		if (actor_cacheable)
			weather_sample_actor_turf = T
			weather_sample_actor_own = actor_own
			weather_sample_actor_epoch = storey_plan_epoch
			weather_sample_actor_tlen = T.contents.len
		return
	weather_sample_turf = rooftop_sky ? null : T
	if (actor_cacheable && !rooftop_sky && T && istype(place))
		weather_sample_actor_turf = T
		weather_sample_actor_own = actor_own
		weather_sample_actor_epoch = storey_plan_epoch
		weather_sample_actor_tlen = T.contents.len
	else
		weather_sample_actor_turf = null
	weather_sample_time = world.time
	weather_sample_class = WEATHER_NONE
	weather_sample_look = ""
	weather_sample_intensity = 0
	weather_sample_kind = null
	if (!istype(place))
		return
	weather_sample_zone_class = place.weather
	weather_sample_zone_look = place.icon_state
	weather_sample_zone_intensity = place.weather_intensity
	// Zone weather pinned by a map script or an admin.
	weather_sample_class = place.weather
	weather_sample_look = place.icon_state
	if (copytext(weather_sample_look, 1, 5) == "rad_")
		weather_sample_look = copytext(weather_sample_look, 5)
	if (weather_sample_look == "roof")
		weather_sample_look = ""
	weather_sample_intensity = (place.weather == WEATHER_WET || place.weather == WEATHER_EXTREME) ? place.weather_intensity : 0
	if (!weather_storm_count || place.location != AREA_OUTSIDE || !istype(place, /area/caribbean))
		return
	var/strength = weather_storm_strength(sparse_atlas_world_x(T), sparse_atlas_world_y(T))
	var/list/state = weather_precip_adjust(weather_storm_state(place.climate, strength, weather_storm_severe), T, strength)
	if (!state)
		return
	// The worse of the two wins.
	if (weather_sample_class == WEATHER_EXTREME && state[2] != WEATHER_EXTREME)
		return
	if (weather_sample_class == state[2] && weather_sample_intensity >= state[3])
		return
	weather_sample_look = state[1]
	weather_sample_class = state[2]
	weather_sample_intensity = state[3]
	if (state.len >= 4)
		weather_sample_kind = state[4]

// WEATHER_NONE, WEATHER_WET, WEATHER_EXTREME or WEATHER_SMOG on this tile.
// Roofed areas are always WEATHER_NONE, as they were as zones.
/// Returns the weather class at A.
/proc/weather_at(atom/A)
	weather_sample(A)
	return weather_sample_class

// What is falling: "", "rain1" to "rain3", "monsoon", "snow1", "snow2",
// "snow_storm" or "sandstorm".
/// Returns the weather look (icon state) at A.
/proc/weather_look_at(atom/A)
	weather_sample(A)
	return weather_sample_look

// 0 in clear weather, 1 to 3 in wet or extreme weather.
/// Returns the weather intensity at A.
/proc/weather_intensity_at(atom/A)
	weather_sample(A)
	return weather_sample_intensity

// TRUE while any precipitation, storm or zone weather is about. A cheap gate
// for callers that would otherwise look up an area every tick.
/// Returns TRUE when any storm or wet weather is active anywhere.
/proc/weather_anywhere()
	return weather_storm_count || weather == WEATHER_WET || weather == WEATHER_EXTREME

// Zone weather wets every outdoor area at once, so callers that react to rain
// fall back to their whole registry while it lasts.
/// Returns TRUE when map-wide zone weather is wet or a map pins wet zones of its own.
/proc/weather_zones_wet()
	return weather == WEATHER_WET || weather == WEATHER_EXTREME || (map && map.pins_zone_weather)

// Tile boxes, list(x1, y1, x2, y2), that the storms could be raining on now:
// strength_at() is 0 beyond 1.1 radii of a storm's centre. Callers react only
// to what lies inside them, never sweeping the whole map.
/// Returns the clamped tile boxes under every live storm, on any level.
/proc/weather_storm_boxes()
	. = list()
	if (!weather_storm_count)
		return
	for (var/datum/weather_system/S in weather_systems)
		if (S.kind != WEATHER_SYSTEM_STORM || S.power() <= 0)
			continue
		var/cx = S.centre_x()
		var/cy = S.centre_y()
		var/rx = S.radius_x * 1.1 + 1
		var/ry = S.radius_y * 1.1 + 1
		var/x1 = max(1, round(cx - rx))
		var/y1 = max(1, round(cy - ry))
		var/x2 = min(world.maxx, round(cx + rx) + 1)
		var/y2 = min(world.maxy, round(cy + ry) + 1)
		if (x1 <= x2 && y1 <= y2)
			. += list(list(x1, y1, x2, y2))

// ---- the sky, each weather tick -----------------------------

/// Moves every weather system one step, ends spent ones and updates vanes and instruments.
/proc/weather_systems_step()
	weather_vanes_turn()
	weather_instruments_step() // weather_instruments.dm
	var/list/wind = weather_wind_unit()
	var/speed = weather_wind_speed()
	for (var/datum/weather_system/S in weather_systems.Copy())
		if (S.spent())
			weather_system_end(S)
			continue
		// A shared storm keeps the course every region gives it (weather_shared.dm).
		if (S.shared_key)
			continue
		// Come round to the wind a little at a time.
		var/new_x = S.vel_x * 0.85 + wind[1] * speed * 0.15
		var/new_y = S.vel_y * 0.85 + wind[2] * speed * 0.15
		if (abs(new_x - S.vel_x) > 0.0002 || abs(new_y - S.vel_y) > 0.0002)
			S.set_course(new_x, new_y)
	weather_systems_tell()
	weather_air_step()
	flower_beds_weather_step() // garden_design.dm
	topiary_regrowth_step() // garden_design.dm
	weather_tornado_consider()

/// Returns a compass bearing word for the offset dx, dy.
/proc/weather_bearing(dx, dy)
	if (abs(dx) > abs(dy) * 2)
		return dx > 0 ? "east" : "west"
	if (abs(dy) > abs(dx) * 2)
		return dy > 0 ? "north" : "south"
	return "[dy > 0 ? "north" : "south"][dx > 0 ? "east" : "west"]"

// Tell the players in a storm's path that it is coming, and those under a
// heat system when it arrives and when it has gone. Nobody else hears of it.
/// Tells outdoor players about storms approaching or overhead.
/proc/weather_systems_tell()
	if (!weather_systems.len)
		return
	for (var/mob/living/M in people_mobs())
		var/turf/T = get_turf(M)
		if (!T || M.stat)
			continue
		var/who = M.ckey || "\ref[M]"
		var/area/place = T.loc
		if (!istype(place) || place.location != AREA_OUTSIDE)
			continue
		var/tx = sparse_atlas_world_x(T)
		var/ty = sparse_atlas_world_y(T)
		for (var/datum/weather_system/S in weather_systems)
			var/strength = S.strength_at(tx, ty)
			if (S.kind == WEATHER_SYSTEM_HEAT)
				if (strength >= WEATHER_BAND_LIGHT)
					if (!(who in S.inside))
						S.inside += who
						to_chat(M, "<big>The air turns hot and dry. A heat wave has settled over this place.</big>")
				else if (who in S.inside)
					S.inside -= who
					to_chat(M, "<big>The heat wave has passed.</big>")
				continue
			if (strength > 0 || (who in S.warned) || S.power() <= 0)
				continue
			var/dx = S.centre_x() - tx
			var/dy = S.centre_y() - ty
			var/reach = max(S.radius_x, S.radius_y) + WEATHER_WARNING_RANGE
			if (dx * dx + dy * dy > reach * reach)
				continue
			// Only those it is heading for: the gap must be closing.
			if (dx * S.vel_x + dy * S.vel_y >= 0)
				continue
			S.warned += who
			var/list/state = weather_storm_state(place.climate, S.peak, S.severe)
			if (!state)
				continue
			var/sight = "Dark clouds are gathering"
			switch (state[1])
				if ("snow_storm")
					sight = "A wall of white is bearing down"
				if ("sandstorm")
					sight = "A wall of dust is rising"
				if ("monsoon")
					sight = "Towering black clouds are building"
				if ("snow1", "snow2")
					sight = "Heavy grey clouds are gathering"
			to_chat(M, "<big>[sight] to the [weather_bearing(dx, dy)].</big>")

// ---- what the sky holds, for admins and instruments ---------

/// Returns a text report listing every weather system and tornado.
/proc/weather_system_report()
	var/list/lines = list()
	for (var/datum/weather_system/S in weather_systems)
		var/x = round(S.centre_x())
		var/y = round(S.centre_y())
		var/what = S.kind == WEATHER_SYSTEM_HEAT ? "heat wave" : (S.severe ? "severe storm" : "storm")
		var/heading = (S.vel_x || S.vel_y) ? weather_bearing(S.vel_x, S.vel_y) : "nowhere"
		lines += "#[S.id] [what] at [x],[y], about [round(S.radius_x)] by [round(S.radius_y)] tiles, strength [round(S.power() * 100)]%, heading [heading], [max(0, round((S.lifetime - (world.time - S.born)) / 600))] min left"
	var/datum/weather_tornado/V = weather_tornado
	if (V)
		var/at = max(world.time, V.landfall)
		var/state = world.time < V.landfall ? "forming" : "on the ground"
		lines += "Tornado [state] near [round(V.x_at(at))],[round(V.y_at(at))],[V.z], tracking [weather_bearing(V.vel_x, V.vel_y)]"
	return lines
