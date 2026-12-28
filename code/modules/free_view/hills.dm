// Civ13 terrain-height adapter for shared 2.5D hills (core/core/modules/free_view/hills.dm).

/datum/free_view/civ13/fv_hills_enabled()
	if (!owner || owner.view_squash == 1 || !centre || !map || !map.terrain_height_file)
		return FALSE
	var/datum/terrain_heights/H = map.terrain_heights()
	return !!(H && H.rows_by_z["[centre.z]"])

/datum/free_view/civ13/fv_terrain_height_at(x, y, z)
	var/datum/terrain_heights/H = map?.terrain_heights()
	return H ? H.at(x, y, z) : 0

/datum/free_view/civ13/fv_building_level(turf/T)
	if (!reader)
		reader = new /datum/side_view(null, null)
	return reader.building_level(T)

/datum/free_view/civ13/fv_hill_displace_plane(plane_num)
	return plane_num != tilt_plane && plane_num != CHAT_PLANE && plane_num != TILT_HILL_PLANE && plane_num != SPACE_PLANE

/datum/free_view/civ13/fv_ledge_floor_plane()
	return FLOOR_PLANE

/// Compatibility aliases for Civ13 callers and probes.
/datum/free_view/proc/ground_of(atom/A)
	return fv_ground_of(A)

/datum/free_view/proc/hill_lift(atom/A)
	return fv_hill_lift(A)

/// Returns what is under the pointer, the client having reported object with params: the same, except on a hill in the tilted view.
/client/proc/pointed_on_hill(atom/object, params)
	if (!free_view?.hills?.len || !params)
		return object
	var/list/point = hud_mouse_pixels(params)
	var/list/found = point ? free_view.hill_pointed(object, point[1], point[2]) : null
	return found ? found["target"] : object
