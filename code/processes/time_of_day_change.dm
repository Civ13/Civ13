/process/time_of_day_change
	var/changeto = null
	var/admincaller = null
	var/announce = TRUE
	var/setup_lighting = FALSE
	var/updating_lighting = FALSE
	var/lighting_revision = 0
	/// Whether daylight counted as light in the last tint sweep (or the first
	/// full sweep, which runs update_overlay with the same rule).
	var/tint_daylight_reveals = TRUE

/process/time_of_day_change/setup()
	name = "time of day change"
	schedule_interval = 2 SECONDS
	fires_at_gamestates = list() // this doesn't fire normally
	priority = PROCESS_PRIORITY_HIGH
	always_runs = TRUE
	processes.time_of_day_change = src

/// Requests share one worker. Calls during a yield replace the pending target.
/process/time_of_day_change/fire(var/special = FALSE)
	if (!special)
		return
	lighting_revision++
	if (updating_lighting)
		return
	updating_lighting = TRUE
	try
		while (TRUE)
			var/revision = lighting_revision
			var/target = changeto
			var/client/request_admin = admincaller
			var/do_announce = announce
			var/old_time = time_of_day
			time_of_day = target
			if (!apply_daylight(target, revision))
				continue
			apply_time_of_day_effects(target)
			if (request_admin)
				to_chat(request_admin, "<span class = 'notice'>Updated lights for [target].</span>")
				var/message = "[key_name(request_admin)] changed the time of day from [old_time] to [target]."
				log_admin(message)
				message_admins(message)
			if (do_announce)
				for (var/M in player_list)
					to_chat(M, "<font size=3><span class = 'notice'>It's <b>[lowertext(capitalize(target))]</b>.</span></font>")
			break
	catch (var/exception/E)
		updating_lighting = FALSE
		admincaller = null
		throw E
	updating_lighting = FALSE
	admincaller = null

/// Both sweeps index a one-time copy instead of using for-in. A for-in loop
/// over a list this size that sleeps pays a cost proportional to the whole
/// list every time it resumes, outside world.tick_usage. On Gaia that held
/// every day/night change ~50% behind real time for 10-15 seconds, which
/// players saw as stuttering movement. The copy keeps for-in's snapshot.
/process/time_of_day_change/proc/apply_daylight(target, revision)
	var/work = 0
	if (lazy_daylight_instance && !QDELETED(lazy_daylight_instance) && length(lazy_daylight_instance.managed_z))
		var/all_lazy = TRUE
		for (var/lz = 1 to max_lighting_z())
			if (map && map.zlevels_without_lighting.len && map.zlevels_without_lighting.Find(lz))
				continue
			if (!lazy_daylight_instance.manages_z(lz))
				all_lazy = FALSE
				break
		civ13_lazy_daylight_follow(TRUE)
		if (daylight_on_client())
			for (var/client/C in clients)
				if (C.mob)
					C.mob.update_lighting_plane()
		if (all_lazy)
			setup_lighting = TRUE
			tint_daylight_reveals = daylight_reveals_turfs()
			return TRUE
	// Daylight on the client (daylight_on_client): the overlays never carry
	// the time of day, so after the first reveal nothing per turf changes.
	// Each client's light mask plane master takes the new tint on its next
	// backdrop (Life calls update_lighting_plane every two seconds); the
	// players online now get it at once.
	if (daylight_on_client() && setup_lighting)
		for (var/client/C in clients)
			if (C.mob)
				C.mob.update_lighting_plane()
		// Only the step into or out of a dayless phase changes which turfs
		// BYOND counts as lit (daylight_reveals_turfs).
		var/reveals = daylight_reveals_turfs()
		if (reveals != tint_daylight_reveals)
			var/list/tint_overlays = lighting_overlay_list.Copy()
			for (var/tint_index = 1, tint_index <= tint_overlays.len, tint_index++)
				var/atom/movable/lighting_overlay/TO = tint_overlays[tint_index]
				if (TO && TO.color_committed)
					TO.luminosity = TO.light_lit || reveals
					TO.last_luminosity = TO.luminosity
				if (environment_sweep_pause(++work))
					work = 0
					if (revision != lighting_revision)
						return FALSE
			tint_daylight_reveals = reveals
		return TRUE
	var/list/sweep_overlays = lighting_overlay_list.Copy()
	for (var/overlay_index = 1, overlay_index <= sweep_overlays.len, overlay_index++)
		var/atom/movable/lighting_overlay/LO = sweep_overlays[overlay_index]
		if (LO)
			LO.invisibility = 0
		if (environment_sweep_pause(++work))
			work = 0
			if (revision != lighting_revision)
				return FALSE
	sweep_overlays = null
	setup_lighting = TRUE
	tint_daylight_reveals = daylight_reveals_turfs()
	// With daylight on the client this first sweep still runs: an overlay no
	// light has touched yet carries the default matrix and full alpha, and
	// only update_overlay gives it its cell's window coefficient.

	var/m_lighting_z = max_lighting_z()
	var/list/no_light_areas = map ? map.areas_without_lighting : null
	var/has_no_light_areas = no_light_areas && no_light_areas.len
	var/list/no_light_z = map ? map.zlevels_without_lighting : null
	var/has_no_light_z = no_light_z && no_light_z.len
	var/list/sweep_turfs = turfs.Copy()
	for (var/turf_index = 1, turf_index <= sweep_turfs.len, turf_index++)
		var/turf/T = sweep_turfs[turf_index]
		if (!istype(T))
			continue
		if (T.z <= m_lighting_z)
			var/area/a = T.loc
			var/areacheck = TRUE
			if (has_no_light_areas)
				for (var/area_type in no_light_areas)
					if (istype(a, area_type))
						areacheck = FALSE
						break
			if (a && a.dynamic_lighting && areacheck && (!has_no_light_z || !no_light_z.Find(T.z)))
				T.adjust_lighting_overlay_to_daylight()
		// All overlays carry TOD, including excluded areas/z levels for vampires.
		var/atom/movable/lighting_overlay/LO = T.lighting_overlay
		if (LO)
			if (!LO.color_committed)
				LO.update_overlay()
			LO.TOD = target
		if (environment_sweep_pause(++work))
			work = 0
			if (revision != lighting_revision)
				return FALSE
	return TRUE
