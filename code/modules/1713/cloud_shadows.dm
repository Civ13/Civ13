// Cloud over the sun (docs/sun-and-shadows.md, "Cloud"). The storms' own drawn
// shadow already darkens the ground under them (weather_chunks.dm). Here the cloud
// cover of the air grid (weather_air.dm) fades the shadows the sun casts there.
//
// Shadows are shared by every viewer, so they fade on the ground: every tile
// takes one of a few steps from the cloud over it, and only the shadows near a
// cell whose cloud changed are looked at again.

// Cover up to the first is broken cloud and changes nothing; from the second it is overcast.
#define CLOUD_THIN 0.2
#define CLOUD_THICK 0.8
// Steps from a crisp shadow (0) to one under an overcast sky.
#define CLOUD_SHADOW_STEPS 4
// Share an overcast sky takes from a cast shadow, and from the shade pooled under a crown.
#define CLOUD_SHADOW_LOSS 0.9
#define CLOUD_POOL_LOSS 0.5
// A cell's shadows follow its cloud once it has changed by this much.
#define CLOUD_SHADOW_CHANGE 0.1
#define CLOUD_SHADOW_INTERVAL (30 SECONDS)

var/global/cloud_shadows_next = 0
// TRUE while a change of cloud is being drawn into the shadows.
var/global/cloud_shadows_busy = FALSE

/datum/weather_air_grid
	/// The cloud over each cell that the shadows are drawn for.
	var/tmp/list/shadow_cloud = null
	/// Number of coarse cells marked dirty in the latest shadow_cloud_take() pass.
	var/tmp/shadow_cloud_changed_count = 0

/obj/effect/sun_tree_shadow/var/tmp/list/sun_soft_twins = null // lazy: this shadow at each cloud step

/// Returns how overcast cloud cover from 0 to 1 is: 0 for broken cloud, 1 for a closed sky.
/proc/cloud_thickness(cover)
	return clamp((cover - CLOUD_THIN) / (CLOUD_THICK - CLOUD_THIN), 0, 1)

/// Returns how far cloud fades the shadows on T, from 0 (crisp) to CLOUD_SHADOW_STEPS.
/proc/cloud_shadow_step_at(turf/T)
	if (!T || !weather_air || !weather_air.shadow_cloud || !map || map.sun_sky == SUN_SKY_NONE || map.sun_sky == SUN_SKY_DUST || orbit_world())
		return 0
	return round(CLOUD_SHADOW_STEPS * cloud_thickness(weather_air.value_at(weather_air.shadow_cloud, T.x, T.y)), 1)

/// Returns the alpha a cast shadow of this alpha keeps at a cloud step.
/proc/cloud_shadow_alpha(alpha, step)
	return round(alpha * (1 - CLOUD_SHADOW_LOSS * step / CLOUD_SHADOW_STEPS))

/// Returns shared shadow S as cloud on turf T fades it. S may be null.
/proc/cloud_softened_shadow(obj/effect/sun_tree_shadow/S, turf/T)
	return S ? S.cloud_softened(cloud_shadow_step_at(T)) : null

/// Returns this shadow faded to a cloud step, shared by every caster of it at that step.
/obj/effect/sun_tree_shadow/proc/cloud_softened(step)
	if (!step)
		return src
	if (!sun_soft_twins)
		sun_soft_twins = new /list(CLOUD_SHADOW_STEPS)
	var/obj/effect/sun_tree_shadow/D = sun_soft_twins[step]
	if (D)
		return D
	D = new /obj/effect/sun_tree_shadow(null)
	D.appearance = appearance
	D.dir = dir // an atom's appearance copy leaves its own dir
	D.alpha = cloud_shadow_alpha(alpha, step)
	D.sun_cast_by(list(sun_az, sun_el), list("cloud", src, step))
	// The overlays keep an alpha of their own. The pool under a crown is shade from the whole sky, so more of it stays.
	var/list/soft_overlays = list()
	for (var/O in overlays)
		var/image/P = new
		P.appearance = O
		if (P.icon_state == "pool")
			P.alpha = round(P.alpha * (1 - CLOUD_POOL_LOSS * step / CLOUD_SHADOW_STEPS))
		else
			P.alpha = cloud_shadow_alpha(P.alpha, step)
		soft_overlays += P
	D.overlays = soft_overlays
	sun_soft_twins[step] = D
	return D

/// Takes up the cloud cells that have changed. Returns the cells whose shadows may differ, as a list of flags by cell, or null.
/datum/weather_air_grid/proc/shadow_cloud_take()
	if (!shadow_cloud || shadow_cloud.len != cloud.len)
		shadow_cloud = new /list(cloud.len)
		for (var/i in 1 to cloud.len)
			shadow_cloud[i] = 0
	shadow_cloud_changed_count = 0
	. = null
	for (var/row = 0, row < rows, row++)
		for (var/col = 0, col < cols, col++)
			var/i = index(col, row)
			if (abs(cloud[i] - shadow_cloud[i]) < CLOUD_SHADOW_CHANGE)
				continue
			var/c_lo = max(col - 1, 0)
			var/c_hi = min(col + 1, cols - 1)
			var/r_lo = max(row - 1, 0)
			var/r_hi = min(row + 1, rows - 1)
			var/all_thin = TRUE
			var/all_thick = TRUE
			for (var/c in c_lo to c_hi)
				for (var/r in r_lo to r_hi)
					var/j = index(c, r)
					if (shadow_cloud[j] > CLOUD_THIN || cloud[j] > CLOUD_THIN)
						all_thin = FALSE
					if (shadow_cloud[j] < CLOUD_THICK || cloud[j] < CLOUD_THICK)
						all_thick = FALSE
			shadow_cloud[i] = cloud[i]
			if (all_thin || all_thick)
				continue
			if (!.)
				. = new /list(cloud.len)
			// A tile's cloud is blended from the cells round it (blend_at).
			for (var/c in c_lo to c_hi)
				for (var/r in r_lo to r_hi)
					var/j = index(c, r)
					if (!.[j])
						.[j] = TRUE
						shadow_cloud_changed_count++

/// Fades or sharpens the ground shadows where the cloud has changed (weather_air_step() calls it).
/proc/cloud_shadows_step()
	set waitfor = FALSE
	if (!weather_air || !sun_enabled() || map.sun_sky == SUN_SKY_NONE || map.sun_sky == SUN_SKY_DUST || cloud_shadows_busy || sun_shadows_busy || world.time < cloud_shadows_next)
		return
	cloud_shadows_next = world.time + CLOUD_SHADOW_INTERVAL
	var/datum/weather_air_grid/air = weather_air
	var/list/changed = air.shadow_cloud_take()
	if (!sun_tree_angles || (!changed && !length(sun_mast_casters)))
		return // no sun, or nothing changed: the next one casts its shadows under this cloud
	cloud_shadows_busy = TRUE
	try
		if (changed && sun_shadow_casters)
			for (var/idx = 1, idx <= sun_shadow_casters.len, idx++)
				if (!sun_tree_angles || weather_air != air || idx > sun_shadow_casters.len)
					break
				var/obj/structure/wild/W = sun_shadow_casters[idx]
				if (!QDELETED(W) && isturf(W.loc) && changed[air.cell_of(W.loc)])
					W.sun_shadow_update()
				CHECK_TICK
		if (changed && wall_sun && sun_tree_angles && weather_air == air)
			wall_sun.cloud_changed(changed)
		// Masts sail from one cloud to the next, so each is looked at.
		if (sun_mast_casters && sun_tree_angles)
			for (var/obj/structure/vehicleparts/movement/sail/S in sun_mast_casters.Copy())
				if (!sun_tree_angles)
					break
				if (!QDELETED(S))
					S.sun_mast_shadow_update()
				CHECK_TICK
	catch (var/exception/e)
		cloud_shadows_busy = FALSE
		throw e
	cloud_shadows_busy = FALSE

/// Shows the wall shadows in the changed cells again under the cloud there now.
/datum/sun_wall_shadows/proc/cloud_changed(list/changed)
	var/datum/weather_air_grid/air = weather_air
	if (!air || !changed || !shown || !shown.len)
		return
	if (air.shadow_cloud_changed_count > 0 && isnum(surface_z) && surface_z >= 1 && surface_z <= world.maxz && air.shadow_cloud_changed_count * 256 < shown.len)
		for (var/row = 0, row < air.rows, row++)
			for (var/col = 0, col < air.cols, col++)
				if (!changed[air.index(col, row)])
					continue
				if (weather_air != air || !sun_tree_angles)
					return
				var/x1 = col * 16 + 1
				var/y1 = row * 16 + 1
				if (x1 > world.maxx || y1 > world.maxy)
					continue
				var/x2 = min(world.maxx, (col + 1) * 16)
				var/y2 = min(world.maxy, (row + 1) * 16)
				for (var/turf/T in block(locate(x1, y1, surface_z), locate(x2, y2, surface_z)))
					var/obj/effect/sun_wall_shadow/I = shown[T]
					if (I && !QDELETED(I) && cloud_shadow_step_at(T) != I.cloud_step)
						show(T, I.rows)
				CHECK_TICK
		return
	for (var/turf/T in shown.Copy())
		if (weather_air != air || !sun_tree_angles)
			return
		if (T && changed[air.cell_of(T)])
			var/obj/effect/sun_wall_shadow/I = shown[T]
			if (I && !QDELETED(I) && cloud_shadow_step_at(T) != I.cloud_step)
				show(T, I.rows)
		CHECK_TICK

#undef CLOUD_THIN
#undef CLOUD_THICK
#undef CLOUD_SHADOW_STEPS
#undef CLOUD_SHADOW_LOSS
#undef CLOUD_POOL_LOSS
#undef CLOUD_SHADOW_CHANGE
#undef CLOUD_SHADOW_INTERVAL
