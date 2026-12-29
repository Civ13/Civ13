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
// TRUE during create_all_lighting_overlays() inside create_lighting().
/var/lighting_bulk_overlay_pass = FALSE
// TRUE only during boot's /hook/startup/proc/setup_lighting() so bulk pregame overlays
// skip redundant matrix renders that apply_daylight() immediately overwrites at roundstart.
/var/lighting_defer_initial_render = FALSE
// Set by world/New() on streamed-ground maps so boot skips lighting the 32x32 compiled corner.
/var/lighting_skip_streamed_boot = FALSE

/// Creates lighting overlays on every lit z-level.
/proc/create_all_lighting_overlays()
	for (var/zlevel = 1 to max_lighting_z())
		create_lighting_overlays_zlevel(zlevel)

/// Creates lighting overlays for the turfs of z-level zlevel.
/proc/create_lighting_overlays_zlevel(var/zlevel)
	ASSERT(zlevel)
	if (map && map.zlevels_without_lighting.len && map.zlevels_without_lighting.Find(zlevel))
		return
	var/work = 0
	var/list/pool = null

	for (var/turf/T in block(locate(1, 1, zlevel), locate(world.maxx, world.maxy, zlevel)))
		if (!(++work % 256) && environment_sweep_pause(work))
			work = 0
		if (T.lighting_never || T.lighting_overlay)
			continue
		var/area/T_area = T.loc
		if (!T_area || !T_area.dynamic_lighting)
			continue
		if (T.lighting_reserved && T.omit_reserved_lighting_overlay())
			continue

		if (T_area.is_void_area)
			if (istype(T, /turf/wall/indestructable))
				var/turf/wall/W = T
				W.icon = 'icons/turf/walls.dmi'
				W.icon_state = "black"
				qdel_list(W.overlays)
				qdel_list(W.damage_overlays)
				continue

		if (pool && !pool.len)
			new /atom/movable/lighting_overlay(T)
		else
			PoolOrNew(/atom/movable/lighting_overlay, T)
			pool = GlobalPool[/atom/movable/lighting_overlay]

// Initial turf New historically filled sites excluded by the bulk overlay sweep.
// Preserve its dynamic-area/default-constructor behavior without per-turf waits.
/// Creates compatibility overlays for turfs that still lack one at startup.
/proc/create_startup_compatibility_overlays()
	var/work = 0
	for (var/turf/T in world)
		if (!T.lighting_overlay && !T.lighting_never && (!T.lighting_reserved || !T.omit_reserved_lighting_overlay()))
			var/area/A = T.loc
			if (A && A.dynamic_lighting)
				PoolOrNew(/atom/movable/lighting_overlay, T)
		if (!(++work % 256) && environment_sweep_pause(work))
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
			if (T.corner_ne && !T.corner_ne.active)
				T.corner_ne.update_active(TRUE)
			if (T.corner_se && !T.corner_se.active)
				T.corner_se.update_active(TRUE)
			if (T.corner_sw && !T.corner_sw.active)
				T.corner_sw.update_active(TRUE)
			if (T.corner_nw && !T.corner_nw.active)
				T.corner_nw.update_active(TRUE)
		if (!(++work % 256) && environment_sweep_pause(work))
			work = 0

// Bulk startup appends directly to its accumulator. Standalone calls own a fresh list.
/// Creates lighting corners for the turfs of z-level zlevel.
/proc/create_lighting_corners_zlevel(var/zlevel, var/defer_activity = FALSE, var/list/fresh_corners = null)
	if (isnull(fresh_corners))
		fresh_corners = list()
	if (map && map.zlevels_without_lighting.len && map.zlevels_without_lighting.Find(zlevel))
		return fresh_corners
	var/work = 0
	for (var/turf/T in block(locate(1, 1, zlevel), locate(world.maxx, world.maxy, zlevel)))

		if (!(++work % 256) && environment_sweep_pause(work))
			work = 0
		if (T.corner_ne && T.corner_se && T.corner_sw && T.corner_nw)
			continue
		if (T.lighting_never || T.lighting_overlay)
			continue
		var/area/T_area = T.loc
		if (!T_area || !T_area.dynamic_lighting)
			continue

		if (istype(T, /turf/wall/rockwall) || istype(T, /turf/wall/indestructable))
			continue

		if (!T.corner_ne)
			var/datum/lighting_corner/C = new(T, NORTHEAST, defer_activity)
			T.corner_ne = C
			fresh_corners += C
		if (!T.corner_se)
			var/datum/lighting_corner/C = new(T, SOUTHEAST, defer_activity)
			T.corner_se = C
			fresh_corners += C
		if (!T.corner_sw)
			var/datum/lighting_corner/C = new(T, SOUTHWEST, defer_activity)
			T.corner_sw = C
			fresh_corners += C
		if (!T.corner_nw)
			var/datum/lighting_corner/C = new(T, NORTHWEST, defer_activity)
			T.corner_nw = C
			fresh_corners += C
	return fresh_corners

/// Startup hook that builds the lighting system.
/hook/startup/proc/setup_lighting()
	if (lighting_skip_streamed_boot)
		time_of_day = pick_TOD()
		lighting_corners_initialised = TRUE
		created_lighting_corners_and_overlays = TRUE
		return TRUE
	lighting_defer_initial_render = TRUE
	try
		create_lighting()
	catch (var/exception/E)
		lighting_defer_initial_render = FALSE
		throw E
	lighting_defer_initial_render = FALSE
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
		lighting_bulk_overlay_pass = TRUE
		create_all_lighting_overlays()
		lighting_bulk_overlay_pass = FALSE
		create_startup_compatibility_overlays()
		// Yielding corner creation must not run activity callbacks before overlays.
		// Release consumed temporary references without retaining a startup registry.
		var/work = 0
		for (var/i in 1 to fresh_corners.len)
			var/datum/lighting_corner/C = fresh_corners[i]
			fresh_corners[i] = null
			C.update_active(TRUE)
			if (!(++work % 256) && environment_sweep_pause(work))
				work = 0
		sync_fullbright_coverage_world()
		activate_existing_lighting_corners()
		lighting_corners_initialised = TRUE
		created_lighting_corners_and_overlays = TRUE
	catch (var/exception/E)
		lighting_bulk_overlay_pass = FALSE
		lighting_startup_in_progress = FALSE
		lighting_corners_initialised = FALSE
		created_lighting_corners_and_overlays = FALSE
		throw E
	lighting_bulk_overlay_pass = FALSE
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
