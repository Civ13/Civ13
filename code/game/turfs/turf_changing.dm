/// The underground levels once found (multiz/dug_underground.dm), shallowest
/// first: a cell there that opens forms the unformed rock around it.
var/global/list/underground_live_levels = list()

/// Hook called when the ground below this turf is opened. Does nothing by default.
/turf/proc/underground_opened()
	return

///Creates a new turf
/turf/proc/ChangeTurf(var/path, var/tell_universe=1, var/force_lighting_update = FALSE, datum/durable_nomads_event/nomads_event = null)
	if (!path)
		return
	// Construction/replacement is an explicit activation, including same-type use.
	activate_reserved_lighting()
	if(path == type)
		return src

	// This makes sure that turfs are not changed to space when one side is part of a zone
	overlays.Cut()
	var/old_density = density
	var/was_liquid_water = is_liquid_water(src)
	var/old_opacity = opacity
	var/old_dynamic_lighting = dynamic_lighting
	// Unlit fill (orbit vacuum, unformed rock) has no overlay to hand on.
	var/old_lighting_never = lighting_never
	var/list/old_affecting_lights = affecting_lights
	var/old_lighting_overlay = lighting_overlay
	// Turf refs are positional: after the replacement src is the new turf, so
	// the shared corners are saved by value and put back on it.
	var/datum/lighting_corner/old_corner_ne = corner_ne
	var/datum/lighting_corner/old_corner_se = corner_se
	var/datum/lighting_corner/old_corner_sw = corner_sw
	var/datum/lighting_corner/old_corner_nw = corner_nw
	var/old_radiation = radiation
	var/old_terrain_grade = terrain_grade
	var/old_pollution = pollution
	var/old_pollution_index = pollution_index
	// The rock index (storey_rock_index.dm) is about the rock under the tile, not its surface.
	var/old_rock_dug_lo = rock_dug_lo
	var/old_rock_dug_hi = rock_dug_hi
	var/old_rock_face_lo = rock_face_lo
	var/old_rock_face_hi = rock_face_hi
	// So are the rooms its cells are in (compartments.dm), until they are found again.
	var/datum/compartment/old_compartment = compartment
	var/list/old_compartment_storeys = compartment_storeys
	var/dmm_suite/preloader/old_dmm_preloader = dmm_preloader
	dmm_preloader = null
	var/turf/W
	if(nomads_event && ispath(path, /turf/floor/lava))
		W = new path(src, null, nomads_event)
	else
		W = new path(src)
	if (old_dmm_preloader)
		old_dmm_preloader.load(W)
	if (istype(W, /turf/sky) && !istype(W, /turf/sky/building/unformed) && !ground_placing && !(building_allocating_z && W.z == building_allocating_z))
		W.turf_base_new()
	if (!ground_placing && streamed_ground)
		ground_mark_turf_dirty(W)

	W.levelupdate()
	// Graded ground stays at its height when the turf on it changes.
	W.terrain_grade = old_terrain_grade
	W.rock_dug_lo = old_rock_dug_lo
	W.rock_dug_hi = old_rock_dug_hi
	W.rock_face_lo = old_rock_face_lo
	W.rock_face_hi = old_rock_face_hi
	W.compartment = old_compartment
	W.compartment_storeys = old_compartment_storeys
	// Ground pollution stays too (ploughing or flooring does not clean it).
	if (old_pollution || old_pollution_index)
		W.pollution_take_over(old_pollution, old_pollution_index)
	. =  W
//end of else
	lighting_overlay = old_lighting_overlay
	affecting_lights = old_affecting_lights
	corner_ne = old_corner_ne
	corner_se = old_corner_se
	corner_sw = old_corner_sw
	corner_nw = old_corner_nw
	// A replacement subtype may itself have a map-authored reservation default.
	// Restore graph ownership before activation can build any missing overlay.
	W.activate_reserved_lighting()
	rad_act(old_radiation)

	for (var/atom/A in contents)
		if (A.light)
			A.light.force_update = TRUE

	for (var/i = TRUE to 4)//Generate more light corners when needed. If removed - pitch black shuttles will come for your soul!
		if (get_corner(i)) // Already have a corner on this direction.
			continue
		set_corner(i, new/datum/lighting_corner(src, LIGHTING_CORNER_DIAGONAL[i]))

	if ((old_opacity != opacity) || (dynamic_lighting != old_dynamic_lighting) || force_lighting_update)
		reconsider_lights()

	if (dynamic_lighting != old_dynamic_lighting)
		if (dynamic_lighting)
			lighting_build_overlay()
		else
			lighting_clear_overlay()
	else if (old_lighting_never != lighting_never && created_lighting_corners_and_overlays)
		if (lighting_never)
			lighting_clear_overlay()
		else if (!lighting_overlay && !(map && (z in map.zlevels_without_lighting)))
			lighting_build_overlay()

	fix_broken_daylights()
	// While floors wait for refresh_deferred_floor_icons() it draws this one too, from its final neighbours.
	if (!floor_icon_updates_deferred || !istype(W, /turf/floor))
		update_icon()

	W.sync_fullbright_coverage()
	if (terrain_shading_applied)
		W.terrain_shade_refresh()
	if (underground_live_levels.len && !W.density && (W.z in underground_live_levels))
		W.underground_opened()
	if (old_density != W.density)
		power_point_barrier_changed(W, 0)
	else
		compartment_barrier_changed(W, 0) // compartments.dm: floor to vacuum and back
		if (W.density)
			free_views_tile_changed(W) // one wall for another
	sun_wall_geometry_changed(W)
	if (length(sewer_drains) && was_liquid_water != is_liquid_water(W))
		sewer_outfall_bank_changed(W)
	return W

/// Copies direction, icon and decals from other onto this turf. Returns FALSE when other is not the same type.
/turf/proc/transport_properties_from(turf/other)
	if(!istype(other, src.type))
		return FALSE
	src.set_dir(other.dir)
	src.icon_state = other.icon_state
	src.icon = other.icon
	// copy_overlays(other)
	src.underlays = other.underlays.Copy()
	if(other.decals)
		src.decals = other.decals.Copy()
		src.update_icon()
	return TRUE
