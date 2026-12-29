// Presentation-only coverage. This is not a light source and cannot reveal a
// hidden turf: normal native turf-root visibility still owns its appearance.
var/global/lighting_fullbright_count = 0

/atom/movable/lighting_fullbright
	name = ""
	icon = 'icons/effects/icon.png'
	plane = LIGHTING_MASK_PLANE
	layer = 13
	blend_mode = BLEND_OVERLAY
	color = list(0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1)
	invisibility = INVISIBILITY_LIGHTING
	mouse_opacity = FALSE
	anchored = TRUE
	simulated = FALSE
	luminosity = 0
	should_save = FALSE
	var/tmp/counted = TRUE

/atom/movable/lighting_fullbright/New()
	..()
	if(counted)
		lighting_fullbright_count++

/atom/movable/lighting_fullbright/Del()
	if(counted)
		counted = FALSE
		lighting_fullbright_count = max(0, lighting_fullbright_count - 1)
	..()

// Missing masks alone are not evidence of fullbright policy. Failed or pending
// dynamic lighting startup must remain dark rather than silently become white.
/// Returns TRUE when this turf needs a fullbright cover because it has no lighting overlay and is unlit.
/turf/proc/needs_fullbright_coverage()
	if(lighting_overlay)
		return FALSE
	var/area/A = get_area(src)
	return (A && !A.dynamic_lighting) || (map && map.zlevels_without_lighting.Find(z))

/// Adds or removes this turf's fullbright cover to match whether it needs one.
/turf/proc/sync_fullbright_coverage()
	#if LIGHTING_COMPOSITION_V2
	if(lighting_overlay && !lighting_fullbright_count)
		return // the usual case: lit, so no cover is needed, and none exists anywhere
	var/needed = needs_fullbright_coverage()
	if(!needed && !lighting_fullbright_count)
		return
	var/atom/movable/lighting_fullbright/retained
	for(var/atom/movable/lighting_fullbright/F in src)
		if(istype(F, /atom/movable/weather_anchor))
			continue
		if(needed && !retained)
			retained = F
		else
			// Detach synchronously, so repeated refreshes cannot see stale owners.
			if(F.counted)
				F.counted = FALSE
				lighting_fullbright_count = max(0, lighting_fullbright_count - 1)
			F.loc = null
			qdel(F)
	if(needed && !retained)
		new /atom/movable/lighting_fullbright(src)
	#endif

/// Syncs the fullbright cover on every turf in the world.
/proc/sync_fullbright_coverage_world()
	#if LIGHTING_COMPOSITION_V2
	var/work = 0
	for(var/turf/T in world)
		if(!T.lighting_overlay || lighting_fullbright_count)
			T.sync_fullbright_coverage()
		if(!(++work % 256) && environment_sweep_pause(work))
			work = 0
	#endif
