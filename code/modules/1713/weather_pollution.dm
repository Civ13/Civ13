// Regional air pollution, acid rain, and standing-water purification.
//
// Air pollution is tracked per weather_air_grid cell (0..100). Industrial
// emitters (engines, furnaces, fires) add load to their cell; each weather
// settle step diffuses load across neighbouring cells and decays it naturally.
// When rain falls in a cell at or above AIR_POLLUTION_ACID_RAIN_THRESHOLD,
// the rain is acidic: open rain barrels collect tainted water, and rain
// washes acid into standing fresh water in that cell.
//
// Standing water bodies in a cell track acidity (standing_acid) and organic
// fouling (standing_foul), plus a purified state (standing_purified). Under
// clean air and clean rain, standing water recovers gradually; players can
// also lime standing water with quicklime to neutralize acidity and purify
// a clean, un-fouled body of water.

#define AIR_POLLUTION_MAX 100
#define AIR_POLLUTION_ACID_RAIN_THRESHOLD 35
#define AIR_POLLUTION_DECAY 0.04
#define AIR_POLLUTION_DIFFUSE 0.12
#define AIR_POLLUTION_RAIN_WASHOUT 0.18

#define STANDING_WATER_ACID_MAX 100
#define STANDING_WATER_ACID_THRESHOLD 10
#define STANDING_WATER_FOUL_MAX 100
#define STANDING_WATER_LIME_ACID_CLEAR 25
#define STANDING_WATER_LIME_FOUL_CLEAR 15
#define STANDING_WATER_CLEAN_RAIN_DECAY 0.12
#define STANDING_WATER_NATURAL_DECAY 0.03

/datum/weather_air_grid
	var/list/pollution = list() // 0..100 air pollution per cell
	var/list/standing_acid = list() // 0..100 standing-water acidity per cell
	var/list/standing_foul = list() // 0..100 standing-water foul load per cell
	var/list/standing_purified = list() // TRUE when standing water in cell is purified

/// Initialises the air-pollution and standing-water arrays on the air grid.
/datum/weather_air_grid/proc/init_pollution_arrays()
	var/count = cols * rows
	pollution = new /list(count)
	standing_acid = new /list(count)
	standing_foul = new /list(count)
	standing_purified = new /list(count)
	for (var/i = 1, i <= count, i++)
		pollution[i] = 0
		standing_acid[i] = 0
		standing_foul[i] = 0
		standing_purified[i] = FALSE

/// Advances air-pollution diffusion, rain washout, acid deposition, and standing-water recovery.
/datum/weather_air_grid/proc/settle_pollution(snap = FALSE)
	var/count = cols * rows
	if (!islist(pollution) || pollution.len != count)
		init_pollution_arrays()
	var/list/next_p = new /list(count)
	for (var/i = 1, i <= count, i++)
		var/p = pollution[i] || 0
		var/col = ((i - 1) % cols) + 1
		var/row = round((i - 1) / cols) + 1
		var/sum_n = 0
		var/n_cnt = 0
		if (col > 1)
			sum_n += pollution[i - 1] || 0
			n_cnt++
		if (col < cols)
			sum_n += pollution[i + 1] || 0
			n_cnt++
		if (row > 1)
			sum_n += pollution[i - cols] || 0
			n_cnt++
		if (row < rows)
			sum_n += pollution[i + cols] || 0
			n_cnt++
		var/avg_n = n_cnt ? (sum_n / n_cnt) : p
		p = p + (avg_n - p) * AIR_POLLUTION_DIFFUSE
		p = max(0, p * (1 - AIR_POLLUTION_DECAY))

		var/raining = (cloud[i] >= 0.7 || weather_air_sys_storm > 0) && temp[i] > 0
		if (raining)
			var/washed = p * AIR_POLLUTION_RAIN_WASHOUT
			p = max(0, p - washed)
			if (p + washed >= AIR_POLLUTION_ACID_RAIN_THRESHOLD)
				// Acid rain deposits acid into open standing water and breaks purification.
				if (water[i])
					standing_acid[i] = min(STANDING_WATER_ACID_MAX, (standing_acid[i] || 0) + max(1, washed * 0.5))
					standing_purified[i] = FALSE
			else
				// Clean rain dilutes standing-water acidity and fouling.
				standing_acid[i] = max(0, (standing_acid[i] || 0) * (1 - STANDING_WATER_CLEAN_RAIN_DECAY))
				standing_foul[i] = max(0, (standing_foul[i] || 0) * (1 - STANDING_WATER_CLEAN_RAIN_DECAY))
		else
			standing_acid[i] = max(0, (standing_acid[i] || 0) * (1 - STANDING_WATER_NATURAL_DECAY))
			standing_foul[i] = max(0, (standing_foul[i] || 0) * (1 - STANDING_WATER_NATURAL_DECAY))

		if (standing_acid[i] < 0.05)
			standing_acid[i] = 0
		if (standing_foul[i] < 0.05)
			standing_foul[i] = 0
		if (standing_acid[i] >= STANDING_WATER_ACID_THRESHOLD || standing_foul[i] >= 10)
			standing_purified[i] = FALSE

		next_p[i] = min(AIR_POLLUTION_MAX, p < 0.05 ? 0 : p)
	pollution = next_p

/// Adds air pollution at turf T from an engine, furnace, or fire.
/proc/air_pollution_emit(turf/T, amount)
	if (!T || amount <= 0 || !weather_air)
		return FALSE
	var/datum/weather_air_grid/G = weather_air
	var/idx = G.cell_of(T)
	if (!idx)
		return FALSE
	if (!islist(G.pollution) || G.pollution.len < idx)
		G.init_pollution_arrays()
	G.pollution[idx] = min(AIR_POLLUTION_MAX, (G.pollution[idx] || 0) + amount)
	return TRUE

/// Returns the local air pollution level (0..100) at turf T.
/proc/weather_air_pollution_at(turf/T)
	if (!T || !weather_air)
		return 0
	var/datum/weather_air_grid/G = weather_air
	var/idx = G.cell_of(T)
	if (!idx || !islist(G.pollution) || G.pollution.len < idx)
		return 0
	return G.pollution[idx] || 0

/// Returns TRUE when rain is currently falling at T and local air pollution is high enough for acid rain.
/proc/weather_acid_rain_at(turf/T)
	if (!T)
		return FALSE
	if (weather_air_pollution_at(T) < AIR_POLLUTION_ACID_RAIN_THRESHOLD)
		return FALSE
	var/falling = weather_look_at(T)
	return findtext(falling, "rain") || falling == "monsoon"

/// Returns the standing-water acidity (0..100) for the weather cell containing turf T.
/proc/standing_water_acid_at(turf/T)
	if (!T || !weather_air)
		return 0
	var/datum/weather_air_grid/G = weather_air
	var/idx = G.cell_of(T)
	if (!idx || !islist(G.standing_acid) || G.standing_acid.len < idx)
		return 0
	return G.standing_acid[idx] || 0

/// Returns the extra germ load from standing-water fouling and acidity at turf T.
/proc/standing_water_foul_germs(turf/T)
	if (!T || !weather_air)
		return 0
	var/datum/weather_air_grid/G = weather_air
	var/idx = G.cell_of(T)
	if (!idx || !islist(G.standing_foul) || G.standing_foul.len < idx)
		return 0
	var/foul = G.standing_foul[idx] || 0
	var/acid = G.standing_acid[idx] || 0
	. = 0
	if (foul > 0)
		. += min(2, foul * 0.05)
	if (acid >= STANDING_WATER_ACID_THRESHOLD)
		. += min(1.5, acid * 0.02)

/// Returns TRUE when the standing water in T's cell has been purified and remains clean.
/proc/standing_water_purified_at(turf/T)
	if (!T || !weather_air)
		return FALSE
	var/datum/weather_air_grid/G = weather_air
	var/idx = G.cell_of(T)
	if (!idx || !islist(G.standing_purified) || G.standing_purified.len < idx)
		return FALSE
	if (!G.standing_purified[idx])
		return FALSE
	if ((G.standing_acid[idx] || 0) >= STANDING_WATER_ACID_THRESHOLD || (G.standing_foul[idx] || 0) > 0)
		return FALSE
	if (river_fouled_at(T))
		return FALSE
	return TRUE

/// Treats a standing body of fresh water with quicklime to neutralize acidity and purify it.
/proc/purify_standing_water_with_lime(turf/floor/beach/water/W, mob/user, obj/item/stack/ore/quicklime/Q)
	if (!istype(W) || !user || !istype(Q))
		return FALSE
	if (W.salty || istype(W, /turf/floor/beach/water/ice))
		to_chat(user, SPAN_WARNING("Quicklime cannot purify salt water or ice."))
		return TRUE
	if (river_current_direction(W))
		to_chat(user, SPAN_WARNING("The current is too fast; quicklime washes away before it can settle."))
		return TRUE
	if (river_fouled_at(W))
		to_chat(user, SPAN_WARNING("Stop the foul inflow first before trying to purify this water."))
		return TRUE
	if (!weather_air)
		to_chat(user, SPAN_WARNING("The water cannot be treated right now."))
		return TRUE
	var/datum/weather_air_grid/G = weather_air
	var/idx = G.cell_of(W)
	if (!idx)
		return FALSE
	if (!islist(G.standing_acid) || G.standing_acid.len < idx)
		G.init_pollution_arrays()
	if (weather_air_pollution_at(W) >= AIR_POLLUTION_ACID_RAIN_THRESHOLD)
		to_chat(user, SPAN_WARNING("The air here is too polluted; reduce local emissions before purifying the water."))
		return TRUE
	G.standing_acid[idx] = max(0, (G.standing_acid[idx] || 0) - STANDING_WATER_LIME_ACID_CLEAR)
	G.standing_foul[idx] = max(0, (G.standing_foul[idx] || 0) - STANDING_WATER_LIME_FOUL_CLEAR)
	Q.use(1)
	if (G.standing_acid[idx] <= 0 && G.standing_foul[idx] <= 0)
		G.standing_purified[idx] = TRUE
		to_chat(user, SPAN_NOTICE("You spread quicklime across the water. It clears and settles clean."))
	else
		to_chat(user, SPAN_NOTICE("You spread quicklime across the water, neutralizing some of the contamination."))
	return TRUE

#undef AIR_POLLUTION_MAX
#undef AIR_POLLUTION_ACID_RAIN_THRESHOLD
#undef AIR_POLLUTION_DECAY
#undef AIR_POLLUTION_DIFFUSE
#undef AIR_POLLUTION_RAIN_WASHOUT
#undef STANDING_WATER_ACID_MAX
#undef STANDING_WATER_ACID_THRESHOLD
#undef STANDING_WATER_FOUL_MAX
#undef STANDING_WATER_LIME_ACID_CLEAR
#undef STANDING_WATER_LIME_FOUL_CLEAR
#undef STANDING_WATER_CLEAN_RAIN_DECAY
#undef STANDING_WATER_NATURAL_DECAY
