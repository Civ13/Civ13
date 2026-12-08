/// used to be called "reset_view" before we realized it already existed, but its
/// only purpose was to reset the eye and HUD overlays - what the fuck guys?
/// you really need to get better at nomenclature, I guess
/// The view this client returns to: widescreen unless the player chose square.
/client/proc/default_view()
	return is_preference_enabled(/datum/client_preference/square_view) ? SQUARE_VIEW : WORLD_VIEW

// The part of client.view the player sees, while the view is larger than
// that: the map control is zoomed so that it cuts the rest off (the orbit
// map turn prototype sends extra tiles this way, orbit_map_turn.dm). Null
// when the player sees all of client.view, which is nearly always.
/client/var/tmp/view_shown = null
// TRUE while the map control's zoom is fixed for view_shown and is not the
// player's own icon size.
/client/var/tmp/view_zoom_held = FALSE

/// Returns the view the player sees: client.view, or the part of it the map control shows.
/client/proc/shown_view()
	return view_shown ? view_shown : view

/// Returns the pixels of client.view cut off on each side, as list(left and right, bottom and top).
/client/proc/shown_view_pad()
	if (!view_shown)
		return list(0, 0)
	var/list/V = getviewsize(view_shown)
	var/list/G = getviewsize(view)
	return list(max(0, (G[1] - V[1]) * 16), max(0, (G[2] - V[2]) * 16))

/// Hook: screen objects were just laid out for shown_view().
/client/proc/hud_laid_out()
	if (orbit_map_turn)
		orbit_map_turn.sweep()

/// Hook: the map pane changed size.
/client/proc/map_pane_resized()
	if (orbit_map_turn)
		orbit_map_turn.refit()

/// Hook: the player chose icon size size for the map (0: stretch to fit).
/client/proc/map_icon_size_chosen(size)
	if (orbit_map_turn)
		orbit_map_turn.zoom_chosen(size)

/// Widens the default view by n tiles on every side (scope and look zoom).
/client/proc/widen_view(n)
	var/list/V = getviewsize(default_view())
	view = "[V[1] + 2 * n]x[V[2] + 2 * n]"

/// Puts the client on its default view, lays the HUD out for it again and
/// refits the map pane so the side panel takes the rest of the window.
/client/proc/apply_default_view()
	view = default_view()
	if (ishuman(mob))
		var/mob/living/human/H = mob
		if (H.hud_used)
			H.apply_hud_layout()
	if (istype(mob, /mob/new_player))
		var/mob/new_player/N = mob
		N.show_lobby_image()
	fit_viewport_soon()

/// Resets the client's zoom and view offset to defaults. Returns TRUE when a client was present.
/mob/proc/reset_zoom()
	if (client)
		client.view = client.default_view()
		client.pixel_x = FALSE
		client.pixel_y = FALSE
		return TRUE
	return FALSE
