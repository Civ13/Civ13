// Admin tools for river stages (code/modules/1713/river_flood.dm, docs/river-flood.md).

/client/var/tmp/list/river_flood_images

/// Debug verb that shows the map's river catchments and flood stages.
/client/proc/river_flood_map()
	set category = "Debug"
	set name = "Flood Map"
	set desc = "Show the map's river catchments and flood stages."
	if (!check_rights(R_DEBUG))
		return
	var/datum/river_flood/F = map ? map.river_flood() : null
	if (!F)
		to_chat(src, SPAN_NOTICE("This map has no river flood file."))
		return
	var/list/order = list()
	for (var/i in 1 to F.count)
		order["[i]"] = F.stage[i]
	order = sortTim(order, /proc/cmp_numeric_dsc, TRUE)
	var/list/rows = list("<table><tr><th>Reach</th><th>Stage</th><th>Flow</th><th>Snow</th><th>Catchment</th><th>Drains to</th><th>Centre</th></tr>")
	var/shown = 0
	for (var/key in order)
		var/i = text2num(key)
		rows += "<tr><td>[i]</td><td>[round(F.stage[i], 0.01)]</td><td>[round(F.flow[i], 0.1)]</td><td>[round(F.snow[i], 0.1)]</td><td>[F.upstream[i]]</td><td>[F.down[i] || "-"]</td><td><a href='?_src_=holder;adminplayerobservecoodjump=1;X=[F.cx[i]];Y=[F.cy[i]];Z=[F.z_level]'>[F.cx[i]],[F.cy[i]]</a></td></tr>"
		if (++shown >= 60)
			break
	rows += "</table>"
	usr << browse("<html><head><title>Flood Map</title></head><body><p>[F.count] reaches on level [F.z_level], season [season]. Highest 60 shown.</p>[jointext(rows, "")]</body></html>", "window=flood_map;size=640x700")

/// Debug verb that sets a river's flood stage in levels above normal.
/client/proc/river_flood_set_stage()
	set category = "Debug"
	set name = "Set River Stage"
	set desc = "Set a river's flood stage in levels above normal."
	if (!check_rights(R_DEBUG))
		return
	var/datum/river_flood/F = map ? map.river_flood() : null
	if (!F)
		to_chat(src, SPAN_NOTICE("This map has no river flood file."))
		return
	var/target = input(src, "Stage in levels above normal ([RIVER_FLOOD_STAGE_MIN] to [RIVER_FLOOD_STAGE_CAP]):", "Set River Stage", 1) as num|null
	if (isnull(target))
		return
	target = clamp(target, RIVER_FLOOD_STAGE_MIN, RIVER_FLOOD_STAGE_CAP)
	var/turf/T = get_turf(mob)
	var/only = (T && T.z == F.z_level) ? F.reach_at(T.x, T.y) : 0
	if (only && alert(src, "Set only the reach you are standing in ([only]), or every reach?", "Set River Stage", "This reach", "Every reach") == "Every reach")
		only = 0
	for (var/i in 1 to F.count)
		if (only && i != only)
			continue
		F.flow[i] = F.upstream[i] * RIVER_FLOOD_MEAN_FLOW * (2 ** (target / (RIVER_FLOOD_STAGE_PER_DOUBLING * F.amplitude(i))))
		F.storage[i] = F.flow[i] / RIVER_FLOOD_RELEASE
		F.stage[i] = F.stage_for(i, F.flow[i])
		F.peak[i] = max(F.peak[i], F.stage[i])
	F.stages_changed()
	F.publish()
	log_admin("[key_name(src)] set river stage [target] on [only ? "reach [only]" : "every reach"].")
	message_admins("[key_name_admin(src)] set river stage [target] on [only ? "reach [only]" : "every reach"].")

/// Debug verb that gives every catchment a winter's snow that melts from now, starting a spring flood.
/client/proc/river_flood_spring()
	set category = "Debug"
	set name = "Start Spring Flood"
	set desc = "Give every catchment a winter's snow that melts from now, starting a spring flood."
	if (!check_rights(R_DEBUG))
		return
	var/datum/river_flood/F = map ? map.river_flood() : null
	if (!F)
		to_chat(src, SPAN_NOTICE("This map has no river flood file."))
		return
	// A winter's snow on every catchment, which melts from now on.
	for (var/i in 1 to F.count)
		F.snow[i] += F.area[i] * RIVER_FLOOD_SNOW_YIELD * 2 * 30
	F.publish()
	log_admin("[key_name(src)] laid a winter's snowpack on every river catchment.")
	message_admins("[key_name_admin(src)] laid a winter's snowpack on every river catchment; it melts outside winter.")

/// Debug verb that shows or hides the flood threshold of each river tile.
/client/proc/toggle_flood_thresholds()
	set category = "Debug"
	set name = "Show Flood Thresholds"
	set desc = "Show or hide the flood threshold of each river tile."
	if (!check_rights(R_DEBUG))
		return
	if (river_flood_images)
		images -= river_flood_images
		river_flood_images = null
		to_chat(src, SPAN_NOTICE("Flood thresholds hidden."))
		return
	var/datum/river_flood/F = map ? map.river_flood() : null
	if (!F)
		to_chat(src, SPAN_NOTICE("This map has no river flood file."))
		return
	river_flood_images = list()
	for (var/turf/T in view(world.view, mob))
		if (T.z != F.z_level)
			continue
		var/threshold = F.effective_threshold(T)
		var/r = F.reach_at(T.x, T.y)
		if (isnull(threshold) || !r)
			continue
		var/depth = flood_depth_at(T)
		var/image/I = image(loc = T, layer = FLY_LAYER)
		I.plane = map_mark_plane()
		I.maptext = "<span style='font-family: Small Fonts; font-size: 7px; color: [depth > 0 ? "#7fd4ff" : "#ffe680"]; -dm-text-outline: 1px black'>[threshold]<br>[r]</span>"
		I.maptext_x = 8
		I.maptext_y = 6
		I.mouse_opacity = 0
		river_flood_images += I
	images += river_flood_images
	to_chat(src, SPAN_NOTICE("Showing flood thresholds (stage needed) and reach ids around you; blue tiles are under water now. Use the verb again to hide them."))

#undef RIVER_FLOOD_RELEASE
#undef RIVER_FLOOD_BASEFLOW
#undef RIVER_FLOOD_RAIN_YIELD
#undef RIVER_FLOOD_MEAN_FLOW
#undef RIVER_FLOOD_SNOW_YIELD
#undef RIVER_FLOOD_MELT_SPRING
#undef RIVER_FLOOD_MELT_SUMMER
#undef RIVER_FLOOD_STAGE_PER_DOUBLING
#undef RIVER_FLOOD_STAGE_MIN
#undef RIVER_FLOOD_STAGE_CAP
#undef RIVER_FLOOD_TICK
#undef RIVER_FLOOD_ID_DIGITS

// Fishing grounds (code/modules/1713/fishing_grounds.dm): every stretch of
// water someone has fished, emptiest first. Unlisted water is full.
/// Debug verb that shows the fishing grounds and how full each one is.
/client/proc/fishing_grounds_map()
	set category = "Debug"
	set name = "Fishing Grounds"
	set desc = "Show fishing grounds and how full each one is."
	if (!check_rights(R_DEBUG))
		return
	fishing_grounds_sync()
	var/list/order = list()
	for (var/key in fishing_grounds)
		var/datum/fishing_ground/G = fishing_grounds[key]
		order[key] = G.fullness()
	order = sortTim(order, /proc/cmp_numeric_asc, TRUE)
	var/list/rows = list("<table><tr><th>Water</th><th>Fish</th><th>Holds</th><th>Centre</th></tr>")
	var/shown = 0
	for (var/key in order)
		var/datum/fishing_ground/G = fishing_grounds[key]
		var/x = G.cx * FISH_GROUND_SIZE + FISH_GROUND_SIZE / 2
		var/y = G.cy * FISH_GROUND_SIZE + FISH_GROUND_SIZE / 2
		rows += "<tr><td>[G.kind]</td><td>[round(G.stock, 0.1)]</td><td>[G.capacity]</td><td><a href='?_src_=holder;adminplayerobservecoodjump=1;X=[x];Y=[y];Z=[G.z]'>[x],[y]</a></td></tr>"
		if (++shown >= 80)
			break
	rows += "</table>"
	var/list/shoals = list()
	if (mob)
		for (var/index = 1 to fish_shoal_count())
			var/list/at = fish_shoal_position(mob.z, index, world.timeofday)
			shoals += "<a href='?_src_=holder;adminplayerobservecoodjump=1;X=[at[1]];Y=[at[2]];Z=[mob.z]'>[at[1]],[at[2]]</a>"
	rows += "<p>Shoals on this level now: [jointext(shoals, " ")]</p>"
	usr << browse("<html><head><title>Fishing Grounds</title></head><body><p>[fishing_grounds.len] fished grounds of [FISH_GROUND_SIZE]x[FISH_GROUND_SIZE] tiles. Water nobody has fished is full and is not listed. Emptiest 80 shown.</p>[jointext(rows, "")]</body></html>", "window=fishing_grounds;size=520x700")
