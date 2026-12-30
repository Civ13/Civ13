// Civ13 integration for core/core_lazy_daylight.dme (lazy_daylight.dm).
//
// Brings streamed_ground's area-driven plain daylight + on-demand per-lamp overlay/corner
// allocation to fixed .dmm maps (Persistence continents such as nomads_gaia.dmm, Ocean,
// Open Sea, Extended Station, and large fixed maps >= 150,000 tiles).
//
// - Unlit outdoor and indoor turfs carry zero /atom/movable/lighting_overlay and zero
//   /datum/lighting_corner objects; their /area draws plain daylight once on the lighting plane.
// - Time-of-day transitions update O(#areas) area images instead of sweeping 175k-500k overlays.
// - When a torch, campfire, vehicle headlight, or electric lamp reaches a turf, light_tile()
//   materializes a pooled lighting overlay and corners on demand; when the last light source
//   leaves or turns off, unlight_tile() returns the overlay to a population-scaled spare pool.

var/global/list/civ13_lazy_unlight_pending = null

/// Returns TRUE when z-level z should use Area-Driven Lazy Daylight instead of upfront per-turf overlays.
/proc/civ13_lazy_daylight_enabled_for_z(z = 1)
	if (!istype(map) || !isnum(z) || z < 1 || z > max_lighting_z())
		return FALSE
	if (map.zlevels_without_lighting.len && map.zlevels_without_lighting.Find(z))
		return FALSE
	if (lighting_skip_streamed_boot || map.streamed_width > 0 || (streamed_ground && z == streamed_ground.z))
		return FALSE
	if (world.params["lazy_daylight"] == "0" || map.use_lazy_daylight == FALSE)
		return FALSE
	if (world.params["lazy_daylight"] == "1" || map.use_lazy_daylight == TRUE)
		return TRUE
#if defined(CORE_BOOT_LIGHTING_LOAD) || defined(CORE_BOOT_LIGHTING_RESTART)
	return FALSE
#endif
	if (world.params["tested_commit"] || ("probe_guard_checks" in global.vars) || ("core_boot_probe" in global.vars))
		return FALSE
	if (map.persistence)
		return TRUE
	if (open_sea_world() || ocean_world())
		return TRUE
	if (istype(map, /obj/map_metadata/station_crew/extended))
		return TRUE
	if (world.maxx * world.maxy >= 150000)
		return TRUE
	return FALSE

/// Fast check returning the active /datum/lazy_daylight controller when turf T lies on a managed z-level, or null.
/proc/civ13_lazy_daylight_for_turf(turf/T)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/lazy_daylight
#endif
	if (!lazy_daylight_instance || QDELETED(lazy_daylight_instance) || !isturf(T))
		return null
	return lazy_daylight_instance.manages_z(T.z) ? lazy_daylight_instance : null

/// Returns TRUE when area A is dynamically lit under Civ13's map exclusion rules.
/proc/civ13_lazy_daylight_area_is_dynamic(area/A)
	if (!istype(A) || !A.dynamic_lighting)
		return FALSE
	if (map && length(map.areas_without_lighting))
		for (var/area_type in map.areas_without_lighting)
			if (istype(A, area_type))
				return FALSE
	return TRUE

/// Builds the shared lighting-plane daylight image for area A (matching ground_daylight.dm).
/proc/civ13_lazy_daylight_make_image(area/A)
	var/image/I = image('icons/effects/effects.dmi', icon_state = "white", layer = 2)
	I.plane = LIGHTING_COMPOSITION_V2 ? LIGHTING_MASK_PLANE : LIGHTING_PLANE
	I.blend_mode = LIGHTING_COMPOSITION_V2 ? BLEND_OVERLAY : BLEND_MULTIPLY
	I.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM | KEEP_APART
	I.mouse_opacity = 0
	return I

/// Updates shared daylight image I for area A at the current time_of_day and sun tint.
/proc/civ13_lazy_daylight_draw_image(area/A, image/I)
	if (!istype(A) || !I)
		return
	var/list/day = area_daylight(A)
	I.color = rgb(day[1] * 255, day[2] * 255, day[3] * 255)
	I.alpha = day[4] * 255

/// Returns the shared corner already owned by an adjacent turf on T's z-level for corner slot i (1..4), or null.
/proc/civ13_lazy_neighbour_corner(turf/T, i)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/lighting_corner
#endif
	var/diagonal = LIGHTING_CORNER_DIAGONAL[i]
	var/corner_x = T.x + ((diagonal & EAST) ? 0.5 : -0.5)
	var/corner_y = T.y + ((diagonal & NORTH) ? 0.5 : -0.5)
	for (var/j = 1 to 4)
		var/toward = LIGHTING_CORNER_DIAGONAL[j]
		var/turf/N = locate(corner_x + ((toward & EAST) ? -0.5 : 0.5), corner_y + ((toward & NORTH) ? -0.5 : 0.5), T.z)
		if (N && N != T)
			var/datum/lighting_corner/C = N.get_corner(j)
			if (C)
				return C
	return null

/// Materializes a pooled /atom/movable/lighting_overlay and 4 shared /datum/lighting_corner objects on turf T.
/proc/civ13_lazy_light_turf(turf/T, datum/lazy_daylight/LD)
	if (!isturf(T) || T.lighting_overlay || T.lighting_never)
		return FALSE
	if (T.lighting_reserved && T.omit_reserved_lighting_overlay())
		return FALSE
	var/area/A = T.loc
	if (!civ13_lazy_daylight_area_is_dynamic(A))
		return FALSE
	if (A.is_void_area && istype(T, /turf/wall/indestructable))
		return FALSE
	var/atom/movable/lighting_overlay/O = LD ? LD.take_overlay() : null
	if (O)
		O.loc = T
		O.invisibility = (!ticker || ticker.current_state == GAME_STATE_PREGAME) ? 100 : initial(O.invisibility)
		O.color_committed = FALSE
		O.light_lit = FALSE
		O.TOD = time_of_day
		T.window_coeff_dirty = TRUE
		T.lighting_overlay = O
		T.luminosity = FALSE
		T.sync_fullbright_coverage()
	else
		O = new /atom/movable/lighting_overlay(T, TRUE)
		if (!ticker || ticker.current_state == GAME_STATE_PREGAME)
			O.invisibility = 100
	for (var/i = 1 to 4)
		var/datum/lighting_corner/C = T.get_corner(i) || civ13_lazy_neighbour_corner(T, i) || new /datum/lighting_corner(T, LIGHTING_CORNER_DIAGONAL[i], TRUE)
		C.active = TRUE
		T.set_corner(i, C)
	if (LD && LD.daylit && LD.daylit[A])
		O.color = list(0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0) + area_daylight(A)
		O.luminosity = initial(T.luminosity)
		O.last_luminosity = O.luminosity
		O.queue_update()
	else
		O.update_overlay()
	O.lighting_overlay_register()
	return TRUE

/// Strips T's overlay back into LD's spare pool and releases any unshared corners once no lamp reaches T.
/proc/civ13_lazy_unlight_turf(turf/T, datum/lazy_daylight/LD)
	if (!isturf(T) || !T.lighting_overlay)
		return FALSE
	if (length(T.affecting_lights))
		return FALSE
	for (var/i = 1 to 4)
		var/datum/lighting_corner/C = T.get_corner(i)
		if (length(C?.affecting))
			return FALSE
	var/atom/movable/lighting_overlay/O = T.lighting_overlay
	if (O.needs_update)
		lighting_update_overlays -= O
		O.needs_update = FALSE
	O.loc = null
	T.lighting_overlay = null
	O.lighting_overlay_unregister()
	if (LD)
		LD.park_overlay(O)
	else
		qdel(O)
	for (var/i = 1 to 4)
		var/datum/lighting_corner/C = T.get_corner(i)
		if (!C)
			continue
		T.set_corner(i, null)
		if (!civ13_lazy_neighbour_corner(T, i))
			C.active = FALSE
			C.affecting = null
	T.luminosity = initial(T.luminosity)
	ground_light_rev++
	#if CIV13_ROOT_TREE_PRESENTATION
	root_tree_light_changed(T)
	#endif
	return TRUE

/// Queues turf T to be checked for overlay reclamation once the current light-source removal completes.
/proc/civ13_lazy_queue_unlight(turf/T)
	if (!lazy_daylight_instance || !isturf(T) || !T.lighting_overlay || !lazy_daylight_instance.manages_z(T.z))
		return
	LAZYSET(civ13_lazy_unlight_pending, T, TRUE)

/// Drains pending unlight checks queued during light_source.remove_lum() or smart_vis_update().
/proc/civ13_lazy_flush_unlights()
	if (!length(civ13_lazy_unlight_pending))
		return 0
	var/datum/lazy_daylight/LD = lazy_daylight_instance
	var/list/batch = civ13_lazy_unlight_pending
	civ13_lazy_unlight_pending = null
	if (!LD || QDELETED(LD))
		return 0
	var/reclaimed = 0
	for (var/turf/T as anything in batch)
		if (isturf(T) && LD.unlight_tile(T))
			reclaimed++
	return reclaimed

/// Boot-time setup for fixed maps where Area-Driven Lazy Daylight manages lit z-levels.
/// Returns TRUE when lazy daylight handled lighting startup (skipping full-world create_lighting() sweeps).
/proc/civ13_lazy_daylight_setup_boot()
	var/top_z = max_lighting_z()
	var/any_lazy = FALSE
	var/list/standard_z = null
	for (var/z in 1 to top_z)
		if (map && map.zlevels_without_lighting.len && map.zlevels_without_lighting.Find(z))
			continue
		if (civ13_lazy_daylight_enabled_for_z(z))
			any_lazy = TRUE
		else
			LAZYADD(standard_z, z)
	if (!any_lazy)
		return FALSE

	time_of_day = pick_TOD()
	var/datum/lazy_daylight/LD = lazy_daylight_controller(TRUE)
	var/work = 0
	for (var/z in 1 to top_z)
		if (!civ13_lazy_daylight_enabled_for_z(z))
			continue
		LD.set_z_managed(z, TRUE)
		for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
			if (!(++work % 512) && environment_sweep_pause(work))
				work = 0
			var/area/A = T.loc
			if (!A)
				continue
			if (A.is_void_area)
				if (istype(T, /turf/wall/indestructable))
					var/turf/wall/W = T
					W.icon = 'icons/turf/walls.dmi'
					W.icon_state = "black"
					qdel_list(W.overlays)
					qdel_list(W.damage_overlays)
					continue
			if (!A.dynamic_lighting)
				T.sync_fullbright_coverage()
				continue
			if (!LD.daylit || !LD.daylit[A])
				LD.ensure_area(A)

	// Any non-lazy z-levels in a mixed multi-z map still receive standard corners & overlays.
	if (length(standard_z))
		var/list/fresh_corners = list()
		for (var/sz in standard_z)
			create_lighting_corners_zlevel(sz, TRUE, fresh_corners)
		lighting_bulk_overlay_pass = TRUE
		for (var/sz in standard_z)
			create_lighting_overlays_zlevel(sz)
		lighting_bulk_overlay_pass = FALSE
		for (var/i in 1 to fresh_corners.len)
			var/datum/lighting_corner/C = fresh_corners[i]
			fresh_corners[i] = null
			C.update_active(TRUE)
			if (!(++work % 256) && environment_sweep_pause(work))
				work = 0
		for (var/sz in standard_z)
			for (var/turf/T in block(locate(1, 1, sz), locate(world.maxx, world.maxy, sz)))
				if (!T.lighting_overlay || lighting_fullbright_count)
					T.sync_fullbright_coverage()
				if (!(++work % 256) && environment_sweep_pause(work))
					work = 0

	// Cover any unlit z-levels above max_lighting_z() or in zlevels_without_lighting with V2 fullbright masks.
	if (map && map.zlevels_without_lighting.len)
		for (var/uz in map.zlevels_without_lighting)
			if (uz >= 1 && uz <= world.maxz)
				for (var/turf/T in block(locate(1, 1, uz), locate(world.maxx, world.maxy, uz)))
					T.sync_fullbright_coverage()
					if (!(++work % 256) && environment_sweep_pause(work))
						work = 0

	LD.daylight_key = core_hooks().lazy_daylight_state_key()
	lighting_corners_initialised = TRUE
	created_lighting_corners_and_overlays = TRUE

	// Re-queue any mapped light sources constructed during map loading so they materialize their local turf overlays.
	if (length(lighting_update_lights))
		for (var/datum/light_source/L as anything in lighting_update_lights)
			if (L && !L.destroyed)
				L.force_update = TRUE
	return TRUE

/// Refreshes all managed area daylight images and lamp-lit overlays when time of day or sun tint changes.
/proc/civ13_lazy_daylight_follow(force = FALSE)
	if (!lazy_daylight_instance || QDELETED(lazy_daylight_instance))
		return FALSE
	if (!lazy_daylight_instance.follow_daylight(force))
		return FALSE
	if (!daylight_on_client())
		for (var/atom/movable/lighting_overlay/O as anything in lighting_overlay_list)
			var/turf/T = O.loc
			if (isturf(T) && lazy_daylight_instance.manages_z(T.z))
				O.TOD = time_of_day
				O.invisibility = 0
				O.queue_update()
	else
		var/reveals = daylight_reveals_turfs()
		for (var/atom/movable/lighting_overlay/O as anything in lighting_overlay_list)
			var/turf/T = O.loc
			if (isturf(T) && lazy_daylight_instance.manages_z(T.z))
				O.TOD = time_of_day
				O.invisibility = 0
				if (O.color_committed)
					O.luminosity = O.light_lit || reveals
					O.last_luminosity = O.luminosity
	#if CIV13_ROOT_TREE_PRESENTATION
	for (var/datum/root_tree_presenter/P in root_tree_presenters)
		if (!P.retired && P.owner)
			P.owner.los_dirty = TRUE
	#endif
	if (!lighting_update_overlays.len)
		ground_lights_settled()
	return TRUE

/// Compact telemetry dictionary for lifecycle diagnostics.
/proc/civ13_lazy_daylight_telemetry()
	if (!lazy_daylight_instance || QDELETED(lazy_daylight_instance))
		return list("active" = FALSE, "overlays" = length(lighting_overlay_list))
	var/list/t = lazy_daylight_instance.telemetry()
	t["active"] = TRUE
	t["live_overlays"] = length(lighting_overlay_list)
	return t
