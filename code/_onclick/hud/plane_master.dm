/obj/screen/plane_master
	screen_loc = "CENTER"
//	icon_state = "blank"
	appearance_flags = NO_CLIENT_COLOR | PLANE_MASTER | RESET_TRANSFORM | RESET_COLOR | RESET_ALPHA
	blend_mode = BLEND_OVERLAY

/// Hook to set up the backdrop for mymob. Does nothing by default.
/obj/screen/plane_master/proc/backdrop(mob/mymob)

/obj/screen/plane_master/game_world
	name = "game world plane master"
	plane = GAME_PLANE
	blend_mode = BLEND_OVERLAY
	appearance_flags = PLANE_MASTER
	invisibility	 = INVISIBILITY_LIGHTING

/obj/screen/plane_master/game_world/backdrop(mob/mymob)
	filters = list()
	if(istype(mymob) && mymob.client && mymob.client.ambient_occlusion_enabled())
		// Filters can spill past the visible silhouette. Shade without tint so
		// that spill stays black on the black line-of-sight background.
		filters += filter(type="drop_shadow", x=sun_ambient_shadow_x(), y=-2, size=4, color="#000000AA")

// Default on; preferences that are not loaded yet keep the usual look.
/// Returns TRUE when this client has ambient occlusion enabled.
/client/proc/ambient_occlusion_enabled()
	if(!prefs)
		return TRUE
	return is_preference_enabled(/datum/client_preference/ambient_occlusion)

/// Refreshes the ambient occlusion effect on this client's game world plane.
/client/proc/refresh_ambient_occlusion()
	if(!mob || !mob.hud_used)
		return
	var/obj/screen/plane_master/game_world/G = mob.hud_used.plane_masters["[GAME_PLANE]"]
	if(!istype(G))
		return
	G.backdrop(mob)
	// An active root tree compositor holds this plane's filters on its scene
	// plane. Move the new list into that lease instead of retiring it, so its
	// tree masks stay in place, including while capture is suspended.
	var/datum/root_tree_presenter/P = root_tree_presenter
	if(P && !P.retired && P.scene_active && P.game_plane == G && P.scene_plane)
		P.original_filters = length(G.filters) ? G.filters.Copy() : list()
		P.scene_plane.filters = P.original_filters.Copy()
		G.filters = list()

/obj/screen/plane_master/lighting
	name = "lighting plane master"
	plane = LIGHTING_PLANE
	layer = LIGHTING_LAYER
	blend_mode = BLEND_MULTIPLY
	invisibility = INVISIBILITY_LEVEL_TWO
	appearance_flags = NO_CLIENT_COLOR | PLANE_MASTER
	mouse_opacity = 0

/obj/screen/plane_master/lighting/New()
	..()
	// Weather is drawn on this plane. Roofed areas cut it away (weather_chunks.dm).
	filters += filter(type = "alpha", render_source = "*weather_roof", flags = MASK_INVERSE)
	#if LIGHTING_COMPOSITION_V2
	// Weather remains on plane 3; it must never share the tile RGB surface.
	blend_mode = BLEND_OVERLAY
	invisibility = 0
	#endif

/obj/screen/plane_master/lighting/backdrop(mob/mymob)
	if(mymob && mymob.client)
		mymob.client.sync_weather_planes()

/// Returns TRUE when the weather plane (LIGHTING_PLANE) and its roof mask (*weather_roof) are actively needed for C.
/proc/weather_plane_needed(client/C = null)
	#if !LIGHTING_COMPOSITION_V2
	return TRUE
	#endif
	if(weather_anywhere() || weather_zones_wet() || weather_chunk_images.len || weather_chunks_fading || global_radiation >= 300)
		return TRUE
	if(C)
		if(C.root_tree_presenter && !C.root_tree_presenter.retired && C.root_tree_presenter.scene_active)
			return TRUE
		var/area/A = get_area(C.eye || C.mob)
		if(A && A.plane == LIGHTING_PLANE && A.icon_state)
			return TRUE
	return FALSE

/// Gates LIGHTING_PLANE (weather) and WEATHER_ROOF_PLANE (*weather_roof) off when no weather is active, reattaching immediately whenever weather or root tree presentation needs them.
/client/proc/sync_weather_planes(force_active = FALSE)
	#if !LIGHTING_COMPOSITION_V2
	return
	#endif
	if(!mob || !mob.hud_used)
		return
	var/obj/screen/plane_master/lighting/LPM = mob.hud_used.plane_masters["[LIGHTING_PLANE]"]
	var/obj/screen/plane_master/weather_roof_mask/WPM = mob.hud_used.plane_masters["[WEATHER_ROOF_PLANE]"]
	if(!LPM || !WPM || LPM.render_target)
		return
	var/want = force_active || weather_plane_needed(src)
	if(want)
		if(WPM.invisibility != 0 || WPM.render_target != "*weather_roof" || WPM.alpha != 255)
			WPM.invisibility = 0
			WPM.render_target = "*weather_roof"
			WPM.alpha = 255
		if(LPM.invisibility != 0)
			LPM.invisibility = 0
		if(!length(LPM.filters))
			LPM.filters = list(filter(type = "alpha", render_source = "*weather_roof", flags = MASK_INVERSE))
	else
		if(length(LPM.filters))
			LPM.filters = list()
		if(LPM.invisibility != 101)
			LPM.invisibility = 101
		// Keep WPM.invisibility = 0 so BYOND still masters WEATHER_ROOF_PLANE at alpha 0 (invisibility = 101 un-masters the plane and leaks white los_presenter roof-mask quads onto the screen).
		if(WPM.invisibility != 0 || WPM.render_target || WPM.alpha)
			WPM.invisibility = 0
			WPM.render_target = null
			WPM.alpha = 0

/// Updates weather plane gating for every connected client and syncs active free_view turned planes.
/proc/sync_all_weather_planes(force_active = FALSE)
	for(var/client/C in clients)
		C.sync_weather_planes(force_active)
		if(C.free_view)
			C.free_view.sync_plane_masters()

// Plain integer counters (zero global-init proc cost) tracking whether any atom has ever entered gated optional world planes this round.
var/global/free_view_underfloor_count = 0
var/global/free_view_roof_plane_count = 0
var/global/free_view_concert_light_count = 0

/// Marks an optional world plane as active this round and attaches its master on any active free_view immediately.
/proc/free_view_plane_used(plane_num)
	var/woke = FALSE
	switch(plane_num)
		if(UNDERFLOOR_PLANE)
			if(!free_view_underfloor_count)
				woke = TRUE
			free_view_underfloor_count++
		if(ROOF_PLANE)
			if(!free_view_roof_plane_count)
				woke = TRUE
			free_view_roof_plane_count++
		if(CONCERT_LIGHT_PLANE)
			if(!free_view_concert_light_count)
				woke = TRUE
			free_view_concert_light_count++
	if(woke)
		for(var/client/C in clients)
			if(C.free_view)
				C.free_view.sync_plane_masters()

/obj/screen/plane_master/storey_dark/backdrop(mob/mymob)
	var/mob/living/human/H = ishuman(mymob) ? mymob : null
	invisibility = (H && H.rock_dark_images) ? 0 : 101

/obj/screen/plane_master/light_mask
	name = "experimental light-only plane master"
	plane = LIGHTING_MASK_PLANE
	blend_mode = BLEND_MULTIPLY
	invisibility = 0
	appearance_flags = NO_CLIENT_COLOR | PLANE_MASTER
	mouse_opacity = 0
	var/tmp/last_lighting_bypass
	var/tmp/last_daylight
	var/tmp/list/last_sun_tint

/obj/screen/plane_master/light_mask/backdrop(mob/mymob)
	#if LIGHTING_COMPOSITION_V2
	var/bypass = mymob && mymob.see_invisible >= INVISIBILITY_LEVEL_TWO
	// With daylight on the client (lighting_overlay.dm) the mask's alpha is the
	// cell's window coefficient, so the alpha column adds daylight times it.
	var/daylight = daylight_on_client() ? daylight_lum() : 0
	// Daylight takes the sun's colour (sun_shadows.dm) on maps with a sun.
	var/list/sun_tint = sun_daylight_tint()
	if(!isnull(last_lighting_bypass) && last_lighting_bypass == bypass && last_daylight == daylight && last_sun_tint == sun_tint)
		return
	last_lighting_bypass = bypass
	last_daylight = daylight
	last_sun_tint = sun_tint
	var/day_r = sun_tint ? daylight * sun_tint[1] : daylight
	var/day_g = sun_tint ? daylight * sun_tint[2] : daylight
	var/day_b = sun_tint ? daylight * sun_tint[3] : daylight
	// Explicit white coverage marks intentionally mask-free visible tiles.
	// Only uncovered pixels on this light-only plane are made black.
	color = bypass ? list(0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1) : list(1,0,0,0,0,1,0,0,0,0,1,0,day_r,day_g,day_b,0,0,0,0,1)
	#endif

/// Refreshes the lighting plane shown to this mob.
/mob/proc/update_lighting_plane()
	if(!client || !hud_used)
		return
	var/obj/screen/plane_master/light_mask/P = hud_used.plane_masters["[LIGHTING_MASK_PLANE]"]
	if(P)
		P.backdrop(src)


/obj/screen/plane_master/hud
	name = "hud plane master"
	plane = HUD_PLANE
	blend_mode = BLEND_OVERLAY
	appearance_flags = NO_CLIENT_COLOR | PLANE_MASTER