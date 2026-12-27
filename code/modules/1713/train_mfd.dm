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
// - STOP: the last few tiles, as the docking view does it for pods: up to
//   standing cars to buffer up or couple, to a station board, or to the end
//   of the line. Distance, closing speed, where the brake would stop the
//   train and a lamp for each thing the stop asks for, the fault of the first
//   dark one written under them, with the driving controls beside.
// - TRAIN: the guard's journal as a page (train_list_entries() in
//   train_conductor.dm): every vehicle from the front with its weight,
//   handbrake, axle boxes, locked doors, load and destination card, the
//   engines' pull against the train's weight and the tail lamp. It is the one
//   page for anybody aboard or beside the train who is not in a cab: the
//   guard's journal opens it.
//
// Units worked in multiple read the engine that sets the pace, as the panel
// does. Nothing here changes how a train runs, and nothing is saved.
// ============================================================

#define TRAIN_MFD_RANGES list(20, 40, 80) // tiles the LINE page may look ahead
#define TRAIN_MFD_STUB 6                   // tiles of the leg a switch does not take
#define TRAIN_MFD_ASIDE 2                  // tiles from the rails a lineside post may stand
#define TRAIN_MFD_STOP_SIGHT 40            // tiles the STOP page looks ahead for something to stop at

// Every car of a train draws its pages as a train's.
/obj/structure/trains/mfd_kind()
	return "train"

// Anybody aboard the train or standing beside it may read its TRAIN page.
/// Returns TRUE when user stands aboard or beside this car's train.
/obj/structure/trains/proc/mfd_aboard(mob/user)
	var/obj/structure/trains/T = ishuman(user) ? train_beside(user) : null
	return T && T.train_head() == train_head()

/obj/structure/trains/mfd_pages(mob/user)
	return mfd_aboard(user) ? list("TRAIN") : null

/obj/structure/trains/mfd_usable(mob/user)
	return mfd_aboard(user)

/obj/structure/trains/mfd_title(mob/user)
	var/obj/structure/trains/head = train_head()
	return "Train of [head.name]"

/obj/structure/trains/mfd_reading(page, mob/user, datum/mfd/view)
	if (page == "TRAIN")
		return mfd_consist(user)
	return list()

/obj/structure/trains/mfd_order(page, order, value, mob/user, datum/mfd/view)
	return "The list is only to read."

// In the cab every page; elsewhere aboard, the TRAIN page alone.
/obj/structure/trains/locomotive/mfd_pages(mob/user)
	var/mob/living/human/H = user
	if (istype(H) && cab_stand_ok(H))
		return list("DRIVE", "LINE", "STOP", "TRAIN")
	return ..()

/obj/structure/trains/locomotive/mfd_usable(mob/user)
	var/mob/living/human/H = user
	return (istype(H) && cab_stand_ok(H)) || ..()

/obj/structure/trains/locomotive/mfd_title(mob/user)
	return "[name]"

/obj/structure/trains/locomotive/mfd_reading(page, mob/user, datum/mfd/view)
	if (page == "TRAIN")
		return ..()
	var/mob/living/human/H = user
	if (!istype(H) || !cab_stand_ok(H))
		return list()
	var/obj/structure/trains/locomotive/E = linked_driver()
	switch (page)
		if ("DRIVE")
			return E.mfd_drive(user, src)
		if ("LINE")
			var/range = view ? view.setting("LINE_range", 40) : 40
			return E.mfd_line(range)
		if ("STOP")
			var/list/R = E.mfd_stop(view ? view.setting("STOP_target") : null)
			var/station = cab_station(user)
			R["controls"] = E.station_controls(station)
			R["stand"] = station
			return R
	return list()

/obj/structure/trains/locomotive/mfd_order(page, order, value, mob/user, datum/mfd/view)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated())
		return "You cannot work the controls like this."
	if (page == "TRAIN" || !cab_stand_ok(H))
		return ..()
	switch (order)
		if ("control")
			if (page != "DRIVE" && page != "STOP")
				return null
			var/obj/structure/trains/locomotive/E = linked_driver()
			var/choice = E.cab_control_named(value)
			if (!choice || !(choice in E.station_controls(cab_station(H))))
				return "That control is not to hand where you stand."
			E.work_control(choice, H)
			return null
		if ("range")
			var/tiles = text2num(value)
			if (page != "LINE" || !(tiles in TRAIN_MFD_RANGES))
				return null
			view.set_setting("LINE_range", tiles)
			return null
		if ("target")
			if (page != "STOP" || !istext(value) || length(value) > 40)
				return null
			view.set_setting("STOP_target", value)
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
	var/handbrakes = train_handbrakes()
	var/pull = (driving && consist_weight) ? pull_ratio() : null
	R["warn"] = mfd_warnings(handbrakes, pull)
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
	R["handbrakes"] = handbrakes
	R["weight"] = round(consist_weight)
	R["pull"] = isnum(pull) ? round(pull, 0.01) : null
	R["stop"] = mfd_stop_tiles()
	R["slip"] = slipping > 0
	R["summary"] = control_summary()
	return R

// Every warning cab_gauges() would give, not just the gravest three.
/// Returns all the cab warnings of this engine, the gravest first.
/obj/structure/trains/locomotive/proc/mfd_warnings(handbrakes = null, pull = null)
	var/list/warn = list()
	var/list/R = list()
	if (derailed)
		warn += list(list("DERAILED", "#ff6060"))
	else if (broken_down)
		warn += list(list("ENGINE DAMAGED", "#ff6060"))
	cab_fill(R, warn)
	if (slipping > 0)
		warn += list(list("WHEEL SLIP", "#ff6060"))
	if (driving ? (consist_braked > 0) : (isnum(handbrakes) ? handbrakes : train_handbrakes()))
		warn += list(list("HANDBRAKES ON", "#ffc040"))
	if (running_blind)
		warn += list(list("RUNNING BLIND", "#ffc040"))
	if (driving && consist_weight && (isnum(pull) ? pull : pull_ratio()) < 1)
		warn += list(list("HEAVY TRAIN", "#ffc040"))
	if (sand <= 0)
		warn += list(list("NO SAND", "#b0b0b0"))
	return warn

// Tiles the train would run with the engine's brake put on now, on level
// track: the drive loop's own deceleration (stopping_decel()) with the brake
// counted as applied, without mutating live braking state.
/// Returns the tiles this train would run before stopping if the brake went on now.
/obj/structure/trains/locomotive/proc/mfd_stop_tiles()
	if (!driving || rail_speed <= 0)
		return 0
	var/heft = max(1, consist_weight / 6)
	var/decel = 0.2 / heft + train_brake_decel(consist_braked + consist_own, consist_weight)
	decel = max(decel, TRAIN_BRAKE_OVER_ACCEL * TRAIN_ACCEL * min(2, pull_ratio()))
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
/obj/structure/trains/locomotive/proc/mfd_line(range, list/out_car = null)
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
	R["block"] = mfd_line_block(tiles, lead, out_car)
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
			var/list/P = list("at" = i - 1, "x" = S.x - origin.x, "y" = S.y - origin.y, "ref" = "\ref[S]")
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
/obj/structure/trains/locomotive/proc/mfd_line_block(list/tiles, obj/structure/trains/lead, list/out_car = null)
	var/list/own = train_consist_list(lead.train_head())
	for (var/i in 2 to tiles.len)
		for (var/obj/structure/trains/TR in storey_contents(tiles[i], src))
			if (!(TR in own))
				if (islist(out_car))
					out_car += TR
				return i - 1
	return null

/////////////////////////////////////////////////////////////////////////////
// STOP

// What the train may stop at on the line ahead, nearest first: standing cars
// of another train (id "cars"), each named station board ("station:<ref>",
// which stays the same as the train runs up to it) and
// the end of the track ("end"). "at" is tiles to run until the leading car
// stands there: against the cars' buffers, abreast of the board, on the last
// rail.
/// Returns the places this train could stop at on the line ahead, nearest first.
/obj/structure/trains/locomotive/proc/mfd_stop_targets(list/L)
	var/list/targets = list()
	if (!isnull(L["block"]))
		targets[++targets.len] = list("id" = "cars", "kind" = "cars", "name" = "Standing cars", "at" = max(0, L["block"] - 1))
	for (var/list/P in L["posts"])
		if (P["kind"] == "station")
			targets[++targets.len] = list("id" = "station:[P["ref"]]", "kind" = "station", "name" = P["name"], "at" = P["at"])
	var/list/end = L["end"]
	if (end && !end["edge"])
		targets[++targets.len] = list("id" = "end", "kind" = "end", "name" = "End of the track", "at" = end["at"])
	// Nearest first; past the standing cars the train cannot run.
	var/list/sorted = list()
	for (var/list/T in targets)
		if (!isnull(L["block"]) && T["kind"] != "cars" && T["at"] > L["block"] - 1)
			continue
		var/i = 1
		while (i <= sorted.len)
			var/list/S = sorted[i]
			if (S["at"] > T["at"])
				break
			i++
		sorted.Insert(i, null)
		sorted[i] = T
	return sorted

// The STOP page: the chosen place to stop (target_id, or the nearest), how
// far, how fast the gap closes, where the brake would stop the train, and a
// lamp for each thing the stop asks for. "lamps" is a list of [name, lit];
// "fault" is what the first dark lamp means.
/// Returns the STOP page reading toward the stop target_id, or the nearest one.
/obj/structure/trains/locomotive/proc/mfd_stop(target_id = null)
	var/speed = driving ? rail_speed : 0
	var/list/R = list("speed" = round(speed * 36), "tps" = round(speed, 0.01), "reverser" = reverser, "braking" = !!braking, "throttle" = throttle, "notches" = train_full_notch(), "sanding" = sanding > 0)
	R["buffer_tps"] = train_buffer_speed()
	R["couple_tps"] = train_auto_couple_speed()
	if (derailed)
		R["derailed"] = TRUE
		return R
	var/list/block_car = list()
	var/list/L = mfd_line(TRAIN_MFD_STOP_SIGHT, block_car)
	var/list/targets = mfd_stop_targets(L)
	R["targets"] = targets
	var/stop = L["stop"]
	R["stop"] = stop
	var/list/T = null
	for (var/list/X in targets)
		if (X["id"] == target_id)
			T = X
			break
	if (!T && targets.len)
		T = targets[1]
	if (!T)
		R["fault"] = "Nothing to stop at within [TRAIN_MFD_STOP_SIGHT] tiles."
		return R
	R["target"] = T["id"]
	var/at = T["at"]
	R["tiles"] = at
	R["closing"] = round(speed, 0.01)
	R["eta"] = speed > 0 ? round(at / speed, 0.1) : null
	var/standing = speed <= 0
	var/holds = standing || (!isnull(stop) && stop <= at)
	var/list/lamps = list()
	var/list/faults = list()
	switch (T["kind"])
		if ("cars")
			// Automatic couplers that meet lock up to a brisker pace than
			// plain buffers take unmarked; hand couplings are done up after.
			var/list/C = cab_lead()
			var/obj/structure/trains/lead = C[1]
			var/obj/structure/trains/other = block_car.len ? block_car[1] : mfd_first_car(C[2])
			var/auto = other && lead.auto_couplers_meet(other)
			R["coupler"] = auto ? "auto" : "hand"
			R["their_handbrakes"] = other ? other.train_handbrakes() : 0
			var/limit = auto ? train_auto_couple_speed() : train_buffer_speed()
			lamps += list(list("SLOW", speed <= limit))
			faults += auto ? "Too fast for the couplers to lock: under [limit] tiles a second, or the cars are knocked away." : "Too fast to buffer up: under [limit] tile a second, or the cars are struck."
			lamps += list(list("HOLDS", holds))
			faults += "The brake will not stop her short of the cars."
		if ("station")
			lamps += list(list("HOLDS", holds))
			faults += "The brake will not stop her by the board."
			lamps += list(list("AT BOARD", at == 0))
			faults += "[at] tile\s short of the board."
			lamps += list(list("STOPPED", standing))
			faults += "Still rolling."
		if ("end")
			var/slow = speed <= train_buffer_speed()
			lamps += list(list("SLOW", slow))
			faults += "Too fast for the end of the line."
			lamps += list(list("HOLDS", holds))
			faults += "The brake will not stop her before the track ends."
	R["lamps"] = lamps
	for (var/i in 1 to lamps.len)
		var/list/lamp = lamps[i]
		if (!lamp[2])
			R["fault"] = faults[i]
			break
	// Set while braking too: the window tells "brake now" from "braking, and
	// she stops at the mark" by braking and stop.
	if (!standing && (isnull(stop) || stop >= at - 1))
		R["brake_now"] = TRUE
	return R

// The first car of another train on the line ahead of the leading car.
/// Returns the first car of another train on the track ahead along heading, or null.
/obj/structure/trains/locomotive/proc/mfd_first_car(heading)
	var/list/C = cab_lead()
	var/obj/structure/trains/lead = C[1]
	var/list/own = train_consist_list(lead.train_head())
	var/turf/T = get_turf(lead)
	var/facing = heading
	for (var/i in 1 to TRAIN_MFD_STOP_SIGHT)
		var/list/route = train_rail_target_from(T, facing)
		if (!route)
			return null
		T = route[1]
		facing = route[2]
		for (var/obj/structure/trains/TR in storey_contents(T, src))
			if (!(TR in own))
				return TR
	return null

/////////////////////////////////////////////////////////////////////////////
// TRAIN

// The TRAIN page: the guard's journal, a row a vehicle from the front, with
// the one user is aboard or beside marked "here" and the engine that sets the
// pace marked "driving".
/// Returns the TRAIN page reading of this car's train for user.
/obj/structure/trains/proc/mfd_consist(mob/user)
	var/list/T = train_list_entries(src)
	if (!T)
		return list()
	var/obj/structure/trains/near = train_beside(user)
	var/list/rows = list()
	var/n = 0
	for (var/list/E in T["cars"])
		n++
		var/list/pieces = E["pieces"]
		var/obj/structure/trains/locomotive/L = E["engine"]
		var/list/row = list("n" = n, "name" = "[E["name"]]", "weight" = round(E["weight"], 0.1), "brake" = !!E["brake"], "axle" = E["axle"], "wrecked" = !!E["wrecked"], "locked" = E["locked"], "card" = E["card"] ? "[E["card"]]" : null, "load" = E["load"], "tiles" = pieces.len, "here" = (near in pieces))
		if (L)
			row["engine"] = L.engine_disabled() ? "wrecked" : (L.on ? "running" : "stopped")
			if (L.driving)
				row["driving"] = TRUE
		rows[++rows.len] = row
	var/weight = T["weight"]
	var/pull = T["pull"]
	return list("cars" = rows, "vehicles" = T["vehicles"], "tiles" = T["tiles"], "weight" = round(weight, 0.1), "pull" = round(pull, 0.1), "overloaded" = pull > 0 && weight > pull, "braked" = T["braked"], "tail" = trim(T["tail"]), "tail_lit" = findtext(T["tail"], "showing") ? TRUE : FALSE)

#undef TRAIN_MFD_RANGES
#undef TRAIN_MFD_STUB
#undef TRAIN_MFD_ASIDE
#undef TRAIN_MFD_STOP_SIGHT
