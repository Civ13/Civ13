// ============================================================
// The helm displays of a player-built hull (docs/vehicle-mfd.md)
// ------------------------------------------------------------
// The pages a commissioned tiller offers the shared multi-function display
// frame (code/modules/mfd/mfd.dm) for whoever stands at it. "Helm displays"
// in the tiller's menu opens one; a second opens from the first.
//
// - HELM: the telegraph and her best step, her heading and a turn under way,
//   the anchor, her lights, the wind on her sails, her drives and what the
//   lookout sees ahead, with a key for every telegraph step, heading and the
//   anchor. Every key orders through helm_choice() with the menu's own
//   words, so the menu's refusals stand.
// - HULL: the bilge against what she holds, holes and patches, her seams,
//   each compartment bow to stern, her pumps, her anchor's hold, fouling and
//   load, and whether she sits on the bottom or is going down.
// - WATCH: everyone aboard and where they stand, the lookout and what they
//   call, and the ship's work that is due.
// - CHART: her square on the sea chart, the ships, boats and aircraft her
//   lookout sees with where they lie from her, and every harbour on this sea
//   with whether it would take her. A key makes for a berth.
//
// Nothing here changes how a hull sails, and nothing is saved.
// ============================================================

#define HULL_MFD_HEADINGS list("Head north", "Head east", "Head south", "Head west")

/obj/structure/hull_tiller/mfd_kind()
	return "hull"

/obj/structure/hull_tiller/mfd_pages(mob/user)
	if (!craft)
		return null
	. = list("HELM", "HULL", "WATCH", "CHART")
	var/datum/hull_ledger/L = craft.ledger
	if (L && (L.dive_station() || L.ballast()))
		. += "DIVE"

/obj/structure/hull_tiller/mfd_usable(mob/user)
	var/mob/living/human/H = user
	return istype(H) && craft && H.z == z && within_reach(H, src)

/obj/structure/hull_tiller/mfd_title(mob/user)
	return craft ? "[craft.name]" : "[name]"

/obj/structure/hull_tiller/mfd_reading(page, mob/user, datum/vehicle_mfd/view)
	switch (page)
		if ("HELM")
			return mfd_helm(user)
		if ("HULL")
			return mfd_hull()
		if ("WATCH")
			return mfd_watch()
		if ("CHART")
			return mfd_chart()
		if ("DIVE")
			var/datum/hull_ledger/L = craft ? craft.ledger : null
			if (!L)
				return list()
			var/list/R = L.dive_reading()
			// The tiller reads; the diving station dives and surfaces her.
			R["controls"] = list()
			return R
	return list()

/obj/structure/hull_tiller/mfd_order(page, order, value, mob/user, datum/vehicle_mfd/view)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated())
		return "You cannot work the helm like this."
	if (order != "control")
		return "The display makes nothing of that."
	if (page != "HELM" && page != "CHART")
		return null
	if (!craft)
		return "She is not commissioned."
	var/list/allowed = page == "HELM" ? mfd_helm_controls() : list("Make for a berth")
	if (!istext(value) || !(value in allowed))
		return "That order is not to hand at the helm."
	var/away = mfd_helm_away()
	if (away)
		return away
	helm_choice(H, value)
	return null

// Why nobody steers her from the helm just now, or null.
/// Returns why the helm cannot be worked now, such as a voyage at sea, or null.
/obj/structure/hull_tiller/proc/mfd_helm_away()
	if (voyage || crossing_hold_current())
		return "She is at sea on the world chart: nobody steers her until she is back."
	return null

// The orders the HELM keys give, as the menu words them.
/// Returns the helm orders the HELM page offers now, as the tiller menu words them.
/obj/structure/hull_tiller/proc/mfd_helm_controls()
	. = list()
	if (!craft)
		return
	var/best = craft.max_speed()
	if (best >= VESSEL_SPEED_FULL)
		. += "Full ahead"
	if (best >= VESSEL_SPEED_HALF)
		. += "Half ahead"
	. += list("Slow ahead", "All stop")
	if (craft.course_free())
		. += HULL_RUDDER_ORDERS
	// Steering for a compass heading needs a compass aboard (naval/sea_bearings.dm).
	if (craft.heading_known())
		. += HULL_MFD_HEADINGS
	if (craft.anchored)
		. += "Weigh anchor"
		if (craft.ledger?.weigh_time() > 0)
			. += "Weigh anchor with a shanty"
	else
		. += "Drop anchor"

/////////////////////////////////////////////////////////////////////////////
// HELM

/// Returns the HELM page reading of this tiller for user.
/obj/structure/hull_tiller/proc/mfd_helm(mob/user)
	var/datum/craft_body/built/B = craft.body
	var/turf/at = B ? B.origin() : get_turf(src)
	var/heading = B ? B.heading() : dir
	var/list/R = list(
		"telegraph" = craft.speed,
		"best" = craft.max_speed(),
		"heading" = dir2text(heading),
		"turning" = craft.turning_to ? dir2text(craft.turning_to) : null,
		"rudder" = craft.course_free() ? craft.rudder_text() : null,
		"anchored" = craft.anchored,
		"dark" = craft.running_dark,
		"grappled" = !!craft.grapple,
		"berth" = craft.berth ? craft.berth.berth_name() : null,
		"away" = mfd_helm_away(),
		"refusal" = craft.last_refusal ? "[craft.last_refusal]" : null)
	// The wind on her and how it stands to her bow.
	var/wind_from = at ? weather_wind_dir_at(at) : null
	R["wind_from"] = wind_from ? dir2text(wind_from) : null
	R["wind"] = at ? weather_wind_beaufort_at(at) : 0
	R["wind_word"] = at ? weather_wind_word(weather_wind_at(at)) : null
	var/list/drives = list()
	var/sails = 0
	for (var/datum/craft_drive/D in craft.drives)
		var/kind = "[D.kind]"
		if (kind == "sail")
			sails++
		var/cap = D.fuel_capacity()
		drives += list(list(
			"name" = "[D.name]",
			"kind" = kind,
			"ready" = D.ready(),
			"push" = D.push(),
			"fuel" = (kind == "sail" || kind == "oars") ? null : round(D.fuel_left() / max(1, cap), 0.01)))
	R["drives"] = drives
	R["sail_point"] = sails ? point_of_sail_angle_name(craft.course_way_angle(), wind_from) : null
	// No compass aboard: the page reads bow-up, the wind against her bow (naval/sea_bearings.dm).
	if (!craft.heading_known())
		var/bow = craft.course_angle()
		R["relative"] = TRUE
		R["heading"] = "north"
		R["turning"] = craft.turning_to ? sea_bow_up_word(bow, dir2angle(craft.turning_to)) : null
		R["wind_from"] = wind_from ? sea_bow_up_word(bow, dir2angle(wind_from)) : null
		R["wind_side"] = wind_from ? sea_side_words(bow, dir2angle(wind_from)) : null
	R["thrust"] = craft.thrust()
	R["mass"] = craft.mass()
	// What lies on her course.
	var/list/seen = craft.ledger ? craft.ledger.sight_ahead() : null
	R["ahead"] = seen ? list("tiles" = seen[1], "what" = "[seen[2]]") : null
	R["lookout"] = craft.ledger ? !!craft.ledger.lookout() : null
	R["controls"] = mfd_helm_controls()
	R["summary"] = strip_html_properly(craft.drives_text())
	return R

/////////////////////////////////////////////////////////////////////////////
// HULL

/// Returns the HULL page reading of this tiller's hull.
/obj/structure/hull_tiller/proc/mfd_hull()
	var/datum/hull_ledger/L = craft.ledger
	var/datum/craft_body/built/B = craft.body
	var/list/R = list(
		"tiles" = B ? B.tile_count() : 0,
		"upper" = B ? B.upper_tile_count() : 0,
		"hold" = B ? B.lower_tile_count() : 0,
		"armour" = strip_html_properly(craft.armour_text()))
	if (!L)
		R["class"] = "small craft"
		return R
	R["class"] = L.class_name()
	R["water"] = round(L.water, 0.1)
	R["awash_at"] = round(L.limit())
	R["capacity"] = round(L.capacity())
	R["fill"] = round(L.fill(), 0.01)
	R["depth"] = hull_depth_name(L.depth())
	R["holes"] = L.holes
	R["patches"] = L.patches
	R["seams"] = L.seam_name()
	R["seep"] = round(L.seep_rate(), 0.1)
	R["grounded"] = L.grounded
	R["sinking"] = L.sink_left > 0
	R["disabled"] = L.depth_disabled && !L.dived
	R["dived"] = L.dived
	var/list/bays = list()
	if (L.bays_split())
		for (var/b in L.bays_bow_to_stern())
			var/cap = L.bay_capacity(b)
			bays += list(list(
				"name" = L.bay_name(b),
				"water" = round(L.bay_water[b], 0.1),
				"fill" = cap ? round(L.bay_water[b] / cap, 0.01) : 0,
				"flooded" = L.bay_flooded(b)))
	R["bays"] = bays
	R["pumps"] = length(L.pumps())
	R["anchor"] = strip_html_properly(L.hold_text())
	R["fouling"] = L.fouls() ? L.fouling_name() : null
	R["notes"] = mfd_hull_notes(L)
	return R

// The ledger's own words for what the figures do not say: load, fouling,
// rigging, the sea, moorings, pumps and diving, one line each.
/// Returns the hull ledger's notes on load, fouling, rigging, sea, mooring, pumps and diving as plain lines.
/obj/structure/hull_tiller/proc/mfd_hull_notes(datum/hull_ledger/L)
	. = list()
	for (var/text in list(L.load_text(), L.fouling_text(), L.rigging_text(), L.sea_text(), L.mooring_text(), L.pumps_text(), L.dive_text()))
		text = trim(strip_html_properly("[text]"))
		if (length(text))
			. += text

/////////////////////////////////////////////////////////////////////////////
// WATCH

/// Returns the WATCH page reading: who is aboard and where they stand.
/obj/structure/hull_tiller/proc/mfd_watch()
	var/datum/hull_ledger/L = craft.ledger
	var/list/R = list("crew" = list(), "lookout" = null, "keeps_lookout" = FALSE, "ahead" = null, "duties" = null)
	var/datum/craft_body/built/B = craft.body
	if (!L || !B || !B.placed())
		return R
	var/list/aboard = B.aboard()
	var/line = L.bow_line()
	var/list/crew = list()
	for (var/mob/living/human/H in aboard)
		if (H.stat == DEAD)
			continue
		crew += list(list("name" = "[H.name]", "station" = L.station_of(H, aboard, src, line), "fit" = watch_fit(H)))
	R["crew"] = crew
	R["keeps_lookout"] = L.keeps_lookout()
	var/mob/living/human/look = L.lookout(aboard)
	R["lookout"] = look ? "[look.name]" : null
	var/list/seen = look ? L.sight_ahead() : null
	R["ahead"] = seen ? list("tiles" = seen[1], "what" = "[seen[2]]") : null
	R["duties"] = trim(strip_html_properly(L.duties_text()))
	return R

/////////////////////////////////////////////////////////////////////////////
// CHART

// The sea chart as figures: what sea_chart_text() writes out, with each
// contact's offset from her in tiles (east, north) so the page can plot it.
/// Returns the CHART page reading: her square and the ships, boats, aircraft and harbours charted around her.
/obj/structure/hull_tiller/proc/mfd_chart()
	var/turf/here = craft.centre()
	var/datum/chart/sea/S = here ? global.sea_chart(here.z) : null
	var/list/R = list("afloat" = FALSE, "contacts" = list(), "harbours" = list(), "controls" = list("Make for a berth"))
	if (!S)
		return R
	S.refresh()
	R["afloat"] = TRUE
	R["x"] = here.x
	R["y"] = here.y
	R["heading"] = dir2text(craft.body.heading())
	R["berth"] = craft.berth ? craft.berth.berth_name() : null
	R["dark"] = craft.running_dark
	var/sees = craft.lookout_range()
	R["sees"] = sees
	R["murk"] = sea_murk_name(here)
	var/datum/chart_token/mine = craft.token
	R["square"] = (mine && mine.chart == S) ? S.square_name(mine.x, mine.y) : null
	var/list/contacts = list()
	var/list/harbours = list()
	for (var/datum/chart_token/T in S.tokens)
		if (T == mine)
			continue
		var/turf/P = T.place()
		if (!P || !sea_same_waters(here, P))
			continue
		var/datum/chart_token/harbour/HT = T
		if (istype(HT))
			var/why = HT.quay.refusal(craft)
			harbours += list(mfd_chart_mark(here, P, "[T.name]") + list("takes" = !why, "why" = why ? "[why]" : null, "freight" = length(HT.quay.contracts(CONTRACT_OPEN))))
			continue
		var/datum/craft/C = T.craft
		if (C ? !craft.sights(C) : (get_dist(here, P) > sees))
			continue
		var/list/M
		if (!C || !craft.knows(C))
			M = mfd_chart_mark(here, P, "[T.contact_name()]")
			M["kind"] = "unknown"
		else
			M = mfd_chart_mark(here, P, "[C.name]")
			M["kind"] = "ship"
			M["heading"] = dir2text(C.body.heading())
			M["state"] = C.berth ? "moored" : (C.making_way() ? "under way" : "stopped")
			M["dark"] = C.running_dark
		contacts += list(M)
	// Modular boats and aircraft as far as her lookout sees, as the chart lists them.
	var/party = craft.party()
	for (var/obj/structure/vehicleparts/axis/ship/V in ship_axes)
		var/turf/P = get_turf(V)
		if (!P || P.z != here.z || get_dist(P, here) > sees || !sea_same_waters(here, P) || V.in_cradle())
			continue
		var/list/M = mfd_chart_mark(here, P, sea_contact_name(V, party))
		M["kind"] = "boat"
		M["heading"] = dir2text(V.dir)
		M["state"] = V.moving ? "under way" : "stopped"
		contacts += list(M)
	for (var/obj/structure/vehicleparts/axis/aircraft/A in airborne_aircraft)
		var/turf/T = get_turf(A)
		// Flying in the sky storey over her own level (aircraft_surface_flight.dm), or over an open-air level above it.
		if (!T || (multiz_level_below(T.z) != here.z && !(T.z == here.z && A.aloft_on_surface())))
			continue
		var/turf/P = locate(T.x, T.y, here.z)
		if (!P || get_dist(P, here) > sees || !sea_same_waters(here, P))
			continue
		var/list/M = mfd_chart_mark(here, P, sea_contact_name(A, party))
		M["kind"] = "aircraft"
		M["heading"] = dir2text(A.dir)
		M["state"] = A.flight_state == AIRCRAFT_CRUISE ? "high" : "low"
		contacts += list(M)
	R["contacts"] = contacts
	R["harbours"] = harbours
	// No compass aboard: the chart is plotted bow-up, bearings told against her bow (naval/sea_bearings.dm).
	if (!craft.heading_known())
		var/bow = craft.course_angle()
		R["relative"] = TRUE
		R["heading"] = "north"
		for (var/list/M in contacts + harbours)
			var/dx = M["dx"]
			var/dy = M["dy"]
			M["bearing"] = sea_side_words(bow, (dx || dy) ? orbit_heading_normal(90 - arctan(dx, dy)) : bow)
			var/list/o = sea_bow_offset(bow, dx, dy)
			M["dx"] = o[1]
			M["dy"] = o[2]
			if (M["heading"])
				M["heading"] = sea_bow_up_word(bow, dir2angle(text2dir("[M["heading"]]")))
	var/ahead = craft.sea_approach_line()
	R["horizon"] = ahead ? trim(strip_html_properly("[ahead]")) : null
	return R

// One mark on the chart: its name, distance, bearing and offset from here.
/// Returns a chart mark for P seen from here: name, tiles, bearing and its east and north offset.
/obj/structure/hull_tiller/proc/mfd_chart_mark(turf/here, turf/P, name)
	return list("name" = name, "tiles" = get_dist(here, P), "bearing" = submarine_bearing(here, P), "dx" = P.x - here.x, "dy" = P.y - here.y)

#undef HULL_MFD_HEADINGS

/////////////////////////////////////////////////////////////////////////////
// The diving station: DIVE, with the keys to dive and surface her.

/obj/structure/hull_dive_station/mfd_kind()
	return "hull"

/obj/structure/hull_dive_station/mfd_pages(mob/user)
	return ledger() ? list("DIVE") : null

/obj/structure/hull_dive_station/mfd_usable(mob/user)
	var/mob/living/human/H = user
	return istype(H) && ledger() && H.z == z && within_reach(H, src)

/obj/structure/hull_dive_station/mfd_title(mob/user)
	var/datum/hull_ledger/L = ledger()
	return L ? "[L.craft.name]" : "[name]"

/obj/structure/hull_dive_station/mfd_reading(page, mob/user, datum/vehicle_mfd/view)
	var/datum/hull_ledger/L = ledger()
	if (page != "DIVE" || !L)
		return list()
	var/list/R = L.dive_reading()
	R["controls"] = L.dive_controls()
	return R

/obj/structure/hull_dive_station/mfd_order(page, order, value, mob/user, datum/vehicle_mfd/view)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || H.incapacitated())
		return "You cannot work the diving board like this."
	if (order != "control")
		return "The display makes nothing of that."
	var/datum/hull_ledger/L = ledger()
	if (page != "DIVE" || !L)
		return null
	if (!(value in L.dive_controls()))
		return "That valve is not to hand just now."
	var/why = L.dive_order(value)
	if (why)
		to_chat(H, SPAN_WARNING(why))
	return why
