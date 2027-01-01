// ============================================================
// The helm displays of a frame ship's wheel (docs/vehicle-mfd.md)
// ------------------------------------------------------------
// The HELM and CHART pages a built hull's tiller has (hull_mfd.dm), for the
// wheel of a ship built from frames. "Helm displays" in the wheel's window
// opens one; a second opens from the first.
//
// - HELM: the engine's telegraph (a ship under sail alone has none), her
//   heading, rudder and how fast her bow swings, her pace against the best
//   this wind or her engine could give her, her sails and engine, and how far
//   she is off the line she follows.
// - CHART: what her crew sees round her, the harbours and channels on this
//   sea, and the line laid or followed. A press on the chart lays a line;
//   keys follow it, take a channel and set a voyage plan.
//
// Every key gives an order of the wheel's own window (ships/wheels.dm), with
// the same refusals. Her instruments, lookout and who she knows come from the
// craft kept for her papers (craft/vehicle_papers.dm). Nothing is saved.
// ============================================================

#define WHEEL_MFD_PLOT_GAP 10   // Deciseconds between lines laid from one wheel.
#define WHEEL_MFD_CHANNEL "Come in by "
#define WHEEL_MFD_STEPS list("Slow ahead", "Half ahead", "Full ahead")

/obj/structure/vehicleparts/shipwheel
	var/tmp/chart_laid_at = null // world.time a line was last laid on the chart from here.

/obj/structure/vehicleparts/shipwheel/mfd_kind()
	return "hull"

/obj/structure/vehicleparts/shipwheel/mfd_pages(mob/user)
	return istype(ship, /obj/structure/vehicleparts/axis/ship) ? list("HELM", "CHART") : null

/obj/structure/vehicleparts/shipwheel/mfd_usable(mob/user)
	var/mob/living/human/H = user
	return istype(H) && anchored && istype(ship, /obj/structure/vehicleparts/axis/ship) && within_reach(H, src)

/obj/structure/vehicleparts/shipwheel/mfd_title(mob/user)
	var/datum/craft/her = craft_of_axis(ship)
	return her ? "[her.name]" : "[name]"

/obj/structure/vehicleparts/shipwheel/mfd_reading(page, mob/user, datum/mfd/view)
	switch (page)
		if ("HELM")
			return mfd_helm()
		if ("CHART")
			return mfd_chart()
	return list()

/obj/structure/vehicleparts/shipwheel/mfd_order(page, order, value, mob/user, datum/mfd/view)
	var/mob/living/human/H = user
	if (!istype(H) || H.lying || H.incapacitated() || !H.can_use_hands())
		return "You cannot work the wheel like this."
	var/obj/structure/vehicleparts/axis/ship/S = ship
	if (!istype(S))
		return "The wheel steers nothing."
	if (page == "CHART" && (order == "lay" || order == "add"))
		return mfd_chart_lay(value, order == "add")
	if (page == "CHART" && order == "channel")
		if (!S.steer_on())
			return "That order is not to hand at the wheel."
		var/list/names = channel_names(S.channels())
		var/target = sea_mfd_provider_channel_order(src, H, value, names, S.passage ? S.passage.channel : null, "That order is not to hand at the wheel.")
		if (target == "That order is not to hand at the wheel.")
			return target
		var/pressed = names.Find(target)
		wheel_order(H, list("take_channel" = "[pressed]"))
		return null
	if (order != "control" || (page != "HELM" && page != "CHART"))
		return "The display makes nothing of that."
	var/list/allowed = page == "HELM" ? mfd_helm_controls() : mfd_chart_controls()
	if (!istext(value) || !(value in allowed))
		return "That order is not to hand at the wheel."
	if (page == "CHART")
		return mfd_chart_order(H, value)
	return mfd_helm_order(H, value)

/////////////////////////////////////////////////////////////////////////////
// HELM

/// Returns the orders the HELM page offers now.
/obj/structure/vehicleparts/shipwheel/proc/mfd_helm_controls()
	. = list()
	var/obj/structure/vehicleparts/axis/ship/S = ship
	if (!istype(S))
		return
	if (S.engine)
		if (S.engine.on)
			var/list/steps = WHEEL_MFD_STEPS
			for (var/i = min(steps.len, S.speeds), i >= 1, i--)
				. += steps[i]
			if (!reversed)
				. += "Dead slow ahead"
			. += "All stop"
		. += S.engine.on ? "Stop the engine" : "Start the engine"
	if (S.masts.len)
		. += sails_on ? "Lower the sails" : "Hoist the sails"
	if (rudder_row())
		. += HULL_RUDDER_ORDERS
	else
		. += list("Turn left", "Turn right")
	if (reversed)
		. += "Go ahead"
	else if (S.engine)
		. += "Go astern"
	. += S.anchor ? "Weigh anchor" : "Drop anchor"

/// Carries out order value of the HELM page for H through the wheel's own orders. Returns a refusal, or null.
/obj/structure/vehicleparts/shipwheel/proc/mfd_helm_order(mob/living/human/H, value)
	var/obj/structure/vehicleparts/axis/ship/S = ship
	if (value == "Dead slow ahead")
		if (S.anchor)
			return "Weigh anchor first."
		wheel_order(H, list("set_dead_slow" = "1"))
		return null
	var/list/steps = WHEEL_MFD_STEPS
	var/step = value == "All stop" ? 0 : steps.Find(value)
	if (step || value == "All stop")
		if (S.anchor && step)
			return "Weigh anchor first."
		// Stopped by the anchor or the shore, she starts again from idle.
		if (!S.moving || S.currentspeed < 0)
			S.currentspeed = 0
		// One pull of the lever for each step, as at the wheel.
		for (var/i = 1 to steps.len)
			if (S.currentspeed == step)
				break
			var/pull = S.currentspeed < step ? "increase_speed" : "decrease_speed"
			var/list/orders = list()
			orders[pull] = "1"
			wheel_order(H, orders)
		return null
	var/list/rudders = HULL_RUDDER_ORDERS
	var/over = rudders.Find(value)
	if (over)
		wheel_order(H, list("set_rudder" = "[over - 3]"))
		return null
	switch (value)
		if ("Hoist the sails", "Lower the sails")
			if (world.time <= spamtimer)
				return "Wait a moment before adjusting the sails."
			wheel_order(H, list("set_sails" = "1"))
		if ("Start the engine", "Stop the engine")
			wheel_order(H, list("set_engine" = "1"))
		if ("Turn left")
			wheel_order(H, list("set_heading_left" = "1"))
		if ("Turn right")
			wheel_order(H, list("set_heading_right" = "1"))
		if ("Go ahead", "Go astern")
			wheel_order(H, list("set_reversed" = "1"))
		if ("Drop anchor", "Weigh anchor")
			wheel_order(H, list("set_anchor" = "1"))
	return null

/// Returns the HELM page reading of this wheel's ship.
/obj/structure/vehicleparts/shipwheel/proc/mfd_helm()
	var/obj/structure/vehicleparts/axis/ship/S = ship
	if (!istype(S))
		return list()
	var/turf/at = get_turf(S)
	var/bow = S.steer_angle()
	var/known = S.heading_known()
	var/top = known ? 0 : bow
	var/wind_from = at ? weather_wind_dir_at(at) : null
	var/engine_on = S.engine && S.engine.on
	var/under_sail = S.sails_only()
	var/way_on = S.moving && !S.anchor && S.currentspeed > 0
	var/list/R = list(
		"wheel" = TRUE,
		// Null: a ship under sail has no telegraph.
		"telegraph" = under_sail ? null : (way_on ? S.currentspeed : 0),
		"dead_slow" = under_sail ? FALSE : (way_on && S.dead_slow && !S.reverse),
		"best" = under_sail ? (sails_on ? 1 : 0) : (engine_on ? S.speeds : 0),
		"heading" = known ? dir2text(angle2dir(bow)) : "north",
		"relative" = !known,
		"rudder" = S.rudder_text(),
		"rudder_set" = S.rudder,
		"anchored" = S.anchor,
		"astern" = S.reverse,
		"wind_from" = null,
		"wind" = at ? weather_wind_beaufort_at(at) : 0,
		"wind_word" = at ? weather_wind_word(weather_wind_at(at)) : null)
	if (wind_from)
		R["wind_from"] = known ? dir2text(wind_from) : sea_bow_up_word(bow, dir2angle(wind_from))
		if (!known)
			R["wind_side"] = sea_side_words(bow, dir2angle(wind_from))
	var/list/drives = list()
	if (S.engine)
		drives += list(list("name" = "[S.engine.name]", "kind" = "engine", "ready" = !!S.engine.on, "fuel" = S.tank_hud_fuel()))
	for (var/obj/structure/vehicleparts/movement/sail/M in S.masts)
		drives += list(list("name" = "[M.name]", "kind" = "sail", "ready" = M.sails && M.sails_on && !M.broken, "fuel" = null))
	R["drives"] = drives
	var/way = S.ship_sail_angle()
	if (S.masts.len)
		R["sail_point"] = point_of_sail_angle_name(way, wind_from)
		R["luffing"] = under_sail && point_of_sail_angle(way, wind_from) == SAIL_POINT_BEATING
	R["controls"] = mfd_helm_controls()
	if (!rudder_row())
		return R
	// How she answers the helm: angles clockwise from the top of the rose, paces in tiles a minute.
	R["course"] = orbit_heading_normal(bow - top)
	R["swing"] = way_on ? round(S.ship_swing(), 0.1) : 0
	R["rudder_at"] = S.ship_rudder_now()
	R["pace"] = way_on ? round(S.ship_water_speed() * S.ship_sea_speed() * 60, 0.1) : 0
	var/list/could = S.ship_paces(list(way))
	R["pace_best"] = round(could[1] * 60, 0.1)
	if (wind_from)
		R["wind_off"] = round(orbit_heading_delta(bow, dir2angle(wind_from)), 1)
	if (under_sail)
		R["ring"] = S.ship_wind_ring(top)
	R["line"] = sea_helm_line(S.passage, top)
	return R

/////////////////////////////////////////////////////////////////////////////
// CHART

/// Returns the CHART page reading: her square, what lies in sight, the harbours and channels of this sea and the line on it.
/obj/structure/vehicleparts/shipwheel/proc/mfd_chart()
	var/obj/structure/vehicleparts/axis/ship/S = ship
	var/turf/here = istype(S) ? S.ship_middle() : null
	var/datum/craft/her = craft_of_axis(S)
	var/datum/chart/sea/C = here ? global.sea_chart(here.z) : null
	var/list/R = list("afloat" = FALSE, "contacts" = list(), "harbours" = list(), "controls" = mfd_chart_controls())
	if (!C || !her)
		return R
	C.refresh()
	var/bow = S.heading_known() ? null : S.steer_angle()
	var/sees = S.ship_lookout()
	R["afloat"] = TRUE
	R["x"] = here.x
	R["y"] = here.y
	R["heading"] = isnum(bow) ? "north" : dir2text(angle2dir(S.steer_angle()))
	R["sees"] = sees
	R["murk"] = sea_murk_name(here)
	var/list/contacts = list()
	var/list/harbours = list()
	for (var/datum/chart_token/T in C.tokens)
		var/turf/P = T.place()
		if (!P || !sea_same_waters(here, P))
			continue
		var/datum/chart_token/harbour/HT = T
		if (istype(HT))
			// Berths are for hulls built whole: she lies off and anchors.
			harbours += list(sea_chart_mark(here, P, "[T.name]") + list("takes" = null, "freight" = length(HT.quay.contracts(CONTRACT_OPEN))))
			continue
		var/list/M = sees ? sea_chart_ship(her, T, here, P, sees) : null
		if (M)
			contacts += list(M)
	if (sees)
		contacts += sea_chart_small_craft(here, sees, her.party(), S)
	if (isnum(bow))
		R["relative"] = TRUE
		sea_chart_bow_up(contacts + harbours, bow)
	R["contacts"] = contacts
	R["harbours"] = harbours
	R["channels"] = sea_chart_channels(S.channels(), here, bow)
	R["lays"] = S.steer_on()
	R["line"] = sea_chart_line(S.chart_plan || S.passage, here, bow)
	if (S.chart_plan)
		R["followed"] = sea_chart_followed(S.passage, here, bow)
	R["voyage"] = S.voyage_plan ? S.voyage_plan.describe() : null
	return R

/// Returns the orders the CHART page offers now.
/obj/structure/vehicleparts/shipwheel/proc/mfd_chart_controls()
	. = list()
	var/obj/structure/vehicleparts/axis/ship/S = ship
	if (!istype(S) || !S.steer_on())
		return
	var/datum/sea_passage/P = S.chart_plan || S.passage
	if (S.chart_plan)
		. += list("Follow the line", "Clear the line")
	// She may still follow one line while another is laid.
	if (S.passage)
		. += "Leave the line"
	if (P && !P.channel && !S.stops_by_anchor())
		. += P.anchor_at_end ? "Only stop at the end" : "Anchor at the end"
	if (S.voyage_plan)
		. += "Drop the voyage"
	else if (sea_edge_travel_on())
		. += "Sail to another land"
	for (var/name in channel_names(S.channels()))
		if (!S.passage || S.passage.channel != name)
			. += "[WHEEL_MFD_CHANNEL][name]"

/// Carries out order value of the CHART page for H. Returns a refusal, or null.
/obj/structure/vehicleparts/shipwheel/proc/mfd_chart_order(mob/living/human/H, value)
	var/obj/structure/vehicleparts/axis/ship/S = ship
	switch (value)
		if ("Follow the line")
			return follow_chart(H)
		if ("Clear the line")
			S.chart_clear()
		if ("Leave the line")
			S.passage?.finish(SPAN_NOTICE("You leave the line and hold this heading."))
		if ("Anchor at the end", "Only stop at the end")
			var/datum/sea_passage/P = S.chart_plan || S.passage
			if (P)
				P.anchor_at_end = value == "Anchor at the end"
		if ("Drop the voyage")
			wheel_order(H, list("plan_voyage" = "0"))
		if ("Sail to another land")
			wheel_order(H, list("plan_voyage" = "1"))
		else
			var/list/names = channel_names(S.channels())
			var/pressed = names.Find(copytext(value, length(WHEEL_MFD_CHANNEL) + 1))
			if (pressed)
				wheel_order(H, list("take_channel" = "[pressed]"))
	return null

/// Lays a line on the chart to value, a place pressed on it, or adds it to the end of the line there (more). Returns a refusal, or null.
/obj/structure/vehicleparts/shipwheel/proc/mfd_chart_lay(value, more = FALSE)
	var/obj/structure/vehicleparts/axis/ship/S = ship
	if (!S.steer_on())
		return "She sails no free course to lay a line for."
	var/turf/T = sea_chart_spot(S.ship_middle(), value, S.heading_known() ? null : S.steer_angle(), S.ship_lookout())
	if (!istype(T))
		return T
	if (isnum(chart_laid_at) && world.time < chart_laid_at + WHEEL_MFD_PLOT_GAP)
		return null
	chart_laid_at = world.time
	var/list/places = sea_chart_places(more ? (S.chart_plan || S.passage) : null, T)
	if (!islist(places))
		return places
	if (!S.chart_lay(places))
		return "No clear way there for a ship her size."
	return null

/// H at this wheel has the helm follow the line laid on her chart. Returns a refusal, or null.
/obj/structure/vehicleparts/shipwheel/proc/follow_chart(mob/living/human/H)
	var/obj/structure/vehicleparts/axis/ship/S = ship
	var/datum/sea_passage/plan = S.chart_plan
	if (!plan)
		return "No line is laid on the chart."
	if (S.anchor)
		return "Weigh anchor before following the line."
	S.rudder = 0
	var/datum/sea_passage/P = sea_passage_start(null, S, H, plan.goals)
	if (!P)
		return "No clear way along that line is seen from here."
	P.anchor_at_end = plan.anchor_at_end
	S.chart_clear()
	to_chat(H, SPAN_NOTICE("You follow the line on the chart, [P.points.len] leg\s."))
	S.steer_update()
	S.steer_start()
	return null

/////////////////////////////////////////////////////////////////////////////
// What a frame ship can tell of herself

/// Returns the tile her middle lies on.
/obj/structure/vehicleparts/axis/ship/proc/ship_middle()
	return steer_middle_turf() || get_turf(src)

/// Returns how far her crew sees over the water, in tiles.
/obj/structure/vehicleparts/axis/ship/proc/ship_lookout()
	var/datum/craft/her = craft_of_axis(src)
	return her ? her.lookout_range() : 0

// Under water she sees nothing on top of it.
/obj/structure/vehicleparts/axis/ship/submarine/ship_lookout()
	return submerged ? 0 : ..()

/// Returns list(length, beam) of her decks in tiles.
/obj/structure/vehicleparts/axis/ship/proc/ship_hull_size()
	var/turf/low = null
	var/turf/high = null
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/turf/T = F.loc
		if (!istype(T))
			continue
		low = low ? locate(min(low.x, T.x), min(low.y, T.y), T.z) : T
		high = high ? locate(max(high.x, T.x), max(high.y, T.y), T.z) : T
	if (!low)
		return list(1, 1)
	var/wide = high.x - low.x + 1
	var/tall = high.y - low.y + 1
	return (dir & (EAST | WEST)) ? list(wide, tall) : list(tall, wide)

/// Returns where her rudder is, -2 to 2: as set, or hard over while the helm steers her round to its course.
/obj/structure/vehicleparts/axis/ship/proc/ship_rudder_now()
	var/target = steer_goal ? steer_align_target() : null
	if (!isnum(target))
		return rudder
	var/off = orbit_heading_delta(steer_angle(), target)
	return abs(off) < 1 ? 0 : (off > 0 ? 2 : -2)

/// Returns how fast her bow swings while she has way on, in degrees a second, clockwise positive.
/obj/structure/vehicleparts/axis/ship/proc/ship_swing()
	var/way = steer_goal ? ship_rudder_now() / 2 : steer_turn_way()
	return way * 900 / max(1, loaded_turntimer())

/// Returns her pace in tiles a second on each of angles: in gear, or at the best she could make. places gives the tile each is reckoned from; without it, where she lies.
/obj/structure/vehicleparts/axis/ship/proc/ship_paces(list/angles, gear = null, list/places = null)
	. = list()
	var/turf/here = get_turf(src)
	// Her engine drives her while it runs, and when she has nothing else.
	var/by_engine = engine && (engine.on || !masts.len)
	var/is_sub = FALSE
	if (istype(src, /obj/structure/vehicleparts/axis/ship/submarine))
		var/obj/structure/vehicleparts/axis/ship/submarine/Sub = src
		is_sub = Sub.submerged
	gear = clamp(isnum(gear) ? gear : speeds, 0, min(speeds, length(speedlist)))
	for (var/i = 1 to angles.len)
		var/turf/at = places ? places[i] : here
		var/delay = by_engine ? (gear ? speedlist[gear] : 0) : (masts.len ? ship_sail_delay(dir, at, angles[i]) : 0)
		if (delay <= 0 || !at)
			. += 0
			continue
		var/through = 10 / (delay + 1) // vehicle_offset_tile_time()
		. += through * water_medium_speed_factor(at, angles[i], through, is_sub)

/// Returns how fast this wind drives her on each of steps headings round the compass, as shares of the fastest, starting from first degrees.
/obj/structure/vehicleparts/axis/ship/proc/ship_wind_ring(first = 0, steps = 36)
	var/list/angles = list()
	for (var/i = 0 to steps - 1)
		angles += orbit_heading_normal(first + i * 360 / steps)
	return sea_pace_shares(ship_paces(angles))

#undef WHEEL_MFD_PLOT_GAP
#undef WHEEL_MFD_CHANNEL
#undef WHEEL_MFD_STEPS
