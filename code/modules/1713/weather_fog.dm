// Fog, mist, dew and frost (docs/weather-fog.md).
//
// Every air cell (weather_air.dm) carries a fog density from 0 to 1:
// - radiation fog: on a clear, calm night the ground cools the air to its dew
//   point; it settles thickest in valleys and lingers into the morning;
// - sea fog: moist air over the water and along the shore, by day or night,
//   while the wind stays light;
// - the sun burns it off by midday, a wind above WEATHER_FOG_WIND_CLEAR m/s
//   blows it away, and rain washes it out.
// Mist is fog of WEATHER_FOG_MIST or more; fog proper is WEATHER_FOG_THICK or
// more. Outdoors it hazes a player's view to about 10 tiles in mist and 5 in
// fog (weather_fog_view_step), takes from a lookout's range at sea
// (sea_weather.dm) and is something a naturalist can record.
//
// On a clear, calm night the ground also cools below the air: dew forms on it,
// or frost when it is near freezing (weather_dew_at, weather_frost_at).

#define WEATHER_FOG_MIST 0.3
#define WEATHER_FOG_THICK 0.65
#define WEATHER_FOG_WIND_CALM 1 // m/s: below this, fog is at its thickest
#define WEATHER_FOG_WIND_LIGHT 4 // m/s: radiation fog needs less wind than this
#define WEATHER_FOG_WIND_CLEAR 7 // m/s: any fog is blown away
#define WEATHER_FOG_GROW 0.1 // share of the gap closed each tick as fog thickens
#define WEATHER_FOG_LIFT 0.2 // and as it clears
#define WEATHER_FOG_SLICE 128 // cells processed per CHECK_TICK slice

/datum/weather_air_grid
	var/list/fog = list() // per cell, 0 to 1
	var/fog_settle_cursor = 1

/// Sizes the fog array to zero defaults so early readers never hit nulls.
/datum/weather_air_grid/proc/init_fog_arrays()
	var/count = cols * rows
	fog.len = count
	fog_settle_cursor = 1
	for (var/i = 1, i <= count, i++)
		fog[i] = 0

// TRUE in the dark hours, when the ground cools under a clear sky.
/// Returns TRUE during the night and early morning hours.
/proc/weather_fog_night()
	return time_of_day == "Night" || time_of_day == "Dark Night" || time_of_day == "Early Morning"

// The fog a cell calls for now, 0 to 1.
/// Returns the fog amount grid cell i is heading toward, from air spread, wind, cloud and time of day.
/datum/weather_air_grid/proc/fog_target(i)
	var/called = divine_fog_at(((i - 1) % cols + 0.5) * weather_map_maxx() / cols, (round((i - 1) / cols) + 0.5) * weather_map_maxy() / rows) // divine_domains.dm
	if (called)
		return called
	var/spread = temp[i] - dew[i]
	var/wind = sqrt(wind_x[i] * wind_x[i] + wind_y[i] * wind_y[i])
	if (wind >= WEATHER_FOG_WIND_CLEAR || cloud[i] >= 0.8)
		return 0
	var/midday = time_of_day == "Midday" || time_of_day == "Afternoon"
	. = 0
	// Radiation fog: clear and calm, within two degrees of saturation.
	var/sun = weather_fog_night() ? 1 : (time_of_day == "Morning" ? 0.7 : 0)
	if (sun && cloud[i] < 0.4 && wind < WEATHER_FOG_WIND_LIGHT && spread <= 2)
		var/calm = clamp((WEATHER_FOG_WIND_LIGHT - wind) / (WEATHER_FOG_WIND_LIGHT - WEATHER_FOG_WIND_CALM), 0, 1)
		var/valley = has_heights && rise.len == temp.len && rise[i] <= -1 ? 0.25 : 0
		. = clamp((1 - spread / 2) * calm + valley, 0, 1) * sun
	// Sea fog: near-saturated air over the water or on the shore.
	if ((water[i] || shore_x[i] || shore_y[i]) && spread <= 1)
		var/sea = clamp(1 - spread, 0, 1) * clamp((WEATHER_FOG_WIND_CLEAR - wind) / 3, 0, 1)
		if (!water[i])
			sea *= 0.6
		if (midday)
			sea *= 0.5
		. = max(., sea)
	// Rain washes it out.
	. *= 1 - clamp(cloud[i] - 0.4, 0, 0.4) / 0.4

// Each weather tick, after the wind (weather_air.dm settle()).
/// Moves every cell's fog toward its target, or straight to it when snap is set.
/datum/weather_air_grid/proc/settle_fog(snap = FALSE)
	var/count = cols * rows
	if (fog.len != count)
		init_fog_arrays()
	if (wind_x.len != count)
		return
	if (snap || fog_settle_cursor < 1 || fog_settle_cursor > count)
		fog_settle_cursor = 1
	var/done_in_slice = 0
	while (fog_settle_cursor <= count)
		var/i = fog_settle_cursor++
		var/target = fog_target(i)
		if (snap)
			fog[i] = target
		else
			fog[i] += (target - fog[i]) * (target > fog[i] ? WEATHER_FOG_GROW : WEATHER_FOG_LIFT)
			if (fog[i] < 0.01)
				fog[i] = 0
		if (++done_in_slice >= WEATHER_FOG_SLICE && fog_settle_cursor <= count)
			done_in_slice = 0
			CHECK_TICK
	fog_settle_cursor = 1

// ---- per-tile readers ----------------------------------------

#ifdef CORE_HAS_ENV_WEATHER
/// Computes outdoor fog density from 0 to 1 from an active core weather field grid at T.
/proc/weather_env_fog_at(datum/env_field_grid/EG, turf/T)
	var/tx = sparse_atlas_world_x(T)
	var/ty = sparse_atlas_world_y(T)
	var/called = divine_fog_at(tx, ty)
	if (called)
		return clamp(called, 0, 1)
	var/midday = time_of_day == "Midday" || time_of_day == "Afternoon"
	var/sun = weather_fog_night() ? 1 : (time_of_day == "Morning" ? 0.7 : 0)
#ifdef CORE_HAS_FOG_VIEW
	return EG.fog_at(tx, ty, sun, midday)
#else
	var/t = EG.temp_at(tx, ty)
	var/d = EG.bilinear(EG.dew_c, tx, ty)
	var/c = clamp(EG.bilinear(EG.cloud, tx, ty), 0, 1)
	var/wx = EG.bilinear(EG.wind_x, tx, ty)
	var/wy = EG.bilinear(EG.wind_y, tx, ty)
	var/wind = sqrt(wx * wx + wy * wy)
	if (wind >= WEATHER_FOG_WIND_CLEAR || c >= 0.8)
		return 0
	var/spread = t - d
	. = 0
	if (sun && c < 0.4 && wind < WEATHER_FOG_WIND_LIGHT && spread <= 2)
		var/calm = clamp((WEATHER_FOG_WIND_LIGHT - wind) / (WEATHER_FOG_WIND_LIGHT - WEATHER_FOG_WIND_CALM), 0, 1)
		. = clamp((1 - spread / 2) * calm, 0, 1) * sun
	var/wf = clamp(EG.bilinear(EG.water_frac, tx, ty), 0, 1)
	if (wf > 0.2 && spread <= 1)
		var/sea = clamp(1 - spread, 0, 1) * clamp((WEATHER_FOG_WIND_CLEAR - wind) / 3, 0, 1)
		if (wf < 0.5)
			sea *= 0.6
		if (midday)
			sea *= 0.5
		. = max(., sea)
	. *= 1 - clamp(c - 0.4, 0, 0.4) / 0.4
	return clamp(., 0, 1)
#endif
#endif

// Fog density 0 to 1 over A, outdoors; 0 under a roof or with no air grid.
/// Returns the fog amount from 0 to 1 at A, or 0 indoors.
/proc/weather_fog_at(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return 0
	var/area/place = T.loc
	if (!istype(place) || place.location != AREA_OUTSIDE)
		return 0
#ifdef CORE_HAS_ENV_WEATHER
	var/datum/env_field_grid/EG = env_weather_grid_for(T.z, FALSE)
	if (EG && EG.survey_done)
		return weather_env_fog_at(EG, T)
#endif
	if (!weather_air || weather_air.fog.len != weather_air.cols * weather_air.rows)
		return 0
	return clamp(weather_air.value_at(weather_air.fog, sparse_atlas_world_x(T), sparse_atlas_world_y(T)), 0, 1)

// "fog", "mist" or "" over A.
/// Returns fog, mist or empty text for the fog thickness at A.
/proc/weather_fog_level(atom/A)
	var/f = weather_fog_at(A)
	if (f >= WEATHER_FOG_THICK)
		return "fog"
	if (f >= WEATHER_FOG_MIST)
		return "mist"
	return ""

// TRUE when the open ground at A is cooling under a clear, calm night sky:
// the time dew or frost forms.
/// Returns TRUE when T is outdoors on a clear, calm cold night or morning, so the ground can chill.
/proc/weather_ground_chill(turf/T)
	if (!T)
		return FALSE
	var/area/place = T.loc
	if (!istype(place) || place.location != AREA_OUTSIDE)
		return FALSE
	if (!weather_fog_night() && time_of_day != "Morning")
		return FALSE
	var/tx = sparse_atlas_world_x(T)
	var/ty = sparse_atlas_world_y(T)
	if (weather_storm_count && weather_storm_strength(tx, ty) >= WEATHER_BAND_LIGHT)
		return FALSE
	var/cloud_val = null
#ifdef CORE_HAS_ENV_WEATHER
	var/datum/env_field_grid/EG = env_weather_grid_for(T.z, FALSE)
	if (EG && EG.survey_done)
		cloud_val = clamp(EG.bilinear(EG.cloud, tx, ty), 0, 1)
#endif
	if (isnull(cloud_val))
		if (!weather_air)
			return FALSE
		var/datum/weather_air_grid/G = weather_air
		cloud_val = G.value_at(G.cloud, tx, ty)
	if (cloud_val >= 0.5)
		return FALSE
	var/list/v = weather_wind_vector_at(T)
	return v[1] * v[1] + v[2] * v[2] < WEATHER_FOG_WIND_LIGHT * WEATHER_FOG_WIND_LIGHT

// TRUE when dew lies on the open ground at A: a clear, calm night with the
// air within three degrees of its dew point, above freezing.
/// Returns TRUE when dew forms at A, on chilled ground close to the dew point.
/proc/weather_dew_at(atom/A)
	var/turf/T = get_turf(A)
	if (!weather_ground_chill(T))
		return FALSE
	var/temp = weather_precip_temp(T)
	if (isnull(temp) || temp <= 1)
		return FALSE
	var/tx = sparse_atlas_world_x(T)
	var/ty = sparse_atlas_world_y(T)
#ifdef CORE_HAS_ENV_WEATHER
	var/datum/env_field_grid/EG = env_weather_grid_for(T.z, FALSE)
	if (EG && EG.survey_done)
		return temp - EG.bilinear(EG.dew_c, tx, ty) <= 3
#endif
	var/datum/weather_air_grid/G = weather_air
	return temp - G.value_at(G.dew, tx, ty) <= 3

// TRUE when frost whitens the open ground at A: a clear, calm night with the
// air at 2 C or below (the ground is colder than the air above it).
/// Returns TRUE when frost forms at A, on chilled ground at or below freezing.
/proc/weather_frost_at(atom/A)
	var/turf/T = get_turf(A)
	if (!weather_ground_chill(T))
		return FALSE
	var/temp = weather_precip_temp(T)
	return !isnull(temp) && temp <= 1

// ---- the view in fog -----------------------------------------

/obj/screen/weather_fog
	name = "fog"
	icon = 'icons/effects/weather_fog.dmi'
	icon_state = "fog_view"
	// The 128 px picture centred on the player's tile, scale times as large:
	// fog covers 20 tiles each way. Under chat text and the HUD.
	screen_loc = "CENTER:-48,CENTER:-48"
	plane = CHAT_PLANE
	layer = -1
	mouse_opacity = 0
	alpha = 0
	should_save = FALSE
	var/scale = 10
	var/on_screen = FALSE

/obj/screen/weather_fog/New()
	..()
	transform = matrix(scale, 0, 0, 0, scale, 0)

// Mist starts nearer, so it shows inside a small view: haze from about 5 tiles.
/obj/screen/weather_fog/mist
	name = "mist"
	icon_state = "mist_view"
	scale = 6

/client/var/tmp/obj/screen/weather_fog/weather_fog_view // owned
/client/var/tmp/obj/screen/weather_fog/mist/weather_mist_view // owned

// The haze tinted for the light: silvery-blue by day, cool slate-lavender at dusk and night
// so drifting mist and volumetric light beams stay clearly legible.
/// Returns the colour tint for fog at the current time of day.
/proc/weather_fog_tint()
	switch (time_of_day)
		if ("Dark Night")
			return "#4e566e"
		if ("Night")
			return "#6c748c"
		if ("Evening")
			return "#9298ac"
		if ("Early Morning")
			return "#aeb6c8"
	return "#dce2ec"

/// Returns the active carried/worn light beam descriptor for mob M in fog, or null.
/proc/weather_fog_light_beam(mob/M)
	if (!isliving(M))
		return null
	var/obj/item/flashlight/best = null
	var/best_directional = FALSE
	var/best_score = 0
	var/list/candidates = null
	if (ishuman(M))
		var/mob/living/human/H = M
		candidates = list(H.l_hand, H.r_hand, H.head, H.wear_suit, H.belt)
	else
		candidates = M.contents
	for (var/obj/item/flashlight/F in candidates)
		if (!F || !F.on)
			continue
		var/is_dir = !F.open_flame && !istype(F, /obj/item/flashlight/lantern) && !istype(F, /obj/item/flashlight/flare)
		var/score = max(1, F.brightness_on) + (is_dir ? 10 : 0)
		if (score > best_score)
			best = F
			best_directional = is_dir
			best_score = score
	if (!best)
		return null
	var/beam_color = best.light_color ? best.light_color : (best_directional ? "#dff6f0" : "#ffdfb4")
	var/beam_range = clamp(best.brightness_on + (best_directional ? 2 : 0), 3, 11)
	var/beam_power = clamp(best.brightness_on / 5, 0.5, 1.3)
	return list(
		"dir" = M.dir,
		"power" = beam_power,
		"range" = beam_range,
		"color" = beam_color,
		"directional" = best_directional,
	)

// Alphas for list(mist, fog) at a fog density.
/// Returns the alpha values for the fog and mist view overlays at fog amount f.
/proc/weather_fog_view_alphas(f)
#ifdef CORE_HAS_FOG_VIEW
	var/list/a = fog_view_layer_alphas(f)
	return list(a["mist"], a["fog"])
#else
	return list(round(255 * clamp((f - 0.25) / 0.2, 0, 1)), round(255 * clamp((f - 0.55) / 0.25, 0, 1)))
#endif

// Each drawing step (2 s), haze the view of everyone living out in fog or mist.
/// Updates every client's fog and mist screen overlays for the fog at their mob.
/proc/weather_fog_view_step()
#ifdef CORE_HAS_FOG_VIEW
	for (var/client/C in clients)
		fog_view_step_client(C)
#else
	var/tint = weather_fog_tint()
	for (var/client/C in clients)
		var/f = 0
		var/mob/M = C.mob
		if (isliving(M) && C.eye == M)
			f = weather_fog_at(M)
		var/mist_alpha = f > 0.25 ? round(255 * clamp((f - 0.25) / 0.2, 0, 1)) : 0
		var/fog_alpha = f > 0.55 ? round(255 * clamp((f - 0.55) / 0.25, 0, 1)) : 0
		if (!mist_alpha && !fog_alpha && (!C.weather_fog_view || (!C.weather_fog_view.on_screen && !C.weather_mist_view.on_screen && !C.weather_fog_view.alpha && !C.weather_mist_view.alpha)))
			continue
		if (!C.weather_fog_view)
			C.weather_fog_view = new
			C.weather_mist_view = new
		weather_fog_view_set(C, C.weather_mist_view, mist_alpha, tint)
		weather_fog_view_set(C, C.weather_fog_view, fog_alpha, tint)
#endif

/// Fades the fog screen overlay V in or out on client C to alpha and tint.
/proc/weather_fog_view_set(client/C, obj/screen/weather_fog/V, alpha, tint)
	if (alpha <= 0)
		if (V.alpha)
			animate(V, alpha = 0, time = 15)
		else if (V.on_screen)
			C.screen -= V
			V.on_screen = FALSE
		return
	C.screen |= V
	V.on_screen = TRUE
	if (C.free_view)
		C.free_view.text_plane_use(50) // until the drawing step after the next
	// A change of thickness fades in 1.5 s; a change of light alone over 5 s.
	if (V.alpha != alpha)
		animate(V, alpha = alpha, color = tint, time = 15)
	else if (V.color != tint)
		animate(V, color = tint, time = 50)

#undef WEATHER_FOG_MIST
#undef WEATHER_FOG_THICK
#undef WEATHER_FOG_WIND_CALM
#undef WEATHER_FOG_WIND_LIGHT
#undef WEATHER_FOG_WIND_CLEAR
#undef WEATHER_FOG_GROW
#undef WEATHER_FOG_LIFT
#undef WEATHER_FOG_SLICE
