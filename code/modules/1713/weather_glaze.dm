// The ice freezing rain leaves on open ground (docs/weather-precip.md).
//
// weather_glazed_at() (weather_precip.dm) says which tiles are iced. Each
// player near one holds an image of the ice on it, one shared image a tile,
// under everything that stands there. The images are on clients only: nothing
// is added to a turf or saved, and with no ice about the step does nothing.

#define WEATHER_GLAZE_LAYER 2.03 // above the ground, below shadows and objects
#define WEATHER_GLAZE_MARGIN 8 // tiles kept ready past the edge of the view
#define WEATHER_GLAZE_RECACHE_DIST 4 // tiles a client can move before rebuilding inside the margin
#define WEATHER_GLAZE_AIR_CELL 16 // coarse air grid cell width in tiles (weather_air.dm)
#define WEATHER_GLAZE_TEMP_MAX 1 // matches WEATHER_SNOW_BELOW (weather_precip.dm)
#define WEATHER_GLAZE_POOL_MAX 2048 // cap pooled glaze images kept for reuse

var/global/list/weather_glaze_images // lazy: "x,y,z" = image, held by at least one client
var/global/list/weather_glaze_counts // lazy: "x,y,z" = active client holder count
var/global/list/weather_glaze_pool // lazy: recycled glaze images awaiting reuse
var/global/weather_glaze_last_clients = 0

/client/var/tmp/list/weather_glaze_shown // "x,y,z" = image this client holds
/client/var/tmp/weather_glaze_last_x = 0
/client/var/tmp/weather_glaze_last_y = 0
/client/var/tmp/weather_glaze_last_z = 0
/client/var/tmp/weather_glaze_last_rx = 0
/client/var/tmp/weather_glaze_last_ry = 0
/client/var/tmp/weather_glaze_last_epoch = -1

/// Returns TRUE when freezing rain has iced the ground of any cell of the map.
/proc/weather_glaze_about()
	if (!weather_air || !weather_air.glaze_until.len)
		return FALSE
	if (weather_air.glaze_active_count > 0)
		if (weather_air.glaze_max_until > world.time)
			return TRUE
		weather_air.glaze_prune_expired()
		return weather_air.glaze_active_count > 0
	return FALSE

/// Returns a cached transform matrix for glaze orientation 0..3.
/proc/weather_glaze_transform(turned)
	var/static/list/transforms
	if (!transforms)
		transforms = list(
			matrix(1, 0, 0, 0, 1, 0),
			matrix(-1, 0, 0, 0, 1, 0),
			matrix(1, 0, 0, 0, -1, 0),
			matrix(-1, 0, 0, 0, -1, 0))
	return transforms[turned + 1]

/// Returns a glaze image for T, reusing a pooled image when available.
/proc/weather_glaze_image(turf/T)
	var/image/I
	if (length(weather_glaze_pool))
		I = weather_glaze_pool[weather_glaze_pool.len]
		weather_glaze_pool.len--
		I.loc = T
	else
		I = image('icons/effects/weather.dmi', T, "glaze", WEATHER_GLAZE_LAYER)
		I.plane = FLOOR_PLANE
		I.mouse_opacity = 0
		I.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
	var/turned = (T.x * 7 + T.y * 13 + round(T.x * T.y / 3)) % 4
	I.transform = weather_glaze_transform(turned)
	return I

/// Recycles an unused glaze image into the pool, clearing its turf reference.
/proc/weather_glaze_recycle(image/I)
	if (!I)
		return
	I.loc = null
	if (!weather_glaze_pool)
		weather_glaze_pool = list()
	if (weather_glaze_pool.len < WEATHER_GLAZE_POOL_MAX)
		weather_glaze_pool += I

/// Decrements the holder count for key and recycles its shared image when unused.
/proc/weather_glaze_release_key(key)
	if (!weather_glaze_counts)
		return
	var/holders = (weather_glaze_counts[key] || 0) - 1
	if (holders > 0)
		weather_glaze_counts[key] = holders
		return
	weather_glaze_counts -= key
	if (weather_glaze_images)
		var/image/I = weather_glaze_images[key]
		weather_glaze_images -= key
		weather_glaze_recycle(I)

/// Clears all glaze images shown on client C and releases their shared references.
/proc/weather_glaze_clear_client(client/C)
	var/list/shown = C.weather_glaze_shown
	if (!shown)
		return
	var/list/gone = list()
	for (var/key in shown)
		gone += shown[key]
		weather_glaze_release_key(key)
	if (gone.len)
		C.images -= gone
	C.weather_glaze_shown = null

/// Rebuilds shared glaze reference counts after a client disconnects so stale images recycle.
/proc/weather_glaze_prune_disconnected()
	if (!length(weather_glaze_images))
		return
	var/list/live_counts = list()
	for (var/client/C in clients)
		var/list/shown = C.weather_glaze_shown
		if (!shown)
			continue
		for (var/key in shown)
			live_counts[key] = (live_counts[key] || 0) + 1
	for (var/key in weather_glaze_images.Copy())
		if (!live_counts[key])
			var/image/I = weather_glaze_images[key]
			weather_glaze_images -= key
			weather_glaze_recycle(I)
	weather_glaze_counts = live_counts.len ? live_counts : null
	if (!length(weather_glaze_images))
		weather_glaze_images = null

/// Returns TRUE when any coarse air cell overlapping x1..x2, y1..y2 currently holds active glaze.
/proc/weather_glaze_local_cells_active(datum/weather_air_grid/G, x1, y1, x2, y2)
	if (!G || G.glaze_until.len != G.cols * G.rows)
		return FALSE
	var/c_low = clamp(round((x1 - 1) / WEATHER_GLAZE_AIR_CELL), 0, G.cols - 1)
	var/c_high = clamp(round((x2 - 1) / WEATHER_GLAZE_AIR_CELL), 0, G.cols - 1)
	var/r_low = clamp(round((y1 - 1) / WEATHER_GLAZE_AIR_CELL), 0, G.rows - 1)
	var/r_high = clamp(round((y2 - 1) / WEATHER_GLAZE_AIR_CELL), 0, G.rows - 1)
	var/now = world.time
	for (var/row = r_low, row <= r_high, row++)
		var/base = row * G.cols + 1
		for (var/col = c_low, col <= c_high, col++)
			var/idx = base + col
			if (G.glaze_until[idx] > now && G.temp[idx] <= WEATHER_GLAZE_TEMP_MAX)
				return TRUE
	return FALSE

/// Gives each client the ice on the tiles around its view, and takes back what has thawed or been left behind.
/proc/weather_glaze_view_step()
	var/about = weather_glaze_about()
	if (!about)
		if (!length(weather_glaze_images))
			weather_glaze_last_clients = clients.len
			return
		for (var/client/C in clients)
			weather_glaze_clear_client(C)
			C.weather_glaze_last_epoch = -1
		if (weather_glaze_images)
			for (var/key in weather_glaze_images)
				weather_glaze_recycle(weather_glaze_images[key])
			weather_glaze_images = null
		weather_glaze_counts = null
		weather_glaze_last_clients = clients.len
		return

	var/datum/weather_air_grid/G = weather_air
	if (G.glaze_min_until && world.time >= G.glaze_min_until)
		G.glaze_prune_expired()
		if (G.glaze_active_count <= 0)
			for (var/client/C in clients)
				weather_glaze_clear_client(C)
				C.weather_glaze_last_epoch = -1
			if (weather_glaze_images)
				for (var/key in weather_glaze_images)
					weather_glaze_recycle(weather_glaze_images[key])
				weather_glaze_images = null
			weather_glaze_counts = null
			weather_glaze_last_clients = clients.len
			return

	var/had_disconnect = clients.len < weather_glaze_last_clients
	weather_glaze_last_clients = clients.len
	var/epoch = G.glaze_epoch
	var/now = world.time

	for (var/client/C in clients)
		var/turf/T = get_turf(C.eye) || get_turf(C.mob)
		if (!T)
			if (C.weather_glaze_shown)
				weather_glaze_clear_client(C)
			C.weather_glaze_last_epoch = -1
			continue
		var/list/size = getviewsize(C.view)
		var/reach_x = round(size[1] / 2) + WEATHER_GLAZE_MARGIN
		var/reach_y = round(size[2] / 2) + WEATHER_GLAZE_MARGIN
		if (C.weather_glaze_last_epoch == epoch && T.z == C.weather_glaze_last_z && reach_x == C.weather_glaze_last_rx && reach_y == C.weather_glaze_last_ry && abs(T.x - C.weather_glaze_last_x) <= WEATHER_GLAZE_RECACHE_DIST && abs(T.y - C.weather_glaze_last_y) <= WEATHER_GLAZE_RECACHE_DIST)
			continue
		C.weather_glaze_last_x = T.x
		C.weather_glaze_last_y = T.y
		C.weather_glaze_last_z = T.z
		C.weather_glaze_last_rx = reach_x
		C.weather_glaze_last_ry = reach_y
		C.weather_glaze_last_epoch = epoch

		var/x1 = max(1, T.x - reach_x)
		var/y1 = max(1, T.y - reach_y)
		var/x2 = min(world.maxx, T.x + reach_x)
		var/y2 = min(world.maxy, T.y + reach_y)
		if (!weather_glaze_local_cells_active(G, x1, y1, x2, y2))
			if (C.weather_glaze_shown)
				weather_glaze_clear_client(C)
			continue

		var/list/want = list()
		var/c_low = clamp(round((x1 - 1) / WEATHER_GLAZE_AIR_CELL), 0, G.cols - 1)
		var/c_high = clamp(round((x2 - 1) / WEATHER_GLAZE_AIR_CELL), 0, G.cols - 1)
		var/r_low = clamp(round((y1 - 1) / WEATHER_GLAZE_AIR_CELL), 0, G.rows - 1)
		var/r_high = clamp(round((y2 - 1) / WEATHER_GLAZE_AIR_CELL), 0, G.rows - 1)
		for (var/row = r_low, row <= r_high, row++)
			var/base = row * G.cols + 1
			var/cy1 = max(y1, row * WEATHER_GLAZE_AIR_CELL + 1)
			var/cy2 = min(y2, (row + 1) * WEATHER_GLAZE_AIR_CELL)
			if (cy1 > cy2)
				continue
			for (var/col = c_low, col <= c_high, col++)
				var/idx = base + col
				if (!(G.glaze_until[idx] > now && G.temp[idx] <= WEATHER_GLAZE_TEMP_MAX))
					continue
				var/cx1 = max(x1, col * WEATHER_GLAZE_AIR_CELL + 1)
				var/cx2 = min(x2, (col + 1) * WEATHER_GLAZE_AIR_CELL)
				if (cx1 > cx2)
					continue
				for (var/turf/ground in block(locate(cx1, cy1, T.z), locate(cx2, cy2, T.z)))
					var/area/A = ground.loc
					if (!istype(A) || A.location != AREA_OUTSIDE)
						continue
					if (istype(ground, /turf/floor/beach/water) || istype(ground, /turf/wall))
						continue
					var/key = "[ground.x],[ground.y],[ground.z]"
					var/image/ice = weather_glaze_images ? weather_glaze_images[key] : null
					if (!ice)
						ice = weather_glaze_image(ground)
						if (!weather_glaze_images)
							weather_glaze_images = list()
						weather_glaze_images[key] = ice
					want[key] = ice

		var/list/shown = C.weather_glaze_shown
		var/list/gone = list()
		if (shown)
			for (var/key in shown)
				if (want[key] != shown[key])
					gone += shown[key]
					weather_glaze_release_key(key)
		var/list/fresh = list()
		for (var/key in want)
			if (!shown || shown[key] != want[key])
				fresh += want[key]
				if (!weather_glaze_counts)
					weather_glaze_counts = list()
				weather_glaze_counts[key] = (weather_glaze_counts[key] || 0) + 1
		if (gone.len)
			C.images -= gone
		if (fresh.len)
			C.images += fresh
		C.weather_glaze_shown = want.len ? want : null

	if (had_disconnect)
		weather_glaze_prune_disconnected()

#undef WEATHER_GLAZE_LAYER
#undef WEATHER_GLAZE_MARGIN
#undef WEATHER_GLAZE_RECACHE_DIST
#undef WEATHER_GLAZE_AIR_CELL
#undef WEATHER_GLAZE_TEMP_MAX
#undef WEATHER_GLAZE_POOL_MAX
