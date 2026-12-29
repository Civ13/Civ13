// River stages and flood depth (docs/river-flood.md). A map with heights may
// have a flood sidecar (maps/heights/<map>.flood.txt, made by
// scripts/river_flood.py): fresh water cut into reaches, which reach every land
// tile floods from, and the stage that reaches it. Once a minute each reach
// gathers the rain and snowmelt over its catchment and passes water on to the
// reach it drains to; its stage, in levels above normal, follows the flow.
// Nothing here loops over tiles: a tile's depth is worked out when asked.

// Share of a reach's stored water that leaves for the next reach each minute.
#define RIVER_FLOOD_RELEASE 0.35
// Water per catchment tile each minute: springs and groundwater, and per point
// of rain intensity.
#define RIVER_FLOOD_BASEFLOW 0.02
#define RIVER_FLOOD_RAIN_YIELD 0.05
// Flow per catchment tile in an ordinary year; a reach at this flow is at stage 0.
#define RIVER_FLOOD_MEAN_FLOW 0.04
// Snow held per catchment tile per point of snowfall intensity each minute, and
// the share of the snowpack that melts each minute out of winter.
#define RIVER_FLOOD_SNOW_YIELD 0.05
#define RIVER_FLOOD_MELT_SPRING 0.06
#define RIVER_FLOOD_MELT_SUMMER 0.12
// Levels of stage per doubling of the flow, for the largest rivers; small
// catchments rise less (river_flood_amplitude).
#define RIVER_FLOOD_STAGE_PER_DOUBLING 1.2
#define RIVER_FLOOD_STAGE_MIN -1.5
// Above this the plains drown; no river rises past it.
#define RIVER_FLOOD_STAGE_CAP 3
// Levels a reach's high-water mark fades each minute, so flood marks show the
// last few years' floods rather than the highest ever.
#define RIVER_FLOOD_MARK_FADE 0.005
// Flow, as a share of an ordinary year's, under which a river gives intakes half
// their water, and under which it gives a quarter (river_yield_share). A river
// with no rain settles at half the ordinary flow times the season's factor.
#define RIVER_YIELD_LOW_FLOW 0.35
#define RIVER_YIELD_DROUGHT_FLOW 0.2
// Deciseconds between river ticks.
#define RIVER_FLOOD_TICK 600

#define RIVER_FLOOD_ID_DIGITS "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_"

/obj/map_metadata
	var/tmp/datum/river_flood/river_flood_cache = null
	var/tmp/river_flood_loaded = FALSE
	// Saved water in each reach: list(reach count, storage..., snowpack..., high-water mark...).
	var/list/river_flood_state = list()

var/global/list/river_flood_id_values = river_flood_id_table()
var/global/next_river_flood_tick = 0

/// Returns the lookup table that turns reach id characters into numbers.
/proc/river_flood_id_table()
	var/list/table = new /list(127)
	for (var/i in 1 to 64)
		table[text2ascii(RIVER_FLOOD_ID_DIGITS, i)] = i - 1
	return table

/datum/river_flood
	should_save = FALSE
	var/z_level = 0
	var/maxx = 0
	var/maxy = 0
	var/count = 0
	// Per reach, by id: the reach it drains to (0 none), catchment centre,
	// catchment tiles, tiles upstream including its own, water tiles.
	var/list/down = list()
	var/list/cx = list()
	var/list/cy = list()
	var/list/area = list()
	var/list/upstream = list()
	var/list/water = list()
	// North-first rows: two characters of reach id per tile, then one
	// threshold character (height alphabet, "." none).
	var/list/label_rows = list()
	var/list/threshold_rows = list()
	// Runtime water, by id.
	var/list/storage = list()
	var/list/snow = list()
	var/list/flow = list()
	var/list/stage = list()
	// Highest recent stage, fading slowly: the flood marks on the banks.
	var/list/peak = list()
	// The state list last written to the map; anything else there was loaded from a save.
	var/list/published = null
	// TRUE while some reach is above stage 0, so some bank may be under water.
	var/flooding = FALSE
	var/error = null

/// Parses the text of a river flood file for a world of the given size and returns the flood data, with any error set on it.
/proc/river_flood_parse(text, world_maxx, world_maxy, world_maxz)
	var/datum/river_flood/F = new
	if (!istext(text) || !length(text))
		F.error = "empty flood file"
		return F
	var/list/lines = splittext(replacetext(text, ascii2text(13), ""), "\n")
	// Version 1 files have no hollows.
	if (lines.len < 4 || (lines[1] != "civ13-river-flood 2" && lines[1] != "civ13-river-flood 1"))
		F.error = "missing 'civ13-river-flood 2' header"
		return F
	if (lines[2] != "size [world_maxx] [world_maxy]")
		F.error = "size line '[lines[2]]' does not match the world"
		return F
	F.maxx = world_maxx
	F.maxy = world_maxy
	var/list/zline = splittext(lines[3], " ")
	var/list/rline = splittext(lines[4], " ")
	F.z_level = zline.len == 2 && zline[1] == "z" ? text2num(zline[2]) : null
	F.count = rline.len == 2 && rline[1] == "reaches" ? text2num(rline[2]) : null
	if (!isnum(F.z_level) || F.z_level < 1 || F.z_level > world_maxz || !isnum(F.count) || F.count < 0 || F.count > 4095)
		F.error = "bad z or reaches line"
		return F
	if (lines.len < 4 + F.count + world_maxy * 2)
		F.error = "file is cut short"
		return F
	for (var/i in 1 to F.count)
		var/list/parts = splittext(lines[4 + i], " ")
		if (parts.len != 8 || parts[1] != "r" || text2num(parts[2]) != i)
			F.error = "bad reach line [i]"
			return F
		var/d = text2num(parts[3])
		if (!isnum(d) || d < 0 || d > F.count || (d && d <= i))
			F.error = "reach [i] drains to [parts[3]]"
			return F
		F.down += d
		F.cx += text2num(parts[4])
		F.cy += text2num(parts[5])
		F.area += max(1, text2num(parts[6]))
		F.upstream += max(1, text2num(parts[7]))
		F.water += text2num(parts[8])
	var/static/regex/bad_label = regex(@"[^0-9a-zA-Z_\-]")
	var/static/regex/bad_threshold = regex(@"[^0-9a-vA-Z!#$%&+.]")
	var/start = 5 + F.count
	for (var/r in 0 to world_maxy - 1)
		var/row = lines[start + r]
		if (length(row) != world_maxx * 2 || bad_label.Find(row))
			F.error = "label row [r + 1] is malformed"
			return F
		F.label_rows += row
	start += world_maxy
	for (var/r in 0 to world_maxy - 1)
		var/row = lines[start + r]
		if (length(row) != world_maxx || bad_threshold.Find(row))
			F.error = "threshold row [r + 1] is malformed"
			return F
		F.threshold_rows += row
	start += world_maxy
	if (!F.parse_hollows(lines, start))
		return F
	F.storage = new /list(F.count)
	F.snow = new /list(F.count)
	F.flow = new /list(F.count)
	F.stage = new /list(F.count)
	F.peak = new /list(F.count)
	for (var/i in 1 to F.count)
		F.settle(i)
	return F

// The optional hollows section: "hollows K", K hollow lines, then
// "hollow_rows R" and R lines "<row from the north> <2 characters per tile>".
/// Reads the hollows section of a flood file starting at line start. Returns FALSE on bad data.
/datum/river_flood/proc/parse_hollows(list/lines, start)
	hollow_rows = new /list(maxy)
	if (start > lines.len || !findtext(lines[start], "hollows ", 1, 9))
		return TRUE
	hollow_count = text2num(copytext(lines[start], 9))
	if (!isnum(hollow_count) || hollow_count < 0 || hollow_count > 4095 || lines.len < start + hollow_count + 1)
		error = "bad hollows line"
		return FALSE
	for (var/i in 1 to hollow_count)
		var/list/parts = splittext(lines[start + i], " ")
		if (parts.len != 9 || parts[1] != "h" || text2num(parts[2]) != i || length(parts[3]) != 1 || length(parts[4]) != 1)
			error = "bad hollow line [i]"
			return FALSE
		var/spill = terrain_height_levels[text2ascii(parts[3])]
		var/bottom = terrain_height_levels[text2ascii(parts[4])]
		var/list/hist = list()
		for (var/n in splittext(parts[9], ","))
			hist += max(0, text2num(n) || 0)
		if (!isnum(spill) || !isnum(bottom) || spill <= bottom || hist.len != round((spill - bottom) * 2))
			error = "bad hollow line [i]"
			return FALSE
		hollow_spill += spill
		hollow_bottom += bottom
		hollow_cx += text2num(parts[5])
		hollow_cy += text2num(parts[6])
		hollow_area += max(1, text2num(parts[7]))
		hollow_catchment += max(1, text2num(parts[8]))
		hollow_hist[++hollow_hist.len] = hist
	start += hollow_count + 1
	var/list/rline = start <= lines.len ? splittext(lines[start], " ") : list()
	var/rows = rline.len == 2 && rline[1] == "hollow_rows" ? text2num(rline[2]) : null
	if (!isnum(rows) || rows < 0 || rows > maxy || lines.len < start + rows)
		error = "bad hollow_rows line"
		return FALSE
	var/static/regex/bad_label = regex(@"[^0-9a-zA-Z_\-]")
	for (var/i in 1 to rows)
		var/line = lines[start + i]
		var/space = findtext(line, " ")
		var/r = space ? text2num(copytext(line, 1, space)) : null
		var/row = space ? copytext(line, space + 1) : null
		if (!isnum(r) || r < 1 || r > maxy || length(row) != maxx * 2 || bad_label.Find(row))
			error = "hollow row [i] is malformed"
			return FALSE
		hollow_rows[r] = row
	hollow_volume = new /list(hollow_count)
	hollow_level = new /list(hollow_count)
	for (var/i in 1 to hollow_count)
		hollow_volume[i] = 0
		hollow_level[i] = hollow_bottom[i]
	return TRUE

/obj/map_metadata/persistence_runtime_var(var/key)
	if (key == "river_flood_cache" || key == "river_flood_loaded")
		return TRUE
	return ..(key)

/// Returns the map's loaded river flood data, loading it once from the terrain height file.
/obj/map_metadata/proc/river_flood()
	if (river_flood_loaded)
		return river_flood_cache
	river_flood_loaded = TRUE
	if (!terrain_height_file)
		return null
	var/path = replacetext(terrain_height_file, ".txt", ".flood.txt")
	if (!fexists(path))
		return null
	var/datum/river_flood/F = river_flood_parse(file2text(path), world.maxx, world.maxy, world.maxz)
	if (F.error)
		log_debug("River flood [path] ignored: [F.error]")
		return null
	F.restore(river_flood_state)
	F.published = river_flood_state
	river_flood_cache = F
	return F

// A reach at the steady flow of an ordinary dry spell.
/// Resets reach i to its steady base flow.
/datum/river_flood/proc/settle(i)
	flow[i] = upstream[i] * RIVER_FLOOD_BASEFLOW
	storage[i] = flow[i] / RIVER_FLOOD_RELEASE
	snow[i] = 0
	stage[i] = stage_for(i, flow[i])
	peak[i] = stage[i]

// Older saves hold no high-water marks; the marks then start at the water.
/// Restores the flood state from a saved list. Returns FALSE if the list does not fit.
/datum/river_flood/proc/restore(list/state)
	if (!islist(state) || state.len < count * 2 + 1 || state[1] != count)
		return FALSE
	var/marks = state.len >= count * 3 + 1
	// After the marks: the hollows block, then the foul load of each reach.
	var/hollows_end = state.len > count * 3 + 1 && isnum(state[count * 3 + 2]) ? count * 3 + 2 + state[count * 3 + 2] : 0
	// Then the quicksilver in each reach's bed (amalgam.dm).
	var/has_mercury = hollows_end && state.len == hollows_end + count * 2
	var/has_foul = hollows_end && (state.len == hollows_end + count || has_mercury)
	if (state.len != count * 2 + 1 && state.len != count * 3 + 1 && !(hollows_end && (state.len == hollows_end || has_foul)))
		return FALSE
	for (var/i in 1 to count)
		var/s = state[i + 1]
		var/w = state[count + i + 1]
		if (!isnum(s) || !isnum(w) || s < 0 || w < 0)
			return FALSE
		if (marks && !isnum(state[count * 2 + i + 1]))
			return FALSE
	for (var/i in 1 to count)
		storage[i] = state[i + 1]
		snow[i] = state[count + i + 1]
		flow[i] = storage[i] * RIVER_FLOOD_RELEASE
		stage[i] = stage_for(i, flow[i])
		peak[i] = marks ? clamp(state[count * 2 + i + 1], RIVER_FLOOD_STAGE_MIN, RIVER_FLOOD_STAGE_CAP) : stage[i]
	// Hollow water (flood_hollows.dm); a save from before hollows, or from a
	// flood file with other hollows, starts them dry.
	restore_hollows(hollows_end ? state.Copy(count * 3 + 2, hollows_end + 1) : null)
	foul = null
	foul_ready()
	if (has_foul)
		for (var/i in 1 to count)
			var/v = state[hollows_end + i]
			foul[i] = isnum(v) && v > 0 ? v : 0
	bed_mercury = null
	bed_mercury_ready()
	if (has_mercury)
		for (var/i in 1 to count)
			var/m = state[hollows_end + count + i]
			bed_mercury[i] = isnum(m) && m > 0 ? m : 0
	foul_update_shown()
	stages_changed()
	return TRUE

// After any change to the stages: whether anything floods, and a redraw.
/// Updates whether any water is flooding after the river stages changed, and refreshes fords, silt and the drawn flood.
/datum/river_flood/proc/stages_changed()
	flooding = hollows_hold_water()
	for (var/i in 1 to count)
		if (flooding)
			break
		if (stage[i] > 0)
			flooding = TRUE
	// Low water opens fords (flood_fords.dm).
	fords_update()
	// Receded floods leave silt (flood_extras.dm).
	silt_update()
	flood_draw_revision++

// Saves the water on the map, where the durable world save picks it up.
/// Stores a snapshot of the flood state on the map so it can be saved.
/datum/river_flood/proc/publish()
	published = snapshot()
	map.river_flood_state = published

/// Returns the flood state as a list of numbers for saving.
/datum/river_flood/proc/snapshot()
	. = list(count)
	for (var/i in 1 to count)
		. += round(storage[i], 0.001)
	for (var/i in 1 to count)
		. += round(snow[i], 0.001)
	for (var/i in 1 to count)
		. += round(peak[i], 0.001)
	. += hollow_count
	for (var/i in 1 to hollow_count)
		. += round(hollow_volume[i], 0.001)
	// Foul load per reach (river_foul.dm).
	foul_ready()
	for (var/i in 1 to count)
		. += round(foul[i], 0.0001)
	// Quicksilver in each reach's bed (amalgam.dm).
	bed_mercury_ready()
	for (var/i in 1 to count)
		. += round(bed_mercury[i], 0.001)

// A reach's flow against an ordinary year's (fords, flood_fords.dm).
/// Returns the current flow of reach i as a ratio of its mean flow.
/datum/river_flood/proc/flow_ratio(i)
	return flow[i] / (upstream[i] * RIVER_FLOOD_MEAN_FLOW)

// Big rivers rise furthest: a stream draining a few hundred tiles moves about
// half as much for the same rain.
/// Returns how strongly reach i swings in height, based on its upstream size, from 0.25 to 1.
/datum/river_flood/proc/amplitude(i)
	return clamp(log(10, upstream[i]) / 4, 0.25, 1)

/// Returns the water stage of reach i for the given flow, within the allowed limits.
/datum/river_flood/proc/stage_for(i, current)
	var/ratio = max(current, 0.000001) / (upstream[i] * RIVER_FLOOD_MEAN_FLOW)
	return clamp(RIVER_FLOOD_STAGE_PER_DOUBLING * amplitude(i) * log(2, ratio), RIVER_FLOOD_STAGE_MIN, RIVER_FLOOD_STAGE_CAP)

// Springs run high after the thaw and low at the end of summer; a heat system
// overhead dries a catchment further.
/// Returns the multiplier the current season gives to river flow.
/proc/river_flood_season_factor()
	if (findtext(season, "Wet"))
		return 1.3
	if (findtext(season, "Dry"))
		return 0.6
	switch (season)
		if ("SPRING")
			return 1.2
		if ("SUMMER")
			return 0.6
		if ("WINTER")
			return 0.8
	return 1

/// Returns the snow melt rate for the current season.
/proc/river_flood_melt_rate()
	if (season_is_wet())
		return RIVER_FLOOD_MELT_SPRING
	if (season == SEASON_WINTER)
		return 0
	return RIVER_FLOOD_MELT_SUMMER

// One minute of water. Reaches come upstream first, so what a reach releases
// reaches the next one in the same pass.
/// Advances the river flood simulation by one minute, updating flow, snow and storage.
/datum/river_flood/proc/step_minute()
	var/base_factor = river_flood_season_factor()
	var/melt_rate = river_flood_melt_rate()
	var/list/incoming = new /list(count)
	for (var/i in 1 to count)
		var/local = area[i]
		var/gain = local * RIVER_FLOOD_BASEFLOW * base_factor
		var/turf/centre = locate(cx[i], cy[i], z_level)
		if (centre && weather_anywhere())
			var/look = weather_look_at(centre)
			var/intensity = weather_intensity_at(centre)
			if (intensity && findtext(look, "snow"))
				snow[i] += local * RIVER_FLOOD_SNOW_YIELD * intensity
			else if (intensity && (findtext(look, "rain") || look == "monsoon"))
				gain += local * RIVER_FLOOD_RAIN_YIELD * intensity
		if (centre && weather_heat_at(centre))
			gain *= 0.5
		if (melt_rate && snow[i] > 0)
			var/melt = snow[i] * melt_rate
			snow[i] -= melt
			gain += melt
		storage[i] += gain + (incoming[i] || 0)
		var/released = storage[i] * RIVER_FLOOD_RELEASE
		storage[i] -= released
		flow[i] = released
		stage[i] = stage_for(i, released)
		peak[i] = max(stage[i], peak[i] - RIVER_FLOOD_MARK_FADE)
		if (down[i])
			incoming[down[i]] = (incoming[down[i]] || 0) + released
	step_hollows()
	// Pumps down in cellars and mines dug as storeys (flood_storey_cellars.dm).
	storey_cellars_minute()
	stages_changed()

// Reach id of a tile (0 none) and the stage that floods it (null for none).
/// Returns the number of the river reach at map position x, y.
/datum/river_flood/proc/reach_at(x, y)
	var/row = label_rows[maxy - y + 1]
	var/p = x * 2 - 1
	return river_flood_id_values[text2ascii(row, p)] * 64 + river_flood_id_values[text2ascii(row, p + 1)]

/// Returns the flood height level at which map position x, y is covered.
/datum/river_flood/proc/threshold_at(x, y)
	return terrain_height_levels[text2ascii(threshold_rows[maxy - y + 1], x)]

/// Runs the river flood simulation step when its timer is due.
/proc/river_flood_step()
	if (!map || world.time < next_river_flood_tick)
		return
	next_river_flood_tick = world.time + RIVER_FLOOD_TICK
	var/datum/river_flood/F = map.river_flood()
	if (!F)
		return
	// A save loaded since the last tick brings its own water.
	if (map.river_flood_state != F.published)
		F.restore(map.river_flood_state)
	// Grading and walls built since the last tick (flood_ground.dm).
	F.process_windows()
	F.step_minute()
	F.tide_step() // flood_tides.dm
	F.step_foul() // river_foul.dm
	F.step_bed_mercury() // amalgam.dm
	F.publish()
	// Flood bells on river gauges (flood_extras.dm).
	river_gauge_bells_minute()

// Share of its usual water a river gives to what draws on it at W: an aqueduct
// intake or noria (aqueducts.dm), a pipe intake (factory_pipes.dm) or a
// hydraulic monitor (late_mining.dm). All of it at an ordinary flow, half when
// the river runs low, as it does through a summer or dry season without rain,
// and a quarter in a drought. Water outside any reach, and every map without a
// flood sidecar, always gives all of it.
/// Returns the share of its usual water the river at W gives to intakes: 1, 0.5 or 0.25.
/proc/river_yield_share(turf/W)
	if (!W || !map)
		return 1
	var/datum/river_flood/F = map.river_flood()
	if (!F || W.z != F.z_level || W.x < 1 || W.x > F.maxx || W.y < 1 || W.y > F.maxy)
		return 1
	var/r = F.reach_at(W.x, W.y)
	if (!r)
		return 1
	var/ratio = F.flow_ratio(r)
	if (ratio >= RIVER_YIELD_LOW_FLOW)
		return 1
	if (ratio >= RIVER_YIELD_DROUGHT_FLOW)
		return 0.5
	return 0.25

/// Returns a line telling how low the river at W runs for what draws on it, or null at an ordinary flow.
/proc/river_yield_text(turf/W)
	var/share = river_yield_share(W)
	if (share >= 1)
		return null
	if (share >= 0.5)
		return "The river is running low, so it gives about half its usual water."
	return "The river is in drought, so it gives about a quarter of its usual water."

// Stage of the reach a tile belongs to, in levels above normal (0 without a sidecar).
/// Returns the current water stage of the river reach at T, or 0 if none.
/proc/river_stage_at(turf/T)
	if (!T || !map)
		return 0
	var/datum/river_flood/F = map.river_flood()
	if (!F || T.z != F.z_level || T.x < 1 || T.x > F.maxx || T.y < 1 || T.y > F.maxy)
		return 0
	var/r = F.reach_at(T.x, T.y)
	return r ? F.stage[r] : 0

// Depth of standing water on a land tile, in levels (0 when dry): floodwater,
// or water let loose there (liquids/loose_liquid.dm), whichever is deeper.
/// Returns the depth of flood water or loose water at T, including seepage below, or 0.
/proc/flood_depth_at(turf/T)
	. = river_flood_depth_at(T)
	if (length(loose_liquids))
		. = max(., liquid_water_levels(T))

/// Returns the depth of the river's, the sea's and the rain's water at T, including seepage below, or 0.
/proc/river_flood_depth_at(turf/T)
	if (!T || !map)
		return 0
	var/datum/river_flood/F = map.river_flood()
	if (!F)
		return 0
	if (T.z != F.z_level)
		// Seepage and floodwater pouring into the level below (flood_cellars.dm).
		return T.z == F.cellar_z() ? F.seep_depth_at(T) : 0
	if (T.x < 1 || T.x > F.maxx || T.y < 1 || T.y > F.maxy)
		return 0
	. = F.hollow_count ? F.hollow_depth_at(T) : 0
	var/r = F.reach_at(T.x, T.y)
	if (r && F.stage[r] > 0)
		var/threshold = F.effective_threshold(T)
		// Once the river tops the rim, it stands on the ground behind it.
		if (!isnull(threshold) && F.stage[r] > threshold)
			. = max(., F.stage[r] - terrain_height_at(T))
	// High water from the sea (flood_tides.dm).
	. = max(., F.tide_depth_at(T))
	// A stilt platform or plinth lifts what stands on it (flood_defences.dm).
	if (. > 0 && T.flood_raise)
		. = max(0, . - T.flood_raise)


// How high the last floods stood on a land tile, in levels (0 for none).
/// Returns the height of the highest flood mark left at T, or 0 if the river has not flooded there.
/proc/flood_mark_at(turf/T)
	if (!T || !map)
		return 0
	var/datum/river_flood/F = map.river_flood()
	if (!F || T.z != F.z_level || T.x < 1 || T.x > F.maxx || T.y < 1 || T.y > F.maxy)
		return 0
	var/r = F.reach_at(T.x, T.y)
	if (!r || F.peak[r] <= 0)
		return 0
	var/threshold = F.effective_threshold(T)
	if (isnull(threshold))
		return 0
	if (F.peak[r] <= threshold)
		return 0
	return max(0, F.peak[r] - terrain_height_at(T))

#undef RIVER_YIELD_LOW_FLOW
#undef RIVER_YIELD_DROUGHT_FLOW
