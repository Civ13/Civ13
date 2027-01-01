// ============================================================
// The helm displays of a player-built hull (docs/vehicle-mfd.md)
// ------------------------------------------------------------
// The pages a commissioned tiller offers the shared multi-function display
// frame (code/modules/mfd/mfd.dm) for whoever stands at it. "Helm displays"
// in the tiller's menu opens one; a second opens from the first.
//
// - HELM: the telegraph and her best step, her heading and a turn under way,
//   the anchor, her lights, the wind on her sails, her drives and what the
//   lookout sees ahead; her pace against the best she could make on this
//   heading, the headings this wind drives her best on, her rudder and how
//   fast her bow swings, and how far she is off the line she follows
//   (course_reckoning.dm). A key for every telegraph step, the rudder, a
//   tack, each heading and the anchor. Every key orders through helm_choice() with the menu's own
//   words, so the menu's refusals stand.
// - HULL: the bilge against what she holds, holes and patches, her seams,
//   each compartment bow to stern, her pumps, her anchor's hold, fouling and
//   load, and whether she sits on the bottom or is going down.
// - WATCH: everyone aboard and where they stand, the lookout and what they
//   call, and the ship's work that is due.
// - CHART: her square on the sea chart, the ships, boats and aircraft her
//   lookout sees with where they lie from her, and every harbour on this sea
//   with whether it would take her. A key makes for a berth. A press on the
//   chart lays a line there, round what lies between and in tacks under sail
//   (sea_passage.dm), with each leg's time and how far off it she may stray;
//   more places can be added, and a key has the helm follow it.
//
// Nothing here changes how a hull sails, and nothing is saved.
// ============================================================

#define HULL_MFD_PLACES 12        // Most places a line on the chart goes through.
#define HULL_MFD_PLOT_GAP 10      // Deciseconds between lines laid from one helm.
#define HULL_MFD_CHANNEL "Come in by "
#define HULL_MFD_HEADINGS list("Head north", "Head east", "Head south", "Head west")

/obj/structure/hull_tiller
	var/tmp/chart_laid_at = null // world.time a line was last laid on the chart from here.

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

/obj/structure/hull_tiller/mfd_reading(page, mob/user, datum/mfd/view)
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

/obj/structure/hull_tiller/mfd_order(page, order, value, mob/user, datum/mfd/view, atom/station = src)
	var/mob/living/human/H = user
	if (!istype(H) || H.lying || H.incapacitated() || !H.can_use_hands())
		return "You cannot work the helm like this."
	var/laying = page == "CHART" && (order == "lay" || order == "add")
	var/taking_channel = page == "CHART" && order == "channel"
	if (order != "control" && !laying && !taking_channel)
		return "The display makes nothing of that."
	if (page != "HELM" && page != "CHART")
		return null
	if (!craft)
		return "She is not commissioned."
	if (laying)
		return mfd_chart_lay(value, order == "add")
	if (taking_channel)
		var/away = mfd_helm_away()
		if (away)
			return away
		var/target = sea_mfd_provider_channel_order(src, H, value, channel_names(craft.channels()), craft.passage ? craft.passage.channel : null, "That order is not to hand at the helm.")
		if (target == "That order is not to hand at the helm.")
			return target
		return follow_channel(H, target)
	var/list/allowed = page == "HELM" ? mfd_helm_controls() : mfd_chart_controls()
	if (!istext(value) || !(value in allowed))
		return "That order is not to hand at the helm."
	var/away = mfd_helm_away()
	if (away)
		return away
	switch (value)
		if ("Follow the line")
			return follow_chart(H)
		if ("Clear the line")
			craft.chart_clear()
			return null
		if ("Leave the line")
			craft.passage?.finish(SPAN_NOTICE("[H] at the tiller: she leaves the line and holds this heading."))
			return null
		if ("Anchor at the end", "Only stop at the end")
			var/datum/sea_passage/P = craft.chart_plan || craft.passage
			if (P)
				P.anchor_at_end = value == "Anchor at the end"
			return null
	if (page == "CHART" && findtext(value, HULL_MFD_CHANNEL) == 1)
		return follow_channel(H, copytext(value, length(HULL_MFD_CHANNEL) + 1))
	helm_choice(H, value, station || src)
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
	. += list("Slow ahead", "Dead slow ahead", "All stop")
	if (craft.can_go_astern())
		if (craft.max_astern_speed() >= VESSEL_SPEED_HALF)
			. += "Half astern"
		. += "Slow astern"
	if (craft.has_active_azimuth_thruster())
		. += list("Crab port", "Crab starboard")
		if (craft.crab_dir)
			. += "Stop crabbing"
	if (craft.fitted_tug_winch())
		if (craft.tow_out)
			. += list("Slew tow to port", "Slew tow to starboard", "Cast off tow")
		else
			. += "Pass tow hawser"
	if (craft.course_free())
		. += HULL_RUDDER_ORDERS
		if (isnum(craft.tack_course()))
			. += "Tack"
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
		"dead_slow" = (craft.dead_slow && !craft.astern && craft.speed > 0),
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
	mfd_helm_course(R)
	R["thrust"] = craft.thrust()
	R["mass"] = craft.mass()
	// What lies on her course.
	var/list/seen = craft.ledger ? craft.ledger.sight_ahead() : null
	R["ahead"] = seen ? list("tiles" = seen[1], "what" = "[seen[2]]") : null
	R["lookout"] = craft.ledger ? !!craft.ledger.lookout() : null
	R["controls"] = mfd_helm_controls()
	R["summary"] = strip_html_properly(craft.drives_text())
	return R

// How she answers the helm. Angles are degrees clockwise from the top of
// the rose: north, or her bow when no compass is aboard. Paces are tiles a
// minute.
/// Adds her course, rudder, swing, pace and place on the line she follows to the HELM reading R.
/obj/structure/hull_tiller/proc/mfd_helm_course(list/R)
	R["astern"] = craft.astern && craft.speed > 0
	if (!craft.course_free())
		return
	var/way = craft.course_way_angle()
	var/top = R["relative"] ? craft.course_angle() : 0
	R["course"] = orbit_heading_normal(craft.course_angle() - top)
	R["rudder_at"] = craft.course_rudder_now()
	R["swing"] = round(craft.course_swing(), 0.1)
	R["pace"] = round(craft.course_pace_now() * 60, 0.1)
	// Backing her is capped at max_astern_speed() (Half Astern on waterjets, Slow Astern otherwise).
	var/list/could = craft.course_paces(list(way), craft.astern ? max(VESSEL_SPEED_SLOW, craft.max_astern_speed()) : null)
	R["pace_best"] = round(could[1] * 60, 0.1)
	var/turf/at = craft.centre()
	var/wind_from = at ? weather_wind_dir_at(at) : null
	R["wind_off"] = wind_from ? round(orbit_heading_delta(craft.course_angle(), dir2angle(wind_from)), 1) : null
	R["ring"] = craft.course_wind_ring(top)
	R["luffing"] = craft.sails_only() && craft.in_irons()
	R["line"] = sea_helm_line(craft.passage, top)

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
	var/list/R = list("afloat" = FALSE, "contacts" = list(), "harbours" = list(), "controls" = mfd_chart_controls())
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
			harbours += list(sea_chart_mark(here, P, "[T.name]") + list("takes" = !why, "why" = why ? "[why]" : null, "freight" = length(HT.quay.contracts(CONTRACT_OPEN))))
			continue
		var/list/M = sea_chart_ship(craft, T, here, P, sees)
		if (M)
			contacts += list(M)
	contacts += sea_chart_small_craft(here, sees, craft.party())
	R["contacts"] = contacts
	R["harbours"] = harbours
	// No compass aboard: the chart is plotted bow-up, bearings told against her bow (naval/sea_bearings.dm).
	if (!craft.heading_known())
		var/bow = craft.course_angle()
		R["relative"] = TRUE
		R["heading"] = "north"
		sea_chart_bow_up(contacts + harbours, bow)
	R["channels"] = sea_chart_channels(craft.channels(), here, craft.heading_known() ? null : craft.course_angle())
	R["lays"] = craft.course_free() && !mfd_helm_away()
	R["line"] = sea_chart_line(craft.chart_plan || craft.passage, here, craft.heading_known() ? null : craft.course_angle())
	if (craft.chart_plan)
		R["followed"] = sea_chart_followed(craft.passage, here, craft.heading_known() ? null : craft.course_angle())
	var/ahead = craft.sea_approach_line()
	R["voyage"] = craft.voyage_plan ? craft.voyage_plan.describe() : null
	R["horizon"] = ahead ? trim(strip_html_properly("[ahead]")) : null
	return R

// The orders the CHART keys give: a berth, the channels she can come in by,
// and what can be done with the line laid on it or the line she follows.
/// Returns the orders the CHART page offers now.
/obj/structure/hull_tiller/proc/mfd_chart_controls()
	. = list()
	if (!craft)
		return
	var/datum/sea_passage/plan = craft.chart_plan
	if (plan)
		. += list("Follow the line", "Clear the line")
	// She may still follow one line while another is laid.
	if (craft.passage)
		. += "Leave the line"
	var/datum/sea_passage/P = plan || craft.passage
	if (P && !P.channel)
		. += (P.anchor_at_end ? "Only stop at the end" : "Anchor at the end")
	. += "Make for a berth"
	. += voyage_plan_orders()
	if (craft.course_free())
		for (var/name in channel_names(craft.channels()))
			if (!craft.passage || craft.passage.channel != name)
				. += "[HULL_MFD_CHANNEL][name]"

/// Lays a line on the chart to value, "starboard,ahead" or "east,north" of her in tiles as the page plots it, or adds it to the end of the line there (more). Returns a refusal, or null.
/obj/structure/hull_tiller/proc/mfd_chart_lay(value, more = FALSE)
	if (!craft.course_free())
		return "She sails no free course to lay a line for."
	var/away = mfd_helm_away()
	if (away)
		return away
	var/turf/T = sea_chart_spot(craft.centre(), value, craft.heading_known() ? null : craft.course_angle(), craft.lookout_range())
	if (!istype(T))
		return T
	if (isnum(chart_laid_at) && world.time < chart_laid_at + HULL_MFD_PLOT_GAP)
		return null
	chart_laid_at = world.time
	var/datum/sea_passage/before = more ? (craft.chart_plan || craft.passage) : null
	var/list/places = sea_chart_places(before, T)
	if (!islist(places))
		return places
	if (!craft.chart_lay(places))
		return "No clear way there for a hull her size."
	return null

/////////////////////////////////////////////////////////////////////////////
// What the chart and helm pages of a hull's tiller and a frame ship's wheel
// (wheel_mfd.dm) both show. bow is the angle of her bow when no compass is
// aboard and the page is drawn bow-up, or null when north is up.

/// Returns the tile pressed on a chart plotted round here, from value, "starboard,ahead" or "east,north" in tiles, or a refusal text.
/proc/sea_chart_spot(turf/here, value, bow, sees)
	var/list/pressed = splittext("[value]", ",")
	var/dx = pressed.len == 2 ? text2num(pressed[1]) : null
	var/dy = pressed.len == 2 ? text2num(pressed[2]) : null
	if (!isnum(dx) || !isnum(dy) || !here)
		return "The chart makes nothing of that."
	// A bow-up page: turn the place pressed back to east and north.
	if (isnum(bow))
		var/east = dx * cos(bow) + dy * sin(bow)
		dy = dy * cos(bow) - dx * sin(bow)
		dx = east
	// The page plots a little past what her lookout sees.
	var/reach = CEILING((sees || 30) * 1.16, 5) * 1.5
	var/turf/T = locate(here.x + round(dx, 1), here.y + round(dy, 1), here.z)
	if (!T || max(abs(dx), abs(dy)) > reach || !sea_same_waters(here, T))
		return "That lies off the chart."
	return T

/// Returns the places a line goes through with T at its end: those of the line before it, if any, and T. A refusal text when there is no room for more.
/proc/sea_chart_places(datum/sea_passage/before, turf/T)
	// A run in by a channel or to a sea edge ends there: the place starts a new line.
	if (before && (before.channel || before.voyage))
		before = null
	. = before ? before.goals.Copy() : list()
	if (length(.) >= HULL_MFD_PLACES)
		return "The line already goes through [HULL_MFD_PLACES] places."
	. += T

/// Returns the line P (laid on the chart, or followed) as the CHART page draws it, her middle lying on here. Null without one.
/proc/sea_chart_line(datum/sea_passage/P, turf/here, bow)
	if (!P)
		return null
	var/list/legs = list()
	var/whole = 0
	var/whole_time = 0
	for (var/list/L in P.legs())
		var/turf/from = L[1]
		var/turf/end = L[2]
		var/list/a = list(from.x - here.x, from.y - here.y)
		var/list/b = list(end.x - here.x, end.y - here.y)
		if (isnum(bow))
			a = sea_bow_offset(bow, a[1], a[2])
			b = sea_bow_offset(bow, b[1], b[2])
		whole += L[4]
		// Null once any leg is one she could make no way on.
		whole_time = isnull(L[5]) || isnull(whole_time) ? null : whole_time + L[5]
		legs += list(list(
			"fx" = a[1], "fy" = a[2], "dx" = b[1], "dy" = b[2],
			"steer" = orbit_heading_normal(round(L[3] - (bow || 0), 1)),
			"tiles" = round(L[4], 1),
			"seconds" = isnull(L[5]) ? null : round(L[5]),
			"close" = L[6],
			"off" = round(L[7], 0.1)))
	var/datum/craft/her = P.papers()
	var/list/size = P.hull_size()
	return list(
		"draft" = P.draft,
		"legs" = legs,
		"places" = length(P.goals),
		"tiles" = round(whole, 1),
		"seconds" = isnull(whole_time) ? null : round(whole_time),
		"tacks" = P.under_sail,
		"anchor" = P.anchors_at_end(),
		"channel" = P.channel,
		"doubt" = her ? round(her.heading_doubt(), 0.1) : 0,
		"by_eye" = !her || !her.heading_precision(),
		"length" = size[1],
		"beam" = size[2])

/// Returns the turning points of the line P she still follows while another is only laid, as list(x, y) from here, where her middle lies. Null without one.
/proc/sea_chart_followed(datum/sea_passage/P, turf/here, bow)
	if (!P)
		return null
	. = list()
	for (var/turf/T in list(here) + P.points)
		var/list/at = list(T.x - here.x, T.y - here.y)
		. += list(isnull(bow) ? at : sea_bow_offset(bow, at[1], at[2]))

/// Returns where she lies on the line P she follows, as the HELM page reads it: angles from top. Null without one.
/proc/sea_helm_line(datum/sea_passage/P, top)
	var/turf/from = P ? P.leg_turf() : null
	var/list/leg = from ? P.leg_place(from.x, from.y) : null
	if (!leg)
		return null
	return list(
		"off" = round(leg[2], 0.1),
		"left" = max(0, round(leg[3] - leg[1], 1)),
		"legs" = P.points.len,
		"channel" = P.channel,
		"steer" = orbit_heading_normal(round(leg[4] - top, 1)))

/// Returns an order key of at most 60 bytes for a sea channel name.
/proc/sea_mfd_short_key(name)
	name = "[name]"
	return length(name) <= 60 ? name : "[copytext(name, 1, 47)]#[copytext(md5(name), 1, 13)]"

/// Resolves a channel order value (full name or short key) against available channel names.
/proc/sea_mfd_channel_match(list/names, value)
	if (!istext(value) || !islist(names))
		return null
	for (var/name in names)
		if (name == value || sea_mfd_short_key(name) == value)
			return name
	return null

/// Returns the channels found (channels_for()) as the CHART page draws them, her middle lying on here: each as the way in, from its start to its front mark.
/proc/sea_chart_channels(list/found, turf/here, bow)
	. = list()
	for (var/list/F in found)
		var/list/C = list("name" = F["name"], "key" = sea_mfd_short_key(F["name"]), "seen" = F["seen"], "why" = F["why"])
		C["steer"] = orbit_heading_normal(F["way_in"] - (bow || 0))
		var/turf/start = F["start"]
		C["tiles"] = get_dist(here, start || F["front"])
		for (var/key in list("start", "end", "front", "rear"))
			var/turf/T = F[key]
			if (T)
				var/list/at = list(T.x - here.x, T.y - here.y)
				C[key] = isnull(bow) ? at : sea_bow_offset(bow, at[1], at[2])
		. += list(C)

/// Returns the chart mark of the ship whose token T lies at P as craft her sees it from here, or null when she is out of sight.
/proc/sea_chart_ship(datum/craft/her, datum/chart_token/T, turf/here, turf/P, sees)
	var/datum/craft/C = T.craft
	if (C ? !her.sights(C) : (get_dist(here, P) > sees))
		return null
	if (!C || !her.knows(C))
		. = sea_chart_mark(here, P, "[T.contact_name()]")
		.["kind"] = "unknown"
		return
	. = sea_chart_mark(here, P, "[C.name]")
	.["kind"] = "ship"
	.["heading"] = dir2text(C.body.heading())
	.["state"] = C.berth ? "moored" : (C.making_way() ? "under way" : "stopped")
	.["dark"] = C.running_dark

/// Returns the chart marks of the modular boats and aircraft within sees tiles of here, named as party knows them, leaving out her own boat skip.
/proc/sea_chart_small_craft(turf/here, sees, party, obj/structure/vehicleparts/axis/skip = null)
	. = list()
	for (var/obj/structure/vehicleparts/axis/ship/V in ship_axes)
		var/turf/P = get_turf(V)
		if (V == skip || !P || P.z != here.z || get_dist(P, here) > sees || !sea_same_waters(here, P) || V.in_cradle())
			continue
		var/list/M = sea_chart_mark(here, P, sea_contact_name(V, party))
		M["kind"] = "boat"
		M["heading"] = dir2text(V.dir)
		M["state"] = V.moving ? "under way" : "stopped"
		. += list(M)
	for (var/obj/structure/vehicleparts/axis/aircraft/A in airborne_aircraft)
		var/turf/T = get_turf(A)
		// Flying in the sky storey over her own level (aircraft_surface_flight.dm), or over an open-air level above it.
		if (!T || (multiz_level_below(T.z) != here.z && !(T.z == here.z && A.aloft_on_surface())))
			continue
		var/turf/P = locate(T.x, T.y, here.z)
		if (!P || get_dist(P, here) > sees || !sea_same_waters(here, P))
			continue
		var/list/M = sea_chart_mark(here, P, sea_contact_name(A, party))
		M["kind"] = "aircraft"
		M["heading"] = dir2text(A.dir)
		M["state"] = A.flight_state == AIRCRAFT_CRUISE ? "high" : "low"
		. += list(M)

/// Turns chart marks to be read against her bow, which lies at angle bow.
/proc/sea_chart_bow_up(list/marks, bow)
	for (var/list/M in marks)
		var/dx = M["dx"]
		var/dy = M["dy"]
		M["bearing"] = sea_side_words(bow, (dx || dy) ? orbit_heading_normal(90 - arctan(dx, dy)) : bow)
		var/list/o = sea_bow_offset(bow, dx, dy)
		M["dx"] = o[1]
		M["dy"] = o[2]
		if (M["heading"])
			M["heading"] = sea_bow_up_word(bow, dir2angle(text2dir("[M["heading"]]")))

// One mark on the chart: its name, distance, bearing and offset from here.
/// Returns a chart mark for P seen from here: name, tiles, bearing and its east and north offset.
/proc/sea_chart_mark(turf/here, turf/P, name)
	return list("name" = name, "tiles" = get_dist(here, P), "bearing" = submarine_bearing(here, P), "dx" = P.x - here.x, "dy" = P.y - here.y)

#undef HULL_MFD_HEADINGS
#undef HULL_MFD_CHANNEL
#undef HULL_MFD_PLACES
#undef HULL_MFD_PLOT_GAP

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

/obj/structure/hull_dive_station/mfd_reading(page, mob/user, datum/mfd/view)
	var/datum/hull_ledger/L = ledger()
	if (page != "DIVE" || !L)
		return list()
	var/list/R = L.dive_reading()
	R["controls"] = L.dive_controls()
	return R

/obj/structure/hull_dive_station/mfd_order(page, order, value, mob/user, datum/mfd/view)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || H.lying || H.incapacitated() || !H.can_use_hands())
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
