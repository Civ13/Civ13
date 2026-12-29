// Pictures a client loses when it logs in to a body.
//
// /mob/Login() empties client.images. Much of what a player sees is kept there
// (storey blanks, the dark of a cave, roofs, rain, the tornado), and whoever
// sends such a picture notes that it was sent, so as not to send it twice.
// After a login those notes are wrong: the picture is gone but still counted as
// shown, and nobody sends it again. A player back in their body after an admin
// ghost, after changing bodies or after a quick reconnect saw through cellar
// and loft walls, and lost roofs and rain.
//
// So both sides forget at each login: the notes kept on the client
// (login_images_reset) and those kept on the body (login_images_lost), which
// then draws its own again at once.

/// Forgets every picture this client was noted to hold. Call right after its images are emptied.
/client/proc/login_images_reset()
	weather_chunk_shown = null
	weather_chunk_fading = null
	weather_chunks_over = FALSE
	weather_tornado_shown = null
	creature_depth_shown = null
	if (free_view)
		qdel(free_view) // a turned view goes back to north up
	item_pile_images = null
	river_flood_images = null
	terrain_height_images = null
	antagonist_hud_images = null
	if (antagonist_hud)
		antagonist_hud_update(src)
	// Figures of people up on lofts, hidden from this client before (loft_storeys.dm).
	for (var/obj/effect/loft_tread/tread in loft_treads)
		if (tread.hidden_from)
			LAZYREMOVE(tread.hidden_from, src)
	// Pegs marked out for building (build_markers.dm).
	var/marked = FALSE
	var/list/pegs_shown = build_marker_shown()
	for (var/set_id in pegs_shown)
		var/list/viewers = pegs_shown[set_id]
		if (viewers && (src in viewers))
			viewers -= src
			marked = TRUE
	if (marked)
		build_markers_refresh()

/// Forgets every picture this body was noted to show its client, whose images a login just emptied, and draws them again.
/mob/proc/login_images_lost()
	return

/mob/living/human/login_images_lost()
	// A view left panned by a scope starts again from the body.
	if (looking)
		look_into_distance(src, FALSE)
	roofs_client = null
	loft_wall_sight_clear()
	loft_under_sight_clear()
	rock_storey_sight_clear()
	storey_dug_water_clear()
	below_deck_sight_clear(src)
	if (!client)
		return
	process_static_roofs()
	loft_wall_sight_update()
	loft_under_sight_update()
	storey_dug_water_update()
	if (istype(loft_floor, /obj/structure/loft/below_deck))
		below_deck_sight(src)
	loft_sight_moved(src, get_turf(src))

/mob/observer/ghost/login_images_lost()
	ghost_storey_sight_clear()
