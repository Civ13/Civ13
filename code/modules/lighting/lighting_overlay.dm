/var/list/lighting_update_overlays  = list()	// List of lighting overlays queued for update.

// TRUE when daylight is added on each client's light mask plane master
// (plane_master.dm) rather than baked into every overlay's matrix here. The
// server then changes the time of day with one appearance per client instead
// of a 350k-overlay sweep. Needs the V2 mask plane; off by default (config
// DAYNIGHT_CLIENT_TINT) until the look is signed off.
/// Returns TRUE when daylight tint is applied on the client side.
/proc/daylight_on_client()
	return LIGHTING_COMPOSITION_V2 && config && config.daynight_client_tint

// The daylight term for a cell: its luminosity times its window coefficient.
/// Returns the current daylight luminosity scaled by window_coeff.
/proc/daylight_lum(window_coeff = 1)
	return daylight_level() * window_coeff

// BYOND only shows a dark turf (luminosity 0) within the viewer's see_in_dark,
// so native visibility must count daylight even when the client draws it.
// Without daylight in the mask, every daylit tile beyond see_in_dark was sent
// as unseen: a climber's or Look into Distance's far view came out black.
/// Returns TRUE when the current time of day is bright enough to reveal turfs.
/proc/daylight_reveals_turfs()
	return daylight_level() > 0

/atom/movable/lighting_overlay
	name			 = ""

	icon			 = 'icons/effects/lighting_corners.dmi' // four directions, so the light turns with a turned map (tests/sprites/create_lighting_corners.py)
	color			= LIGHTING_BASE_MATRIX

	mouse_opacity	= FALSE
	// Set here and not in New(): each change of a look costs time, and start-up makes one per turf.
	#if LIGHTING_COMPOSITION_V2
	plane			= LIGHTING_MASK_PLANE
	blend_mode	   = BLEND_OVERLAY
	#else
	plane			= LIGHTING_PLANE
	blend_mode	   = BLEND_MULTIPLY
	#endif
	layer			= 13 // above everything, weather effects included
	invisibility	 = INVISIBILITY_LIGHTING

	simulated = FALSE
	anchored = TRUE
	flags = NOREACT

	var/needs_update = FALSE
	var/TOD = "Midday"
	// TRUE when a light source (not daylight) reaches one of the corners.
	var/tmp/light_lit = FALSE
	// The committed matrix lives in the shared appearance (color); a private
	// last_color copy per overlay cost about 500 bytes times ~350k Gaia turfs.
	var/tmp/color_committed = FALSE
	var/last_luminosity
	// Slot in lighting_overlay_list, so leaving it is O(1). That list holds
	// one overlay per lit turf (about a million on Gaia), and `list -= src`
	// scanned it: about 1 ms per destroyed overlay, seconds per season sweep.
	var/tmp/registry_index = 0
	/// When its colour last changed, for screens that colour what stands by its tile's light (free_view/tilt.dm).
	var/tmp/changed_at = 0

/atom/movable/lighting_overlay/pre_bullet_act(var/obj/item/projectile/P)
	return FALSE

/atom/movable/lighting_overlay/New(var/atom/loc, var/no_update = FALSE)
	var/turf/reserved_turf = loc
	if (isturf(reserved_turf) && reserved_turf.lighting_reserved)
		if (isturf(reserved_turf) && reserved_turf.omit_reserved_lighting_overlay())
			// Deferred cleanup must never clear an overlay activated after refusal.
			src.loc = null
			qdel(src)
			return
	// Nothing a movable does in New() applies to these, and start-up makes one per turf.
	if (!lighting_bulk_overlay_pass)
		. = ..()
	if (verbs.len)
		verbs.Cut()

	var/turf/T		 = loc // If this runtimes at least we'll know what's creating overlays in things that aren't turfs.
	if (T)
		T.lighting_overlay = src
		T.luminosity	   = FALSE
		T.sync_fullbright_coverage()

	if (no_update)
		return

	if (!(lighting_defer_initial_render && lighting_bulk_overlay_pass))
		update_overlay()

	// so observers can actually see things
	if (!ticker || ticker.current_state == GAME_STATE_PREGAME)
		invisibility = 100

	lighting_overlay_register()

/// Adds this overlay to the global lighting overlay list if it is not already there.
/atom/movable/lighting_overlay/proc/lighting_overlay_register()
	if (registry_index && registry_index <= lighting_overlay_list.len && lighting_overlay_list[registry_index] == src)
		return
	lighting_overlay_list += src
	registry_index = lighting_overlay_list.len

// Swap-remove: the last overlay takes this slot. Order is not meaningful.
/// Removes this overlay from the global lighting overlay list.
/atom/movable/lighting_overlay/proc/lighting_overlay_unregister()
	var/index = registry_index
	registry_index = 0
	var/count = lighting_overlay_list.len
	if (!index || index > count || lighting_overlay_list[index] != src)
		// Added without a slot (direct list edits): fall back to the scan.
		lighting_overlay_list -= src
		return
	if (index != count)
		var/atom/movable/lighting_overlay/last = lighting_overlay_list[count]
		lighting_overlay_list[index] = last
		if (istype(last))
			last.registry_index = index
	lighting_overlay_list.len = count - 1

/atom/movable/lighting_overlay/Destroy()
	var/turf/T   = loc
	if (istype(T) && T.lighting_overlay == src)
		T.lighting_overlay = null

		T.luminosity = TRUE

	lighting_update_overlays -= src
	ground_light_rev++

	..()

/atom/movable/lighting_overlay/Destroy()
	lighting_overlay_unregister()
	..()

/// Returns a copy of list L, or an empty list if L is not a list.
/proc/copylist(var/list/L)
	if (!L || !islist(L))
		return list()
	return L.Copy()

/// Queues this overlay for the lighting process, once however often it is asked.
/atom/movable/lighting_overlay/proc/queue_update()
	if (needs_update)
		return
	#if CIV13_ROOT_TREE_PRESENTATION
	root_tree_light_changed(loc)
	#endif
	needs_update = TRUE
	lighting_update_overlays += src

/// Recomputes this overlay's colour and alpha from the light at its turf's corners.
/atom/movable/lighting_overlay/proc/update_overlay()
	var/turf/T = loc
	if (!T || !istype(T)) // Erm...
		if (loc)
			warning("A lighting overlay realised its loc was NOT a turf (actual loc: [loc], [loc.type]) in update_overlay() and got pooled!")

		else
			warning("A lighting overlay realised it was in nullspace in update_overlay() and got pooled!")

		qdel(src)
		return
	var/client_tint = daylight_on_client()
	// On the client the mask's alpha is the cell's window coefficient (the
	// matrix's constant alpha below), so the plane master's matrix adds
	// daylight times alpha: full outside, half indoors. BYOND folds the alpha
	// var into a colour matrix, so the coefficient is written into the matrix.
	var/TOD_lum = client_tint ? 0 : daylight_lum(T.get_window_coeff())
	// Daylight takes the sun's colour (sun_shadows.dm) on maps with a sun.
	var/list/sun_tint = sun_daylight_tint()
	var/TOD_r
	var/TOD_g
	var/TOD_b
	if (sun_tint)
		TOD_r = TOD_lum * sun_tint[1]
		TOD_g = TOD_lum * sun_tint[2]
		TOD_b = TOD_lum * sun_tint[3]
	else
		TOD_r = TOD_lum
		TOD_g = TOD_lum
		TOD_b = TOD_lum
	// Opt-in masks compose on a separate light-only plane.
	blend_mode = LIGHTING_COMPOSITION_V2 ? BLEND_OVERLAY : BLEND_MULTIPLY
	var/current_color = color
	var/list/current_matrix = islist(current_color) ? current_color : null
	var/list/L = current_matrix ? current_matrix.Copy() : list()

	var/anylums = FALSE

	for (var/ci = 1 to 4)
		var/datum/lighting_corner/C
		var/i = 0
		switch (ci)
			if (1)
				C = T.corner_ne
				i = AR
			if (2)
				C = T.corner_se
				i = GR
			if (3)
				C = T.corner_sw
				i = RR
			if (4)
				C = T.corner_nw
				i = BR
		if (!C)
			continue

		var/adjusted_r = C.lum_r + TOD_r
		var/adjusted_g = C.lum_g + TOD_g
		var/adjusted_b = C.lum_b + TOD_b

		var/mx = max(adjusted_r, adjusted_g, adjusted_b) // Scale it so 1 is the strongest lum, if it is above 1.
		anylums += mx
		. = 1.0 // factor
		if (mx > 1)
			. = 1.0 / mx

		L[i]   = adjusted_r * .
		L[i + 1]   = adjusted_g * .
		L[i + 2]   = adjusted_b * .

	var/matrix_len = L.len
	if (matrix_len >= 20)
		// Daylight goes in with the corners. A streamed tile starts in the colour of its area, which holds it here (ground_daylight.dm).
		L[17] = 0
		L[18] = 0
		L[19] = 0
		L[20] = client_tint ? T.get_window_coeff() : 1

	light_lit = anylums > 0
	// With daylight on the client the matrix leaves it out, but the turf is
	// still lit for BYOND's own sight (daylight_reveals_turfs).
	var/new_luminosity = light_lit || (client_tint && daylight_reveals_turfs())

	// Check against last values for early return (the committed matrix in color)
	if (color_committed && current_matrix && last_luminosity == new_luminosity && matrix_len == current_matrix.len)
		var/identical = TRUE
		for (var/i in 1 to matrix_len)
			if (L[i] != current_matrix[i])
				identical = FALSE
				break
		if (identical)
			return

	// An unchanged update must not withdraw/re-publish client tree images.
	// Pending-corner notifications retain the still-displayed committed mask.
	#if CIV13_ROOT_TREE_PRESENTATION
	root_tree_light_changed(loc)
	#endif
	// Update last values and apply changes
	last_luminosity = new_luminosity
	color = L
	color_committed = TRUE
	changed_at = world.time
	ground_light_rev++
	luminosity = new_luminosity
