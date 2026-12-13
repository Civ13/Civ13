// Weather events: storm boxes, cleanable cells and the snowy-tile list, on
// production code in an isolated world with no map, scheduler or saves.
/world
	maxx = 64
	maxy = 64
	maxz = 2
	turf = /turf/floor/dirt

/obj/effect/decal/cleanable/weather_probe

/proc/weather_events_assert(ok, message)
	if (!ok)
		throw EXCEPTION(message)

/proc/weather_events_storm(x, y, radius)
	var/datum/weather_system/S = new
	S.kind = WEATHER_SYSTEM_STORM
	S.origin_x = x
	S.origin_y = y
	S.origin_time = world.time
	S.radius_x = radius
	S.radius_y = radius
	S.born = world.time - 6000
	S.lifetime = 60000
	weather_systems += S
	weather_storm_count++
	return S

/proc/weather_events_drop(datum/weather_system/S)
	weather_systems -= S
	weather_storm_count--

/world/New()
	text2file(json_encode(list("commit" = world.params["tested_commit"], "byond" = "[world.byond_version].[world.byond_build]")), "metadata.json")
	try
		weather = WEATHER_NONE
		weather_events_assert(!weather_storm_boxes().len && !weather_zones_wet(), "a clear sky has no storm boxes")
		var/datum/weather_system/S = weather_events_storm(10, 10, 6)
		var/datum/weather_system/edge = weather_events_storm(2, 30, 6)
		var/list/edge_box = weather_storm_boxes()[2]
		weather_events_assert(edge_box[1] == 1, "a box past the map edge is clamped")
		weather_events_drop(edge)
		var/list/boxes = weather_storm_boxes()
		weather_events_assert(boxes.len == 1, "one storm, one box")
		var/list/box = boxes[1]
		weather_events_assert(box[1] >= 1 && box[1] <= 3 && box[2] == box[1] && box[3] >= 17 && box[4] >= 17 && box[3] <= 19, "box covers 1.1 radii, clamped to the map")
		// Every tile the storm can reach lies inside its box.
		for (var/x = 1, x <= world.maxx, x++)
			for (var/y = 1, y <= world.maxy, y++)
				if (S.strength_at(x, y) > 0)
					weather_events_assert(x >= box[1] && x <= box[3] && y >= box[2] && y <= box[4], "storm reach at [x],[y] outside its box")
		var/datum/weather_system/far = weather_events_storm(-200, -200, 6)
		weather_events_assert(weather_storm_boxes().len == 1, "a storm off the map has no box")
		weather_events_drop(far)

		var/obj/effect/decal/cleanable/weather_probe/near = new(locate(5, 5, 1))
		var/obj/effect/decal/cleanable/weather_probe/upper = new(locate(5, 5, 2))
		var/obj/effect/decal/cleanable/weather_probe/away = new(locate(60, 60, 1))
		weather_events_assert(near.cleanable_cell == "1|0|0" && upper.cleanable_cell == "2|0|0" && away.cleanable_cell == "1|3|3", "decals filed by level and 16-tile cell")
		var/list/wet = cleanables_under_storms()
		weather_events_assert((near in wet) && (upper in wet) && !(away in wet) && wet.len == 2, "storm cells hold only the decals under the storm, on every level")
		near.forceMove(locate(40, 5, 1))
		weather_events_assert(near.cleanable_cell == "1|2|0" && !(near in cleanables_under_storms()), "moved decal filed again under its new cell")
		near.forceMove(locate(5, 5, 1))

		var/process/self_cleaning/P = new
		P.setup()
		P.reset_current_list()
		weather_events_assert(P.current_list.len == 2 && (near in P.current_list) && !(away in P.current_list), "storm only: pass visits the storm cells")
		weather_events_drop(S)
		P.reset_current_list()
		weather_events_assert(!P.current_list.len, "dry sky: pass visits nothing")
		weather = WEATHER_WET
		P.reset_current_list()
		weather_events_assert((away in P.current_list) && P.current_list.len == cleanables.len, "zone weather: pass visits every decal")
		weather = WEATHER_NONE
		var/turf/pile = locate(30, 30, 1)
		var/obj/effect/decal/cleanable/weather_probe/older = new(pile)
		weather_events_assert(!cleanable_pile_queue().holds(pile), "a lone decal starts no pile")
		var/obj/effect/decal/cleanable/weather_probe/newer = new(pile)
		weather_events_assert(cleanable_pile_queue().holds(pile) && !QDELETED(older), "a second decal files the tile to settle later, leaving both for now")
		var/obj/effect/decal/cleanable/weather_probe/walker = new(locate(31, 30, 1))
		walker.forceMove(pile)
		weather_events_assert(walker.cleanable_cell == "1|1|1" && cleanable_pile_queue().count == 1, "a decal moved onto the pile is filed again, and the tile once")
		var/process/cleanable_piles/settle = new
		settle.setup()
		settle.fire()
		weather_events_assert(!QDELETED(older) && !QDELETED(newer), "the pile is not settled early")
		weather_events_assert(cleanable_pile_trim(pile) == 2 && QDELETED(older) && QDELETED(newer) && !QDELETED(walker), "settling keeps only the newest decal")
		qdel(walker)
		qdel(away)
		weather_events_assert(isnull(away.cleanable_cell) && !cleanable_cells["1|3|3"], "deleted decal leaves its cell, and the empty cell goes")
		qdel(near)
		qdel(upper)

		var/turf/T = locate(20, 20, 1)
		weather_events_assert(T.snowfall_ground_eligible(), "dirt can hold snow")
		T.snowfall_ground_register()
		weather_events_assert(!T.snowfall_snowy_index, "bare ground is not snowy")
		T.weather_snow = 2
		T.snowfall_ground_icon()
		weather_events_assert(T.snowfall_snowy_index && (T in snowfall_snowy), "snow puts the tile on the snowy list")
		var/turf/U = locate(21, 20, 1)
		U.snowfall_ground_register()
		U.weather_snow = 1
		U.snowfall_ground_icon()
		T.weather_snow = 0
		T.snowfall_ground_icon()
		weather_events_assert(!T.snowfall_snowy_index && snowfall_snowy.len == 1 && snowfall_snowy[1] == U && U.snowfall_snowy_index == 1, "melting swaps the last snowy tile into place")
		U.snowfall_ground_unregister()
		weather_events_assert(!U.snowfall_snowy_index && !snowfall_snowy.len, "unregistered tile leaves the snowy list")
		text2file("PASS: weather events", "result.txt")
	catch(var/exception/error)
		text2file("FAIL: [error] at [error.file]:[error.line]", "result.txt")
	del(world)
