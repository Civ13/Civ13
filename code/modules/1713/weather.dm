/var/global/weather = WEATHER_NONE
/var/global/weather_intensity = 1.0
/var/global/environment_weather_running = FALSE
/var/global/environment_weather_revision = 0

/var/global/global_radiation = 0.0
/var/global/global_pollution = 0.0

/// Adds amount to the global radiation level.
/proc/change_global_radiation(amount)
	global_radiation += amount

/// Sets the global radiation level to amount.
/proc/set_global_radiation(amount)
	global_radiation = amount

/// Returns the global radiation level.
/proc/get_global_radiation()
	return global_radiation

/// Adds amount to the global pollution level.
/proc/change_global_pollution(amount)
	global_pollution += amount

/// Sets the global pollution level to amount.
/proc/set_global_pollution(amount)
	global_pollution = amount

/// Returns the global pollution level.
/proc/get_global_pollution()
	return global_pollution

/// Switches the world to the given weather if the map allows it, unless it is already active and bypass_same_weather_check is unset.
/proc/change_weather(_weather = WEATHER_NONE, var/bypass_same_weather_check = FALSE)
#ifdef CIV13_ZONE_PERSISTENCE
	if(persistence_area_registry_blocked()) return FALSE
#endif

	if (_weather == null)
		return

	if (weather == _weather && !bypass_same_weather_check)
		return

	if (map && !(_weather in map.valid_weather_types) && _weather != WEATHER_NONE)
		return

//	var/old_weather = weather
	switch (_weather)
		if (WEATHER_NONE) weather = WEATHER_NONE
		if (WEATHER_EXTREME) weather = WEATHER_EXTREME
		if (WEATHER_WET) weather = WEATHER_WET
		if (WEATHER_SMOG) weather = WEATHER_SMOG
		else weather = WEATHER_NONE

	environment_weather_revision++
	weather_sample_time = -1 // the per-tile answer may be a tick old (weather_systems.dm)
	sync_all_weather_planes()
	if (environment_weather_running)
		return
	environment_weather_running = TRUE
	try
		while (TRUE)
			var/revision = environment_weather_revision
			var/work = 0
			var/any_visible = FALSE
#ifdef CIV13_ZONE_PERSISTENCE
			var/datum/persistence_area_registry_epoch/registry_epoch = persistence_area_epoch
#endif
			for (var/area/caribbean/A in area_list)
#ifdef CIV13_ZONE_PERSISTENCE
				if(persistence_area_registry_blocked()) throw EXCEPTION("Weather registry became unavailable during load")
#endif
				if (apply_area_weather(A))
					any_visible = TRUE
				if (environment_sweep_pause(++work))
					work = 0
#ifdef CIV13_ZONE_PERSISTENCE
					require_persistence_area_snapshot(registry_epoch)
#endif
					if (revision != environment_weather_revision)
						break
			if (any_visible)
				sync_all_weather_planes(TRUE)
			else if (revision == environment_weather_revision)
				sync_all_weather_planes()
			if (revision == environment_weather_revision)
				break
	catch (var/exception/E)
		environment_weather_running = FALSE
		throw E
	environment_weather_running = FALSE

// What a climate makes of a weather class in the current season: the look
// (a precipitation icon state or ""), the local class and its intensity.
// Zone weather and moving weather systems both read this one table.
/// Returns the area icon state, weather and intensity for the climate at the given weather.
/proc/climate_weather_state(climate, weather, weather_intensity)
	var/look = ""
	var/local = WEATHER_NONE
	var/strength = weather_intensity
	switch (climate)
		if ("tundra")
			switch (season)
				if ("Wet Season", "WINTER", "FALL", "SPRING")
					switch (weather)
						if (WEATHER_EXTREME)
							look = "snow_storm"
							local = WEATHER_EXTREME
							strength = weather_intensity
						if (WEATHER_WET)
							look = "snow2"
							local = WEATHER_WET
							strength = weather_intensity
						else
							look = ""
							local = WEATHER_NONE
							strength = weather_intensity
				if ("Dry Season", "SUMMER")
					switch (weather)
						if (WEATHER_EXTREME)
							look = "snow1"
							local = WEATHER_WET
							strength = weather_intensity
						if (WEATHER_WET)
							look = "snow2"
							local = WEATHER_WET
							strength = weather_intensity
						else
							look = ""
							local = WEATHER_NONE
							strength = weather_intensity

		if ("taiga")
			switch (season)
				if ("Wet Season", "WINTER", "FALL")
					switch (weather)
						if (WEATHER_EXTREME)
							look = "snow_storm"
							local = WEATHER_EXTREME
							strength = weather_intensity
						if (WEATHER_WET)
							look = "snow2"
							local = WEATHER_WET
							strength = weather_intensity
						else
							look = ""
							local = WEATHER_NONE
							strength = weather_intensity
				// Northern forest gets most of its rain in the warm half of the year.
				if ("SPRING")
					switch (weather)
						if (WEATHER_EXTREME)
							look = "snow2"
							local = WEATHER_WET
							strength = weather_intensity
						if (WEATHER_WET)
							look = "snow2"
							local = WEATHER_WET
							strength = weather_intensity
						else
							look = ""
							local = WEATHER_NONE
							strength = weather_intensity
				if ("SUMMER")
					switch (weather)
						if (WEATHER_EXTREME)
							look = "rain3"
							local = WEATHER_WET
							strength = weather_intensity
						if (WEATHER_WET)
							look = "rain2"
							local = WEATHER_WET
							strength = weather_intensity
						else
							look = ""
							local = WEATHER_NONE
							strength = weather_intensity
				if ("Dry Season")
					switch (weather)
						if (WEATHER_EXTREME)
							look = "snow1"
							local = WEATHER_WET
							strength = weather_intensity
						if (WEATHER_WET)
							look = ""
							local = WEATHER_NONE
							strength = weather_intensity
						else
							look = ""
							local = WEATHER_NONE
							strength = weather_intensity

		if ("jungle")
			switch (season)
				// Tropical rain follows the high sun: summer and fall are the wet half.
				if ("Wet Season", "SUMMER", "FALL")
					switch (weather)
						if (WEATHER_EXTREME)
							look = "monsoon"
							local = WEATHER_EXTREME
							strength = weather_intensity
						if (WEATHER_WET)
							look = "rain3"
							local = WEATHER_WET
							strength = weather_intensity
						else
							look = ""
							local = weather
							strength = weather_intensity
				if ("Dry Season", "WINTER", "SPRING")
					switch (weather)
						if (WEATHER_EXTREME)
							look = "rain2"
							local = WEATHER_WET
							strength = weather_intensity
						if (WEATHER_WET)
							look = "rain1"
							local = WEATHER_WET
							strength = weather_intensity
						else
							look = ""
							local = weather
							strength = weather_intensity

		if ("savanna")
			switch (season)
				if ("Wet Season", "SUMMER", "FALL")
					switch (weather)
						if (WEATHER_EXTREME)
							look = "rain3"
							local = WEATHER_EXTREME
							strength = 3
						if (WEATHER_WET)
							look = "rain2"
							local = WEATHER_WET
							strength = 2
						else
							look = ""
							local = weather
							strength = weather_intensity
				if ("Dry Season", "WINTER", "SPRING")
					switch (weather)
						if (WEATHER_EXTREME)
							look = ""
							local = WEATHER_NONE
							strength = weather_intensity
						if (WEATHER_WET)
							look = ""
							local = WEATHER_NONE
							strength = weather_intensity
						else
							look = ""
							local = weather
							strength = weather_intensity

		if ("desert")
			if (barren_world())
				if (weather == WEATHER_EXTREME)
					look = "sandstorm"
					local = WEATHER_EXTREME
					strength = weather_intensity
				else
					look = ""
					local = WEATHER_NONE
					strength = weather_intensity
			else switch (season)
				if ("Dry Season", "SUMMER", "FALL")
					switch (weather)
						if (WEATHER_EXTREME)
							look = "sandstorm"
							local = WEATHER_EXTREME
							strength = weather_intensity
						if (WEATHER_WET)
							look = ""
							local = WEATHER_NONE
							strength = weather_intensity
						else
							look = ""
							local = weather
							strength = weather_intensity
				if ("Wet Season", "WINTER", "SPRING")
					switch (weather)
						if (WEATHER_EXTREME)
							look = ""
							local = WEATHER_NONE
							strength = weather_intensity
						if (WEATHER_WET)
							look = "rain1"
							local = WEATHER_WET
							strength = weather_intensity
						else
							look = ""
							local = weather
							strength = weather_intensity

		if ("sea")
			switch (season)
				if ("Wet Season", "WINTER", "FALL")
					switch (weather)
						if (WEATHER_EXTREME)
							look = "monsoon"
							local = WEATHER_EXTREME
							strength = weather_intensity
						if (WEATHER_WET)
							look = "rain1"
							local = WEATHER_WET
							strength = weather_intensity
						else
							look = ""
							local = weather
							strength = weather_intensity
				if ("Dry Season", "SUMMER", "SPRING")
					switch (weather)
						if (WEATHER_EXTREME)
							look = "rain2"
							local = WEATHER_WET
							strength = weather_intensity
						if (WEATHER_WET)
							look = "rain2"
							local = WEATHER_WET
							strength = weather_intensity
						else
							look = ""
							local = weather
							strength = weather_intensity
		if ("semiarid")
			switch (season)
				if ("Wet Season", "WINTER", "FALL")
					switch (weather)
						if (WEATHER_EXTREME)
							look = "rain3"
							local = WEATHER_WET
							strength = 3
						if (WEATHER_WET)
							look = "rain1"
							local = WEATHER_WET
							strength = weather_intensity
						else
							look = ""
							local = weather
							strength = weather_intensity
				if ("Dry Season", "SUMMER", "SPRING")
					switch (weather)
						if (WEATHER_EXTREME)
							look = ""
							local = WEATHER_NONE
							strength = weather_intensity
						if (WEATHER_WET)
							look = "rain1"
							local = WEATHER_WET
							strength = 1
						else
							look = ""
							local = weather
							strength = weather_intensity
		if ("temperate")
			switch (season)
				if ("Wet Season", "WINTER")
					switch (weather)
						if (WEATHER_EXTREME)
							look = "snow_storm"
							local = WEATHER_EXTREME
							strength = weather_intensity
						if (WEATHER_WET)
							look = "snow2"
							local = WEATHER_WET
							strength = weather_intensity
						else
							look = ""
							local = WEATHER_NONE
							strength = weather_intensity
				// Temperate summers rain too, in showers and summer storms.
				if ("Dry Season", "FALL", "SPRING", "SUMMER")
					switch (weather)
						if (WEATHER_EXTREME)
							look = "rain2"
							local = WEATHER_WET
							strength = weather_intensity
						if (WEATHER_WET)
							look = "rain2"
							local = WEATHER_WET
							strength = weather_intensity
						else
							look = ""
							local = WEATHER_NONE
							strength = weather_intensity
		else
			look = ""
			local = WEATHER_NONE
			strength = weather_intensity
	return list(look, local, strength)

/// Updates an outdoor area A to show the current weather for its climate.
/proc/apply_area_weather(var/area/caribbean/A)
#ifdef CIV13_ZONE_PERSISTENCE
	if(persistence_area_registry_blocked()) return
#endif
	if (!istype(A) || A.location != AREA_OUTSIDE)
		return
	var/list/state = climate_weather_state(A.climate, weather, weather_intensity)
	A.icon_state = state[1]
	A.weather = state[2]
	A.weather_intensity = state[3]
	/*
	if (global_pollution >= 2000)
		if (map.nomads || map.civilizations )
			A.icon_state = "fog"
			A.weather = WEATHER_SMOG
	*/
	if (global_radiation >= 300)
		A.icon_state = "rad_[A.icon_state]"
	return A.icon_state ? TRUE : FALSE
/*
	if (old_weather != weather)
		announce_weather_change(old_weather, weather)
*/
/// Returns TRUE if the given area icon_state represents precipitation
/// (rain, snow, monsoon) that would soak an MDF wand.
/proc/is_wet_weather_icon(var/icon_state_str)
	if (copytext(icon_state_str, 1, 5) == "rad_")
		icon_state_str = copytext(icon_state_str, 5)
	switch (icon_state_str)
		if ("rain", "rain1", "rain2", "rain3", "monsoon", "snow1", "snow2", "snow_storm")
			return TRUE
	return FALSE

/// Randomly raises or lowers the current weather intensity and reapplies the weather.
/proc/modify_weather_somehow()
	if (map && !map.weather_policy_valid())
		return
	if (weather == WEATHER_NONE)
		return

	if (prob(66) && weather_intensity < 3.0)
		++weather_intensity
	else if (weather_intensity > 1.0)
		--weather_intensity
	change_weather(weather, TRUE)

/// Picks a new weather for the current season and applies it.
/proc/change_weather_somehow()

	var/list/possibilities = list(WEATHER_NONE)

	switch (season)
		if ("WINTER")
			possibilities = list(WEATHER_EXTREME, WEATHER_WET, WEATHER_NONE)
		if ("SPRING")
			possibilities = list(WEATHER_WET, WEATHER_NONE, WEATHER_EXTREME)
		if ("Wet Season")
			if (map.ID == MAP_NOMADS_DESERT)
				possibilities = list(WEATHER_WET,WEATHER_NONE)
			else
				possibilities = list(WEATHER_WET,WEATHER_NONE, WEATHER_EXTREME)
		if ("Dry Season")
			possibilities = list(WEATHER_NONE,WEATHER_EXTREME)
		if ("SUMMER")
			possibilities = list(WEATHER_NONE,WEATHER_WET)
		if ("FALL")
			possibilities = list(WEATHER_WET,WEATHER_NONE)
	// In the tropics the worst storms come in the other half of the year (weather_shared.dm).
	if (map && weather_in_tropics(map.sun_latitude) && weather_stormy_season(map.sun_latitude, season))
		possibilities = list(WEATHER_WET, WEATHER_NONE, WEATHER_EXTREME)
	/*
	if (map)
		if (global_pollution >= 2000)
			if (map.nomads || map.civilizations )
				possibilities += WEATHER_SMOG
	*/
	if (map)
		possibilities = map.weather_policy_choices(possibilities)
	if (possibilities && possibilities.len)
		weather_roll(pick(possibilities))

/// Returns the local temperature at A, based on its area, climate and time.
/proc/get_temp(var/atom/A) //gets the local (area-based) temperature
	var/loc_temp = 20
	if (!A)
		return loc_temp
	var/area/mob_area = get_area(A)

	if (!mob_area)
		return loc_temp

	var/heated = vehicle_heater_temperature(A)
	if (!isnull(heated))
		return heated

	// Underground the earth holds a steady cool temperature: no weather
	// reaches it, and the season only moves it a little. On an earth storey
	// it holds the land's average year (cool_cellars.dm).
	if (turf_in_cool_cellar(A))
		loc_temp = climate_air_temperature(A, mob_area)
		loc_temp = cool_cellar_temperature(loc_temp, A)
		var/datum/building_room/cellar_room = building_room_at(get_turf(A))
		// Earth tubes and heat pumps on this storey (ground_heat.dm).
		loc_temp = ground_heat_room_temperature(cellar_room, loc_temp, mob_area.climate, storey_of_own(A))
		// Vent grilles fed by air units (hvac_ducts.dm).
		loc_temp = hvac_room_temperature(cellar_room, loc_temp, storey_of_own(A))
		// Electric heaters and air conditioners (room_climate.dm).
		loc_temp = room_climate_temperature(cellar_room, loc_temp, storey_of_own(A))
		var/mob/living/human/cellar_human = A
		var/cellar_flue = istype(cellar_human) ? cellar_human.life_flue_heat() : nearby_flue_heat(A)
		var/cellar_heat = max(cellar_room?.heat_on_storey(storey_of(A)) || 0, clamp(cellar_flue / 4, 0, 1))
		if (cellar_heat > 0 && loc_temp < 22)
			loc_temp = round(loc_temp + (22 - loc_temp) * cellar_heat)
		if (istype(cellar_human) ? cellar_human.life_nearby_heat() : nearby_heat_source(A))
			loc_temp = max(loc_temp, 22)
		return loc_temp

	// The weather on this tile: a storm overhead or pinned zone weather.
	var/local_weather = weather_at(A)
	// The air over the land, with its fronts, storms and heat (climate_normals.dm).
	loc_temp = outdoor_air_temperature(A, mob_area)
	// High ground is colder: hills from the terrain height file, plus any
	// authored geographic elevation (elevation_climate.dm).
	loc_temp -= elevation_temperature_drop(A)
	loc_temp = round(loc_temp)

	// A roofed room holds warmth by how well its walls, doors and windows
	// insulate it (building_insulation.dm); a bare roof only breaks the wind.
	var/datum/building_room/room = null
	if ((mob_area.location == AREA_INSIDE && !storey_rooftop_sky(A)) || storey_covered(A)) // storey_sky.dm: up on the roof is out of the room
		room = building_room_at(get_turf(A))
		// Heavy walls take the edge off the day and night swing (building_insulation.dm).
		if (room)
			loc_temp = round(loc_temp - building_room_mass_offset(room, A, mob_area))
		var/shelter = room ? room.moderation() : 5
		if (loc_temp > 22)
			loc_temp = (max(22,loc_temp-shelter))
		else if (loc_temp < 10)
			loc_temp = (min(10,loc_temp+shelter))
		if ((!room || room.draughty) && local_weather == WEATHER_EXTREME && season == SEASON_WINTER && (mob_area.climate == "temperate" || mob_area.climate == "taiga" || mob_area.climate == "tundra"))
			loc_temp = min(loc_temp, -10)
		if (loc_temp < 19 && map && map.ID == MAP_ANTARCTICA)
			for (var/obj/structure/oven/big/FN in range(5, A))
				if (FN.on && storey_heat_reaches(FN, A, 5))
					if (loc_temp < 19)
						loc_temp = 19
						break
		// Earth tubes and heat pumps even the room out (ground_heat.dm).
		loc_temp = ground_heat_room_temperature(room, loc_temp, mob_area.climate)
		// Vent grilles fed by air units (hvac_ducts.dm).
		loc_temp = hvac_room_temperature(room, loc_temp, storey_of_own(A))
		// Electric heaters and air conditioners (room_climate.dm).
		loc_temp = room_climate_temperature(room, loc_temp, storey_of_own(A))
	if (loc_temp < 22)
		// A fire in the room warms it as far as the room can hold the heat.
		// A human asks every Life tick; it remembers the answer for its tile and floor for 3 seconds.
		var/mob/living/human/H = A
		var/flue_heat = istype(H) ? H.life_flue_heat() : nearby_flue_heat(A)
		var/room_heat = max(room?.heat_on_storey(storey_of(A)) || 0, clamp(flue_heat / 4, 0, 1))
		if (room_heat > 0)
			loc_temp = round(loc_temp + (22 - loc_temp) * room_heat)
		if (istype(H) ? H.life_nearby_heat() : nearby_heat_source(A))
			loc_temp = 22

	return loc_temp

/// Returns the active carrier whose relative decks bound heat, or null for land.
/proc/storey_heat_carrier(atom/A)
	var/atom/movable/M = A
	return istype(M) && M.aloft_in && aloft_aboard(M) ? M.aloft_in : null

/// Returns whether a source and recipient share a floor or nearby open air path.
/proc/storey_heat_reaches(atom/source, atom/target, radius)
	var/turf/from_turf = get_turf(source)
	var/turf/to_turf = get_turf(target)
	if (!from_turf || !to_turf || from_turf.z != to_turf.z)
		return FALSE
	var/datum/carrier = storey_heat_carrier(source)
	if (carrier != storey_heat_carrier(target))
		return FALSE
	var/source_storey = storey_of_own(source)
	var/target_storey = storey_of_own(target)
	var/lower = min(source_storey, target_storey)
	var/upper = max(source_storey, target_storey)
	if (upper == lower)
		return TRUE
	if (upper - lower > radius)
		return FALSE
	// An open column at a different tile is not a path through the target's floor.
	if (to_turf == from_turf && storey_heat_column_open(from_turf, lower, upper, carrier))
		return TRUE
	for (var/obj/structure/loft_stairs/S in range(radius, from_turf))
		if (QDELETED(S) || min(S.from_storey, S.storey) != lower || max(S.from_storey, S.storey) != upper || storey_heat_carrier(S) != carrier || (S.watertight && S.lid_shut) || storey_trapdoor_lid_refusal(S, TRUE))
			continue
		var/turf/top = S.top_turf()
		if (!top || get_dist(to_turf, get_turf(S)) > radius || get_dist(to_turf, top) > radius)
			continue
		for (var/obj/structure/loft/L in top)
			if (!QDELETED(L) && L.storey == S.storey && storey_heat_carrier(L) == carrier)
				return TRUE
	return FALSE

/// Returns whether the vertical air path is open and not covered by a hatch.
/proc/storey_heat_column_open(turf/T, lower, upper, datum/carrier)
	for (var/obj/structure/loft/L in T)
		if (QDELETED(L) || storey_heat_carrier(L) != carrier)
			continue
		// At/below ground, the cellar's own ceiling separates it from the floor above.
		var/below = L.storey < 0 ? L.storey : L.storey - 1
		if (L.storey && below >= lower && below < upper)
			return FALSE
	for (var/obj/structure/loft_stairs/S in T) // any storey: the stairs' storeys are checked in the loop
		if (!QDELETED(S) && max(S.from_storey, S.storey) > lower && min(S.from_storey, S.storey) < upper && storey_heat_carrier(S) == carrier && ((S.watertight && S.lid_shut) || storey_trapdoor_lid_refusal(S, TRUE)))
			return FALSE
	return TRUE

// A lit brazier or heat source within 2 tiles, or a lit fireplace or running engine next to A.
/// Returns TRUE when a lit heat source such as a brazier or fireplace is near A.
/proc/nearby_heat_source(var/atom/A)
	for (var/obj/structure/brazier/BR in range(2, A))
		if (BR.on && storey_heat_reaches(BR, A, 2))
			return TRUE
	for (var/obj/structure/heatsource/HS in range(2, A))
		if (HS.on && storey_heat_reaches(HS, A, 2))
			return TRUE
	for (var/obj/structure/oven/fireplace/FP in range(1, A))
		if (FP.on && storey_heat_reaches(FP, A, 1))
			return TRUE
	for (var/obj/structure/engine/EN in range(1, A))
		if (EN.on && storey_heat_reaches(EN, A, 1))
			return TRUE
	// A powered smart heater (smart_home_sensors.dm).
	return smart_heater_near(A)

// The seven range scans behind get_temp() and near_drying_fire() were a tenth of
// every human Life tick. A human standing on one tile repeats them every 3 seconds
// instead of every second; stepping onto another tile scans again at once.
#define LIFE_HEAT_SCAN_INTERVAL 30
/mob/living/human/var/tmp/turf/life_heat_scan_turf = null
/mob/living/human/var/tmp/life_heat_scan_storey = 0
/mob/living/human/var/tmp/datum/weakref/life_heat_scan_carrier
/mob/living/human/var/tmp/life_heat_scan_until = 0
/mob/living/human/var/tmp/life_heat_scan_warm = null
/mob/living/human/var/tmp/life_heat_scan_drying = null
/mob/living/human/var/tmp/life_heat_scan_flue = null

/// Refreshes the cached heat scan if the human moved or it expired. Returns FALSE when not on a turf.
/mob/living/human/proc/life_heat_scan_current()
	var/turf/T = loc
	if (!isturf(T))
		return FALSE
	var/storey = storey_of_own(src)
	var/datum/carrier = storey_heat_carrier(src)
	if (T != life_heat_scan_turf || storey != life_heat_scan_storey || carrier != life_heat_scan_carrier?.resolve() || world.time >= life_heat_scan_until)
		life_heat_scan_turf = T
		life_heat_scan_storey = storey
		life_heat_scan_carrier = carrier ? WEAKREF(carrier) : null
		life_heat_scan_until = world.time + LIFE_HEAT_SCAN_INTERVAL
		life_heat_scan_warm = null
		life_heat_scan_drying = null
		life_heat_scan_flue = null
	return TRUE

/// Returns TRUE when a heat source is near this human, using the cached heat scan.
/mob/living/human/proc/life_nearby_heat()
	if (!life_heat_scan_current())
		return nearby_heat_source(src)
	if (isnull(life_heat_scan_warm))
		life_heat_scan_warm = nearby_heat_source(src)
	return life_heat_scan_warm

/// Returns TRUE when this human is near a fire that dries things, using the cached heat scan.
/mob/living/human/proc/life_near_drying_fire()
	if (!life_heat_scan_current())
		return near_drying_fire(src)
	if (isnull(life_heat_scan_drying))
		life_heat_scan_drying = near_drying_fire(src)
	return life_heat_scan_drying
/// Returns the heat from a nearby flue without treating it as direct fire.
/mob/living/human/proc/life_flue_heat()
	if (!life_heat_scan_current())
		return nearby_flue_heat(src)
	if (isnull(life_heat_scan_flue))
		life_heat_scan_flue = nearby_flue_heat(src)
	return life_heat_scan_flue
#undef LIFE_HEAT_SCAN_INTERVAL
