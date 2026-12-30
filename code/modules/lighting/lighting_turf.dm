/area
	// Pre-startup author switch, not a certificate of source/appearance clearance.
	// Leave false unless a frozen declared-clearance review covers this region.
	var/tmp/lighting_reserved_clearance_enabled = FALSE

/turf
	// Map-authored, pre-startup policy only. Never infer this from empty space or z.
	// Activation is one-way; imported cells deliberately fail open to ordinary lighting.
	var/tmp/lighting_reserved = FALSE
	// Never lit while it stands (unformed rock, multiz/dug_underground.dm):
	// the startup sweeps skip it; the turf that replaces it builds its own.
	var/tmp/lighting_never = FALSE
	var/dynamic_lighting = TRUE
	luminosity		   = TRUE

	var/window_coeff = 0.25
	var/window_coeff_dirty = TRUE

	var/list/affecting_lights	   // List of light sources affecting this turf.
	var/tmp/atom/movable/lighting_overlay/lighting_overlay // owned: Our lighting overlay.
	// The four shared corners in LIGHTING_CORNER_DIAGONAL order (NE, SE, SW,
	// NW). Four vars instead of a sized list: Gaia has 350k turfs and a
	// four-entry list cost about 200 bytes each. Use get_corner()/set_corner()
	// with the diagonal index, or corner_list() for a fresh ordered list.
	var/tmp/datum/lighting_corner/corner_ne
	var/tmp/datum/lighting_corner/corner_se
	var/tmp/datum/lighting_corner/corner_sw
	var/tmp/datum/lighting_corner/corner_nw
	var/tmp/has_opaque_atom = FALSE // Not to be confused with opacity, this will be TRUE if there's any opaque atom on the tile.

	// misc
	var/next_calculate_window_coeff = -1

/// Returns this turf's lighting corner at position i (1 to 4).
/turf/proc/get_corner(var/i)
	switch(i)
		if (1)
			return corner_ne
		if (2)
			return corner_se
		if (3)
			return corner_sw
		if (4)
			return corner_nw
	return null

/// Stores corner C at position i (1 to 4) on this turf.
/turf/proc/set_corner(var/i, var/datum/lighting_corner/C)
	switch(i)
		if (1)
			corner_ne = C
		if (2)
			corner_se = C
		if (3)
			corner_sw = C
		if (4)
			corner_nw = C

// A fresh list in diagonal order; missing corners stay null.
/// Returns a list of this turf's four lighting corners.
/turf/proc/corner_list()
	return list(corner_ne, corner_se, corner_sw, corner_nw)

/// Returns TRUE when this turf has all four lighting corners.
/turf/proc/has_all_corners()
	return corner_ne && corner_se && corner_sw && corner_nw

/// Lighting constructor work invoked by /turf/proc/turf_base_new() for real turfs.
/turf/proc/lighting_turf_init()
	if (opacity && !has_opaque_atom)
		has_opaque_atom = TRUE
	if (ground_placing)
		return // lit a square at a time (streamed_ground.dm)
	// Initial map turfs are covered by bulk startup, without one sleeper each.
	// Replacements made during startup still retain their runtime request.
	if (created_lighting_corners_and_overlays || lighting_startup_in_progress)
		spawn(5)
			var/area/A = get_area(src)
			if (A && A.dynamic_lighting)
				lighting_build_overlay()
			sync_fullbright_coverage()

/// Returns how much outdoor light passes through this turf's windows, recalculating if needed.
/turf/proc/get_window_coeff()
	if (window_coeff_dirty)
		calculate_window_coeff()
	return window_coeff

// Causes any affecting light sources to be queued for a visibility update, for example a door got opened.
/// Tells every light affecting this turf to recompute.
/turf/proc/reconsider_lights()
	sun_wall_geometry_changed(src)
	for (var/A in affecting_lights)
		if (!A)
			continue

		var/datum/light_source/L = A
		L.vis_update()

/// Removes this turf's lighting overlay.
/turf/proc/lighting_clear_overlay()
	if (lighting_overlay)
		qdel(lighting_overlay)
		#if LIGHTING_COMPOSITION_V2
		lighting_overlay = null
		#endif
	sync_fullbright_coverage()

	for (var/i = 1 to 4)
		var/datum/lighting_corner/C = get_corner(i)
		if (!C)
			continue
		C.update_active()

// Builds a lighting overlay for us, but only if our area is dynamic.
/// Creates this turf's lighting overlay if it can have one.
/turf/proc/lighting_build_overlay()
	// Only actual runtime requests can wait here; initial map New schedules none.
	var/startup_request = FALSE
	while (lighting_startup_in_progress)
		startup_request = TRUE
		sleep(world.tick_lag)
	// An interrupted startup releases its waiters without publishing readiness.
	if (startup_request && !created_lighting_corners_and_overlays)
		return
	if (omit_reserved_lighting_overlay())
		return
	#ifdef CORE_HAS_LAZY_DAYLIGHT
	var/datum/lazy_daylight/LD = civ13_lazy_daylight_for_turf(src)
	if (LD)
		if (istype(loc, /area))
			LD.ensure_area(loc)
		if (length(affecting_lights))
			LD.light_tile(src)
		return
	#endif
	if (!lighting_overlay)
		var/area/A = loc
		if (A && A.dynamic_lighting)
			PoolOrNew(/atom/movable/lighting_overlay, src)

			for (var/i = 1 to 4)
				var/datum/lighting_corner/C = get_corner(i)
				if (!C)
					continue
				if (!C.active) // We would activate the corner, calculate the lighting for it.
					for (var/L in C.affecting)
						var/datum/light_source/S = L
						S.recalc_corner(C)

					C.active = TRUE

// DAYLIGHT RELATED MEMBER PROCS

// make this turf have a darkness level based on the time of day
/// Updates this turf's lighting overlay to the current daylight.
/turf/proc/adjust_lighting_overlay_to_daylight()
	if (istype(src, /turf/floor/beach/water/ice))
		fix_corners_and_lighting_overlay()
	if (lighting_overlay)
		lighting_overlay.update_overlay()

// HACKCODE

/// Refreshes lighting on this turf if it is in an area without dynamic lighting.
/turf/proc/fix_broken_daylights()
	var/area/A = get_area(src)
	if (!A.dynamic_lighting)
		adjust_lighting_overlay_to_daylight()
		reconsider_lights()

/// Creates any missing lighting corners on this turf and updates its overlay.
/turf/proc/fix_corners_and_lighting_overlay() // workaround for broken ice corners
	for (var/i = 1 to 4)
		if (get_corner(i)) // Already have a corner on this direction.
			continue

		set_corner(i, new/datum/lighting_corner(src, LIGHTING_CORNER_DIAGONAL[i]))
	for (var/atom/movable/lighting_overlay/LO in contents)
		lighting_overlay = LO
		break

// Used to get a scaled lumcount.
/// Returns the light level of this turf, clamped between minlum and maxlum.
/turf/proc/get_lumcount(var/minlum = 0, var/maxlum = 1, var/excluded_lum = 0)
	if (plain_daylight())
		return CLAMP01((daylight_lum(area_window_coeff(loc)) - excluded_lum - minlum) / (maxlum - minlum))
	if (!lighting_overlay)
		// Only an intentional omission can use the retained production graph.
		// Ordinary mask-free cells and incomplete startup keep their fallback.
		if (lighting_startup_in_progress || !created_lighting_corners_and_overlays || !omit_reserved_lighting_overlay())
			return 0.5
		if (!has_all_corners())
			return 0.5
		// An omitted overlay cannot refresh its turf's daylight coefficient.
		get_window_coeff()

	var/TOD_lum = daylight_level() * window_coeff
	var/totallums = 0
	for (var/i = 1 to 4)
		var/datum/lighting_corner/L = get_corner(i)
		if (!L)
			continue
		totallums += L.lum_r + L.lum_g + L.lum_b + TOD_lum*3

	totallums /= 12 // 4 corners, each with 3 channels, get the average.

	totallums = (totallums - excluded_lum - minlum) / (maxlum - minlum)

	return CLAMP01(totallums)

// Cache whether this turf or any of its immediate contents blocks light.
/// Recalculates whether this turf contains an opaque atom.
/turf/proc/recalc_atom_opacity()
	if (opacity)
		has_opaque_atom = TRUE
		return
	for (var/atom/A in contents)
		if (A.opacity)
			has_opaque_atom = TRUE
			return
	has_opaque_atom = FALSE

// If an opaque movable atom moves around we need to potentially update visibility.
/turf/Entered(var/atom/movable/Obj, var/atom/OldLoc)
	. = ..()

	if (!ground_placing && streamed_ground && z == streamed_ground.z && Obj && !ground_ignores(Obj))
		ground_mark_turf_dirty(src)
	if (Obj && Obj.opacity)
		has_opaque_atom = TRUE // Make sure to do this before reconsider_lights(), in case we're on instant updates. Guaranteed to be on in this case.
		reconsider_lights()
	else if (istype(Obj, /obj/roof))
		sun_wall_geometry_changed(src)

/turf/Exited(var/atom/movable/Obj, var/atom/newloc)
	. = ..()

	if (!ground_placing && streamed_ground && z == streamed_ground.z && Obj && !ground_ignores(Obj))
		ground_mark_turf_dirty(src)
	if (Obj && Obj.opacity)
		recalc_atom_opacity() // Make sure to do this before reconsider_lights(), in case we're on instant updates.
		reconsider_lights()
	else if (istype(Obj, /obj/roof))
		sun_wall_geometry_changed(src)

/turf/change_area(var/area/old_area, var/area/new_area)
	// Earlier area notifications may have superseded an unapplied transition.
	// Reconcile the destination policy, not the old area's presumed mask state.
	window_coeff_dirty = TRUE
	if (streamed_ground?.light_new_area(src, new_area))
		return
	if (new_area.dynamic_lighting)
		if (lazy_daylight_instance && lazy_daylight_instance.light_new_area(src, new_area))
			if (civ13_lazy_daylight_area_is_dynamic(new_area))
				ground_light_rev++
				if (lighting_overlay)
					lighting_overlay.update_overlay()
				sync_fullbright_coverage()
				sun_wall_geometry_changed(src)
				return
		lighting_build_overlay()
	// Building can wait for startup. Read the actual area again after that wait.
	var/area/current_area = get_area(src)
	if (current_area && !current_area.dynamic_lighting && lighting_overlay)
		lighting_clear_overlay()

	sync_fullbright_coverage()
	sun_wall_geometry_changed(src)

/// Returns this turf's lighting corners, or null if an opaque atom blocks light.
/turf/proc/get_corners(var/dir)
	if (has_opaque_atom)
		return null // Since this proc gets used in a for loop, null won't be looped though.

	return corner_list()

/// Recalculates how much outdoor light reaches this turf based on its area.
/turf/proc/calculate_window_coeff()
	var/area/src_area = loc
	if (src_area && istype(src_area, /area/caribbean/dark))
		window_coeff = 0.5
	else if (src_area && src_area.location == AREA_OUTSIDE)
		window_coeff = 1.0
	else
		window_coeff = 0.5

	if (corner_ne)
		corner_ne.window_coeff = window_coeff
	if (corner_se)
		corner_se.window_coeff = window_coeff
	if (corner_sw)
		corner_sw.window_coeff = window_coeff
	if (corner_nw)
		corner_nw.window_coeff = window_coeff

	window_coeff_dirty = FALSE


// don't put this proc anywhere other than where it already is, because it checks for the lack of lighting overlays - Kachnov
/// Returns TRUE when this turf can hold a lighting overlay.
/turf/proc/supports_lighting_overlays()
	if (lighting_never || lighting_overlay)
		return FALSE
	if (map && map.zlevels_without_lighting.len && map.zlevels_without_lighting.Find(z))
		return FALSE

	var/area/src_area = loc
	if (!src_area || !src_area.dynamic_lighting)
		return FALSE

	return TRUE

// Keep the ordinary corner graph and a visible one-tile halo. No shared corner
// is removed. Map authors may opt in only unreachable, not-yet-built interiors.
/// Returns TRUE when this turf's lighting overlay is deliberately left out.
/turf/proc/omit_reserved_lighting_overlay()
	if (!lighting_reserved)
		return FALSE
	if (x == 1 || y == 1 || x == world.maxx || y == world.maxy)
		return FALSE
	var/area/A = get_area(src)
	if (!A || !A.dynamic_lighting || A.lighting_reserved_clearance_enabled != TRUE)
		return FALSE
	for (var/turf/T in range(1, src))
		if (!T.lighting_reserved)
			return FALSE
	return TRUE

// Clearing a reservation exposes the neighboring halo as well. Existing corner
// luminosities and source memberships are current even while overlays are absent.
/// Gives a previously reserved turf its lighting overlay.
/turf/proc/activate_reserved_lighting()
	if (!lighting_reserved)
		return
	lighting_reserved = FALSE
	if (lighting_startup_in_progress)
		// Never make a bulk-startup owner wait on its own readiness barrier.
		spawn()
			while (lighting_startup_in_progress)
				sleep(world.tick_lag)
			if (created_lighting_corners_and_overlays)
				refresh_reserved_lighting_halo()
		return
	if (!created_lighting_corners_and_overlays)
		return
	refresh_reserved_lighting_halo()

/// Builds lighting overlays on nearby turfs after a reserved turf is activated.
/turf/proc/refresh_reserved_lighting_halo()
	for (var/turf/T in range(1, src))
		if (!T.omit_reserved_lighting_overlay())
			T.lighting_build_overlay()
			if (T.lighting_overlay)
				T.lighting_overlay.TOD = time_of_day
				T.lighting_overlay.update_overlay()
				if (processes.time_of_day_change && processes.time_of_day_change.setup_lighting)
					T.lighting_overlay.invisibility = 0

// Storeys (loft_storeys.dm) share their tiles' lighting corners, so a lamp on
// a loft draws a glow on the room below too; that glow is kept as a sensory
// effect. A real z-level floor stops light (a light source lights only its own
// z), so anything that needs light to work (reading, research, sketching,
// light-shy creatures) counts only light from storeys connected to the viewer:
// the same storey, loft stairs or open loft floor (storey_connected).
/// Returns get_lumcount for viewer, without the light of sources a storey floor separates from it.
/turf/proc/storey_lumcount(atom/viewer, minlum = 0, maxlum = 1)
	if (!length(loft_pieces) || !viewer || !length(affecting_lights) || !lighting_overlay)
		return get_lumcount(minlum, maxlum)
	var/cut = 0
	for (var/datum/light_source/S in affecting_lights)
		if (!S.top_atom || !storey_blocks(S.top_atom, viewer))
			continue
		for (var/i = 1 to 4)
			var/datum/lighting_corner/C = get_corner(i)
			if (C && S.effect_str && (C in S.effect_str))
				cut += S.effect_str[C] * (S.applied_lum_r + S.applied_lum_g + S.applied_lum_b)
	return get_lumcount(minlum, maxlum, cut / 12)
