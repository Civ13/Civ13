// Client-held ocean surface visual effects driven by SSenv_ocean.
//
// Draws directional swell/current streaks, open-water whitecaps and breaking
// coastal surf using shared, pooled client images on FLOOR_PLANE (layer 2.02).
// Nothing is added to turf overlays, no objects are created and nothing is
// saved. Calm or landlocked views pre-cull at coarse ocean cells in O(0) tile
// work, and steady views hit the per-client viewport dirty cache.

#define SEA_FX_LAYER 2.02 // above water turf, below glaze (2.03), shadows and objects
#define SEA_FX_MARGIN 6 // tiles kept ready past the edge of the view
#define SEA_FX_RECACHE_DIST 4 // tiles a client can move before rebuilding inside the margin
#define SEA_FX_POOL_MAX 1024 // cap recycled surface effect images kept for reuse
#define SEA_FX_SURF_WAVE 0.6 // minimum significant wave height in meters for coastal surf
#define SEA_FX_SURF_MID_WAVE 1.2 // medium breaking surf wave height in meters
#define SEA_FX_SURF_HEAVY_WAVE 2.2 // heavy breaking surf wave height in meters
#define SEA_FX_WHITECAP_WAVE 1.8 // minimum significant wave height in meters for whitecaps
#define SEA_FX_SWELL_WAVE 0.5 // minimum significant wave height in meters for swell streaks
#define SEA_FX_CURRENT_STREAK 0.08 // minimum current speed in tiles/s for current streaks
#define SEA_FX_STRONG_WAVE 1.2 // wave height in meters for stronger flow_*2 streaks
#define SEA_FX_STRONG_CURRENT 0.14 // current speed in tiles/s for stronger flow_*2 streaks
#define SEA_FX_CELL_STEP_SLICE 4 // coarse cells scanned per CHECK_TICK slice

var/global/list/sea_surface_fx_images // lazy: "x,y,z" = image, held by at least one client
var/global/list/sea_surface_fx_counts // lazy: "x,y,z" = active client holder count
var/global/list/sea_surface_fx_pool // lazy: recycled surface effect images awaiting reuse
var/global/sea_surface_fx_last_clients = 0

/client/var/tmp/list/sea_surface_fx_shown // "x,y,z" = image this client holds
/client/var/tmp/sea_surface_fx_last_x = 0
/client/var/tmp/sea_surface_fx_last_y = 0
/client/var/tmp/sea_surface_fx_last_z = 0
/client/var/tmp/sea_surface_fx_last_rx = 0
/client/var/tmp/sea_surface_fx_last_ry = 0
/client/var/tmp/sea_surface_fx_last_step = -1

/// Returns the 8-way BYOND compass direction toward vector (vx, vy), or 0 when near zero.
/proc/sea_surface_fx_dir_from_vector(vx, vy)
	if (vx * vx + vy * vy < 0.0001)
		return 0
	var/angle = arctan(vx, vy)
	var/bearing = 90 - angle
	while (bearing < 0)
		bearing += 360
	var/compass = round(bearing / 45, 1) % 8
	var/static/list/dirs
	if (!dirs)
		dirs = list(NORTH, NORTHEAST, EAST, SOUTHEAST, SOUTH, SOUTHWEST, WEST, NORTHWEST)
	return dirs[compass + 1]

/// Returns the ocean surface visual state spec for saltwater turf T on grid G, or null when calm or inapplicable.
/// When sparse is TRUE, applies deterministic stride hashing for open-water whitecaps and streaks.
/proc/sea_surface_fx_state_for_turf(turf/T, datum/env_ocean_grid/G = null, sparse = FALSE)
#ifdef CORE_HAS_ENV_OCEAN
	if (!istype(T, /turf/floor/beach/water))
		return null
	if (istype(T, /turf/floor/beach/water/ice) || istype(T, /turf/floor/beach/water/deep/saltwater/underwater))
		return null
	var/turf/floor/beach/water/W = T
	if (!W.salty || sea_flats_bare(W))
		return null
	if (!G)
		G = env_ocean_grid_for(T.z, FALSE)
	if (!istype(G) || QDELETED(G))
		return null

	var/wave_h = G.wave_height_at(T.x, T.y)
	var/is_shallow = !istype(W, /turf/floor/beach/water/deep)

	// Coastal breaking surf along shore-adjacent shallow saltwater.
	if (is_shallow && wave_h >= SEA_FX_SURF_WAVE && W.flats_shore_distance() <= 1)
		var/surf_state = "seashallow_over1"
		if (wave_h >= SEA_FX_SURF_HEAVY_WAVE)
			surf_state = "seashallow_over3"
		else if (wave_h >= SEA_FX_SURF_MID_WAVE)
			surf_state = "seashallow_over2"
		var/surf_alpha = clamp(round(125 + (wave_h - SEA_FX_SURF_WAVE) * 40), 125, 240)
		return list(
			"kind" = "surf",
			"icon" = 'icons/turf/beach.dmi',
			"icon_state" = surf_state,
			"state" = surf_state,
			"alpha" = surf_alpha,
		)

	// Open-water whitecaps in rough seas.
	if (wave_h >= SEA_FX_WHITECAP_WAVE)
		var/whitecap_hit = TRUE
		if (sparse)
			var/stride = wave_h >= 4.5 ? 3 : (wave_h >= 3.0 ? 4 : 6)
			whitecap_hit = ((T.x * 7 + T.y * 13) % stride) == 0
		if (whitecap_hit)
			var/cap_alpha = clamp(round(110 + (wave_h - SEA_FX_WHITECAP_WAVE) * 32), 110, 235)
			return list(
				"kind" = "whitecap",
				"icon" = 'icons/effects/hull_awash.dmi',
				"icon_state" = "awash",
				"state" = "awash",
				"alpha" = cap_alpha,
			)

	// Directional swell or surface current streaks.
	if (sparse && ((T.x * 3 + T.y * 5) % 4) != 0)
		return null
	var/cur_x = G.bilinear(G.cur_x, T.x, T.y)
	var/cur_y = G.bilinear(G.cur_y, T.x, T.y)
	var/cur_spd = sqrt(cur_x * cur_x + cur_y * cur_y)
	if (wave_h < SEA_FX_SWELL_WAVE && cur_spd < SEA_FX_CURRENT_STREAK)
		return null

	var/vx = cur_x
	var/vy = cur_y
	if (wave_h >= SEA_FX_SWELL_WAVE)
		var/sx = G.bilinear(G.swell_x, T.x, T.y)
		var/sy = G.bilinear(G.swell_y, T.x, T.y)
		if (sx * sx + sy * sy > 0.0001)
			vx = sx
			vy = sy
	var/flow_dir = sea_surface_fx_dir_from_vector(vx, vy)
	if (!flow_dir)
		return null
	var/dir_name = dir2text(flow_dir)
	if (!dir_name)
		return null
	var/strong = wave_h >= SEA_FX_STRONG_WAVE || cur_spd >= SEA_FX_STRONG_CURRENT
	var/flow_state = strong ? "flow_[dir_name]2" : "flow_[dir_name]"
	var/intensity = max(wave_h / 2.5, cur_spd / 0.25)
	var/flow_alpha = clamp(round(75 + intensity * 95), 75, 195)
	return list(
		"kind" = "swell",
		"icon" = 'icons/turf/water_flow.dmi',
		"icon_state" = flow_state,
		"state" = flow_state,
		"alpha" = flow_alpha,
	)
#else
	return null
#endif

/// Returns TRUE when any active ocean grid exists with live ocean cells.
/proc/sea_surface_fx_about()
#ifdef CORE_HAS_ENV_OCEAN
	if (!SSenv_ocean || QDELETED(SSenv_ocean) || !length(SSenv_ocean.grids))
		return FALSE
	for (var/zkey in SSenv_ocean.grids)
		var/datum/env_ocean_grid/G = SSenv_ocean.grids[zkey]
		if (istype(G) && !QDELETED(G) && G.active_ocean_cells > 0)
			return TRUE
#endif
	return FALSE

/// Returns a surface effect image for T configured from spec, reusing a pooled image when available.
/proc/sea_surface_fx_image(turf/T, list/spec)
	var/image/I
	if (length(sea_surface_fx_pool))
		I = sea_surface_fx_pool[sea_surface_fx_pool.len]
		sea_surface_fx_pool.len--
		I.loc = T
		I.icon = spec["icon"]
		I.icon_state = spec["icon_state"]
	else
		I = image(spec["icon"], T, spec["icon_state"], SEA_FX_LAYER)
		I.plane = FLOOR_PLANE
		I.mouse_opacity = 0
		I.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
	I.alpha = spec["alpha"]
	return I

/// Recycles an unused surface effect image into the bounded pool, clearing its turf reference.
/proc/sea_surface_fx_recycle(image/I)
	if (!I)
		return
	I.loc = null
	if (!sea_surface_fx_pool)
		sea_surface_fx_pool = list()
	if (sea_surface_fx_pool.len < SEA_FX_POOL_MAX)
		sea_surface_fx_pool += I

/// Decrements the holder count for key and recycles its shared image when unused.
/proc/sea_surface_fx_release_key(key)
	if (!sea_surface_fx_counts)
		return
	var/holders = (sea_surface_fx_counts[key] || 0) - 1
	if (holders > 0)
		sea_surface_fx_counts[key] = holders
		return
	sea_surface_fx_counts -= key
	if (sea_surface_fx_images)
		var/image/I = sea_surface_fx_images[key]
		sea_surface_fx_images -= key
		sea_surface_fx_recycle(I)

/// Clears all ocean surface effect images shown on client C and releases their shared references.
/proc/sea_surface_fx_clear_client(client/C)
	var/list/shown = C.sea_surface_fx_shown
	if (!shown)
		return
	var/list/gone = list()
	for (var/key in shown)
		gone += shown[key]
		sea_surface_fx_release_key(key)
	if (gone.len)
		C.images -= gone
	C.sea_surface_fx_shown = null

/// Clears all client ocean surface effect images and recycles every active shared image.
/proc/sea_surface_fx_clear_all()
	for (var/client/C in clients)
		sea_surface_fx_clear_client(C)
		C.sea_surface_fx_last_step = -1
	if (sea_surface_fx_images)
		for (var/key in sea_surface_fx_images)
			sea_surface_fx_recycle(sea_surface_fx_images[key])
		sea_surface_fx_images = null
	sea_surface_fx_counts = null

/// Rebuilds shared reference counts after a client disconnects so stale images recycle.
/proc/sea_surface_fx_prune_disconnected()
	if (!length(sea_surface_fx_images))
		return
	var/list/live_counts = list()
	for (var/client/C in clients)
		var/list/shown = C.sea_surface_fx_shown
		if (!shown)
			continue
		for (var/key in shown)
			live_counts[key] = (live_counts[key] || 0) + 1
	for (var/key in sea_surface_fx_images.Copy())
		if (!live_counts[key])
			var/image/I = sea_surface_fx_images[key]
			sea_surface_fx_images -= key
			sea_surface_fx_recycle(I)
	sea_surface_fx_counts = live_counts.len ? live_counts : null
	if (!length(sea_surface_fx_images))
		sea_surface_fx_images = null

/// Returns TRUE when coarse cell (cx, cy) or its 1-cell bilinear halo has ocean water and active waves or currents.
/proc/sea_surface_fx_cell_halo_active(datum/env_ocean_grid/G, cx, cy)
#ifdef CORE_HAS_ENV_OCEAN
	var/cur_sq_min = SEA_FX_CURRENT_STREAK * SEA_FX_CURRENT_STREAK
	var/has_water = FALSE
	var/has_energy = FALSE
	for (var/dy = -1, dy <= 1, dy++)
		for (var/dx = -1, dx <= 1, dx++)
			var/idx = G.index(cx + dx, cy + dy)
			if (!idx)
				continue
			if (!has_water && G.water_frac[idx] > 0)
				has_water = TRUE
			if (!has_energy)
				if (G.wave_h[idx] >= SEA_FX_SWELL_WAVE)
					has_energy = TRUE
				else
					var/vx = G.cur_x[idx]
					var/vy = G.cur_y[idx]
					if (vx * vx + vy * vy >= cur_sq_min)
						has_energy = TRUE
			if (has_water && has_energy)
				return TRUE
#endif
	return FALSE

/// Returns TRUE when coarse ocean cells overlapping x1..x2, y1..y2 (plus 1-cell halo) have water and active waves or currents.
/proc/sea_surface_fx_local_cells_active(datum/env_ocean_grid/G, x1, y1, x2, y2)
#ifdef CORE_HAS_ENV_OCEAN
	if (!G || !G.water_frac || G.cols <= 0 || G.rows <= 0)
		return FALSE
	var/cs = max(1, G.cell_size)
	var/c_low = clamp(round((x1 - 1) / cs) + 1, 1, G.cols)
	var/c_high = clamp(round((x2 - 1) / cs) + 1, 1, G.cols)
	var/r_low = clamp(round((y1 - 1) / cs) + 1, 1, G.rows)
	var/r_high = clamp(round((y2 - 1) / cs) + 1, 1, G.rows)
	var/cur_sq_min = SEA_FX_CURRENT_STREAK * SEA_FX_CURRENT_STREAK
	var/has_water = FALSE
	var/has_energy = FALSE
	for (var/cy = r_low - 1, cy <= r_high + 1, cy++)
		for (var/cx = c_low - 1, cx <= c_high + 1, cx++)
			var/idx = G.index(cx, cy)
			if (!idx)
				continue
			if (!has_water && G.water_frac[idx] > 0)
				has_water = TRUE
			if (!has_energy)
				if (G.wave_h[idx] >= SEA_FX_SWELL_WAVE)
					has_energy = TRUE
				else
					var/vx = G.cur_x[idx]
					var/vy = G.cur_y[idx]
					if (vx * vx + vy * vy >= cur_sq_min)
						has_energy = TRUE
			if (has_water && has_energy)
				return TRUE
#endif
	return FALSE

/// Updates client-held ocean surface visual effects around active views, idling in O(0) on calm or landlocked views.
/proc/sea_surface_fx_step()
#ifdef CORE_HAS_ENV_OCEAN
	if (!sea_surface_fx_about())
		if (!length(sea_surface_fx_images))
			sea_surface_fx_last_clients = clients.len
			return
		sea_surface_fx_clear_all()
		sea_surface_fx_last_clients = clients.len
		return

	var/had_disconnect = clients.len < sea_surface_fx_last_clients
	sea_surface_fx_last_clients = clients.len
	if (!clients.len)
		if (had_disconnect)
			sea_surface_fx_prune_disconnected()
		return

	var/cells_scanned = 0
	var/list/viewers = clients.Copy()
	for (var/client/C in viewers)
		if (!C)
			continue
		var/turf/T = get_turf(C.eye) || get_turf(C.mob)
		if (!T)
			if (C.sea_surface_fx_shown)
				sea_surface_fx_clear_client(C)
			C.sea_surface_fx_last_step = -1
			continue
		var/datum/env_ocean_grid/G = env_ocean_grid_for(T.z, FALSE)
		if (!G || QDELETED(G) || G.active_ocean_cells <= 0)
			if (C.sea_surface_fx_shown)
				sea_surface_fx_clear_client(C)
			C.sea_surface_fx_last_step = -1
			continue
		var/list/size = getviewsize(C.view)
		var/reach_x = round(size[1] / 2) + SEA_FX_MARGIN
		var/reach_y = round(size[2] / 2) + SEA_FX_MARGIN
		var/step_id = G.steps
		if (C.sea_surface_fx_last_step == step_id && T.z == C.sea_surface_fx_last_z && reach_x == C.sea_surface_fx_last_rx && reach_y == C.sea_surface_fx_last_ry && abs(T.x - C.sea_surface_fx_last_x) <= SEA_FX_RECACHE_DIST && abs(T.y - C.sea_surface_fx_last_y) <= SEA_FX_RECACHE_DIST)
			continue
		C.sea_surface_fx_last_x = T.x
		C.sea_surface_fx_last_y = T.y
		C.sea_surface_fx_last_z = T.z
		C.sea_surface_fx_last_rx = reach_x
		C.sea_surface_fx_last_ry = reach_y
		C.sea_surface_fx_last_step = step_id

		var/x1 = max(1, T.x - reach_x)
		var/y1 = max(1, T.y - reach_y)
		var/x2 = min(world.maxx, T.x + reach_x)
		var/y2 = min(world.maxy, T.y + reach_y)
		if (!sea_surface_fx_local_cells_active(G, x1, y1, x2, y2))
			if (C.sea_surface_fx_shown)
				sea_surface_fx_clear_client(C)
			continue

		var/list/want = list()
		var/cs = max(1, G.cell_size)
		var/c_low = clamp(round((x1 - 1) / cs) + 1, 1, G.cols)
		var/c_high = clamp(round((x2 - 1) / cs) + 1, 1, G.cols)
		var/r_low = clamp(round((y1 - 1) / cs) + 1, 1, G.rows)
		var/r_high = clamp(round((y2 - 1) / cs) + 1, 1, G.rows)
		var/aborted = FALSE
		for (var/cy = r_low, cy <= r_high, cy++)
			var/cy1 = max(y1, (cy - 1) * cs + 1)
			var/cy2 = min(y2, cy * cs)
			if (cy1 > cy2)
				continue
			for (var/cx = c_low, cx <= c_high, cx++)
				if (!sea_surface_fx_cell_halo_active(G, cx, cy))
					continue
				var/cx1 = max(x1, (cx - 1) * cs + 1)
				var/cx2 = min(x2, cx * cs)
				if (cx1 > cx2)
					continue
				for (var/turf/ground in block(locate(cx1, cy1, T.z), locate(cx2, cy2, T.z)))
					if (!istype(ground, /turf/floor/beach/water))
						continue
					var/area/A = ground.loc
					if (!istype(A) || A.location != AREA_OUTSIDE)
						continue
					var/list/spec = sea_surface_fx_state_for_turf(ground, G, TRUE)
					if (!spec || ground.iscovered())
						continue
					var/key = "[ground.x],[ground.y],[ground.z]"
					var/image/fx = sea_surface_fx_images ? sea_surface_fx_images[key] : null
					if (!fx)
						fx = sea_surface_fx_image(ground, spec)
						if (!sea_surface_fx_images)
							sea_surface_fx_images = list()
						sea_surface_fx_images[key] = fx
					else
						if (fx.icon != spec["icon"])
							fx.icon = spec["icon"]
						if (fx.icon_state != spec["icon_state"])
							fx.icon_state = spec["icon_state"]
						if (fx.alpha != spec["alpha"])
							fx.alpha = spec["alpha"]
					want[key] = fx
				if (++cells_scanned >= SEA_FX_CELL_STEP_SLICE)
					cells_scanned = 0
					CHECK_TICK
					if (!C || !G || QDELETED(G))
						aborted = TRUE
						break
			if (aborted)
				break

		if (aborted || !C)
			had_disconnect = TRUE
			continue

		var/list/shown = C.sea_surface_fx_shown
		var/list/gone = list()
		if (shown)
			for (var/key in shown)
				if (want[key] != shown[key])
					gone += shown[key]
					sea_surface_fx_release_key(key)
		var/list/fresh = list()
		for (var/key in want)
			if (!shown || shown[key] != want[key])
				fresh += want[key]
				if (!sea_surface_fx_counts)
					sea_surface_fx_counts = list()
				sea_surface_fx_counts[key] = (sea_surface_fx_counts[key] || 0) + 1
		if (gone.len)
			C.images -= gone
		if (fresh.len)
			C.images += fresh
		C.sea_surface_fx_shown = want.len ? want : null

	if (had_disconnect)
		sea_surface_fx_prune_disconnected()
#endif

#undef SEA_FX_LAYER
#undef SEA_FX_MARGIN
#undef SEA_FX_RECACHE_DIST
#undef SEA_FX_POOL_MAX
#undef SEA_FX_SURF_WAVE
#undef SEA_FX_SURF_MID_WAVE
#undef SEA_FX_SURF_HEAVY_WAVE
#undef SEA_FX_WHITECAP_WAVE
#undef SEA_FX_SWELL_WAVE
#undef SEA_FX_CURRENT_STREAK
#undef SEA_FX_STRONG_WAVE
#undef SEA_FX_STRONG_CURRENT
#undef SEA_FX_CELL_STEP_SLICE
