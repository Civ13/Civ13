// ============================================================
// The train's cab displays (docs/vehicle-mfd.md, docs/trains.md "Cab displays")
// ------------------------------------------------------------
// The pages a locomotive offers the shared multi-function display frame
// (code/modules/mfd/mfd.dm) for whoever stands in its cab:
//
// - DRIVE: the cab panel's gauges laid out large, the warnings in full and a
//   key for every control the controls menu offers at the viewer's station.
//   Every key calls work_control() with the menu's own choice, so the station
//   rules and refusals are the menu's.
// - LINE: the track ahead the way the reverser is set, traced over the rails
//   themselves: bends, switches and how they lie, signals and how they stand,
//   station boards, standing trains, the end of the track and a linked
//   border, with where the train would stop if the brake went on now.
//
// Units worked in multiple read the engine that sets the pace, as the panel
// does. Nothing here changes how a train runs, and nothing is saved.
// ============================================================

#define TRAIN_MFD_RANGES list(20, 40, 80) // tiles the LINE page may look ahead
#define TRAIN_MFD_STUB 6                   // tiles of the leg a switch does not take
#define TRAIN_MFD_ASIDE 2                  // tiles from the rails a lineside post may stand

/obj/structure/trains/locomotive/mfd_pages(mob/user)
	return list("DRIVE", "LINE")

/obj/structure/trains/locomotive/mfd_usable(mob/user)
	var/mob/living/human/H = user
	return istype(H) && cab_stand_ok(H)

/obj/structure/trains/locomotive/mfd_title(mob/user)
	return "[name]"

/obj/structure/trains/locomotive/mfd_reading(page, mob/user, datum/vehicle_mfd/view)
	var/obj/structure/trains/locomotive/E = linked_driver()
	switch (page)
		if ("DRIVE")
			return E.mfd_drive(user, src)
		if ("LINE")
			var/range = view ? view.setting("LINE_range", 40) : 40
			return E.mfd_line(range)
	return list()

/obj/structure/trains/locomotive/mfd_order(page, order, value, mob/user, datum/vehicle_mfd/view)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated())
		return "You cannot work the controls like this."
	switch (order)
		if ("control")
			if (page != "DRIVE")
				return null
			var/obj/structure/trains/locomotive/E = linked_driver()
			var/choice = E.cab_control_named(value)
			if (!choice || !(choice in E.station_controls(E.cab_station(H))))
				return "That control is not to hand where you stand."
			E.work_control(choice, H)
			return null
		if ("range")
			var/tiles = text2num(value)
			if (page != "LINE" || !(tiles in TRAIN_MFD_RANGES))
				return null
			view.set_setting("LINE_range", tiles)
			return null
	return "The display makes nothing of that."

/////////////////////////////////////////////////////////////////////////////
// DRIVE

// The panel's reading with what the bigger page adds: every warning, the
// controls at the viewer's station and the figures behind the needles.
// at is the engine the viewer stands in; this one sets the pace.
/// Returns the DRIVE page reading of this engine for user, standing in engine at.
/obj/structure/trains/locomotive/proc/mfd_drive(mob/user, obj/structure/trains/locomotive/at)
	var/list/G = cab_gauges()
	var/list/R = G.Copy()
	R["warn"] = mfd_warnings()
	var/station = at.cab_station(user)
	R["stand"] = station
	R["controls"] = station_controls(station)
	R["notches"] = train_full_notch()
	R["top"] = round(10 / max(0.5, max_train_speed) * 36)
	R["whistle"] = whistle_name()
	R["fuel_store"] = "[fuel_store]"
	R["fuel_left"] = round(fuel, 0.1)
	R["fuel_max"] = max_fuel
	R["sand"] = sand
	R["handbrakes"] = train_handbrakes()
	R["weight"] = round(consist_weight)
	R["pull"] = (driving && consist_weight) ? round(pull_ratio(), 0.01) : null
	R["stop"] = mfd_stop_tiles()
	R["slip"] = slipping > 0
	R["summary"] = control_summary()
	return R

// Every warning cab_gauges() would give, not just the gravest three.
/// Returns all the cab warnings of this engine, the gravest first.
/obj/structure/trains/locomotive/proc/mfd_warnings()
	var/list/warn = list()
	var/list/R = list()
	if (derailed)
		warn += list(list("DERAILED", "#ff6060"))
	else if (broken_down)
		warn += list(list("ENGINE DAMAGED", "#ff6060"))
	cab_fill(R, warn)
	if (slipping > 0)
		warn += list(list("WHEEL SLIP", "#ff6060"))
	if (driving ? (consist_braked > 0) : train_handbrakes())
		warn += list(list("HANDBRAKES ON", "#ffc040"))
	if (running_blind)
		warn += list(list("RUNNING BLIND", "#ffc040"))
	if (driving && consist_weight && pull_ratio() < 1)
		warn += list(list("HEAVY TRAIN", "#ffc040"))
	if (sand <= 0)
		warn += list(list("NO SAND", "#b0b0b0"))
	return warn

// Tiles the train would run with the engine's brake put on now, on level
// track: the drive loop's own deceleration (stopping_decel()) with the brake
// counted as applied.
/// Returns the tiles this train would run before stopping if the brake went on now.
/obj/structure/trains/locomotive/proc/mfd_stop_tiles()
	if (!driving || rail_speed <= 0)
		return 0
	var/was = braking
	braking = TRUE
	var/decel = stopping_decel(0, max(1, consist_weight / 6))
	braking = was
	if (decel <= 0)
		return null
	return round(rail_speed * rail_speed / (2 * decel), 0.1)

/////////////////////////////////////////////////////////////////////////////
// LINE

// The track ahead of the leading car the way the reverser is set, out to
// range tiles. Positions are tiles east and north of that car ("x", "y");
// "up" is the way it heads, so the window can turn the picture to run up the
// screen. "path" is the line the train will take; "at" on everything else is
// its index along the path (0 under the leading car).
/// Returns the LINE page reading: the traced track ahead out to range tiles.
/obj/structure/trains/locomotive/proc/mfd_line(range)
	var/list/R = list("range" = range, "ranges" = TRAIN_MFD_RANGES, "speed" = round(rail_speed * 36), "reverser" = reverser)
	if (derailed)
		R["derailed"] = TRUE
		return R
	var/list/L = cab_lead()
	var/obj/structure/trains/lead = L[1]
	var/heading = L[2]
	var/turf/origin = get_turf(lead)
	if (!origin)
		return R
	R["up"] = heading
	var/list/path = list(list(0, 0))
	var/list/facings = list(heading)
	var/list/tiles = list(origin)
	var/list/switches = list()
	var/list/stubs = list()
	var/turf/T = origin
	var/facing = heading
	for (var/i in 0 to range)
		var/obj/structure/rails/split/switcher/SW = rail_routing_at(T)
		if (istype(SW))
			var/list/S = list("at" = i, "set" = (SW.switched == "split") ? SW.sw_direction : "straight", "facing" = (SW.dir == facing))
			switches[++switches.len] = S
			if (S["facing"])
				// The leg the switch does not take, a few tiles of it.
				var/turf/other = (SW.switched == "split") ? get_step(T, facing) : SW.branch_turf()
				if (other && rail_at(other))
					stubs[++stubs.len] = mfd_trace(other, facing, TRAIN_MFD_STUB, origin)
		if (i >= range)
			break
		var/list/route = train_rail_target_from(T, facing)
		if (!route)
			// At the map's edge the line may run on to another land.
			R["end"] = list("at" = i, "edge" = !get_step(T, facing))
			break
		T = route[1]
		facing = route[2]
		path[++path.len] = list(T.x - origin.x, T.y - origin.y)
		facings += facing
		tiles += T
	R["path"] = path
	R["switches"] = switches
	R["stubs"] = stubs
	R["posts"] = mfd_line_posts(tiles, facings, origin)
	R["block"] = mfd_line_block(tiles, lead)
	R["stop"] = mfd_stop_tiles()
	if (driving && rail_approach)
		var/list/border = rail_approach
		R["border"] = list("place" = "[border["place"]]", "tiles" = round(border["tiles"]), "state" = border["state"], "eta" = round(border["eta"]))
	return R

// Up to tiles of rail from T running toward facing, as positions from origin.
/// Returns the positions of up to tiles of track traced from T toward facing, relative to origin.
/obj/structure/trains/locomotive/proc/mfd_trace(turf/T, facing, tiles, turf/origin)
	var/list/out = list(list(T.x - origin.x, T.y - origin.y))
	for (var/i in 1 to tiles)
		var/list/route = train_rail_target_from(T, facing)
		if (!route)
			break
		T = route[1]
		facing = route[2]
		out[++out.len] = list(T.x - origin.x, T.y - origin.y)
	return out

// The signals and station boards beside the path that speak to a train
// running it, each at the first path tile it stands beside.
/// Returns the lineside signals and station boards along the traced tiles.
/obj/structure/trains/locomotive/proc/mfd_line_posts(list/tiles, list/facings, turf/origin)
	var/list/posts = list()
	if (!train_lineside.len || !tiles.len)
		return posts
	var/minx = origin.x
	var/maxx = origin.x
	var/miny = origin.y
	var/maxy = origin.y
	for (var/turf/T in tiles)
		minx = min(minx, T.x)
		maxx = max(maxx, T.x)
		miny = min(miny, T.y)
		maxy = max(maxy, T.y)
	for (var/obj/structure/train_lineside/S in train_lineside)
		if (S.z != origin.z || S.x < minx - TRAIN_MFD_ASIDE || S.x > maxx + TRAIN_MFD_ASIDE || S.y < miny - TRAIN_MFD_ASIDE || S.y > maxy + TRAIN_MFD_ASIDE)
			continue
		var/is_signal = istype(S, /obj/structure/train_lineside/signal)
		var/obj/structure/train_lineside/station/B = S
		if (!is_signal && !(istype(B) && B.station))
			continue
		for (var/i in 1 to tiles.len)
			var/turf/T = tiles[i]
			if (!S.speaks_to(facings[i]) || get_dist(S, T) > TRAIN_MFD_ASIDE || S.ahead_of(T, facings[i]) != 0)
				continue
			var/list/P = list("at" = i - 1, "x" = S.x - origin.x, "y" = S.y - origin.y)
			if (is_signal)
				var/obj/structure/train_lineside/signal/G = S
				P["kind"] = "signal"
				P["clear"] = !!G.clear
			else
				P["kind"] = "station"
				P["name"] = "[B.station]"
			posts[++posts.len] = P
			break
	return posts

// The first tile of the path that holds a car of another train.
/// Returns the path index of the first car of another train on the traced tiles, or null.
/obj/structure/trains/locomotive/proc/mfd_line_block(list/tiles, obj/structure/trains/lead)
	var/list/own = train_consist_list(lead.train_head())
	for (var/i in 2 to tiles.len)
		for (var/obj/structure/trains/TR in tiles[i])
			if (!(TR in own))
				return i - 1
	return null

#undef TRAIN_MFD_RANGES
#undef TRAIN_MFD_STUB
#undef TRAIN_MFD_ASIDE
