// Tides (docs/sea-tides.md). On a map with a flood sidecar (river_flood.dm)
// the sea rises and falls twice a game day, a little over an hour of real
// time from one high water to the next, and spring tides around new and full
// moon run higher than neap tides between them. The clock is the real one
// (world_calendar.dm), so every region shares the same moon, each moved by its
// longitude.
//
// High water stands on low land the sea reaches over the ground: the sea's
// own priority flood, worked out lazily for a 16 x 16 cell (with a margin)
// the first time the tide tops a tile's ground there, and kept until the ground
// changes. Its depth is the tide's level above the tile's ground, and every
// flood effect (wading, crops, wells, fires, things afloat, the drawing) reads
// it through flood_depth_at(). Nothing loops over the map.

#define SEA_TIDE_HALF_DAY 621         // Real tenths of a minute from one high water to the next (12 h 25 m of game time).
#define SEA_TIDE_MONTH 35436          // Real tenths of a minute in a lunar month of game days (29.53 days of 2 hours).
#define SEA_TIDE_AMPLITUDE 0.6        // Levels above and below mean sea level at an average tide.
#define SEA_TIDE_SPRING 0.3           // Share the amplitude grows at springs and shrinks at neaps.
#define SEA_TIDE_CAP 1.5              // No tide or coastal surge reaches land above this level.
#define SEA_SURGE_REF_HPA 1013.25     // Standard sea-level pressure in hPa for inverted barometer surge.
#define SEA_SURGE_BARO_PER_HPA 0.01   // Levels of surge per hPa below SEA_SURGE_REF_HPA (~1 cm/hPa).
#define SEA_SURGE_WIND_MIN 6          // Sustained onshore wind speed in m/s before wind setup begins.
#define SEA_SURGE_WIND_SCALE 0.02     // Levels of wind setup per m/s of onshore wind above SEA_SURGE_WIND_MIN.
#define SEA_SURGE_WIND_CAP 0.4        // Maximum coastal wind setup in levels.
#define SEA_SURGE_CAP 0.7             // Maximum total coastal storm surge in levels.
#define SEA_SURGE_LEVELS_PER_M 0.5    // Flood levels per meter of stateful ocean storm surge.
#define SEA_TIDE_CELL 16              // Tiles a side in one cached cell of tidal land.
#define SEA_TIDE_MARGIN 8             // Tiles around a cell the sea's flood starts from.
#define SEA_FLATS_EDGE 0.3            // Levels below mean sea level that bare the shallows beside the shore.
#define SEA_FLATS_WIDE 0.65           // Levels below, at spring low water, that bare them two tiles out.
#define SEA_FLATS_SEARCH 2            // Tiles out from the shore the search looks: the widest flats.
#define SEA_STREAM_MAX 0.1            // Tiles a second of tidal stream beside the shore at an average mid-tide.
#define SEA_STREAM_REACH 4            // Tiles out from the shore the tidal stream reaches.

/obj/map_metadata
	// Levels above and below mean sea level of an average tide; null for the usual, 0 for no tide.
	var/tide_amplitude = null

/datum/river_flood
	var/tmp/list/tide_cells = null    // "cx,cy" -> list of SEA_TIDE_CELL^2 levels the sea must reach (null none); lazy.
	var/tmp/tide_level = 0            // The sea's level now, above mean sea level.
	var/tmp/tide_drawn = null         // tide_level in twentieths when the drawing last changed.

/// Returns the map's tide amplitude in levels, 0 where there is no tide.
/proc/sea_tide_amplitude()
	if (!map)
		return 0
	return isnum(map.tide_amplitude) ? max(0, map.tide_amplitude) : SEA_TIDE_AMPLITUDE

/// Returns real tenths of a minute since the calendar's start, modulo the whole number span.
/proc/sea_tide_tenths_mod(span)
	// Whole-number spans keep (day * 14400) mod span exact across day boundaries.
	var/list/now = world_calendar_now()
	var/day_part = world_calendar_fmod(world_calendar_fmod(now[1], span) * world_calendar_fmod(14400, span), span)
	return world_calendar_fmod(day_part + now[2] / 60, span)

/// Returns the phase of the tide now in degrees: 0 at high water, 180 at low water.
/proc/sea_tide_phase()
	var/longitude = map && isnum(map.world_longitude) ? map.world_longitude : 0
	return orbit_heading_normal(360 * sea_tide_tenths_mod(SEA_TIDE_HALF_DAY) / SEA_TIDE_HALF_DAY + longitude * 2)

/// Returns how strong the tides run now: 1 + SEA_TIDE_SPRING at springs, 1 - SEA_TIDE_SPRING at neaps.
/proc/sea_tide_spring_factor()
	// Springs twice a lunar month, at new and full moon.
	return 1 + SEA_TIDE_SPRING * cos(720 * sea_tide_tenths_mod(SEA_TIDE_MONTH) / SEA_TIDE_MONTH)

// The same month the tides follow: new at its start, full halfway.
/// Returns how much of the moon is lit now, 0 at new moon to 1 at full moon.
/proc/moon_fullness()
	return (1 - cos(360 * sea_tide_tenths_mod(SEA_TIDE_MONTH) / SEA_TIDE_MONTH)) / 2

/// Returns the coastal storm surge in levels from low barometric pressure and sustained onshore wind, or 0 when weather air is inactive.
/proc/sea_storm_surge_now()
	if (!weather_air)
		return 0
	var/datum/weather_air_grid/G = weather_air
	var/list/pressures = G.pressure
	if (!islist(pressures) || !pressures.len)
		return 0
	var/count = pressures.len
	var/list/wx_list = G.wind_x
	var/list/wy_list = G.wind_y
	var/list/sx_list = G.shore_x
	var/list/sy_list = G.shore_y
	var/has_wind = islist(wx_list) && islist(wy_list) && wx_list.len >= count && wy_list.len >= count
	var/has_shore = islist(sx_list) && islist(sy_list) && sx_list.len >= count && sy_list.len >= count
	var/any_shore = FALSE
	var/shore_surge = 0
	var/fallback_baro = 0
	for (var/i = 1, i <= count, i++)
		var/p = pressures[i]
		var/baro = (isnum(p) && p < 1013) ? max(0, (SEA_SURGE_REF_HPA - p) * SEA_SURGE_BARO_PER_HPA) : 0
		if (has_shore)
			var/sx = sx_list[i]
			var/sy = sy_list[i]
			if ((isnum(sx) && sx) || (isnum(sy) && sy))
				any_shore = TRUE
				var/wind_setup = 0
				if (has_wind)
					var/wx = wx_list[i]
					var/wy = wy_list[i]
					if (isnum(wx) && isnum(wy))
						var/onshore = wx * (isnum(sx) ? sx : 0) + wy * (isnum(sy) ? sy : 0)
						if (onshore > SEA_SURGE_WIND_MIN)
							wind_setup = min(SEA_SURGE_WIND_CAP, (onshore - SEA_SURGE_WIND_MIN) * SEA_SURGE_WIND_SCALE)
				var/cell_surge = min(SEA_SURGE_CAP, baro + wind_setup)
				if (cell_surge > shore_surge)
					shore_surge = cell_surge
		if (baro > fallback_baro)
			fallback_baro = baro
	return any_shore ? shore_surge : min(SEA_SURGE_CAP, fallback_baro)

/// Returns the coastal storm surge in levels at turf T (or map peak when T is null) from SSenv_ocean when active, falling back to sea_storm_surge_now().
/proc/sea_storm_surge_at(turf/T = null)
	if (!weather_air)
		return 0
#ifdef CORE_HAS_ENV_OCEAN
	if (isturf(T))
		var/datum/env_ocean_grid/G = env_ocean_grid_for(T.z, FALSE)
		if (G && G.survey_done && G.active_ocean_cells > 0)
			var/surge_m = max(0, env_ocean_surge_at(T))
			return clamp(surge_m * SEA_SURGE_LEVELS_PER_M, 0, SEA_SURGE_CAP)
	else if (istype(map))
		var/datum/env_ocean_grid/G = env_ocean_grid_for(map.ocean_surface_z(), FALSE)
		if (G && G.survey_done && G.active_ocean_cells > 0 && islist(G.surge_m) && islist(G.water_frac))
			var/peak_m = 0
			var/count = min(G.surge_m.len, G.water_frac.len)
			for (var/i = 1, i <= count, i++)
				if (G.water_frac[i] > 0 && G.surge_m[i] > peak_m)
					peak_m = G.surge_m[i]
			if (G.steps > 0 || peak_m > 0)
				return clamp(peak_m * SEA_SURGE_LEVELS_PER_M, 0, SEA_SURGE_CAP)
#endif
	return sea_storm_surge_now()

/// Returns the sea's level now in levels above mean sea level, including coastal storm surge when active.
/proc/sea_tide_level_now()
	var/amplitude = sea_tide_amplitude()
	if (amplitude <= 0)
		return 0
	return amplitude * sea_tide_spring_factor() * cos(sea_tide_phase()) + sea_storm_surge_at()

/// Works out the tide for this minute and redraws the water when it has moved. Called each river tick.
/datum/river_flood/proc/tide_step()
	tide_level = sea_tide_level_now()
	var/drawn = round(tide_level * 20)
	if (drawn != tide_drawn)
		tide_drawn = drawn
		flood_draw_revision++

/// Returns TRUE when high water may be standing on some land: the tide is above mean sea level.
/datum/river_flood/proc/tide_covers()
	return tide_level > 0

/// Returns the level the sea must rise to reach turf T over the ground, or null where it never does.
/datum/river_flood/proc/tide_threshold(turf/T)
	var/cx = round((T.x - 1) / SEA_TIDE_CELL)
	var/cy = round((T.y - 1) / SEA_TIDE_CELL)
	var/key = "[cx],[cy]"
	LAZYINITLIST(tide_cells)
	var/list/cell = tide_cells[key]
	if (!cell)
		cell = tide_cell_levels(cx, cy, T.z)
		tide_cells[key] = cell
	return cell[(T.y - 1 - cy * SEA_TIDE_CELL) * SEA_TIDE_CELL + (T.x - cx * SEA_TIDE_CELL)]

// The sea's priority flood over one cell and its margin, seeded from the salt
// water there. Levels come in half steps, so a bucket per half level up to
// SEA_TIDE_CAP serves as the priority queue.
/// Returns the tide thresholds of cell cx, cy on level z, as a flat list from its south-west corner.
/datum/river_flood/proc/tide_cell_levels(cx, cy, z)
	var/list/out = new /list(SEA_TIDE_CELL * SEA_TIDE_CELL)
	var/x0 = max(1, cx * SEA_TIDE_CELL + 1 - SEA_TIDE_MARGIN)
	var/y0 = max(1, cy * SEA_TIDE_CELL + 1 - SEA_TIDE_MARGIN)
	var/x1 = min(maxx, (cx + 1) * SEA_TIDE_CELL + SEA_TIDE_MARGIN)
	var/y1 = min(maxy, (cy + 1) * SEA_TIDE_CELL + SEA_TIDE_MARGIN)
	var/w = x1 - x0 + 1
	var/list/level = new /list(w * (y1 - y0 + 1))
	var/buckets = round(SEA_TIDE_CAP * 2) + 1
	var/list/queues = new /list(buckets)
	for (var/i in 1 to buckets)
		queues[i] = list()
	var/any = FALSE
	for (var/turf/floor/beach/water/W in block(locate(x0, y0, z), locate(x1, y1, z)))
		if (!W.salty)
			continue
		level[(W.y - y0) * w + (W.x - x0) + 1] = 0
		queues[1] += W
		any = TRUE
	if (!any)
		return out
	for (var/b in 1 to buckets)
		var/list/queue = queues[b]
		var/i = 1
		while (i <= queue.len)
			var/turf/T = queue[i++]
			var/here = level[(T.y - y0) * w + (T.x - x0) + 1]
			for (var/d in cardinal)
				var/turf/N = get_step(T, d)
				if (!N || N.x < x0 || N.x > x1 || N.y < y0 || N.y > y1)
					continue
				var/index = (N.y - y0) * w + (N.x - x0) + 1
				if (!isnull(level[index]))
					continue
				var/v = max(here, flood_tile_ground(N))
				if (v > SEA_TIDE_CAP)
					continue
				level[index] = v
				// The bucket of the half level at or above v.
				queues[clamp(-round(-v * 2) + 1, b, buckets)] += N
	for (var/y in 1 to SEA_TIDE_CELL)
		var/ty = cy * SEA_TIDE_CELL + y
		if (ty < y0 || ty > y1)
			continue
		for (var/x in 1 to SEA_TIDE_CELL)
			var/tx = cx * SEA_TIDE_CELL + x
			if (tx < x0 || tx > x1)
				continue
			var/turf/T = locate(tx, ty, z)
			if (istype(T, /turf/floor/beach/water))
				continue
			out[(y - 1) * SEA_TIDE_CELL + x] = level[(ty - y0) * w + (tx - x0) + 1]
	return out

/// Forgets the tidal land of the cells near turf T after its ground changed (flood_ground_changed calls it).
/datum/river_flood/proc/tide_ground_changed(turf/T)
	sea_flats_ground_changed(T)
	if (!tide_cells)
		return
	// The margin reaches into the neighbouring cells, so they go too.
	var/cx = round((T.x - 1) / SEA_TIDE_CELL)
	var/cy = round((T.y - 1) / SEA_TIDE_CELL)
	for (var/dx in -1 to 1)
		for (var/dy in -1 to 1)
			tide_cells -= "[cx + dx],[cy + dy]"
	flood_draw_revision++

/// Returns how deep high water stands on land turf T, in levels, or 0.
/datum/river_flood/proc/tide_depth_at(turf/T)
	if (tide_level <= 0 || T.z != z_level || istype(T, /turf/floor/beach/water))
		return 0
	var/ground = flood_tile_ground(T)
	if (ground >= tide_level)
		return 0
	var/threshold = tide_threshold(T)
	if (isnull(threshold) || threshold >= tide_level)
		return 0
	return tide_level - terrain_height_at(T)

/// Returns TRUE when turf T stands under high water now.
/proc/sea_tide_covers(turf/T)
	var/datum/river_flood/F = T && map ? map.river_flood() : null
	return F ? F.tide_depth_at(T) > 0 : FALSE

// ---- What players are told ---------------------------------------------------

/// Returns the state of the tide in words, such as "The tide is rising, high water in about 20 minutes.", or null where there is none.
/proc/sea_tide_text()
	if (!map || !map.river_flood() || sea_tide_amplitude() <= 0)
		return null
	var/phase = sea_tide_phase()
	var/minutes_per_degree = SEA_TIDE_HALF_DAY / 3600
	var/springs = sea_tide_spring_factor()
	var/kind = springs >= 1 + SEA_TIDE_SPRING * 0.7 ? "spring " : (springs <= 1 - SEA_TIDE_SPRING * 0.7 ? "neap " : "")
	if (phase < 15 || phase > 345)
		return "It is high water, a [kind]tide."
	if (phase > 165 && phase < 195)
		return "It is low water, a [kind]tide."
	if (phase > 180)
		return "The [kind]tide is rising: high water in about [max(1, round((360 - phase) * minutes_per_degree))] minute\s."
	return "The [kind]tide is falling: low water in about [max(1, round((180 - phase) * minutes_per_degree))] minute\s."

/// Tells user how the tide stands, when they examine salt water.
/turf/floor/beach/water/proc/tide_examine(mob/user)
	if (!salty)
		return
	var/text = sea_tide_text()
	if (text)
		to_chat(user, text)
	if (user && get_dist(src, user) <= 3 && sea_flats_bare(src))
		to_chat(user, SPAN_NOTICE("The tide is out and the flats here are bare: a ship would take the ground on them until the tide comes back."))

// ---- Low water: the flats -----------------------------------------------------
// When the tide falls well below mean sea level, the shallow salt water beside
// the shore dries to flats: first the tiles touching land, then, at spring low
// water, two tiles out. Built hulls and modular ships take the ground on them
// and stay until the tide makes again. Nothing ticks: the width follows the
// tide's level, and a tile asks how far it is from the shore once.

// Tiles from this water to the nearest shore, capped at SEA_FLATS_SEARCH + 1; worked out once per tile.
/turf/floor/beach/water/var/tmp/flats_shore = -1

/// Returns how far this water tile is from the nearest shore, cached after the first search.
/turf/floor/beach/water/proc/flats_shore_distance()
	if (flats_shore >= 0)
		return flats_shore
	. = SEA_FLATS_SEARCH + 1
	for (var/turf/T in range(SEA_FLATS_SEARCH, src))
		// Cliffs and walls are no shore to dry out from.
		if (T.density || istype(T, /turf/floor/beach/water) || istype(T, /turf/floor/trench/flooded))
			continue
		var/d = max(abs(T.x - x), abs(T.y - y))
		if (d < .)
			. = d
	flats_shore = .

/// Returns how many tiles out from the shore the flats are bare now: 0, 1 or 2.
/datum/river_flood/proc/flats_width()
	if (sea_tide_amplitude() <= 0)
		return 0
	return tide_level <= -SEA_FLATS_WIDE ? 2 : (tide_level <= -SEA_FLATS_EDGE ? 1 : 0)

/// Returns TRUE when shallow salt water turf T is bare at low water.
/proc/sea_flats_bare(turf/T)
	var/turf/floor/beach/water/W = T
	if (!istype(W) || !W.salty || istype(W, /turf/floor/beach/water/deep) || istype(W, /turf/floor/beach/water/ice) || !map)
		return FALSE
	var/datum/river_flood/F = map.river_flood()
	if (!F || W.z != F.z_level || W.x > F.maxx || W.y > F.maxy)
		return FALSE
	var/w = F.flats_width()
	return w && W.flats_shore_distance() <= w

/// Forgets the shore distance and bearing of the water around turf T after its ground changed.
/proc/sea_flats_ground_changed(turf/T)
	for (var/turf/floor/beach/water/W in range(SEA_STREAM_REACH, T))
		W.flats_shore = -1
		W.shore_bearing = -1

// ---- Tidal streams -------------------------------------------------------------
// Near the shore the tide runs as a stream: in towards the land while the tide
// rises (the flood), out to sea while it falls (the ebb), strongest at mid-tide
// and slack at high and low water. It fades over SEA_STREAM_REACH tiles out and
// adds to the sea's current (naval/sea_currents.dm).

// Bearing in degrees from this water towards the shore within SEA_STREAM_REACH, null when none; searched once.
/turf/floor/beach/water/var/tmp/shore_bearing = -1
// Tiles from this water to the nearest shore within SEA_STREAM_REACH, cached with the bearing.
/turf/floor/beach/water/var/tmp/shore_reach = 0

/// Works out and caches the bearing towards the nearby shore. Returns it, or null when no shore is near.
/turf/floor/beach/water/proc/shore_bearing_now()
	if (shore_bearing != -1)
		return shore_bearing
	var/east = 0
	var/north = 0
	var/nearest = SEA_STREAM_REACH + 1
	for (var/turf/T in range(SEA_STREAM_REACH, src))
		if (T.density || istype(T, /turf/floor/beach/water) || istype(T, /turf/floor/trench/flooded))
			continue
		var/dx = T.x - x
		var/dy = T.y - y
		var/d2 = dx * dx + dy * dy
		east += dx / d2
		north += dy / d2
		nearest = min(nearest, max(abs(dx), abs(dy)))
	shore_reach = nearest
	if (nearest > SEA_STREAM_REACH || (abs(east) < 0.001 && abs(north) < 0.001))
		shore_bearing = null
	else
		shore_bearing = orbit_heading_normal(arctan(north, east))
	return shore_bearing

/// Returns the tidal stream over salt water T as list(east, north) in tiles a second, or null where there is none.
/proc/sea_tide_stream_at(turf/T)
	var/turf/floor/beach/water/W = T
	if (!istype(W) || !W.salty || istype(W, /turf/floor/beach/water/ice) || !map)
		return null
	var/datum/river_flood/F = map.river_flood()
	var/amplitude = sea_tide_amplitude()
	if (!F || amplitude <= 0 || W.z != F.z_level || W.x > F.maxx || W.y > F.maxy || sea_flats_bare(W))
		return null
	var/bearing = W.shore_bearing_now()
	if (isnull(bearing))
		return null
	// The level is amplitude * cos(phase), so it rises fastest at phase 270.
	var/rate = -sin(sea_tide_phase()) * sea_tide_spring_factor() * amplitude / SEA_TIDE_AMPLITUDE
	var/strength = SEA_STREAM_MAX * rate * (1 - (W.shore_reach - 1) / SEA_STREAM_REACH)
	if (abs(strength) < 0.001)
		return null
	// The flood runs towards the shore, the ebb away from it.
	return list(strength * sin(bearing), strength * cos(bearing))

#undef SEA_TIDE_HALF_DAY
#undef SEA_TIDE_MONTH
#undef SEA_TIDE_AMPLITUDE
#undef SEA_TIDE_SPRING
#undef SEA_TIDE_CAP
#undef SEA_SURGE_REF_HPA
#undef SEA_SURGE_BARO_PER_HPA
#undef SEA_SURGE_WIND_MIN
#undef SEA_SURGE_WIND_SCALE
#undef SEA_SURGE_WIND_CAP
#undef SEA_SURGE_CAP
#undef SEA_SURGE_LEVELS_PER_M
#undef SEA_FLATS_EDGE
#undef SEA_FLATS_WIDE
#undef SEA_FLATS_SEARCH
#undef SEA_STREAM_MAX
#undef SEA_STREAM_REACH
#undef SEA_TIDE_CELL
#undef SEA_TIDE_MARGIN
