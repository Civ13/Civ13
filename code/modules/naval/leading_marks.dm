// ============================================================
// Leading marks: two marks in line show the way in
// ------------------------------------------------------------
// Two marks ashore given the same channel name make a leading line. A helm
// that keeps the front mark right under the back one is in the channel
// (harbour_approach.dm). What a coast can build changes with its age:
//
// - Cairn (Ritual & Worship): seen close in, by day.
// - Daymark (Primitive Construction): a whitewashed board on a post, seen
//   farther, by day.
// - Lighthouse beacon and reflector lamp: seen by day like a daymark, and far
//   out at night while they burn.
// - Leading radio beacon (Naval Aviation): heard in any weather by a vessel
//   with a radio direction finder aboard, while it has power.
//
// Rain, fog and mist shorten how far a mark is seen as they do a lookout's
// sight (sea_weather.dm). The line runs out over the water from whichever
// mark has the longer stretch of open water before it.
//
// Cost: marks are kept in a list that only named ones join. A line is read
// when a chart or a helm asks for it.
// ============================================================

#define LEAD_MIN_APART 4      // Tiles between two marks for them to point anywhere.
#define LEAD_RUN 4            // Tiles before the front mark from which the back one must be made out at the best of times.
#define LEAD_MAX_APART 60     // Farther apart than this, two marks are not one channel's.
#define LEAD_SHORE 25         // Most tiles of land or shoal between the front mark and the channel.
#define LEAD_WATER 40         // Most tiles of open water counted before a mark.
#define LEAD_UNLIT_NIGHT 8    // Tiles an unlit mark is made out from at night.
#define LEAD_NAME_LENGTH 24

// Every mark with a channel name; null until the first is named.
var/global/list/leading_marks

/obj/structure
	var/lead_channel = null // The channel this mark leads into, for marks only.

/// Hook: returns how many tiles off this mark can be made out in clear weather now, 0 when it is no leading mark or shows nothing.
/obj/structure/proc/lead_reach()
	return 0

/// Hook: returns how many tiles off this mark can be made out at the best of times.
/obj/structure/proc/lead_reach_most()
	return 0

/// Hook: returns TRUE when this mark is heard by radio and not seen.
/obj/structure/proc/lead_by_radio()
	return FALSE

/// Returns text as a channel's name is kept, or null when nothing is left of it.
/proc/lead_name_text(text)
	text = trim(copytext(strip_html_properly("[text]"), 1, LEAD_NAME_LENGTH + 1))
	return length(text) ? text : null

/// Names the channel this mark leads into, or takes it off the chart when text is blank. Returns TRUE when it changed.
/obj/structure/proc/lead_name(text)
	text = lead_name_text(text)
	if (text == lead_channel)
		return FALSE
	lead_channel = text
	lead_register()
	return TRUE

/// Puts this mark in the list of leading marks, or takes it out, by whether it has a channel name.
/obj/structure/proc/lead_register()
	if (lead_channel && !QDELETED(src))
		LAZYINITLIST(leading_marks)
		leading_marks |= src
	else if (leading_marks)
		leading_marks -= src

/// Asks user which channel this mark leads into.
/obj/structure/proc/lead_ask(mob/living/human/user)
	if (!istype(user) || user.incapacitated() || !within_reach(user, src))
		return
	// A lone mark near by is most likely the other half of the pair.
	var/suggest = lead_channel
	if (!suggest)
		for (var/obj/structure/M in leading_marks)
			if (M.z == z && get_dist(M, src) <= LEAD_MAX_APART && !leading_line_named(M.lead_channel, z))
				suggest = M.lead_channel
				break
	var/text = player_input(user, "Which channel does this mark lead into? Give two marks the same name and ships are led along the line through them. Leave it empty to take the mark off the chart.", "[name]", suggest, "text", null, TRUE)
	if (isnull(text) || QDELETED(src) || user.incapacitated() || !within_reach(user, src))
		return
	if (!lead_name(text))
		return
	if (!lead_channel)
		to_chat(user, SPAN_NOTICE("\The [src] no longer marks a channel."))
		return
	to_chat(user, SPAN_NOTICE("\The [src] marks the channel [lead_channel]. [lead_pair_text()]"))

/// Returns whether this mark's channel has its two marks and a way in, in words.
/obj/structure/proc/lead_pair_text()
	var/datum/leading_line/L = leading_line_named(lead_channel, z)
	if (L)
		return "It stands in line with another mark, [get_dist(L.front, L.rear)] tiles off."
	return leading_line_problem(lead_channel, z)

/// Tells user which channel this mark leads into, if it is close enough to read.
/obj/structure/proc/lead_examine(mob/user)
	if (lead_channel)
		to_chat(user, SPAN_NOTICE("It marks the channel [lead_channel]. [lead_pair_text()]"))

// ---- The marks -------------------------------------------------------------------

/obj/structure/leading_mark
	name = "daymark"
	desc = "A tall post with a whitewashed board, set up on a shore for ships to steer by."
	icon = 'icons/obj/leading_marks.dmi'
	icon_state = "daymark"
	density = TRUE
	anchored = TRUE
	not_disassemblable = FALSE

/obj/structure/leading_mark/lead_reach()
	return sea_night() ? LEAD_UNLIT_NIGHT : 45

/obj/structure/leading_mark/lead_reach_most()
	return 45

/obj/structure/leading_mark/after_load()
	..()
	lead_register()

/obj/structure/leading_mark/on_runtime_spawn()
	..()
	lead_register()

/obj/structure/leading_mark/Destroy()
	LAZYREMOVE(leading_marks, src)
	return ..()

/obj/structure/leading_mark/examine(mob/user)
	..()
	lead_examine(user)

/obj/structure/leading_mark/attack_hand(mob/user)
	if (istype(user, /mob/living/human))
		lead_ask(user)
		return
	return ..()

/obj/structure/leading_mark/radio
	name = "leading radio beacon"
	desc = "A short mast sending one note without end. A ship with a radio direction finder can follow it in when nothing can be seen."
	icon_state = "radio_off"
	flammable = FALSE
	powerneeded = 5
	var/tmp/powered_until = 0
	var/tmp/power_ok = FALSE

/// Returns TRUE when the beacon has power, asking its cable at most once a second.
/obj/structure/leading_mark/radio/proc/beacon_powered()
	if (world.time < powered_until)
		return power_ok
	powered_until = world.time + 10
	var/was = power_ok
	power_ok = draw_cable_power() ? TRUE : FALSE
	if (was != power_ok)
		update_icon()
	return power_ok

/obj/structure/leading_mark/radio/update_icon()
	icon_state = power_ok ? "radio" : "radio_off"

/obj/structure/leading_mark/radio/lead_by_radio()
	return TRUE

/obj/structure/leading_mark/radio/lead_reach()
	return beacon_powered() ? 150 : 0

/obj/structure/leading_mark/radio/lead_reach_most()
	return 150

/obj/structure/leading_mark/radio/examine(mob/user)
	..()
	to_chat(user, beacon_powered() ? "Its lamp is lit: it is sending." : "It is dark: wire it to a powered cable to send.")

// A cairn and a lighthouse are marks too, once somebody names their channel.

/obj/structure/religious/cairn/lead_reach()
	return sea_night() ? LEAD_UNLIT_NIGHT : 30

/obj/structure/religious/cairn/lead_reach_most()
	return 30

/obj/structure/religious/cairn/after_load()
	..()
	lead_register()

/obj/structure/religious/cairn/on_runtime_spawn()
	..()
	lead_register()

/obj/structure/religious/cairn/Destroy()
	LAZYREMOVE(leading_marks, src)
	return ..()

/obj/structure/religious/cairn/examine(mob/user)
	..()
	lead_examine(user)

/obj/structure/religious/cairn/verb/name_channel()
	set name = "Name a Channel"
	set category = null
	set src in oview(1)
	lead_ask(usr)

/obj/structure/lighthouse_beacon/lead_reach()
	if (lit && sea_night())
		return light_reach
	return sea_night() ? LEAD_UNLIT_NIGHT : 45

/obj/structure/lighthouse_beacon/lead_reach_most()
	return max(45, light_reach)

/obj/structure/lighthouse_beacon/verb/name_channel()
	set name = "Name a Channel"
	set category = null
	set src in oview(1)
	lead_ask(usr)

// ---- Reading a line -----------------------------------------------------------------

/// Two marks in line and the way out over the water from them.
/datum/leading_line
	var/name = null
	var/obj/structure/front = null // holder
	var/obj/structure/rear = null  // holder
	var/east = 0                   // One tile along the line out to sea.
	var/north = 0

/// Returns the bearing in whole degrees a ship steers to come in along the line.
/datum/leading_line/proc/way_in()
	return orbit_heading_normal(round(90 - arctan(-east, -north), 1))

/// Returns the turf tiles out to sea from the front mark, or null off the map.
/datum/leading_line/proc/out(tiles)
	var/turf/F = get_turf(front)
	var/x = F.x + round(east * tiles, 1)
	var/y = F.y + round(north * tiles, 1)
	if (x < 1 || y < 1 || x > world.maxx || y > world.maxy)
		return null
	return locate(x, y, F.z)

/// Returns how many tiles of open water lie before mark A on the side away from B, looking past LEAD_SHORE tiles of shore.
/proc/leading_water_before(turf/A, turf/B)
	. = 0
	var/length = sqrt((A.x - B.x) ** 2 + (A.y - B.y) ** 2)
	var/east = (A.x - B.x) / length
	var/north = (A.y - B.y) / length
	for (var/i = 1 to LEAD_SHORE + LEAD_WATER)
		var/turf/T = locate(A.x + round(east * i, 1), A.y + round(north * i, 1), A.z)
		if (T && is_open_water(T))
			.++
			if (. >= LEAD_WATER)
				return
		else if (. || i > LEAD_SHORE)
			return

/// Returns the marks of the channel called channel on level z.
/proc/leading_marks_of(channel, z)
	. = list()
	if (!channel)
		return
	for (var/obj/structure/M in leading_marks)
		if (M.z == z && isturf(M.loc) && lowertext(M.lead_channel) == lowertext(channel))
			. += M

/// Returns why the marks called channel on level z make no line, or null when they do.
/proc/leading_line_problem(channel, z)
	var/list/marks = leading_marks_of(channel, z)
	if (marks.len < 2)
		return "It needs a second mark of the same name behind or before it."
	if (marks.len > 2)
		return "[marks.len] marks carry that name: a channel has only two."
	var/apart = get_dist(marks[1], marks[2])
	if (apart < LEAD_MIN_APART)
		return "The two marks stand too close together to point anywhere: set them [LEAD_MIN_APART] tiles apart or more."
	if (apart > LEAD_MAX_APART)
		return "The two marks stand more than [LEAD_MAX_APART] tiles apart."
	var/before_first = leading_water_before(get_turf(marks[1]), get_turf(marks[2]))
	var/before_second = leading_water_before(get_turf(marks[2]), get_turf(marks[1]))
	if (!before_first && !before_second)
		return "There is no open water on the line through the two marks."
	// Both are looked for from the water, so the back one must show well past the front one.
	var/obj/structure/rear = before_second > before_first ? marks[1] : marks[2]
	var/reach = rear.lead_reach_most()
	if (apart + LEAD_RUN > reach)
		return "The back mark cannot be made out from the water, as it shows [reach] tiles off at most: set the two within [reach - LEAD_RUN] tiles of each other, or make the back one a mark that shows farther."
	return null

/// Returns the leading line of the channel called channel on level z, or null when its marks make none.
/proc/leading_line_named(channel, z)
	if (leading_line_problem(channel, z))
		return null
	var/list/marks = leading_marks_of(channel, z)
	var/obj/structure/A = marks[1]
	var/obj/structure/B = marks[2]
	if (leading_water_before(get_turf(B), get_turf(A)) > leading_water_before(get_turf(A), get_turf(B)))
		A = marks[2]
		B = marks[1]
	var/datum/leading_line/L = new
	L.name = A.lead_channel
	L.front = A
	L.rear = B
	var/length = sqrt((A.x - B.x) ** 2 + (A.y - B.y) ** 2)
	L.east = (A.x - B.x) / length
	L.north = (A.y - B.y) / length
	return L

/// Returns every leading line on level z.
/proc/leading_lines_on(z)
	. = list()
	var/list/names = list()
	for (var/obj/structure/M in leading_marks)
		if (M.z != z || (lowertext(M.lead_channel) in names))
			continue
		names += lowertext(M.lead_channel)
		var/datum/leading_line/L = leading_line_named(M.lead_channel, z)
		if (L)
			. += L

/// Returns TRUE when mark M is made out from turf T, aloft being the extra tiles a lookout up a mast sees and finder whether a radio direction finder is aboard.
/proc/leading_mark_shows(obj/structure/M, turf/T, aloft = 0, finder = FALSE)
	if (QDELETED(M) || !T || M.z != T.z)
		return FALSE
	var/reach = M.lead_reach()
	if (!reach)
		return FALSE
	if (M.lead_by_radio())
		return finder && get_dist(T, M) <= reach
	reach = max(min(reach, LEAD_UNLIT_NIGHT), reach - max(sea_murk_at(T), sea_murk_at(get_turf(M)))) + aloft
	return get_dist(T, M) <= reach

#undef LEAD_MIN_APART
#undef LEAD_RUN
#undef LEAD_MAX_APART
#undef LEAD_SHORE
#undef LEAD_WATER
#undef LEAD_UNLIT_NIGHT
#undef LEAD_NAME_LENGTH
