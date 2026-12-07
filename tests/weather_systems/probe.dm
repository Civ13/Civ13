// Native probe for moving weather systems (docs/weather-systems.md).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/weather_systems/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 200
	maxy = 120
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/ws_probe/New()
	return
/area/caribbean/ws_probe
/area/caribbean/ws_probe/roofed
	location = AREA_INSIDE
var/ws_failures = 0
var/ws_runtime_error = FALSE
/proc/ws_check(condition, label)
	if (!condition)
		ws_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	ws_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		map = new /obj/map_metadata/ws_probe
		ws_checks()
		ws_forecast_next_storm_checks()
	catch(var/exception/e)
		ws_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = ws_failures, "runtime_error" = ws_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/ws_area(climate, x1, x2, roofed = FALSE)
	var/area/caribbean/ws_probe/A = roofed ? new /area/caribbean/ws_probe/roofed : new /area/caribbean/ws_probe
	A.climate = climate
	for (var/turf/T in block(locate(x1, 1, 1), locate(x2, world.maxy, 1)))
		A.contents += T
	return A

// Age a system as if this many deciseconds had passed.
/proc/ws_age(datum/weather_system/S, time)
	S.origin_time -= time
	S.born -= time
	weather_sample_time = -1

/proc/ws_checks()
	ws_ingress_checks()
	season = "SPRING"
	time_of_day = "Midday"
	map.valid_weather_types = list(WEATHER_NONE, WEATHER_WET, WEATHER_EXTREME)
	map.winddirection = "West" // blows from the west: weather travels east
	map.windspeedvar = 2
	// West to east: temperate, a roofed strip, tundra, desert.
	var/area/temperate = ws_area("temperate", 1, 80)
	var/area/roofed = ws_area("temperate", 81, 90, TRUE)
	ws_area("tundra", 91, 150)
	ws_area("desert", 151, 200)
	var/turf/field = locate(60, 60, 1)
	var/turf/indoors = locate(85, 60, 1)
	var/turf/ice = locate(120, 60, 1)
	var/turf/sand = locate(170, 60, 1)

	// The one table both zone weather and systems read.
	var/list/state = climate_weather_state("temperate", WEATHER_WET, 2)
	ws_check(state[1] == "rain2" && state[2] == WEATHER_WET && state[3] == 2, "temperate spring wet is rain")
	state = climate_weather_state("tundra", WEATHER_EXTREME, 3)
	ws_check(state[1] == "snow_storm" && state[2] == WEATHER_EXTREME, "tundra spring extreme is a blizzard")
	state = climate_weather_state("desert", WEATHER_WET, 1)
	ws_check(state[1] == "rain1" && state[2] == WEATHER_WET, "desert wet season rains")
	ws_check(roofed.icon_state == "roof" && roofed.plane == WEATHER_ROOF_PLANE && temperate.icon_state == "", "roofed areas draw the weather mask, open ones do not")

	// Clear sky.
	ws_check(weather_at(field) == WEATHER_NONE && weather_look_at(field) == "" && weather_intensity_at(field) == 0 && !weather_anywhere(), "clear sky is clear")
	ws_check(weather_system_capacity() == 1, "a small map holds one storm")

	// A storm aimed at the field starts off the map, upwind.
	var/datum/weather_system/S = weather_system_spawn(WEATHER_SYSTEM_STORM, FALSE, 60, 60)
	S.peak = 1
	ws_check(S && weather_systems.len == 1 && weather_storm_count == 1, "storm spawned")
	ws_check(S.centre_x() + S.radius_x <= 0.01 && S.vel_x > 0 && S.vel_y == 0, "storm starts off the west edge heading east")
	ws_check(weather_at(field) == WEATHER_NONE, "field is dry before it arrives")
	// Bring its centre over the field, past its first minute of growth.
	ws_age(S, (60 - S.origin_x) / S.vel_x)
	ws_check(abs(S.centre_x() - 60) < 0.5, "storm centre reached the field")
	ws_check(S.power() == 1, "storm at full power")
	ws_check(weather_at(field) == WEATHER_WET && weather_look_at(field) == "rain2" && weather_intensity_at(field) == 3, "ordinary storm core is heavy rain, not extreme weather")
	ws_check(weather_at(indoors) == WEATHER_NONE || S.strength_at(85, 60) == 0, "roofed tile stays dry")
	var/obj/structure/flower_bed/rain_bed = new(field)
	rain_bed.flower = "rose"
	rain_bed.bloom = "pink"
	rain_bed.watered_at = world.realtime - 4 * 864000
	ws_check(rain_bed.blooming(), "moving rain brings a wilted flower bed back")
	qdel(rain_bed)

	// Each tile can be the only sky opening in a roofed chunk.
	var/list/roof_chunk = block(locate(61, 57, 1), locate(64, 60, 1))
	for (var/turf/T in roof_chunk)
		roofed.contents += T
	ws_check(isnull(weather_chunk_state(15, 14, 1)), "a fully roofed chunk draws no storm")
	for (var/turf/T in roof_chunk)
		temperate.contents += T
		var/list/roof_chunk_state = weather_chunk_state(15, 14, 1)
		ws_check(weather_at(T) == WEATHER_WET && islist(roof_chunk_state) && roof_chunk_state[1] == "rain2", "an open tile at [T.x],[T.y] draws rain beside roofs")
		roofed.contents += T
	for (var/turf/T in roof_chunk)
		temperate.contents += T
	var/turf/far = locate(60 + round(S.radius_x) + 12, 60, 1)
	ws_check(S.strength_at(far.x, far.y) == 0, "nothing beyond the oval")
	// The band at the edge is lighter than the core.
	var/edge_x = 60 + round(S.radius_x * 0.85)
	var/edge = S.strength_at(edge_x, 60)
	ws_check(edge > 0 && edge < 1, "edge of the storm is weaker than its core ([edge])")
	ws_check(weather_anywhere(), "weather is about")
	ws_check(weather_wind_at(field) >= 3, "wind rises under the storm")
	var/steady_peak = S.peak
	S.peak = 0.5
	ws_check(!weather_lightning_sky(field), "steady rain throws no lightning")
	S.peak = 1
	ws_check(weather_lightning_sky(field), "heavy rain is a lightning sky")
	var/strikes = weather_lightning_count
	ws_check(weather_lightning(field.x, field.y) == 0 && weather_lightning_count == strikes + 1, "a strike with nobody near is seen by nobody")
	var/turf/floor/grass/grass = field.ChangeTurf(/turf/floor/grass)
	var/turf/covered_grass = indoors.ChangeTurf(/turf/floor/grass)
	var/turf/water = locate(61, 60, 1)
	water = water.ChangeTurf(/turf/floor/beach/water)
	var/turf/bare = locate(62, 60, 1)
	bare = bare.ChangeTurf(/turf/floor/dirt)
	weather_lightning(grass.x, grass.y)
	ws_check(!(locate(/obj/effect/fire) in grass), "ordinary lightning does not start a fire")
	ws_check(!weather_lightning_fire(covered_grass.x, covered_grass.y), "covered grass cannot ignite")
	ws_check(!weather_lightning_fire(water.x, water.y), "open water cannot ignite")
	ws_check(!weather_lightning_fire(bare.x, bare.y), "bare dirt without fuel cannot ignite")
	var/area/grass_area = get_area(grass)
	var/old_zone_weather = grass_area.weather
	grass_area.weather = WEATHER_EXTREME
	var/obj/effect/fire/drowned = weather_lightning_fire(grass.x, grass.y)
	ws_check(weather_at(grass) == WEATHER_EXTREME && !drowned, "extreme weather does not light a fire it would drown")
	if (drowned)
		qdel(drowned)
	grass_area.weather = old_zone_weather
	persistence_save_in_progress = TRUE
	ws_check(!weather_lightning_fire(grass.x, grass.y), "world save blocks new lightning fires")
	persistence_save_in_progress = FALSE
	var/obj/effect/fire/fire = weather_lightning_fire(grass.x, grass.y)
	ws_check(fire && fire.loc == grass, "a physical strike can light exposed grass without viewers")
	ws_check(!weather_lightning_fire(grass.x, grass.y), "a strike cannot duplicate a fire")
	if (fire)
		qdel(fire)
	// Lightning rods (lightning_rod.dm) draw strikes in reach to themselves.
	var/turf/rod_turf = locate(grass.x + 3, grass.y, 1)
	var/obj/structure/lightning_rod/rod = new(rod_turf)
	ws_check(lightning_rod_catching(grass.x, grass.y) == rod, "a rod in the open catches a strike within reach")
	ws_check(!lightning_rod_catching(grass.x - 20, grass.y), "a rod does not reach far off")
	ws_check(!weather_lightning_fire(grass.x, grass.y) && !(locate(/obj/effect/fire) in grass), "a strike a rod guards lights no fire")
	var/rod_strikes = weather_lightning_count
	rod.take_strike()
	ws_check(rod.strikes == 1 && weather_lightning_count == rod_strikes + 1, "a rod takes the strike as a bolt of its own")
	var/obj/structure/lightning_rod/sheltered_rod = new(indoors)
	ws_check(!sheltered_rod.lightning_rod_reach(), "a rod under cover cannot draw lightning")
	qdel(sheltered_rod)
	qdel(rod)
	ws_check(!lightning_rod_catching(grass.x, grass.y) && !(rod in lightning_rods()), "a removed rod guards nothing")
	field = grass
	indoors = covered_grass
	map.winddirection = "North"
	S.peak = steady_peak
	ws_check(weather_shadow_look() == "shadow_s", "cloud shadow slides the way a north wind carries it")
	map.winddirection = "West"
	ws_check(weather_shadow_look() == "shadow_e", "cloud shadow slides east on a west wind")

	// The same storm over other climates.
	S.origin_x = 120
	S.origin_y = 60
	S.origin_time = world.time
	weather_sample_time = -1
	ws_check(weather_at(ice) == WEATHER_WET && weather_look_at(ice) == "snow2", "the same storm snows on the tundra")
	var/obj/structure/flower_bed/snow_bed = new(ice)
	snow_bed.flower = "rose"
	snow_bed.bloom = "pink"
	snow_bed.watered_at = world.realtime - 4 * 864000
	ws_check(!snow_bed.blooming(), "falling snow does not water a wilted flower bed")
	qdel(snow_bed)

	S.severe = TRUE
	weather_sample_time = -1
	ws_check(weather_at(ice) == WEATHER_EXTREME && weather_look_at(ice) == "snow_storm", "a severe core over tundra is a blizzard")
	ws_check(get_temp(ice) == round(climate_air_temperature(ice, get_area(ice)) - 10), "a blizzard is 10 C colder than the season ([get_temp(ice)])")
	ws_check(local_precipitation(ice) == "snow", "ground snow sees the storm's snow")
	var/list/chunk = weather_chunk_state(round(119 / 4), round(59 / 4), 1)
	ws_check(islist(chunk) && chunk[1] == "snow_storm" && chunk[2] == 255, "drawn chunk under the core is a full blizzard")
	ws_check(chunk[3] == 190, "the core casts the full cloud shadow")
	ws_check(chunk[4] == "" && chunk[5] == "", "the core is drawn whole, with no fade")
	ws_check(isnull(weather_edge_mask(0, 0, 0, 0)) && weather_edge_mask(3, 3, 3, 3) == "" && weather_edge_mask(0, 1, 2, 3) == "m0123", "a piece's fade is named by its four corners")
	// On the storm's edge neighbouring pieces fade, and share their corners.
	var/joined = FALSE
	var/faded = FALSE
	for (var/cx = round(119 / 4), cx <= round((120 + S.radius_x + 8) / 4), cx++)
		var/list/west_piece = weather_chunk_state(cx, round(59 / 4), 1)
		var/list/east_piece = weather_chunk_state(cx + 1, round(59 / 4), 1)
		if (!west_piece || !east_piece || length(west_piece[4]) != 5 || length(east_piece[4]) != 5)
			continue
		faded = TRUE
		// m<sw><se><nw><ne>: the west piece's east corners are the east piece's west corners.
		joined = copytext(west_piece[4], 3, 4) == copytext(east_piece[4], 2, 3) && copytext(west_piece[4], 5, 6) == copytext(east_piece[4], 4, 5)
		if (!joined)
			break
	ws_check(faded && joined, "pieces on the storm's edge fade and meet at shared corners")
	ws_check(!weather_lightning_sky(ice), "a blizzard throws no lightning")
	ws_check(isnull(weather_chunk_state(0, 0, 1)), "no chunk is drawn outside the storm")
	season = "Dry Season"
	weather_sample_time = -1
	S.origin_x = 170
	S.origin_time = world.time
	weather_sample_time = -1
	ws_check(weather_at(sand) == WEATHER_EXTREME && weather_look_at(sand) == "sandstorm", "a severe core over dry desert is a sandstorm")
	season = "SPRING"

	// It passes over and is retired.
	S.origin_x = world.maxx + S.radius_x + 5
	S.origin_time = world.time
	weather_sample_time = -1
	ws_check(S.spent(), "storm past the east edge is spent")
	weather_systems_step()
	ws_check(!weather_systems.len && !weather_storm_count && weather_at(sand) == WEATHER_NONE, "spent storm is removed")

	// Rolls.
	weather_roll(WEATHER_NONE)
	ws_check(!weather_systems.len, "a clear roll sends nothing")
	weather_roll(WEATHER_WET)
	ws_check(weather_systems.len == 1, "a wet roll sends a storm")
	weather_roll(WEATHER_EXTREME)
	ws_check(weather_systems.len == 1, "no more storms than the map holds")
	weather_systems_clear()
	map.valid_weather_types = list(WEATHER_NONE, WEATHER_WET)
	weather_roll(WEATHER_EXTREME)
	ws_check(!weather_systems.len, "a map without extreme weather gets no severe storm")
	map.valid_weather_types = list(WEATHER_NONE, WEATHER_WET, WEATHER_EXTREME)

	// Pinned zone weather still works and a clear roll lifts it.
	change_weather(WEATHER_WET)
	ws_check(weather == WEATHER_WET && temperate.icon_state == "rain2" && weather_at(field) == WEATHER_WET && weather_look_at(field) == "rain2", "pinned zone weather still rains on the zone")
	ws_check(weather_at(indoors) == WEATHER_NONE && roofed.icon_state == "roof", "pinned zone weather leaves roofed areas alone")
	weather_roll(WEATHER_NONE)
	ws_check(weather == WEATHER_NONE && weather_at(field) == WEATHER_NONE, "a clear roll lifts pinned zone weather")

	// Called-down events are systems.
	map.triggered_blizzard = TRUE
	weather_events()
	ws_check(!map.triggered_blizzard && weather_systems.len == 1, "a triggered blizzard is a storm system")
	var/datum/weather_system/B = weather_systems[1]
	ws_check(B.severe && B.kind == WEATHER_SYSTEM_STORM, "the triggered storm is severe")
	weather_systems_clear()
	map.triggered_heatwave = TRUE
	weather_events()
	var/datum/weather_system/H = weather_systems.len ? weather_systems[1] : null
	ws_check(H && H.kind == WEATHER_SYSTEM_HEAT && !weather_storm_count && !map.triggered_heatwave, "a triggered heat wave is a heat system")
	if (H)
		H.origin_x = 60
		H.origin_y = 60
		// Fixed size: a heat wave can be 120 tiles wide, which reaches the sand.
		H.radius_x = 80
		H.radius_y = 80
		H.origin_time = world.time
		H.born = world.time - 6000
		weather_sample_time = -1
		ws_check(weather_heat_at(field) && !weather_heat_at(sand), "heat only under the heat system")
		ws_check(weather_at(field) == WEATHER_NONE, "a heat wave brings no rain")
	weather_systems_clear()
	ws_check(!weather_heat_at(field), "no heat once it has gone")

	// Wind veers, never reverses.
	var/static/list/opposite = list("North" = "South", "South" = "North", "East" = "West", "West" = "East", "Northeast" = "Southwest", "Southwest" = "Northeast", "Southeast" = "Northwest", "Northwest" = "Southeast")
	var/reversed = FALSE
	var/turned = FALSE
	var/direction = "North"
	for (var/i = 1, i <= 400, i++)
		var/next = weather_veer(direction)
		if (next == opposite[direction])
			reversed = TRUE
		if (next != direction)
			turned = TRUE
		direction = next
	ws_check(!reversed && turned, "wind veers by eighth turns and never reverses")

	// A storm comes round to a new wind without jumping.
	S = weather_system_spawn(WEATHER_SYSTEM_STORM, FALSE, 100, 60)
	var/before_x = S.centre_x()
	var/before_y = S.centre_y()
	map.winddirection = "South"
	weather_systems_step()
	ws_check(abs(S.centre_x() - before_x) < 0.01 && abs(S.centre_y() - before_y) < 0.01 && S.vel_y > 0 && S.vel_x > 0, "a storm turns toward a new wind from where it is")
	weather_disperse(locate(clamp(round(S.centre_x()), 1, world.maxx), 60, 1))
	weather_systems_clear()

	// Forecasting: the same sum, asked ahead of time.
	map.winddirection = "West"
	var/list/forecast = weather_forecast(field)
	ws_check(forecast["eta"] == -1 && forecast["now"] == 0 && findtext(barometer_reading(field), "steady"), "a clear sky forecasts no change")
	S = weather_system_spawn(WEATHER_SYSTEM_STORM, FALSE, 60, 60)
	S.peak = 1
	forecast = weather_forecast(field)
	var/eta = forecast["eta"]
	ws_check(eta > 0 && forecast["bearing"] == "west" && forecast["now"] == 0, "a storm on its way is forecast from the west ([eta])")
	ws_check(forecast["peak"] >= WEATHER_BAND_HEAVY && !forecast["severe"], "the forecast knows how heavy it will be")
	ws_check(findtext(barometer_reading(field), "falling steadily") && findtext(weather_forecast_line(field), "from the west"), "the barometer falls before a heavy storm")
	ws_check(weather_forecast(sand, 600)["eta"] == -1, "a storm too far off to arrive within the horizon is not forecast")
	var/obj/structure/weather_vane/vane = new(field)
	var/obj/structure/weather_vane/shut_in = new(indoors)
	ws_check(vane.icon_state == "weather_vane_west" && (vane in weather_vanes), "a weather vane points into the wind")
	map.winddirection = "North"
	// The local wind (weather_wind.dm) comes round over a few ticks; settle it at once.
	if (weather_air)
		weather_air.settle(TRUE)
	weather_vanes_turn()
	ws_check(vane.icon_state == "weather_vane_north" && shut_in.icon_state == "weather_vane_east", "the vane swings with the wind, but not under a roof")
	map.winddirection = "West"
	if (weather_air)
		weather_air.settle(TRUE)
	weather_vanes_turn()
	// A little before the forecast time it is still dry; at it, raining.
	ws_age(S, eta - 300)
	ws_check(weather_at(field) == WEATHER_NONE, "dry half a minute before the forecast time")
	ws_age(S, 300)
	ws_check(weather_at(field) != WEATHER_NONE, "raining at the forecast time")
	forecast = weather_forecast(field)
	ws_check(forecast["now"] >= WEATHER_BAND_LIGHT && forecast["eta"] == -1 && findtext(barometer_reading(field), "column is low"), "under the storm the barometer is low")
	var/clears = forecast["clears"]
	if (clears > 0)
		ws_age(S, clears)
		ws_check(weather_at(field) == WEATHER_NONE, "clear at the time the forecast said it would pass")
	S.severe = TRUE
	S.origin_x = 60 - S.radius_x - 20
	S.origin_y = 60
	S.origin_time = world.time
	S.born = world.time - 1200
	weather_sample_time = -1
	ws_check(findtext(barometer_reading(field), "dropping fast"), "the barometer drops fast before a severe storm")
	ws_check(weather_sea_state(field) == "choppy" && weather_wind_word(4) == "a gale", "sea state follows the wind")
	qdel(vane)
	qdel(shut_in)
	ws_check(!weather_vanes.len, "removed vanes are forgotten")
	weather_systems_clear()
	ws_check(length(weather_system_report()) == 0, "report is empty with a clear sky")

// Fixed strength windows isolate forecast selection from the real movement
// geometry already exercised by the single-storm tests above.
/datum/weather_system/ws_forecast_fixture
	var/begins = 600
	var/ends = 1200
	var/strength = 0.2

/datum/weather_system/ws_forecast_fixture/strength_in(x, y, ahead)
	return ahead >= begins && ahead < ends ? strength : 0

/proc/ws_forecast_next_storm_checks()
	var/turf/field = locate(60, 60, 1)
	var/datum/weather_system/ws_forecast_fixture/early = new
	var/datum/weather_system/ws_forecast_fixture/late = new
	early.origin_x = 50
	early.origin_y = 60
	late.origin_x = 60
	late.origin_y = 75
	late.begins = 1800
	late.ends = 3600
	late.strength = 0.9
	late.severe = TRUE

	weather_systems = list(late, early)
	var/list/forecast = weather_forecast(field)
	ws_check(forecast["eta"] == 600 && forecast["bearing"] == "west" && !forecast["severe"] && forecast["peak"] < WEATHER_BAND_HEAVY, "the next shower keeps its own strength, not that of a later storm")
	ws_check(findtext(barometer_reading(field), "Wet weather") && !findtext(barometer_reading(field), "severe storm"), "the barometer describes the next arrival as a shower")
	weather_systems = list(late)
	forecast = weather_forecast(field)
	ws_check(forecast["eta"] == 1800 && forecast["bearing"] == "north" && forecast["severe"] && forecast["peak"] >= WEATHER_BAND_HEAVY, "the severe storm is still forecast when it is the next arrival")
	late.begins = early.begins
	weather_systems = list(early, late)
	forecast = weather_forecast(field)
	ws_check(forecast["eta"] == 600 && forecast["bearing"] == "north" && forecast["severe"], "when both arrive at one sample, the stronger storm supplies the severity and bearing")
	weather_systems_clear()

// Pure ingress geometry: no diagonal wind is selected by gameplay yet.
/proc/ws_ingress_checks()
	var/list/winds = list(list(1, 0), list(-1, 0), list(0, 1), list(0, -1))
	var/list/expected = list(90, 170, 80, 80)
	for (var/i = 1, i <= winds.len, i++)
		var/list/W = winds[i]
		ws_check(weather_upwind_distance(W[1], W[2], 60, 60, 30, 20, 200, 120) == expected[i], "cardinal ingress [i] unchanged")
	var/diagonal = 1 / sqrt(2)
	for (var/sx in list(-1, 1))
		for (var/sy in list(-1, 1))
			for (var/aim_x in list(1, 60, 199))
				for (var/aim_y in list(1, 60, 119))
					var/wx = sx * diagonal
					var/wy = sy * diagonal
					var/back = weather_upwind_distance(wx, wy, aim_x, aim_y, 30, 20, 200, 120)
					var/x = aim_x - wx * back
					var/y = aim_y - wy * back
					ws_check(x + 30 <= 0.001 || x - 30 >= 199.999 || y + 20 <= 0.001 || y - 20 >= 119.999, "diagonal ingress outside a boundary")
					// A shorter offset must leave the bounding box overlapping the map.
					x = aim_x - wx * (back - 0.1)
					y = aim_y - wy * (back - 0.1)
					ws_check(x + 30 > 0 && x - 30 < 200 && y + 20 > 0 && y - 20 < 120, "diagonal ingress does not overshoot the nearest exit")
	ws_check(weather_upwind_distance(0, 0, 60, 60, 30, 20, 200, 120) == 0, "zero vector has no ingress offset")
