// ============================================================
// Cab instruments (docs/trains.md "Cab instruments")
// ------------------------------------------------------------
// What the engine tells the instrument panel of whoever stands at its
// controls (code/_onclick/hud/hud_trains.dm). This file only reads the
// engine: cab_gauges() gathers one reading, and the panel draws it. Nothing
// here changes how a train runs.
//
// - Someone stands at the controls while they are inside the cab of a
//   walk-in engine, or within a tile of a one-tile engine whose controls
//   they have worked.
// - The reading names the gauges for the kind of engine (steam: pressure,
//   the gauge glass, tank and fire; diesel and motor: fuel; electric: the
//   line), the regulator, reverser and brake, what the line ahead holds
//   (the nearest signal, station board, facing switch, the end of the track
//   and a linked border) and the warnings that matter now.
// - The drive loop pokes the panels as the train moves, at most twice a
//   second, so the needles follow the train between life ticks.
// ============================================================

#define CAB_SIGNAL_SIGHT 10 // tiles ahead a cab reads a signal: SIGNAL_SIGHT in train_signals.dm
#define CAB_LINE_SIGHT 30 // tiles of track looked down for a switch or the end of the line
#define CAB_READING_FRESH 5 // deciseconds one reading serves every panel
#define CAB_WARNINGS 3 // warnings shown at once, the gravest first

/obj/structure/trains/locomotive
	var/tmp/list/cab_watchers = null // the people whose panel shows this engine
	var/tmp/list/cab_reading = null
	var/tmp/cab_read_at = -100
	var/tmp/cab_poked_at = -100

/////////////////////////////////////////////////////////////////////////////
// Who stands at the controls

// TRUE while H stands inside a cab of this walk-in engine, or on a one-tile
// engine's own tile.
/// Returns TRUE when H is standing in this locomotive's cab.
/obj/structure/trains/locomotive/proc/cab_holds(mob/living/human/H)
	if (!H || !isturf(H.loc) || !isturf(loc))
		return FALSE
	if (!body_kind)
		return H.loc == loc
	for (var/obj/structure/trains/S in list(control_spot(), rear_cab()))
		if (isturf(S.loc) && (H.loc in train_platform_tiles(S.loc, S.dir)))
			return TRUE
	return FALSE

// TRUE while H, who took this engine's controls, is still at them.
/// Returns TRUE when H is close enough to the cab controls to stand at them.
/obj/structure/trains/locomotive/proc/cab_stand_ok(mob/living/human/H)
	if (!H || !isturf(H.loc) || !isturf(loc) || H.z != z)
		return FALSE
	if (body_kind)
		return cab_holds(H)
	return within_reach(H, src)

// The engine in whose cab H stands, or null.
/// Returns the engine whose cab human H is standing in, or null.
/proc/train_cab_engine(mob/living/human/H)
	if (!H || !isturf(H.loc))
		return null
	for (var/obj/structure/O in storey_contents(H.loc, H))
		var/obj/structure/trains/locomotive/E = null
		var/obj/structure/trains/TR = train_deck_segment(O)
		if (!TR && istype(O, /obj/structure/trains))
			TR = O
		if (istype(TR, /obj/structure/trains/locomotive))
			E = TR
		else if (TR)
			E = TR.unit_engine()
		else if (istype(O, /obj/structure/train_part/deck/body))
			var/obj/structure/train_part/deck/body/B = O
			E = B.car_engine()
		if (E && !QDELETED(E) && E.cab_holds(H))
			return E
	return null

// user has worked this engine's controls: their panel comes up now rather
// than at their next life tick.
/// Puts user's HUD on this locomotive's cab if they can stand at it.
/obj/structure/trains/locomotive/proc/cab_take_stand(mob/living/human/user)
	if (istype(user) && user.hud_used && cab_stand_ok(user))
		user.hud_used.set_train_stand(user, src)

/////////////////////////////////////////////////////////////////////////////
// The reading

// "steam", "diesel", "electric" or "motor": which gauges the panel shows.
/// Returns the kind of cab gauges to show, motor by default.
/obj/structure/trains/locomotive/proc/cab_kind()
	return "motor"

/obj/structure/trains/locomotive/coal/cab_kind()
	return "steam"

/obj/structure/trains/locomotive/heavy_diesel/cab_kind()
	return "diesel"

/obj/structure/trains/locomotive/electric/cab_kind()
	return "electric"

// What this kind of engine adds to reading R, and the warnings it gives.
// Each warning is list(text, colour); the gravest go in first.
/// Adds the fuel gauge and engine warnings to the cab reading R and warning list warn.
/obj/structure/trains/locomotive/proc/cab_fill(list/R, list/warn)
	R["fuel"] = max_fuel ? clamp(fuel / max_fuel, 0, 1) : 1
	if (!on)
		warn += list(list("ENGINE OFF", "#b0b0b0"))
	else if (max_fuel && fuel < max_fuel * 0.15)
		warn += list(list("LOW FUEL", "#ffc040"))

/obj/structure/trains/locomotive/coal/cab_fill(list/R, list/warn)
	R["fuel"] = max_fuel ? clamp(fuel / max_fuel, 0, 1) : 1
	R["pressure"] = clamp(pressure / 100, 0, 1)
	R["glass"] = max_boiler ? clamp(boiler_water / max_boiler, 0, 1) : 0
	R["tank"] = max_water ? clamp(water / max_water, 0, 1) : 0
	R["injector"] = !!injector
	if (plug_dropped)
		warn += list(list("PLUG MELTED", "#ff6060"))
		return
	if (boiler_water < max_boiler / 4)
		warn += list(list("LOW WATER", "#ff6060"))
	if (!on)
		warn += list(list("FIRE OUT", "#b0b0b0"))
	else if (steam_factor() <= 0)
		warn += list(list("RAISING STEAM", "#ffc040"))
	if (!injector)
		warn += list(list("INJECTOR OFF", "#ffc040"))
	if (on && max_fuel && fuel < max_fuel * 0.15)
		warn += list(list("FIRE LOW", "#ffc040"))
	if (clinker >= 80)
		warn += list(list("FIRE CHOKED", "#ffc040"))

/obj/structure/trains/locomotive/electric/cab_fill(list/R, list/warn)
	R["line"] = (on && line_live) ? 1 : 0
	if (!on)
		warn += list(list("[uppertext(collector)] DOWN", "#b0b0b0"))
	else if (!line_live)
		warn += list(list("NO LINE POWER", "#ff6060"))

// The car that leads the train the way it is set to run, and that way as a
// direction, as list(car, heading). A standing train is read by its links.
/// Returns the train piece at the leading end for the direction of travel.
/obj/structure/trains/locomotive/proc/cab_lead()
	var/way = train_way()
	var/obj/structure/trains/lead = null
	if (driving)
		lead = (way > 0) ? drive_head : drive_tail
	else
		var/obj/structure/trains/head = train_head()
		if (way > 0)
			lead = head
		else
			var/list/cars = train_consist_list(head)
			lead = cars.len ? cars[cars.len] : null
	if (!lead || QDELETED(lead) || !isturf(lead.loc))
		lead = src
	var/heading = lead.train_heading()
	return list(lead, (way > 0) ? heading : OPPOSITE_DIR(heading))

// What the track holds within range tiles of a car on from that runs toward
// heading: list("switch" = tiles to the first facing switch, "set" =
// "straight", "left" or "right") and, when the rails stop short of the map's
// edge, "end" = tiles left to run. A switch under the car itself counts.
/// Returns the list of track and signals found ahead of turf from along heading, up to range.
/proc/train_line_ahead(turf/from, heading, range)
	var/list/found = list()
	var/turf/T = from
	var/facing = heading
	for (var/tiles in 0 to range)
		if (isnull(found["switch"]))
			var/obj/structure/rails/split/switcher/SW = rail_routing_at(T)
			if (istype(SW) && SW.dir == facing)
				found["switch"] = tiles
				found["set"] = (SW.switched == "split" && rail_at(SW.branch_turf())) ? SW.sw_direction : "straight"
		var/list/route = train_rail_target_from(T, facing)
		if (!route)
			// At the map's edge the line may run on to another land.
			if (get_step(T, facing))
				found["end"] = tiles
			break
		T = route[1]
		facing = route[2]
	return found

// What stands beside the line ahead of lead: the nearest signal and the
// nearest named station board.
/// Adds the nearest trackside signal and station ahead of lead to the cab reading R.
/obj/structure/trains/locomotive/proc/cab_lineside(obj/structure/trains/lead, heading, list/R)
	if (!train_lineside.len)
		return
	var/signal_at = CAB_SIGNAL_SIGHT + 1
	var/station_at = CAB_SIGNAL_SIGHT + 1
	for (var/obj/structure/train_lineside/S in train_lineside)
		if (!isturf(S.loc) || !S.speaks_to(heading))
			continue
		var/ahead = S.ahead_of(lead, heading)
		if (isnull(ahead) || ahead <= 0)
			continue
		if (istype(S, /obj/structure/train_lineside/signal))
			var/obj/structure/train_lineside/signal/G = S
			if (ahead < signal_at)
				signal_at = ahead
				R["signal"] = list("clear" = !!G.clear, "tiles" = ahead)
		else if (istype(S, /obj/structure/train_lineside/station))
			var/obj/structure/train_lineside/station/B = S
			if (B.station && ahead < station_at)
				station_at = ahead
				R["station"] = list("name" = B.station, "tiles" = ahead)

// One reading of everything the panel shows. It is shared by every panel
// that asks within CAB_READING_FRESH.
/// Returns the cab gauge readings for the HUD, reusing a recent reading when there is one.
/obj/structure/trains/locomotive/proc/cab_gauges()
	if (cab_reading && world.time - cab_read_at < CAB_READING_FRESH && world.time >= cab_read_at)
		return cab_reading
	boiler_tick()
	var/list/R = list()
	var/list/warn = list()
	var/top = 10 / max(0.5, max_train_speed)
	R["kind"] = cab_kind()
	R["on"] = !!on
	R["speed"] = round(rail_speed * 3.6 * 10) // as speed_text() gives it
	R["speed_share"] = clamp(rail_speed / top, 0, 1)
	R["throttle"] = throttle
	R["reverser"] = reverser
	R["braking"] = !!braking
	R["headlamp"] = !!headlamp
	R["sanding"] = sanding > 0
	R["horn"] = whistle_name() == "horn"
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
	if (warn.len > CAB_WARNINGS)
		warn.Cut(CAB_WARNINGS + 1)
	R["warn"] = warn
	// The line ahead, the way the reverser is set.
	if (!derailed)
		var/list/L = cab_lead()
		var/obj/structure/trains/lead = L[1]
		cab_lineside(lead, L[2], R)
		var/list/line = train_line_ahead(lead.loc, L[2], CAB_LINE_SIGHT)
		if (!isnull(line["switch"]))
			R["switch"] = list("tiles" = line["switch"], "set" = line["set"])
		if (!isnull(line["end"]))
			R["end"] = line["end"]
	// A linked border the line runs on over (persistence/train_edge_approach.dm).
	if (driving && rail_approach)
		R["border"] = rail_approach
	cab_reading = R
	cab_read_at = world.time
	return R

/////////////////////////////////////////////////////////////////////////////
// Keeping the panels up to date

// Redraws the panels that show this engine now.
/// Refreshes the cab HUD of everyone watching this locomotive.
/obj/structure/trains/locomotive/proc/cab_hud_show()
	if (!cab_watchers)
		return
	for (var/mob/living/human/H in cab_watchers)
		if (QDELETED(H) || !H.hud_used || H.hud_used.train_engine != src)
			cab_watchers -= H
			continue
		H.hud_used.refresh_train_hud()
	if (!cab_watchers.len)
		cab_watchers = null

// The engine moved or a control was worked. A drive loop calls this each
// step; panels redraw at most every CAB_READING_FRESH unless forced. The
// units worked in multiple with this one show the same reading.
/// Refreshes the cab HUDs of this and the linked locomotives, at most once per reading interval unless forced.
/obj/structure/trains/locomotive/proc/cab_hud_poke(force = FALSE)
	if (!force && world.time - cab_poked_at < CAB_READING_FRESH && world.time >= cab_poked_at)
		return
	cab_poked_at = world.time
	if (force)
		cab_reading = null
	cab_hud_show()
	if (linked)
		for (var/id in linked)
			var/obj/structure/trains/locomotive/L = linked[id]
			if (istype(L) && L != src && L.cab_watchers)
				L.cab_hud_show()

#undef CAB_SIGNAL_SIGHT
#undef CAB_LINE_SIGHT
#undef CAB_READING_FRESH
#undef CAB_WARNINGS
