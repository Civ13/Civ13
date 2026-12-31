// Precipitation types (docs/weather-precip.md).
//
// The climate table (climate_weather_state in weather.dm) still says how much
// a storm drops over a climate in a season. What falls is now settled by the
// air on the tile (weather_air.dm, plus hill cooling):
// - rain at 3 C and above, drizzle when it is light in near-saturated air;
// - sleet from 1 to 3 C;
// - snow below 1 C;
// - freezing rain at 0 C or below under the warm air ahead of a low (warm air
//   aloft melts the snow, which refreezes on the cold ground) - it glazes the
//   ground with ice for a while;
// - hail in the heavy core of a severe thunderstorm in warm air.
// Hills lift the air: storms drop more on slopes facing the wind and less in
// the rain shadow behind them.
//
// The look readers (weather_look_at) keep their old words, so floods, rain
// barrels, rain gear and snow on the ground need no change: sleet, freezing
// rain, drizzle and hail look like rain; snow looks like snow.
// weather_precip_at() names the type for anything that cares.

#define WEATHER_SNOW_BELOW 1
#define WEATHER_RAIN_FROM 3
#define WEATHER_HAIL_FROM 10
#define WEATHER_GLAZE_TIME 6000 // ten minutes of ice after freezing rain
#define WEATHER_PRECIP_SLICE 128 // cells processed per CHECK_TICK slice
#define WEATHER_HAIL_HURT_PROB 50
#define WEATHER_HAIL_ANIMAL_PROB 10 // each Life of an animal out in it
#define WEATHER_HAIL_ANIMAL_FLOOR 0.5 // hail never takes an animal below this share of its health

var/global/weather_storm_convective = FALSE // set with weather_storm_severe

/datum/weather_system
	var/convective = FALSE // built in place on a hot afternoon (weather_fronts.dm)

/datum/weather_air_grid
	var/list/lift = list() // per cell: share of a storm's rain that falls here, from hills
	var/list/glaze_until = list() // per cell: world.time the ground stays iced to
	var/glaze_active_count = 0 // number of cells with active glaze
	var/glaze_epoch = 0 // bumped whenever active glaze cell membership changes
	var/glaze_min_until = 0 // earliest expiry timestamp among glazed cells, or 0
	var/glaze_max_until = 0 // latest expiry timestamp among glazed cells, or 0
	var/precip_settle_cursor = 1

/// Sizes precipitation lift and glaze arrays to safe defaults so early readers never hit nulls.
/datum/weather_air_grid/proc/init_precip_arrays()
	var/count = cols * rows
	lift.len = count
	glaze_until.len = count
	glaze_active_count = 0
	glaze_min_until = 0
	glaze_max_until = 0
	precip_settle_cursor = 1
	for (var/i = 1, i <= count, i++)
		lift[i] = 1
		glaze_until[i] = 0

/// Clears expired glaze timestamps and updates active glaze counts and epoch.
/datum/weather_air_grid/proc/glaze_prune_expired()
	var/count = cols * rows
	if (glaze_until.len != count)
		glaze_active_count = 0
		glaze_min_until = 0
		glaze_max_until = 0
		return
	var/now = world.time
	var/active = 0
	var/min_until = 0
	var/max_until = 0
	var/changed = FALSE
	for (var/i = 1, i <= count, i++)
		var/until = glaze_until[i]
		if (!until)
			continue
		if (until <= now || temp[i] > WEATHER_SNOW_BELOW)
			glaze_until[i] = 0
			changed = TRUE
			continue
		active++
		if (until > max_until)
			max_until = until
		if (!min_until || until < min_until)
			min_until = until
	if (changed || active != glaze_active_count)
		glaze_epoch++
	glaze_active_count = active
	glaze_min_until = min_until
	glaze_max_until = max_until

// The air temperature on a tile, with hill cooling; null with no air grid.
/// Returns the air temperature at T for precipitation, adjusted for terrain height.
/proc/weather_precip_temp(turf/T)
	if (!T)
		return null
	var/tx = sparse_atlas_world_x(T)
	var/ty = sparse_atlas_world_y(T)
#ifdef CORE_HAS_ENV_WEATHER
	var/datum/env_field_grid/EG = env_weather_grid_for(T.z, FALSE)
	if (EG && EG.survey_done)
		return EG.temp_at(tx, ty) - elevation_temperature_drop(T)
#endif
	if (!weather_air)
		return null
	var/datum/weather_air_grid/G = weather_air
	return G.value_at(G.temp, tx, ty) - elevation_temperature_drop(T)

// What falls at this temperature: "rain", "drizzle", "sleet", "freezing_rain",
// "snow" or "hail".
/// Returns the precipitation kind (hail, freezing rain, snow, sleet, drizzle or rain) from temperature and storm conditions.
/proc/weather_precip_kind(temp, intensity, warm_aloft, convective, severe, strength, humidity)
	if (convective && severe && strength >= WEATHER_BAND_HEAVY && temp >= WEATHER_HAIL_FROM)
		return "hail"
	if (temp <= 0 && warm_aloft)
		return "freezing_rain"
	if (temp < WEATHER_SNOW_BELOW)
		return "snow"
	if (temp < WEATHER_RAIN_FROM)
		return "sleet"
	if (intensity <= 1 && !convective && humidity >= 90)
		return "drizzle"
	return "rain"

// A storm state, list(look, class, intensity), turned into what actually
// falls on the tile: list(look, class, intensity, kind). Sandstorms and
// cloud stay as they are, and so does everything before the air grid exists.
/// Adjusts a weather state list for T so precipitation matches the local temperature.
/proc/weather_precip_adjust(list/state, turf/T, strength)
	if (!state || !T)
		return state
	var/look = state[1]
	if (!look || look == "sandstorm")
		return state
	var/temp = weather_precip_temp(T)
	if (isnull(temp))
		return state
	var/intensity = state[3]
	var/class = state[2]
	var/warm_aloft = temp <= 0 ? (weather_centres_temperature_at(sparse_atlas_world_x(T), sparse_atlas_world_y(T)) >= 1) : FALSE
	var/humidity = (temp >= WEATHER_RAIN_FROM && intensity <= 1 && !weather_storm_convective) ? weather_humidity_at(T) : 0
	var/kind = weather_precip_kind(temp, intensity, warm_aloft, weather_storm_convective, weather_storm_severe, strength, humidity)
	var/heavy = intensity >= 3 || class == WEATHER_EXTREME
	switch (kind)
		if ("snow")
			if (findtext(look, "snow"))
				return list(look, class, intensity, kind)
			if (heavy && weather_storm_severe)
				return list("snow_storm", WEATHER_EXTREME, 3, kind)
			return list(intensity >= 2 ? "snow2" : "snow1", WEATHER_WET, intensity, kind)
		if ("sleet")
			return list(intensity >= 2 ? "rain2" : "rain1", WEATHER_WET, min(intensity, 2), kind)
		if ("hail")
			return list("rain3", WEATHER_WET, 3, kind)
	// Rain of some kind: keep a rain look, melt a snow one.
	if (findtext(look, "snow"))
		if (look == "snow_storm")
			return list("rain3", WEATHER_WET, 3, kind)
		return list(look == "snow2" ? "rain2" : "rain1", WEATHER_WET, intensity, kind)
	return list(look, class, intensity, kind)

// What the client draws for a precipitation state: sleet and hail have their
// own art (tests/sprites/create_weather_precip.py); everything else draws its look.
/// Returns the icon look to draw for a weather state list.
/proc/weather_precip_draw_look(list/state)
	if (!state || state.len < 4)
		return state ? state[1] : null
	switch (state[4])
		if ("sleet")
			return state[3] >= 2 ? "sleet2" : "sleet1"
		if ("hail")
			return "hail"
	return state[1]

// The kind of precipitation on A: "" when nothing falls, else "rain",
// "drizzle", "sleet", "freezing_rain", "snow" or "hail".
/// Returns the precipitation at A as rain, snow, another kind, or empty text when dry.
/proc/weather_precip_at(atom/A)
	weather_sample(A)
	if (weather_sample_kind)
		return weather_sample_kind
	var/look = weather_sample_look
	if (look == "sandstorm" || weather_sample_class == WEATHER_SMOG)
		return ""
	if (look)
		return findtext(look, "snow") ? "snow" : "rain"
#ifdef CORE_HAS_ENV_WEATHER
	var/turf/T = get_turf(A)
	if (T)
		var/area/place = T.loc
		if (istype(place) && place.location == AREA_OUTSIDE)
			var/datum/env_field_grid/EG = env_weather_grid_for(T.z, FALSE)
			if (EG && EG.survey_done)
				var/eidx = EG.cell_of(sparse_atlas_world_x(T), sparse_atlas_world_y(T))
				if (eidx && EG.precip_rate[eidx] > 0.05)
					switch (EG.precip_kind[eidx])
						if (ENV_PRECIP_DRIZZLE)
							return "drizzle"
						if (ENV_PRECIP_RAIN)
							return "rain"
						if (ENV_PRECIP_SLEET)
							return "sleet"
						if (ENV_PRECIP_FREEZING_RAIN)
							return "freezing_rain"
						if (ENV_PRECIP_SNOW)
							return "snow"
#endif
	return ""

// ---- hills and glaze, each weather tick ---------------------

/// Updates the grid's precipitation lift and glaze (freezing rain) state for every cell.
/datum/weather_air_grid/proc/settle_precip()
	var/count = cols * rows
	if (lift.len != count || glaze_until.len != count)
		init_precip_arrays()
	if (precip_settle_cursor < 1 || precip_settle_cursor > count)
		precip_settle_cursor = 1
	var/done_in_slice = 0
	var/now = world.time
	while (precip_settle_cursor <= count)
		var/i = precip_settle_cursor++
		var/row = round((i - 1) / cols)
		var/col = (i - 1) % cols
		var/y = (row + 0.5) * cell
		// Air pushed up a slope drops more; air coming down the far side dries out.
		if (has_heights && slope_x.len == count)
			var/up = wind_x[i] * slope_x[i] + wind_y[i] * slope_y[i]
			lift[i] = clamp(1 + 0.04 * up, 0.6, 1.5)
		else
			lift[i] = 1
		var/prev_until = glaze_until[i]
		var/new_until = prev_until
		if (temp[i] > WEATHER_SNOW_BELOW || (prev_until && prev_until <= now))
			new_until = 0
		else if (weather_storm_count)
			var/x = (col + 0.5) * cell
			if (temp[i] <= 0 && weather_centres_temperature_at(x, y) >= 1 && weather_storm_strength(x, y) >= WEATHER_BAND_LIGHT)
				new_until = now + WEATHER_GLAZE_TIME
		if (new_until != prev_until)
			glaze_until[i] = new_until
			var/was_on = prev_until > 0
			var/now_on = new_until > 0
			if (was_on != now_on)
				glaze_active_count = max(0, glaze_active_count + (now_on ? 1 : -1))
				glaze_epoch++
			if (now_on)
				if (new_until > glaze_max_until)
					glaze_max_until = new_until
				if (!glaze_min_until || new_until < glaze_min_until)
					glaze_min_until = new_until
		if (++done_in_slice >= WEATHER_PRECIP_SLICE && precip_settle_cursor <= count)
			done_in_slice = 0
			CHECK_TICK
			now = world.time
	precip_settle_cursor = 1
	if (!glaze_active_count)
		glaze_min_until = 0
		glaze_max_until = 0

// Share of a storm's rain that reaches x, y: more on windward slopes, less
// in a rain shadow. 1 on flat maps.
/// Returns the mountain lift factor on precipitation at x, y, or 1 without height data.
/proc/weather_orographic_at(x, y)
	if (!weather_air || !weather_air.has_heights || weather_air.lift.len != weather_air.cols * weather_air.rows)
		return 1
	return weather_air.value_at(weather_air.lift, x, y)

// TRUE where freezing rain has left the open ground iced over.
/// Returns TRUE when outdoor ground at T is glazed with freezing rain.
/proc/weather_glazed_at(turf/T)
	if (!T)
		return FALSE
	var/area/A = T.loc
	if (!istype(A) || A.location != AREA_OUTSIDE)
		return FALSE
#ifdef CORE_HAS_ENV_WEATHER
	var/datum/env_field_grid/EG = env_weather_grid_for(T.z, FALSE)
	if (EG && EG.survey_done)
		if (EG.glaze_cells_active <= 0)
			return FALSE
		if (istype(T, /turf/floor/beach/water) || istype(T, /turf/wall))
			return FALSE
		var/eidx = EG.cell_of(sparse_atlas_world_x(T), sparse_atlas_world_y(T))
		return eidx && EG.glaze_epoch[eidx] > 0 && EG.temp_c[eidx] <= WEATHER_SNOW_BELOW
#endif
	if (!weather_air || weather_air.glaze_active_count <= 0 || weather_air.glaze_until.len != weather_air.cols * weather_air.rows)
		return FALSE
	if (istype(T, /turf/floor/beach/water) || istype(T, /turf/wall))
		return FALSE
	var/datum/weather_air_grid/G = weather_air
	var/idx = G.cell_of(T)
	return G.glaze_until[idx] > world.time && G.temp[idx] <= WEATHER_SNOW_BELOW

// ---- hail ---------------------------------------------------

// TRUE when what is on H's head stops hailstones.
/// Returns TRUE when H wears a helmet or tough hat that protects against hail.
/proc/weather_hail_proof(mob/living/human/H)
	var/obj/item/clothing/head/hat = H.head
	if (!istype(hat))
		return FALSE
	if (istype(hat, /obj/item/clothing/head/helmet))
		return TRUE
	return hat.armor && hat.armor["melee"] >= 20

// TRUE while a storm that can hail is over the map: animals and crops ask this
// before looking at the sky over them.
var/global/weather_hail_about = FALSE

/// Returns TRUE when any storm on the map is a severe thunderstorm, the only kind that hails.
/proc/weather_hail_possible()
	if (!weather_storm_count || !weather_air)
		return FALSE
	for (var/datum/weather_system/S in weather_systems)
		if (S.kind == WEATHER_SYSTEM_STORM && S.severe && S.convective)
			return TRUE
	return FALSE

// Each weather tick, hail stings everyone out under it without a helmet:
// players and computer-controlled characters alike. The body of a player who
// is away is left alone.
/// Strikes players and agent characters with hail during storms, one chance each.
/proc/weather_hail_step()
	weather_hail_about = weather_hail_possible()
	if (!weather_hail_about)
		return
	for (var/client/C in clients)
		var/mob/living/human/H = C.mob
		if (istype(H))
			weather_hail_strike(H)
	for (var/mob/living/human/H in agent_characters)
		if (!H.client && (is_agent_account(H.persistence_owner_ckey) || is_managed_player_account(H.persistence_owner_ckey)))
			weather_hail_strike(H)

// One tick of hail on H: "blocked" by a helmet, "hit", or null when no hail
// reaches them or it missed.
/// Possibly hurts outdoor human H with hail, chance percent. Returns null when no hail hits.
/proc/weather_hail_strike(mob/living/human/H, chance = WEATHER_HAIL_HURT_PROB)
	if (!istype(H) || H.stat == DEAD)
		return null
	// Not in a cellar or under a floor, and up on a rooftop too (storey_sky.dm).
	if (!storey_open_sky(H) || under_canopy(get_turf(H), H))
		return null
	if (weather_precip_at(H) != "hail")
		return null
	if (weather_hail_proof(H))
		if (prob(30))
			to_chat(H, SPAN_NOTICE("Hailstones rattle off your [H.head.name]."))
		return "blocked"
	if (!prob(chance))
		return null
	H.apply_damage(rand(1, 3), BRUTE, "head", 0, used_weapon = "hailstones")
	to_chat(H, SPAN_WARNING("Hailstones pelt your head! Get under a roof or put on a helmet."))
	return "hit"

// Hail bruises small and middling animals caught out in it. Cattle, horses and
// other big beasts have the hide for it, and none is beaten below half health,
// so a flock left out is hurt but not lost. Called from Life().
/// Possibly bruises this animal with hail, chance percent. Returns TRUE when it was hit.
/mob/living/simple_animal/proc/weather_hail_animal(chance = WEATHER_HAIL_ANIMAL_PROB)
	if (!prob(chance) || stat == DEAD || mob_size >= MOB_LARGE || health <= maxHealth * WEATHER_HAIL_ANIMAL_FLOOR)
		return FALSE
	// Soldiers and townsfolk drawn as one sprite have no hat to check.
	if (istype(src, /mob/living/simple_animal/hostile/human))
		return FALSE
	if (!isturf(loc) || !storey_open_sky(src) || under_canopy(loc, src) || weather_precip_at(src) != "hail")
		return FALSE
	adjustBruteLoss(min(rand(1, 2), health - maxHealth * WEATHER_HAIL_ANIMAL_FLOOR))
	updatehealth()
	return TRUE

#undef WEATHER_SNOW_BELOW
#undef WEATHER_RAIN_FROM
#undef WEATHER_HAIL_FROM
#undef WEATHER_GLAZE_TIME
#undef WEATHER_PRECIP_SLICE
#undef WEATHER_HAIL_HURT_PROB
#undef WEATHER_HAIL_ANIMAL_PROB
#undef WEATHER_HAIL_ANIMAL_FLOOR
