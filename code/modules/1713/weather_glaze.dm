// The ice freezing rain leaves on open ground (docs/weather-precip.md).
//
// weather_glazed_at() (weather_precip.dm) says which tiles are iced. Each
// player near one holds an image of the ice on it, one shared image a tile,
// under everything that stands there. The images are on clients only: nothing
// is added to a turf or saved, and with no ice about the step does nothing.

#define WEATHER_GLAZE_LAYER 2.03 // above the ground, below shadows and objects
#define WEATHER_GLAZE_MARGIN 8 // tiles kept ready past the edge of the view

var/global/list/weather_glaze_images = list() // "x,y,z" = image, held by somebody

/client/var/tmp/list/weather_glaze_shown // "x,y,z" = image this client holds

/// Returns TRUE when freezing rain has iced the ground of any cell of the map.
/proc/weather_glaze_about()
	if (!weather_air)
		return FALSE
	for (var/until in weather_air.glaze_until)
		if (until > world.time)
			return TRUE
	return FALSE

/// Returns a new image of ice on T, turned one of four ways so the pattern does not repeat.
/proc/weather_glaze_image(turf/T)
	var/image/I = image('icons/effects/weather.dmi', T, "glaze", WEATHER_GLAZE_LAYER)
	I.plane = FLOOR_PLANE
	I.mouse_opacity = 0
	I.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
	var/turned = (T.x * 7 + T.y * 13 + round(T.x * T.y / 3)) % 4
	I.transform = matrix((turned & 1) ? -1 : 1, 0, 0, 0, (turned & 2) ? -1 : 1, 0)
	return I

/// Gives each client the ice on the tiles around its view, and takes back what has thawed or been left behind.
/proc/weather_glaze_view_step()
	var/about = weather_glaze_about()
	if (!about && !weather_glaze_images.len)
		return
	var/list/live = list()
	var/list/known = list() // tile key = its image, or FALSE for bare ground
	for (var/client/C in clients)
		var/list/want = list()
		var/turf/T = get_turf(C.eye) || get_turf(C.mob)
		if (T && about)
			var/list/size = getviewsize(C.view)
			var/reach_x = round(size[1] / 2) + WEATHER_GLAZE_MARGIN
			var/reach_y = round(size[2] / 2) + WEATHER_GLAZE_MARGIN
			for (var/turf/ground in block(locate(max(1, T.x - reach_x), max(1, T.y - reach_y), T.z), locate(min(world.maxx, T.x + reach_x), min(world.maxy, T.y + reach_y), T.z)))
				var/key = "[ground.x],[ground.y],[ground.z]"
				var/image/ice = known[key]
				if (isnull(ice))
					ice = FALSE
					if (weather_glazed_at(ground))
						ice = weather_glaze_images[key] || weather_glaze_image(ground)
						live[key] = ice
					known[key] = ice
				if (ice)
					want[key] = ice
		var/list/shown = C.weather_glaze_shown
		var/list/gone = list()
		for (var/key in shown)
			if (want[key] != shown[key])
				gone += shown[key]
		var/list/fresh = list()
		for (var/key in want)
			if (!shown || shown[key] != want[key])
				fresh += want[key]
		if (gone.len)
			C.images -= gone
		if (fresh.len)
			C.images += fresh
		C.weather_glaze_shown = want.len ? want : null
	weather_glaze_images = live

#undef WEATHER_GLAZE_LAYER
#undef WEATHER_GLAZE_MARGIN
