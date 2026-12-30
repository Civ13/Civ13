#define WEATHER_SOUND_CHANNEL_WIND 779
#define WEATHER_SOUND_CHANNEL_SURF 782
#define WEATHER_AUDIO_STORM_REACH 7

/mob/living/var/last_life_tick = 0
/mob/living/var/next_weather_scan = 0
/mob/living/var/cached_near_rainy_area = FALSE
/mob/living/var/cached_rain_dist = 100

/client/var/tmp/weather_wind_sound_file = null
/client/var/tmp/weather_wind_sound_volume = 0
/client/var/tmp/weather_surf_sound_volume = 0
// A player's or agent's character is held in time while its level is saved, as its input is
// (restart_transaction.dm): Life() does not run, so hunger, thirst, the bladder and bowels,
// breathing, bleeding, sickness and healing all wait until the level's capture finishes.
/proc/persistence_life_frozen(mob/living/M)
	if (!persistence_frozen_levels.len || !M || (!M.ckey && !agent_characters[M]))
		return FALSE
	var/turf/T = get_turf(M)
	return (T && persistence_frozen_levels["[T.z]"]) ? TRUE : FALSE

// While a world save loads, restored bodies are half-built: no turf yet, and their
// organs and contents arrive field by field across many ticks. Life() on such a body
// can read a missing brain as 200 brain damage and kill it; logged-off players died
// this way when Gaia reloaded after the underground migration (2026-11-17).
// Nothing lives until the load ends.
/proc/persistence_load_holds_life()
	return persistence_active_operation && persistence_active_operation.kind == "load"

// After the load, a restored body still waits, without hunger, breathing or drowning, until the load
// hands players back (finish_player_restoration),
// so a world whose import stays unresolved does not starve logged-off players' bodies.
/proc/persistence_restore_holds_life(mob/living/M)
	if (!ishuman(M))
		return FALSE
	var/mob/living/human/H = M
	if (!H.persistence_restored)
		return FALSE
	return (!H.loc || !persistence_player_restore_ready) ? TRUE : FALSE

/mob/living/Life()

	..()

	last_life_tick = world.realtime

	if (!loc)
		return

	if (window_viewer(src))

		var/near_rainy_area = FALSE
		var/rdist = 100
		// rain and monsoon only fall under a weather system or pinned zone weather,
		// checked in O(1) via local weather and storm boxes instead of scanning turfs
		if (weather_anywhere())
			var/rain_dist = weather_rain_audio_distance()
			if (rain_dist >= 0)
				near_rainy_area = TRUE
				rdist = rain_dist

		update_rain_sound(near_rainy_area ? (100 - (rdist*2)) : 0)
		update_weather_ambient_sound()

	if (transforming)
		return

	if (stat != DEAD)

		//Breathing, if applicable
		handle_breathing()

		//Mutations and radiation
		handle_mutations_and_radiation()

		//Chemicals in the body
		handle_chemicals_in_body()

		//Blood
		handle_blood()

		//Random events (vomiting etc)
		handle_random_events()

		//Cool colour filters
		update_client_colour()

		. = TRUE

		handle_environment()

	// Only liquid water puts us out before we check fire stuff.
	if (is_liquid_water(loc))
		var/turf/floor/beach/water/W = loc
		if (!W.iscovered())
			W.Extinguish(src)

	//Check if we're on fire
	handle_fire()

	//stuff in the stomach
	handle_stomach()

	update_pulling()

	for (var/obj/item/weapon/grab/G in src)
		G.process()

	blinded = FALSE // Placing this here just show how out of place it is.
	// human/handle_regular_status_updates() needs a cleanup, as blindness should be handled in handle_disabilities()
	if (handle_regular_status_updates()) // Status & health update, are we dead or alive etc.
		handle_disabilities() // eye, ear, brain damages
		handle_status_effects() //all special effects, stunned, weakened, jitteryness, hallucination, sleeping, etc

	handle_actions()

	update_canmove()

	handle_regular_hud_updates()

/mob/living/proc/handle_breathing()
	return

/mob/living/proc/handle_mutations_and_radiation()
	return

/mob/living/proc/handle_chemicals_in_body()
	return

/mob/living/proc/handle_blood()
	return

/mob/living/proc/handle_random_events()
	return

/mob/living/proc/handle_environment()
	return

/mob/living/proc/handle_stomach()
	return

/mob/living/proc/update_pulling()
	if (pulling)
		if (incapacitated() || prone)
			stop_pulling()

//This updates the health and status of the mob (conscious, unconscious, dead)
/mob/living/proc/handle_regular_status_updates()
	updatehealth()
	if (stat != DEAD)
		if (paralysis)
			stat = UNCONSCIOUS
		else if (status_flags & FAKEDEATH)
			stat = UNCONSCIOUS
		else
			set_stat(CONSCIOUS)
		return TRUE

//this updates all special effects: stunned, sleeping, weakened, druggy, stuttering, etc..
/mob/living/proc/handle_status_effects()
	if (paralysis)
		paralysis = max(paralysis-1,0)
	if (stunned)
		stunned = max(stunned-1,0)
		if (!stunned)
			update_icons()

	if (weakened)
		weakened = max(weakened-1,0)
		if (!weakened)
			update_icons()

/mob/living/proc/handle_disabilities()
	//Eyes
	if ((sdisabilities & BLIND) || stat || find_trait("Blind"))	//blindness from disability or unconsciousness doesn't get better on its own
		eye_blind = max(eye_blind, TRUE)
	else if (eye_blind)			//blindness, heals slowly over time
		eye_blind = max(eye_blind-1,0)
	else if (eye_blurry)			//blurry eyes heal slowly
		eye_blurry = max(eye_blurry-1, FALSE)

	//Ears
	if ((sdisabilities & DEAF) || find_trait("Deaf"))		//disabled-deaf, doesn't get better on its own
		setEarDamage(-1, max(ear_deaf, TRUE))
	else
		// deafness heals slowly over time, unless ear_damage is over 100
		if (ear_damage < 100)
			adjustEarDamage(-0.05,-1)

//this handles hud updates. Calls update_vision() and handle_hud_icons()
/mob/living/proc/handle_regular_hud_updates()
	if (!client)	return FALSE

	handle_hud_icons()
	handle_vision()
	update_lighting_plane()

	return TRUE

/mob/living/proc/handle_vision()
//	client.screen.Remove(global_hud.blurry, global_hud.druggy, global_hud.vimpaired, global_hud.darkMask, global_hud.nvg, global_hud.thermal, global_hud.meson, global_hud.science)
	update_sight()

	if (stat == DEAD)
		return

	if (using_object)
		var/viewflags = using_object.check_eye(src)
		if (viewflags < 0)
			reset_view(null, FALSE)
		else if (viewflags)
			sight |= viewflags
/*	else if (eyeobj)
		if (eyeobj.owner != src)
			reset_view(null)*/
	else if (!client.adminobs)
		reset_view(null)
	if (sdisabilities & NEARSIGHTED)
		client.screen += global_hud.vimpaired

/mob/living/proc/update_sight()
	if (stat == DEAD/* || eyeobj*/)
		update_dead_sight()
	else
		sight &= ~(SEE_TURFS|SEE_MOBS|SEE_OBJS)
		see_in_dark = initial(see_in_dark)
		see_invisible = initial(see_invisible)
		// From a lander on its way down nothing is hidden behind anything (landing_party/descent.dm).
		if (istype(loc, /obj/structure/descent_craft))
			sight |= SEE_TURFS|SEE_OBJS|SEE_MOBS
		// Watching through a camera, a drone or someone else: their storey, not this one's (storey_remote_sight.dm).
		var/atom/movable/watched = storey_remote_eye()
		if (watched)
			see_invisible = max(see_invisible, storey_eye_see_level(watched))
		// Up on a loft storey: see the loft (loft_storeys.dm).
		else if (loft_floor)
			see_invisible = max(see_invisible, loft_see_invisible(src))
		// On a hill level with a storey beside them: they see into it (storey_exterior.dm).
		else if (storey_hill_peek_storey > 0)
			see_invisible = max(see_invisible, storey_hide_level(storey_hill_peek_storey))
		// Aboard a submarine down the water storeys: her decks (naval/hull_sea_storeys.dm).
		else if (aloft_in && length(sea_dived_hulls))
			see_invisible = max(see_invisible, sea_dived_see_level(src))
		// Inside a submersible down the water storeys (naval/submersible_storeys.dm).
		else if (ismovable(loc))
			see_invisible = max(see_invisible, sea_container_see_level(src))
		// Across a hall to its galleries, in a tilted view (free_view/tilt.dm).
		if (galleries_seen())
			see_invisible = max(see_invisible, storey_hide_level(galleries_seen()))
		// Up in a lift past a storey, in a tilted view (free_view/riding.dm).
		if (storey_climb && lift_passes() > 0)
			see_invisible = max(see_invisible, storey_hide_level(lift_passes()))

/mob/living/proc/update_dead_sight()
	sight |= SEE_TURFS
	sight |= SEE_MOBS
	sight |= SEE_OBJS
	see_in_dark = 8
	see_invisible = SEE_INVISIBLE_LEVEL_TWO

/mob/living/proc/handle_hud_icons()
	handle_hud_icons_health()

/mob/living/proc/handle_hud_icons_health()
	return
// Rain loops on the client (repeat = TRUE), so it keeps playing through a
// server stall instead of stopping when a server-timed replay is missed.
// The server only starts it, changes its volume and stops it.
/mob/living/proc/update_rain_sound(volume)
	var/client/C = client
	volume = clamp(round(volume), 0, 100)
	if (!C)
		var/datum/agent_character/discord/play = discord_play_session(src)
		play?.hear_loop(SOUND_CHANNEL_RAIN, 'sound/ambience/rain.ogg', volume)
		return
	if (volume == C.rain_sound_volume)
		return
	if (!volume)
		stop_rain_sound(C)
		return
	var/sound/S = sound('sound/ambience/rain.ogg', repeat = TRUE, wait = FALSE, volume = volume, channel = SOUND_CHANNEL_RAIN)
	if (C.rain_sound_volume)
		S.status = SOUND_UPDATE
	C.rain_sound_volume = volume
	C << S

/proc/stop_rain_sound(var/mob_or_client)
	var/client/C = isclient(mob_or_client) ? mob_or_client : mob_or_client:client
	if (C)
		C.rain_sound_volume = 0
		C.weather_wind_sound_file = null
		C.weather_wind_sound_volume = 0
		C.weather_surf_sound_volume = 0
	mob_or_client << sound(null, channel = SOUND_CHANNEL_RAIN)
	mob_or_client << sound(null, channel = WEATHER_SOUND_CHANNEL_WIND)
	mob_or_client << sound(null, channel = WEATHER_SOUND_CHANNEL_SURF)

/// Returns the outdoor climate at turf T from the air grid or local area, or null.
/proc/weather_audio_climate_at(turf/T)
	if (!T)
		return null
	if (weather_air && weather_air.climates.len == weather_air.cols * weather_air.rows)
		var/climate = weather_air.climates[weather_air.cell_of(T)]
		if (climate)
			return climate
	var/area/A = T.loc
	return istype(A) ? A.climate : null

/// Returns the active precipitation look over turf T even when under a roof, or empty text.
/proc/weather_audio_overhead_look(turf/T, atom/viewer)
	var/wclass = weather_at(viewer)
	var/wlook = weather_look_at(viewer)
	if (wlook && (wclass == WEATHER_WET || wclass == WEATHER_EXTREME))
		return wlook
	var/climate = weather_audio_climate_at(T)
	if (!climate)
		return ""
	if (weather == WEATHER_WET || weather == WEATHER_EXTREME)
		var/list/zstate = weather_state_cached(climate, weather, weather_intensity)
		if (zstate && zstate[1])
			return zstate[1]
	if (weather_storm_count)
		var/strength = weather_storm_strength(T.x, T.y)
		if (strength >= WEATHER_BAND_LIGHT)
			var/list/sstate = weather_precip_adjust(weather_storm_state(climate, strength, weather_storm_severe), T, strength)
			if (sstate && sstate[1])
				return sstate[1]
	return ""

/// Computes O(1) effective rain or monsoon audio distance for this mob, or -1 when silent.
/mob/living/proc/weather_rain_audio_distance()
	var/turf/T = get_turf(src)
	if (!T)
		return -1
	var/wclass = weather_at(src)
	var/wlook = weather_look_at(src)
	if ((wclass == WEATHER_WET || wclass == WEATHER_EXTREME) && (findtext(wlook, "rain") || wlook == "monsoon"))
		return 0
	if (T.z != underground_surface_z() || turf_in_cool_cellar(src))
		return -1
	var/open_sky = storey_open_sky(src)
	var/climate = weather_audio_climate_at(T)
	if (!climate)
		return -1
	if (weather == WEATHER_WET || weather == WEATHER_EXTREME)
		var/list/zstate = weather_state_cached(climate, weather, weather_intensity)
		if (zstate && (findtext(zstate[1], "rain") || zstate[1] == "monsoon"))
			return open_sky ? 0 : 15
	if (!weather_storm_count)
		return -1
	var/best_dist = WEATHER_AUDIO_STORM_REACH + 1
	var/sample_x = T.x
	var/sample_y = T.y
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
		if (x1 > x2 || y1 > y2)
			continue
		var/dx = 0
		if (T.x < x1)
			dx = x1 - T.x
		else if (T.x > x2)
			dx = T.x - x2
		var/dy = 0
		if (T.y < y1)
			dy = y1 - T.y
		else if (T.y > y2)
			dy = T.y - y2
		var/d = max(dx, dy)
		if (d < best_dist)
			best_dist = d
			sample_x = clamp(T.x, x1, x2)
			sample_y = clamp(T.y, y1, y2)
	if (best_dist > WEATHER_AUDIO_STORM_REACH)
		return -1
	var/strength = weather_storm_strength(sample_x, sample_y)
	if (strength < WEATHER_BAND_LIGHT)
		return -1
	var/turf/sample_turf = (sample_x == T.x && sample_y == T.y) ? T : locate(sample_x, sample_y, T.z)
	var/list/sstate = weather_precip_adjust(weather_storm_state(climate, strength, weather_storm_severe), sample_turf, strength)
	if (!sstate || (!findtext(sstate[1], "rain") && sstate[1] != "monsoon"))
		return -1
	if (!open_sky)
		return min(35, 15 + best_dist * 2)
	return min(40, max(2, best_dist * 3))

/// Updates looping storm wind, blizzard, sandstorm, gale and coastal surf ambience for this mob.
/mob/living/proc/update_weather_ambient_sound()
	var/turf/T = get_turf(src)
	if (!T || T.z != underground_surface_z() || turf_in_cool_cellar(src))
		update_weather_wind_sound(null, 0)
		update_weather_surf_sound(0)
		return
	var/open_sky = storey_open_sky(src)
	var/wind_ms = weather_wind_ms_at(T)
	var/look = weather_anywhere() ? weather_audio_overhead_look(T, src) : ""
	var/wind_file = null
	var/wind_vol = 0
	if (look == "snow_storm")
		wind_file = "sound/ambience/winter.ogg"
		wind_vol = open_sky ? 75 : 32
	else if (look == "sandstorm")
		wind_file = "sound/ambience/desert.ogg"
		wind_vol = open_sky ? 75 : 32
	else if (look == "monsoon")
		wind_file = 'sound/effects/wind/wind_5_1.ogg'
		wind_vol = open_sky ? 65 : 28
	else if (wind_ms >= 17)
		wind_file = 'sound/effects/wind/wind_5_1.ogg'
		wind_vol = clamp(round(40 + (wind_ms - 17) * 3), 40, 80)
		if (!open_sky)
			wind_vol = round(wind_vol * 0.45)
	else if (wind_ms >= 10)
		wind_file = 'sound/effects/wind/wind_4_1.ogg'
		wind_vol = clamp(round(18 + (wind_ms - 10) * 3), 18, 45)
		if (!open_sky)
			wind_vol = round(wind_vol * 0.45)
	update_weather_wind_sound(wind_file, wind_vol)

	var/coastal = istype(T, /turf/floor/beach/water/coastwater) || istype(T, /turf/floor/beach/sand) || istype(T, /turf/floor/beach/water/shallowsaltwater) || istype(T, /turf/floor/beach/water/deep/saltwater/breakers)
	if (!coastal && weather_air && weather_air.shore_x.len == weather_air.cols * weather_air.rows)
		var/idx = weather_air.cell_of(T)
		if (weather_air.shore_x[idx] || weather_air.shore_y[idx])
			coastal = TRUE
	var/surf_vol = 0
	if (coastal)
		var/already_shore = client && ("[client.ambience_playing]" == "sound/ambience/shore.ogg")
		if (!already_shore || wind_ms >= 8)
			surf_vol = clamp(round(18 + wind_ms * 2.5), 18, 65)
			if (!open_sky)
				surf_vol = round(surf_vol * 0.45)
	update_weather_surf_sound(surf_vol)

/// Loops or stops reactive storm wind, blizzard or sandstorm audio on the dedicated wind channel.
/mob/living/proc/update_weather_wind_sound(sound_file, volume)
	var/client/C = client
	volume = sound_file ? clamp(round(volume), 0, 100) : 0
	if (!C)
		var/datum/agent_character/discord/play = discord_play_session(src)
		play?.hear_loop(WEATHER_SOUND_CHANNEL_WIND, volume ? sound_file : null, volume)
		return
	if (volume == C.weather_wind_sound_volume && sound_file == C.weather_wind_sound_file)
		return
	if (!volume)
		C.weather_wind_sound_file = null
		C.weather_wind_sound_volume = 0
		C << sound(null, channel = WEATHER_SOUND_CHANNEL_WIND)
		return
	var/sound/S = sound(istext(sound_file) ? civ13_sound_file(sound_file) : sound_file, repeat = TRUE, wait = FALSE, volume = volume, channel = WEATHER_SOUND_CHANNEL_WIND)
	if (C.weather_wind_sound_volume && C.weather_wind_sound_file == sound_file)
		S.status = SOUND_UPDATE
	else if (C.weather_wind_sound_volume)
		C << sound(null, channel = WEATHER_SOUND_CHANNEL_WIND)
	C.weather_wind_sound_file = sound_file
	C.weather_wind_sound_volume = volume
	C << S

/// Loops or stops reactive coastal surf audio on the dedicated surf channel.
/mob/living/proc/update_weather_surf_sound(volume)
	var/client/C = client
	volume = clamp(round(volume), 0, 100)
	if (!C)
		var/datum/agent_character/discord/play = discord_play_session(src)
		play?.hear_loop(WEATHER_SOUND_CHANNEL_SURF, volume ? "sound/ambience/shore.ogg" : null, volume)
		return
	if (volume == C.weather_surf_sound_volume)
		return
	if (!volume)
		C.weather_surf_sound_volume = 0
		C << sound(null, channel = WEATHER_SOUND_CHANNEL_SURF)
		return
	var/sound/S = sound(civ13_sound_file("sound/ambience/shore.ogg"), repeat = TRUE, wait = FALSE, volume = volume, channel = WEATHER_SOUND_CHANNEL_SURF)
	if (C.weather_surf_sound_volume)
		S.status = SOUND_UPDATE
	C.weather_surf_sound_volume = volume
	C << S

#undef WEATHER_SOUND_CHANNEL_WIND
#undef WEATHER_SOUND_CHANNEL_SURF
#undef WEATHER_AUDIO_STORM_REACH
