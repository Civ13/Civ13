/obj/screen/plane_master
	screen_loc = "CENTER"
//	icon_state = "blank"
	appearance_flags = NO_CLIENT_COLOR | PLANE_MASTER | RESET_TRANSFORM | RESET_COLOR | RESET_ALPHA
	blend_mode = BLEND_OVERLAY

/// Hook to set up the backdrop for mymob. Does nothing by default.
/obj/screen/plane_master/proc/backdrop(mob/mymob)

/// Returns TRUE while this master is needed on its client's screen.
/obj/screen/plane_master/proc/wanted()
	return TRUE

// The client draws every plane that has a master on a hidden picture of its own, at least as big as the whole view,
// also when the plane is empty. Enlarged this much, all of the plane that fits in the view is a few pixels, and those
// are taken from far outside the map, so nothing of the plane shows.
#define PLANE_REST_SCALE 64
#define PLANE_REST_AWAY (4096 * PLANE_REST_SCALE)
/obj/screen/plane_master/var/tmp/resting = FALSE

/// Rests this master while its plane has nothing to show, so it costs the client next to nothing, or wakes it. Returns TRUE when that changed.
/obj/screen/plane_master/proc/rest(on)
	if(resting == on)
		return FALSE
	resting = on
	transform = own_matrix()
	return TRUE

/// Returns this master's transform while the view doesn't turn it.
/obj/screen/plane_master/proc/own_matrix()
	return resting ? matrix(PLANE_REST_SCALE, 0, PLANE_REST_AWAY, 0, PLANE_REST_SCALE, 0) : matrix()
#undef PLANE_REST_SCALE
#undef PLANE_REST_AWAY

/obj/screen/plane_master/game_world
	name = "game world plane master"
	plane = GAME_PLANE
	blend_mode = BLEND_OVERLAY
	appearance_flags = PLANE_MASTER
	invisibility	 = INVISIBILITY_LIGHTING

/obj/screen/plane_master/game_world/backdrop(mob/mymob)
	filters = list()
	// The 2.5D view draws walls, furniture and people on a plane of their own, so nothing is left here for the shadow
	// to show under, and the filter would cost the client more than all the rest of the picture.
	if(istype(mymob) && mymob.client && mymob.client.view_squash == 1 && mymob.client.ambient_occlusion_enabled())
		// Filters can spill past the visible silhouette. Shade without tint so
		// that spill stays black on the black line-of-sight background.
		// A sharp shadow with a soft rim round it looks like a blurred shadow (size 1 or more), which would take
		// a client without a graphics card longer than all the rest of the flat view.
		filters += filter(type="drop_shadow", x=sun_ambient_shadow_x(), y=-2, size=0, color="#00000046")
		filters += filter(type="outline", size=2, color="#0000002D")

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
	// The 2.5D view draws the weather on the ground (GROUND_WEATHER_LAYER). It needs the plane only while it still
	// holds pieces of a storm that were made for the flat view.
	if(C && C.weather_on_ground() && !(C.root_tree_presenter && !C.root_tree_presenter.retired && C.root_tree_presenter.scene_active))
		return C.weather_chunks_over
	if(weather_anywhere() || weather_zones_wet() || weather_chunk_images.len || weather_chunks_fading || global_radiation >= 300)
		return TRUE
	if(C)
		if(C.root_tree_presenter && !C.root_tree_presenter.retired && C.root_tree_presenter.scene_active)
			return TRUE
		var/area/A = get_area(C.eye || C.mob)
		if(A && A.plane == LIGHTING_PLANE && A.icon_state)
			return TRUE
	return FALSE

/// Rests LIGHTING_PLANE (weather) and WEATHER_ROOF_PLANE (*weather_roof) when no weather is active, waking them immediately whenever weather or root tree presentation needs them.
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
	var/want = (force_active && !weather_on_ground()) || weather_plane_needed(src)
	if(want)
		if(WPM.render_target != "*weather_roof" || WPM.alpha != 255)
			WPM.render_target = "*weather_roof"
			WPM.alpha = 255
		WPM.rest(FALSE)
		if(LPM.rest(FALSE))
			map_turn_forget_plane(LPM)
		if(!length(LPM.filters))
			LPM.filters = list(filter(type = "alpha", render_source = "*weather_roof", flags = MASK_INVERSE))
	else
		if(length(LPM.filters))
			LPM.filters = list()
		// Rested, never hidden: without its master a plane is drawn straight onto the screen, the weather as
		// a blank tile for each tile outdoors and the roof mask as the white tiles of los_presenter.
		if(LPM.rest(TRUE))
			map_turn_forget_plane(LPM)
		if(WPM.render_target || WPM.alpha)
			WPM.render_target = null
			WPM.alpha = 0
		WPM.rest(TRUE)

/// Has the view's turn lay plane master P again at its next drawing, after its transform was set from outside.
/client/proc/map_turn_forget_plane(obj/screen/plane_master/P)
	var/datum/map_turn/T = map_turn
	if(istype(T) && T.turned)
		T.turned -= P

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
	if(resting) // the 2.5D view draws the light on the ground (ground_light.dm)
		return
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

// The buttons look the same drawn straight on the screen, also while the whole screen is tinted, and the client is spared a
// hidden picture as big as the view. Only a film camera needs this master, to hide them by its alpha (film_camera_hud_plane()).
/obj/screen/plane_master/hud/wanted()
	return alpha != 255
