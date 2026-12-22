// ============================================================
// Coming in along leading marks (naval/leading_marks.dm)
// ------------------------------------------------------------
// From a hull's CHART page or a frame ship's wheel the helm is told to come
// in by a channel. It plots a passage (sea_passage.dm) to the seaward end of
// the channel, then takes her in along the line at slow ahead:
//
// - She must be on the line, or near it, before she is well inside. Off it
//   for good, or late onto it, the helm goes back out and tries again, twice.
// - She must make out both marks. Lost from sight for a while, or not seen
//   from the start, she stops and anchors where she is.
// - Under sail alone she needs a wind she can lie the channel on.
// - At the end a hull makes for a berth close by that takes her. With none,
//   or a frame ship, she anchors.
//
// Cost: a channel is measured against her size when a chart shows it, at most
// every CHANNEL_KEPT, then a few sums each time the helm updates.
// ============================================================

#define CHANNEL_SHOAL 25      // Most tiles from the front mark to where she can first lie.
#define CHANNEL_RUN 36        // Most tiles of the line she sails in on.
#define CHANNEL_SHORT 8       // Fewer tiles than this is no run in.
#define CHANNEL_SPARE 4       // Tiles beyond her turn in from which the marks must still show.
#define CHANNEL_KEPT 100      // Deciseconds a channel's measure for a hull is kept.
#define CHANNEL_ON 1.5        // Tiles off the line that count as on it.
#define CHANNEL_ALONG 30      // Degrees off the line's own heading that count as along it.
#define CHANNEL_OFF 4         // Tiles off the line, once on it, that send her round again.
#define CHANNEL_LATE 0.7      // Share of the run by which she must have been on the line.
#define CHANNEL_RETRIES 2     // Times she goes round again.
#define CHANNEL_LOOK 20       // Deciseconds between looks for the marks.
#define CHANNEL_LOST 120      // Deciseconds without the marks before she stops.
#define CHANNEL_CHART 3       // Channels offered at a helm.

/datum/sea_passage
	var/channel = null            // The channel she comes in by.
	var/turf/channel_out = null   // Its seaward end and
	var/turf/channel_in = null    // where she stops inside.
	var/channel_running = FALSE   // She is past the seaward end, on her way in.
	var/channel_held = FALSE      // She has been on the line since.
	var/channel_tries = 0
	var/channel_look_at = 0       // world.time of the next look for the marks.
	var/channel_seen = null       // world.time both marks were last made out, null before the run in.

// ---- What she can make of a channel ------------------------------------------------

/// Returns TRUE when a radio direction finder lies on one of turfs or is carried there.
/proc/sea_direction_finder_on(list/turfs)
	for (var/turf/T in turfs)
		for (var/atom/movable/A in T) // any storey: a finder on any deck serves the helm
			if (istype(A, /obj/item/navigation_instrument/direction_finder))
				return TRUE
			if (ismob(A) && (locate(/obj/item/navigation_instrument/direction_finder) in A.GetAllContents(3)))
				return TRUE
	return FALSE

/// Returns the turfs she lies on.
/datum/sea_passage/proc/decks()
	if (craft)
		return craft.body ? craft.body.cells() : list()
	. = list()
	if (frame_ship)
		for (var/obj/structure/vehicleparts/frame/F in frame_ship.components)
			if (isturf(F.loc))
				. |= F.loc

/// Returns the heading she steers now, in degrees.
/datum/sea_passage/proc/heading_now()
	return craft ? craft.course_angle() : frame_ship.steer_angle()

/// Returns TRUE when both marks of line L are made out from where she lies, or would be from the tile at.
/datum/sea_passage/proc/marks_show(datum/leading_line/L, turf/at = null)
	at = at || start_turf()
	var/datum/craft/her = papers()
	var/aloft = her ? her.aloft_reach() : 0
	var/finder = (L.front.lead_by_radio() || L.rear.lead_by_radio()) && sea_direction_finder_on(decks())
	return leading_mark_shows(L.front, at, aloft, finder) && leading_mark_shows(L.rear, at, aloft, finder)

/// Returns TRUE when a hull with her middle on T has room to turn short of the edge of the land.
/datum/sea_passage/proc/channel_off_edge(turf/T)
	var/room = clearance + 1
	return T.x > room && T.y > room && T.x <= world.maxx - room && T.y <= world.maxy - room

/// Measures line L for a hull her size. Returns list(its seaward end, where she stops), or why she cannot come in by it.
/datum/sea_passage/proc/channel_measure(datum/leading_line/L)
	var/list/cache = list()
	var/first = 0
	for (var/i = 1 to CHANNEL_SHOAL)
		if (fits(L.out(i), cache))
			first = i
			break
	if (!first)
		return "there is no water for her within [CHANNEL_SHOAL] tiles of the front mark"
	var/last = first
	while (last - first < CHANNEL_RUN && fits(L.out(last + 1), cache) && channel_off_edge(L.out(last + 1)))
		last++
	if (last - first < CHANNEL_SHORT)
		return "the channel is too short or too narrow for her"
	// She turns in no farther out than both marks are made out from, with some tiles to spare for her turn.
	while (last - first >= CHANNEL_SHORT && !marks_show(L, L.out(last + CHANNEL_SPARE) || L.out(last)))
		last--
	if (last - first < CHANNEL_SHORT)
		return "its two marks cannot both be made out from far enough off now"
	return list(L.out(last), L.out(first))

/// Returns TRUE when she can lie a course in along L with the wind as it stands.
/datum/sea_passage/proc/channel_wind_fair(datum/leading_line/L)
	if (!sails_only())
		return TRUE
	var/wind = dir2angle(weather_wind_dir_at(get_turf(L.front))) || 0
	return abs(orbit_heading_delta(wind, L.way_in())) >= SAIL_NO_GO_ANGLE + 2

/// Returns a passage plotted for nothing yet, to measure channels for hull C or frame ship S. Delete it after use.
/proc/channel_gauge(datum/craft/C, obj/structure/vehicleparts/axis/ship/S)
	var/datum/sea_passage/P = new
	P.craft = C
	SET_LAZY_ON(P, frame_ship, S)
	P.draft = TRUE
	P.clearance = C ? C.passage_clearance() : max(1, round(S.maxdist / 2))
	return P

/// Returns the channels hull C or frame ship S could come in by, nearest first, each a list: name, front and rear (turfs of its marks), way_in (degrees), start and end (turfs, null when she cannot lie there), why (a refusal, or null), seen (both marks made out from her helm now), tiles (to its start).
/proc/channels_for(datum/craft/C, obj/structure/vehicleparts/axis/ship/S)
	var/list/channels = list()
	. = channels
	var/turf/here = C ? C.centre() : S.ship_middle()
	if (!here || !length(leading_marks))
		return
	var/datum/sea_passage/gauge = channel_gauge(C, S)
	for (var/datum/leading_line/L in leading_lines_on(here.z))
		var/turf/water = null
		for (var/i = 1 to CHANNEL_SHOAL)
			water = L.out(i)
			if (!water || is_open_water(water))
				break
		if (!water || !sea_same_waters(here, water))
			continue
		var/list/found = list("name" = L.name, "front" = get_turf(L.front), "rear" = get_turf(L.rear), "way_in" = L.way_in(), "seen" = gauge.marks_show(L))
		var/list/run = gauge.channel_measure(L)
		if (istext(run))
			found["why"] = run
		else
			found["start"] = run[1]
			found["end"] = run[2]
			if (!gauge.channel_wind_fair(L))
				found["why"] = "the wind blows out of the channel and she cannot sail into it"
		var/tiles = get_dist(here, found["start"] || water)
		found["tiles"] = tiles
		var/at = 1
		for (var/list/other in channels)
			if (other["tiles"] > tiles)
				break
			at++
		channels.Insert(at, list(found))
	qdel(gauge)

/datum/craft
	var/tmp/list/channels_known = null
	var/tmp/channels_until = 0

/// Returns channels_for her, measured at most every CHANNEL_KEPT.
/datum/craft/proc/channels()
	if (!channels_known || world.time >= channels_until)
		channels_known = channels_for(src, null)
		channels_until = world.time + CHANNEL_KEPT
	return channels_known

/obj/structure/vehicleparts/axis/ship
	var/tmp/list/channels_known = null
	var/tmp/channels_until = 0

/// Returns channels_for her, measured at most every CHANNEL_KEPT.
/obj/structure/vehicleparts/axis/ship/proc/channels()
	if (!channels_known || world.time >= channels_until)
		channels_known = channels_for(null, src)
		channels_until = world.time + CHANNEL_KEPT
	return channels_known

/// Returns the names of the nearest channels among found that she can come in by, for the keys at her helm.
/proc/channel_names(list/found)
	. = list()
	for (var/list/F in found)
		if (!F["why"])
			. += F["name"]
		if (length(.) >= CHANNEL_CHART)
			return

// ---- Setting out ---------------------------------------------------------------------

/// Has the helm of hull C or frame ship S, worked by H, come in by the channel called name. Returns a refusal, or null.
/proc/channel_approach(datum/craft/C, obj/structure/vehicleparts/axis/ship/S, mob/living/human/H, name)
	for (var/list/F in channels_for(C, S))
		if (lowertext(F["name"]) != lowertext(name))
			continue
		if (F["why"])
			return "She cannot come in by [F["name"]]: [F["why"]]."
		var/turf/start = F["start"]
		var/turf/end = F["end"]
		// Already lying in the channel with room to run, she need not go out for it.
		var/datum/sea_passage/gauge = channel_gauge(C, S)
		var/turf/at = gauge.start_turf()
		qdel(gauge)
		if (!at)
			return "She is not afloat."
		var/out = F["way_in"] + 180
		var/along = (at.x - end.x) * sin(out) + (at.y - end.y) * cos(out)
		var/off = abs((at.x - end.x) * cos(out) - (at.y - end.y) * sin(out))
		var/inside = along >= CHANNEL_SHORT && along <= get_dist(start, end) && off <= CHANNEL_ON
		var/datum/sea_passage/P = sea_passage_start(C, S, H, inside ? list(end) : list(start, end))
		if (!P)
			return "No clear way to that channel is seen from here."
		P.channel = F["name"]
		P.channel_out = start
		P.channel_in = end
		P.anchor_at_end = TRUE
		P.channel_line_up()
		return null
	return "No channel of that name is on the chart."

// ---- Coming in -----------------------------------------------------------------------

/// Watches her run in each time the helm updates, her helm at from. Returns FALSE when that ended the passage.
/datum/sea_passage/proc/channel_watch(turf/from)
	if (length(goals) > 1)
		return TRUE
	if (!channel_running)
		channel_running = TRUE
		channel_held = FALSE
		channel_look_at = 0
		ease()
		tell(SPAN_NOTICE("She turns in for [channel]."))
	if (world.time >= channel_look_at)
		channel_look_at = world.time + CHANNEL_LOOK
		var/datum/leading_line/L = leading_line_named(channel, from.z)
		if (!L)
			channel_stop("The marks of [channel] no longer stand in line")
			return FALSE
		if (marks_show(L))
			channel_seen = world.time
		else if (isnull(channel_seen))
			channel_stop("The marks of [channel] cannot be made out from here")
			return FALSE
		else if (world.time - channel_seen > CHANNEL_LOST)
			channel_stop("The marks of [channel] are lost from sight")
			return FALSE
	var/list/place = leg_place(from.x, from.y)
	if (!place)
		return TRUE
	var/off = abs(place[2])
	if (off <= CHANNEL_ON && abs(orbit_heading_delta(heading_now(), place[4])) <= CHANNEL_ALONG)
		channel_held = TRUE
		return TRUE
	if (channel_held ? off <= CHANNEL_OFF : place[1] < place[3] * CHANNEL_LATE)
		return TRUE
	return channel_round_again()

// Coming about for the run in swings a hull's middle off to one side
// (steer_middle()), and there is no more of the run than she needs. So she
// makes for a place that much to the other side, where the water allows it.
/// Moves the turning point at the seaward end of the channel so that a hull comes out of the turn on its line.
/datum/sea_passage/proc/channel_line_up()
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || length(goals) != 2 || length(goal_points) != 2 || length(points) < 2)
		return
	var/at = points.Find(goal_points[1])
	var/turf/before = at > 1 ? points[at - 1] : leg_from
	var/turf/T = points[at]
	if (!before || before == T || at == points.len)
		return
	var/way_in = steer_spot_bearing(T, points[at + 1])
	var/lie = steer_lie(B.dir, steer_spot_bearing(before, T))
	var/list/was = B.middle_off(lie)
	var/list/now = B.middle_off(steer_lie(lie, way_in))
	// How far to starboard of the line the turn leaves her.
	var/off = (now[1] - was[1]) * cos(way_in) - (now[2] - was[2]) * sin(way_in)
	var/turf/onto = locate(round(T.x - off * cos(way_in), 1), round(T.y + off * sin(way_in), 1), T.z)
	var/list/cache = list()
	if (!onto || onto == T || !line_fits(before, onto, cache) || !line_fits(onto, T, cache))
		return
	points[at] = onto
	goal_points[1] = onto
	aim()

/// Takes her back out to come in again. Returns FALSE when that ended the passage.
/datum/sea_passage/proc/channel_round_again()
	channel_tries++
	if (channel_tries > CHANNEL_RETRIES)
		channel_stop("She cannot hold the line into [channel]")
		return FALSE
	var/datum/leading_line/L = leading_line_named(channel, channel_in.z)
	if (!L)
		channel_stop("The marks of [channel] no longer stand in line")
		return FALSE
	if (!channel_wind_fair(L))
		channel_stop("The wind now blows out of [channel]")
		return FALSE
	goals = list(channel_out, channel_in)
	channel_running = FALSE
	channel_seen = null
	if (!replot())
		channel_stop("No clear way back out of [channel] is seen")
		return FALSE
	channel_line_up()
	tell(SPAN_NOTICE("She is off the line: the helm takes her out to come in again."))
	return TRUE

/// Ends her run in with why, stopped and anchored where she is.
/datum/sea_passage/proc/channel_stop(why)
	var/datum/craft/C = craft
	var/obj/structure/vehicleparts/axis/ship/S = frame_ship
	finish(SPAN_WARNING("[why]: she stops and drops anchor."))
	if (C)
		C.set_speed(VESSEL_SPEED_STOP)
		C.set_anchor(TRUE)
	else if (S)
		S.passage_stop(TRUE)

/// Has hull C make for the nearest berth that takes her and has clear water beside it. Returns the berth, or null when she must anchor.
/proc/channel_berth(datum/craft/C)
	var/turf/here = C.centre()
	if (!here)
		return null
	var/list/near = list()
	for (var/obj/structure/berth/quay/Q in sea_harbours)
		if (Q.z != here.z || !Q.takes_ships || Q.refusal(C) || !sea_same_waters(here, get_turf(Q)))
			continue
		var/at = 1
		while (at <= near.len && get_dist(here, near[at]) <= get_dist(here, Q))
			at++
		near.Insert(at, Q)
	for (var/obj/structure/berth/quay/Q in near)
		if (C.order_dock(Q))
			return Q
	return null

// ---- Slowing and stopping --------------------------------------------------------------

/// Brings her down to slow ahead.
/datum/sea_passage/proc/ease()
	eased = TRUE
	if (craft)
		if (craft.speed > VESSEL_SPEED_SLOW)
			craft.set_speed(VESSEL_SPEED_SLOW)
	else if (frame_ship)
		frame_ship.passage_ease()

/// Rings an engine driven ship down to slow. Under sail the wind sets her pace.
/obj/structure/vehicleparts/axis/ship/proc/passage_ease()
	if (!stops_by_anchor() && currentspeed > 1)
		currentspeed = 1
		vehicle_m_delay = get_speed()

/// Stops her, and anchors her when asked. A ship under sail has no other way to lie still, so she always anchors.
/obj/structure/vehicleparts/axis/ship/proc/passage_stop(drop_anchor)
	if (engine)
		currentspeed = 0
	moving = FALSE
	if (drop_anchor || stops_by_anchor())
		anchor = TRUE
		visible_message("<b>[src]</b>'s anchor is dropped!")
	stopmovementloop()

// ---- The orders at a wheel ---------------------------------------------------------------

/// Returns the helm panel's row of channels a frame ship can come in by, or null when there are none.
/obj/structure/vehicleparts/shipwheel/proc/channel_row()
	var/obj/structure/vehicleparts/axis/ship/S = ship
	if (!istype(S) || !S.steer_on())
		return null
	if (S.passage && S.passage.channel)
		return panel_row("Channel", "Coming in by [S.passage.channel]", buttons = list(panel_button("Leave it", "take_channel", "0")))
	var/list/names = channel_names(S.channels())
	if (!names.len)
		return null
	var/list/buttons = list()
	for (var/i = 1 to names.len)
		buttons += list(panel_button(names[i], "take_channel", "[i]"))
	return panel_row("Channel", "Come in by", buttons = buttons)

/// H at this wheel takes the channel numbered pressed on the panel, or leaves the one she is on for 0.
/obj/structure/vehicleparts/shipwheel/proc/wheel_take_channel(mob/living/human/H, pressed)
	var/obj/structure/vehicleparts/axis/ship/S = ship
	if (!istype(S) || !istype(H))
		return
	pressed = text2num("[pressed]")
	if (!pressed)
		if (S.passage && S.passage.channel)
			S.passage.finish(SPAN_NOTICE("You leave the channel and hold this heading."))
		return
	var/list/names = channel_names(S.channels())
	if (pressed < 1 || pressed > names.len || !S.steer_on())
		return
	if (S.anchor)
		to_chat(H, SPAN_WARNING("Lift the anchor before coming in."))
		return
	S.rudder = 0
	var/why = channel_approach(null, S, H, names[pressed])
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	S.steer_update()
	S.steer_start()
	to_chat(H, SPAN_NOTICE("You make for [names[pressed]]."))

#undef CHANNEL_SHOAL
#undef CHANNEL_RUN
#undef CHANNEL_SHORT
#undef CHANNEL_SPARE
#undef CHANNEL_KEPT
#undef CHANNEL_ON
#undef CHANNEL_ALONG
#undef CHANNEL_OFF
#undef CHANNEL_LATE
#undef CHANNEL_RETRIES
#undef CHANNEL_LOOK
#undef CHANNEL_LOST
#undef CHANNEL_CHART
