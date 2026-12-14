/// Returns the highest z-level that has lighting.
/proc/max_lighting_z()
	. = world.maxz
	if (map)
		while (map.zlevels_without_lighting.Find(.))
			--.
	. = max(., 1)

/var/lighting_corners_initialised = FALSE
// Transient startup barrier; initial map turfs are owned by the bulk sweeps.
/var/lighting_startup_in_progress = FALSE

/// Creates lighting overlays on every lit z-level.
/proc/create_all_lighting_overlays()
	for (var/zlevel = 1 to max_lighting_z())
		create_lighting_overlays_zlevel(zlevel)

/// Creates lighting overlays for the turfs of z-level zlevel.
/proc/create_lighting_overlays_zlevel(var/zlevel)
	ASSERT(zlevel)
	var/work = 0

	for (var/turf/T in block(locate(1, 1, zlevel), locate(world.maxx, world.maxy, zlevel)))
		if (environment_sweep_pause(++work))
			work = 0
		if (T.supports_lighting_overlays() && !T.omit_reserved_lighting_overlay())

			var/area/T_area = get_area(T)
			if (T_area.is_void_area)
				if (istype(T, /turf/wall/indestructable))
					var/turf/wall/W = T
					W.icon = 'icons/turf/walls.dmi'
					W.icon_state = "black"
					qdel_list(W.overlays)
					qdel_list(W.damage_overlays)
					continue

			PoolOrNew(/atom/movable/lighting_overlay, T, TRUE)

// Initial turf New historically filled sites excluded by the bulk overlay sweep.
// Preserve its dynamic-area/default-constructor behavior without per-turf waits.
/// Creates compatibility overlays for turfs that still lack one at startup.
/proc/create_startup_compatibility_overlays()
	var/work = 0
	for (var/turf/T in world)
		if (!T.lighting_overlay && !T.lighting_never && !T.omit_reserved_lighting_overlay())
			var/area/A = get_area(T)
			if (A && A.dynamic_lighting)
				PoolOrNew(/atom/movable/lighting_overlay, T)
		if (environment_sweep_pause(++work))
			work = 0

// Startup defers activity until all overlays exist. Standalone callers retain
// ordinary constructor callbacks; the returned list owns only newly made corners.
/// Creates lighting corners on every lit z-level.
/proc/create_all_lighting_corners(var/defer_activity = FALSE)
	var/list/fresh_corners = list()
	for (var/zlevel = 1 to max_lighting_z())
		create_lighting_corners_zlevel(zlevel, defer_activity, fresh_corners)
	if (!defer_activity)
		global.lighting_corners_initialised = TRUE
	return fresh_corners

// A later startup can add overlays to previously inactive, already shared
// corners. Once activated through an overlay master, further visits skip them.
// This uses no retained registry and does not reactivate fresh active corners.
/// Activates the lighting corners that already exist, in the background.
/proc/activate_existing_lighting_corners()
	// Startup walks every turf; BYOND already moved it to the background on
	// every boot ("Infinite loop suspected"), so say so instead of tripping the check.
	set background = TRUE
	var/work = 0
	for (var/turf/T in world)
		if (T.lighting_overlay)
			for (var/i = 1 to 4)
				var/datum/lighting_corner/C = T.get_corner(i)
				if (C && !C.active)
					C.update_active(TRUE)
		if (environment_sweep_pause(++work))
			work = 0

// Bulk startup appends directly to its accumulator. Standalone calls own a fresh list.
/// Creates lighting corners for the turfs of z-level zlevel.
/proc/create_lighting_corners_zlevel(var/zlevel, var/defer_activity = FALSE, var/list/fresh_corners = null)
	if (isnull(fresh_corners))
		fresh_corners = list()
	var/work = 0
	for (var/turf/T in block(locate(1, 1, zlevel), locate(world.maxx, world.maxy, zlevel)))

		if (environment_sweep_pause(++work))
			work = 0
		if (!T.supports_lighting_overlays())
			continue

		if (istype(T, /turf/wall/rockwall) || istype(T, /turf/wall/indestructable))
			continue

		for (var/i = 1 to 4)
			if (T.get_corner(i)) // Already have a corner on this direction.
				continue

			var/datum/lighting_corner/C = new(T, LIGHTING_CORNER_DIAGONAL[i], defer_activity)
			T.set_corner(i, C)
			fresh_corners += C
	return fresh_corners

/// Startup hook that builds the lighting system.
/hook/startup/proc/setup_lighting()
	create_lighting()
	return TRUE

var/created_lighting_corners_and_overlays = FALSE
/// Creates all lighting overlays and corners and sets the starting time of day.
/proc/create_lighting(_time_of_day)

	if (_time_of_day)
		time_of_day = _time_of_day
	else
		time_of_day = pick_TOD()

	created_lighting_corners_and_overlays = FALSE
	lighting_corners_initialised = FALSE
	lighting_startup_in_progress = TRUE
	try
		var/list/fresh_corners = create_all_lighting_corners(TRUE)
		create_all_lighting_overlays()
		create_startup_compatibility_overlays()
		// Yielding corner creation must not run activity callbacks before overlays.
		// Release consumed temporary references without retaining a startup registry.
		var/work = 0
		for (var/i in 1 to fresh_corners.len)
			var/datum/lighting_corner/C = fresh_corners[i]
			fresh_corners[i] = null
			C.update_active(TRUE)
			if (environment_sweep_pause(++work))
				work = 0
		sync_fullbright_coverage_world()
		activate_existing_lighting_corners()
		lighting_corners_initialised = TRUE
		created_lighting_corners_and_overlays = TRUE
	catch (var/exception/E)
		lighting_startup_in_progress = FALSE
		lighting_corners_initialised = FALSE
		created_lighting_corners_and_overlays = FALSE
		throw E
	lighting_startup_in_progress = FALSE

// A restored round skips ticker.setup() and its roundstart hook, which is what
// normally applies daylight. Overlays built during pregame stay hidden from
// players (invisibility 100) and carry the startup time of day until daylight is
// applied, so world restoration applies the restored time of day for every
// restored round, including legacy saves without durable metadata. Imports run
// after startup has built the overlays.
/// Reapplies the saved time of day lighting after a load. Returns FALSE when it cannot.
/proc/apply_restored_lighting()
	var/process/time_of_day_change/P = processes.time_of_day_change
	if (!P || !created_lighting_corners_and_overlays)
		return FALSE
	// An in-flight worker pass applies its own target and settles time_of_day.
	if (P.updating_lighting)
		return TRUE
	P.lighting_revision++
	. = P.apply_daylight(time_of_day, P.lighting_revision)
	// Restore the daylight visuals skipped with apply_time_of_day_effects.
	if (.)
		sun_shadows_phase(time_of_day)
		stained_glass_daylight_step()

/// Changes the world's time of day to _time_of_day and updates the lighting, optionally announcing it.
/proc/update_lighting(_time_of_day, var/client/admincaller = null, var/announce = TRUE)

	while (!created_lighting_corners_and_overlays)
		sleep(1)

	processes.time_of_day_change.changeto = _time_of_day
	processes.time_of_day_change.admincaller = admincaller
	processes.time_of_day_change.announce = announce
	processes.time_of_day_change.fire(TRUE)

// Run map effects for the completed request, after a queued target has settled.
/// Runs the world effects that depend on the time of day target.
/proc/apply_time_of_day_effects(target)
	sun_shadows_phase(target)
	antarctic_meteorite_step() // antarctic_meteorites.dm
	polar_stations_step() // antarctic_polar_station.dm
	stained_glass_daylight_step() // stained_glass.dm
	power_switches_time_step(target) // power_switches.dm
	if (target == "Night" && map && map.ID == MAP_NOMADS_WASTELAND_2)
		var/obj/map_metadata/nomads/wasteland/two/map2 = map
		map2.zombies(TRUE)
	if (target == "Morning" && map && map.ID == MAP_NOMADS_WASTELAND_2)
		var/obj/map_metadata/nomads/wasteland/two/map2 = map
		map2.zombies(FALSE)
