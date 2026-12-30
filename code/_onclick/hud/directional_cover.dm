// Personal, non-interactive markers for the approved parapet demo. This does
// not call the randomized projectile verdict or inspect possible attackers.
/// Returns TRUE when directional cover display is on by default for the current map, such as team deathmatch.
/proc/directional_cover_tdm_default()
	if (!map)
		return FALSE
	return tactical_cover_mode_active()

/datum/client_preference/directional_cover_tdm
	description = "Show directional cover"
	key = "DIRECTIONAL_COVER_TDM"

/datum/client_preference/directional_cover_tdm/may_toggle(mob/preference_mob)
	return directional_cover_tdm_default()

/datum/client_preference/directional_cover_tdm/toggled(mob/preference_mob, enabled)
	if (ishuman(preference_mob))
		var/mob/living/human/H = preference_mob
		H.update_directional_cover()

/datum/client_preference/directional_cover_other
	description = "Show directional cover"
	key = "DIRECTIONAL_COVER_OTHER"
	enabled_by_default = FALSE

/datum/client_preference/directional_cover_other/may_toggle(mob/preference_mob)
	return !directional_cover_tdm_default()

/datum/client_preference/directional_cover_other/toggled(mob/preference_mob, enabled)
	if (ishuman(preference_mob))
		var/mob/living/human/H = preference_mob
		H.update_directional_cover()

/client/var/list/directional_cover_images
/client/var/turf/directional_cover_tile
/client/var/directional_cover_edges = 0
/client/var/directional_cover_low = FALSE

/// Removes the directional cover markers from this client's view.
/client/proc/clear_directional_cover()
	if (directional_cover_images)
		images -= directional_cover_images
		directional_cover_images = null
	directional_cover_tile = null
	directional_cover_edges = 0
	directional_cover_low = FALSE

// Parapets protect the tile they border, not neighboring tiles. Read only
// visible standing defenses on that same tile; no scans of adjacent space.
/// Returns the directions of parapet barriers on turf T that the viewer can see.
/proc/directional_cover_parapet_edges(turf/T, viewer_see_invisible)
	var/edges = 0
	for (var/obj/structure/window/barrier/B in T) // any storey: a parapet hidden from this viewer is skipped below
		if (QDELETED(B) || B.loc != T || B.incomplete || B.alpha <= 0 || B.invisibility > viewer_see_invisible || !(B.dir in cardinal))
			continue
		if (istype(B, /obj/structure/window/barrier/rock/parapet) || istype(B, /obj/structure/window/barrier/sandstone/parapet))
			edges |= B.dir
	return edges

/// Updates the directional cover markers shown to this human's client based on nearby parapets.
/mob/living/human/proc/update_directional_cover()
	var/client/C = client
	if (!C)
		return
	var/preference_key = directional_cover_tdm_default() ? "DIRECTIONAL_COVER_TDM" : "DIRECTIONAL_COVER_OTHER"
	if (!C.is_preference_enabled(preference_key) || C.mob != src || (C.eye && C.eye != src) || !isturf(loc) || stat != CONSCIOUS || is_blind(src))
		if (C.directional_cover_tile)
			C.clear_directional_cover()
		return
	var/turf/T = loc
	var/use_tactical = tactical_cover_mode_active()
	var/edges = 0
	var/list/edge_grades
	if (use_tactical)
		edge_grades = list()
		for (var/edge in cardinal)
			var/g = tactical_cover_edge_grade(T, edge, src)
			if (g > TACTICAL_COVER_NONE)
				edges |= edge
				edge_grades["[edge]"] = g
	else
		edges = directional_cover_parapet_edges(T, see_invisible)
	if (!edges)
		if (C.directional_cover_tile)
			C.clear_directional_cover()
		return
	var/low = !!(prone || lying)
	if (C.directional_cover_tile == T && C.directional_cover_edges == edges && C.directional_cover_low == low)
		return
	C.clear_directional_cover()
	C.directional_cover_tile = T
	C.directional_cover_edges = edges
	C.directional_cover_low = low
	C.directional_cover_images = list()
	for (var/edge in cardinal)
		if (!(edges & edge))
			continue
		var/is_strong = low
		if (use_tactical && edge_grades["[edge]"] == TACTICAL_COVER_FULL)
			is_strong = TRUE
		var/image/marker = image('icons/effects/directional_cover.dmi', T, is_strong ? "stronger" : "partial", MOB_LAYER + 3, edge)
		marker.plane = GAME_PLANE
		marker.mouse_opacity = 0
		C.directional_cover_images += marker
	C.images += C.directional_cover_images
