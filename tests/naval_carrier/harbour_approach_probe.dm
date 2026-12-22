// Leading marks and coming in by them (code/modules/naval/leading_marks.dm,
// harbour_approach.dm): two marks of one name make a line out to sea, what
// each kind shows by day, at night, in a radio's hearing, and a built hull
// brought in along the line, sent round again off it, stopped without the
// marks, and taken to a berth.
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 60
	maxz = 3
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/naval_research_done = FALSE
/obj/map_metadata/naval_probe/New()
	return
/obj/map_metadata/naval_probe/is_node_done(faction, node_id)
	return naval_research_done
/mob/living/human/naval_probe/New()
	return
var/hull_probe_watched = FALSE
// Nobody has a client here; the probe says when a player is near.
/datum/vehicle_offset/hull/watched()
	return hull_probe_watched
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Rock under everything, sand ashore (x 1-20) and deep sea beyond, sky above.
/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(x <= 20 ? /turf/floor/beach/sand : /turf/floor/beach/water/deep/saltwater)
			var/turf/S = locate(x, y, 3)
			S.ChangeTurf(/turf/sky/building)

/obj/structure/probe_rock
	name = "probe rock"
	anchored = TRUE
	density = TRUE

// A mark the probe says how far to see.
var/probe_reach = 100
/obj/structure/leading_mark/probe/lead_reach()
	return probe_reach

/proc/hull_lay(x, y)
	var/obj/covers/repairedfloor/ship/C = new(locate(x, y, 2))
	C.updateturf()

// As if she had the drives for full ahead.
/datum/craft/max_speed()
	return VESSEL_SPEED_FULL
var/passage_probe_sails = FALSE
/datum/sea_passage/sails_only()
	return passage_probe_sails

// Sails her by pixels until the passage ends or ticks run out. Returns the farthest she lay off the channel after she was on it.
/proc/approach_sail(datum/craft/P, ticks)
	. = 0
	var/datum/sea_passage/route = P.passage
	for (var/i = 1 to ticks)
		if (QDELETED(route) || P.passage != route)
			return
		P.course_last = world.time - P.offset_period()
		P.course_update()
		P.offset_tick()
		if (P.turning_to)
			P.finish_turn()
		if (!QDELETED(route) && route.channel_held)
			var/turf/at = route.start_turf()
			. = max(., abs(at.y - 30))

/proc/naval_checks()
	naval_fixture()
	for (var/x = 22, x <= 68, x++)
		for (var/y = 4, y <= 56, y++)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(/turf/floor/beach/water)
	time_of_day = "Midday"

	// ---- Two marks make a line ----
	var/obj/structure/leading_mark/probe/front = new(locate(18, 30, 2))
	var/obj/structure/leading_mark/probe/rear = new(locate(10, 30, 2))
	naval_check(!length(leading_marks) && !leading_lines_on(2).len, "marks without a name lead nowhere")
	front.lead_name("<b>Sable</b> Sound")
	naval_check(front.lead_channel == "Sable Sound" && leading_line_problem("sable sound", 2) == "It needs a second mark of the same name behind or before it.", "one mark is no channel ([front.lead_channel])")
	rear.lead_name("sable sound")
	var/datum/leading_line/L = leading_line_named("Sable Sound", 2)
	naval_check(L && L.front == front && L.rear == rear && L.way_in() == 270 && L.out(4) == locate(22, 30, 2), "two are, the one nearer the water in front, the way in due west ([L ? L.way_in() : leading_line_problem("Sable Sound", 2)])")
	var/obj/structure/leading_mark/probe/third = new(locate(15, 40, 2))
	third.lead_name("Sable Sound")
	naval_check(findtext(leading_line_problem("Sable Sound", 2), "only two"), "a third of the name spoils it")
	third.lead_name("Inland")
	var/obj/structure/leading_mark/probe/fourth = new(locate(15, 42, 2))
	fourth.lead_name("Inland")
	naval_check(findtext(leading_line_problem("Inland", 2), "too close"), "marks side by side point nowhere")
	fourth.forceMove(locate(15, 50, 2))
	naval_check(findtext(leading_line_problem("Inland", 2), "no open water"), "nor does a line that never meets the sea")
	naval_check(leading_lines_on(2).len == 1, "so the sea has the one channel")
	qdel(third)
	qdel(fourth)
	naval_check(length(leading_marks) == 2, "a mark taken down leaves the list")

	// ---- What each kind of mark shows ----
	var/obj/structure/religious/cairn/cairn = new(locate(5, 30, 2))
	var/obj/structure/leading_mark/daymark = new(locate(5, 31, 2))
	var/obj/structure/lighthouse_beacon/beacon = new(locate(5, 32, 2))
	var/obj/structure/leading_mark/radio/sender = new(locate(5, 33, 2))
	naval_check(cairn.lead_reach() < daymark.lead_reach() && daymark.lead_reach() == beacon.lead_reach(), "by day a daymark is seen farther than a cairn ([cairn.lead_reach()], [daymark.lead_reach()])")
	time_of_day = "Night"
	beacon.lit = TRUE
	naval_check(cairn.lead_reach() == daymark.lead_reach() && daymark.lead_reach() < 10 && beacon.lead_reach() == beacon.light_reach, "at night only the lit beacon shows from afar ([daymark.lead_reach()], [beacon.lead_reach()])")
	time_of_day = "Midday"
	naval_check(!sender.lead_reach(), "a radio beacon without power sends nothing")
	sender.power_ok = TRUE
	sender.powered_until = world.time + 100
	var/turf/far = locate(65, 33, 2)
	naval_check(!leading_mark_shows(sender, far) && leading_mark_shows(sender, far, 0, TRUE), "with power it is heard, by a ship with a direction finder")
	naval_check(!leading_mark_shows(daymark, far) && leading_mark_shows(daymark, far, 20), "a hand up the mast makes out a daymark farther off")
	naval_check(!sea_direction_finder_on(list(far)), "no finder lies there")
	new /obj/item/navigation_instrument/direction_finder(far)
	naval_check(sea_direction_finder_on(list(far)), "now one does")

	// ---- A hull and the channel ----
	for (var/x = 50, x <= 52, x++)
		hull_lay(x, 40)
		hull_lay(x, 41)
	var/obj/structure/hull_tiller/tiller = new(locate(50, 40, 2))
	naval_check(isnull(tiller.commission("Course", EAST)), "a three by two hull is commissioned")
	var/datum/craft/P = tiller.craft
	var/mob/living/human/naval_probe/ann = new(locate(51, 40, 2))
	hull_probe_watched = TRUE
	var/list/found = P.channels()
	var/list/F = found.len == 1 ? found[1] : list()
	var/turf/start = F["start"]
	var/turf/end = F["end"]
	naval_check(start && end && start.y == 30 && end.y == 30 && end.x > 21 && end.x < 26 && start.x > 50 && !F["why"] && F["seen"], "she can lie the channel from its seaward end to near the shore ([start?.x] to [end?.x], [F["why"]])")
	var/datum/mfd/view = new
	var/list/R = tiller.mfd_reading("CHART", ann, null)
	var/list/shown = length(R["channels"]) ? R["channels"][1] : list()
	naval_check(shown["name"] == F["name"] && shown["steer"] == 270 && ("Come in by [F["name"]]" in R["controls"]), "CHART shows it and has its key ([json_encode(shown)])")
	naval_check(tiller.mfd_order("CHART", "control", "Come in by [F["name"]]", ann, view) == "Weigh anchor before steering for a spot.", "at anchor the helm's refusal stands")
	P.set_anchor(FALSE)
	P.set_speed(VESSEL_SPEED_FULL)
	naval_check(isnull(tiller.mfd_order("CHART", "control", "Come in by [F["name"]]", ann, view)) && P.passage && P.passage.channel && P.passage.goals.len == 2, "the key sends her to the seaward end first")
	R = tiller.mfd_reading("CHART", ann, null)
	var/list/line = R["line"]
	naval_check(line && line["channel"] && !("Only stop at the end" in R["controls"]) && ("Leave the line" in R["controls"]), "CHART names the channel over the line, and the end is not hers to choose")
	var/datum/sea_passage/route = P.passage
	var/off = approach_sail(P, 6000)
	var/turf/now = P.body.origin()
	naval_check(QDELETED(route) && !P.passage && P.anchored && P.speed == VESSEL_SPEED_STOP, "she comes in, stops and anchors ([P.passage ? "still under way at [now.x],[now.y], [P.passage.points.len] legs" : "ended"], speed [P.speed])")
	naval_check(get_dist(locate(tiller.x, tiller.y, 2), end) <= 3 && off <= 3, "at the inner end, never far off the line on her way ([tiller.x],[tiller.y], [off] tiles)")

	// ---- Off the line ----
	P.set_anchor(FALSE)
	P.channels_known = null
	naval_check(isnull(channel_approach(P, null, ann, "Sable Sound")) && P.passage.goals.len == 2, "asked again from inside she goes out for it")
	route = P.passage
	route.goals = list(end)
	route.points = list(end)
	route.goal_points = list(end)
	route.leg_from = start
	P.set_speed(VESSEL_SPEED_FULL)
	P.course = 200
	naval_check(route.channel_watch(locate(start.x - 2, 31, 2)) && !route.channel_held, "crossing the line on the turn she is not on it yet")
	P.course = 265
	naval_check(route.channel_watch(locate(start.x - 2, 31, 2)) && route.channel_running && route.channel_held && P.speed == VESSEL_SPEED_SLOW, "turning in she comes down to slow ahead and is on the line")
	naval_check(route.channel_watch(locate(start.x - 6, 33, 2)) && !route.channel_tries, "a little off it she steers back")
	naval_check(route.channel_watch(locate(start.x - 8, 36, 2)) && route.channel_tries == 1 && route.goals.len == 2 && !route.channel_running, "well off it she goes out to come in again")
	route.goals = list(end)
	route.leg_from = start
	route.points = list(end)
	naval_check(route.channel_watch(locate(start.x - 2, 36, 2)) && route.channel_tries == 1, "not yet on the line near its seaward end, she has room")
	naval_check(route.channel_watch(locate(end.x + 5, 36, 2)) && route.channel_tries == 2, "still off it far in, she goes round again")
	route.goals = list(end)
	route.leg_from = start
	route.points = list(end)
	naval_check(!route.channel_watch(locate(end.x + 5, 36, 2)) && !P.passage && P.anchored, "the third time she stops and anchors")

	// ---- Marks not made out ----
	P.set_anchor(FALSE)
	channel_approach(P, null, ann, "Sable Sound")
	route = P.passage
	route.goals = list(end)
	route.points = list(end)
	route.leg_from = start
	probe_reach = 5
	naval_check(!route.channel_watch(start) && !P.passage && P.anchored, "at the seaward end without the marks in sight she anchors")
	P.set_anchor(FALSE)
	channel_approach(P, null, ann, "Sable Sound")
	route = P.passage
	route.goals = list(end)
	route.points = list(end)
	route.leg_from = start
	route.channel_running = TRUE
	route.channel_seen = world.time
	naval_check(route.channel_watch(start), "lost for a moment she holds on")
	route.channel_seen = world.time - 200
	route.channel_look_at = 0
	naval_check(!route.channel_watch(start) && P.anchored, "lost for good she stops")
	probe_reach = 100

	// ---- Refusals ----
	P.set_anchor(FALSE)
	passage_probe_sails = TRUE
	map.winddirection = "East"
	var/list/with_wind = channels_for(P, null)
	map.winddirection = "West"
	var/list/foul = channels_for(P, null)
	naval_check(!with_wind[1]["why"] && findtext(foul[1]["why"], "wind") && !channel_names(foul).len, "under sail alone she cannot come in against the wind ([with_wind[1]["why"]]; [foul[1]["why"]])")
	passage_probe_sails = FALSE
	for (var/y = 29 to 31)
		new /obj/structure/probe_rock(locate(29, y, 2))
	var/list/blocked = channels_for(P, null)
	naval_check(findtext(blocked[1]["why"], "too short") && findtext(channel_approach(P, null, ann, "Sable Sound"), "too short"), "a rock in the channel shuts it to her ([blocked[1]["why"]])")
	for (var/obj/structure/probe_rock/K in world)
		qdel(K)
	naval_check(channel_approach(P, null, ann, "Nowhere") == "No channel of that name is on the chart.", "a channel nobody marked is not on the chart")

	// ---- A berth at the end ----
	var/obj/structure/berth/quay/post = new(locate(21, 34, 2))
	post.dir = EAST
	naval_check(isnull(channel_approach(P, null, ann, "Sable Sound")), "she is sent in again")
	P.passage.arrive()
	naval_check(!P.passage && P.docking && !P.anchored, "in from the channel she makes for the berth close by ([P.last_refusal])")

/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/naval_probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
