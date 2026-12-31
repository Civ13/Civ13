// A built hull on a free course (code/modules/naval/hull_course.dm): the
// rudder turns her course only with way on her, she runs along it by pixels
// ahead and to the side with her facing kept, comes about a quarter past 45
// degrees, hops along it unwatched, is drawn turned by a third of the
// leftover angle, and saves her course.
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

/obj/structure/probe_gun
	name = "probe gun"
	anchored = TRUE
// Writes down the glide it had when it was moved: the engine draws a move at
// the glide a thing has at that moment.
/obj/structure/probe_glide_spy
	var/moved_at_glide = -1

/obj/structure/probe_glide_spy/forceMove(atom/destination)
	. = ..()
	moved_at_glide = glide_size

/obj/structure/probe_rock
	name = "probe rock"
	anchored = TRUE
	density = TRUE

// A plank laid the way a player lays one, with its first update already run.
/proc/hull_lay(x, y)
	var/turf/T = locate(x, y, 2)
	var/obj/covers/repairedfloor/ship/C = new(T)
	C.updateturf()
	return C

/proc/hull_planks(turf/T)
	. = 0
	for (var/obj/covers/C in T)
		if (C.loc == T)
			.++

/proc/course_turned(atom/movable/A)
	var/matrix/M = A.transform
	return M.b != 0 || M.d != 0

// As if she had the drives for full ahead.
/datum/craft/max_speed()
	return VESSEL_SPEED_FULL

/proc/course_hull(x0, y0, heading)
	for (var/x = x0, x <= x0 + 2, x++)
		hull_lay(x, y0)
		hull_lay(x, y0 + 1)
	var/obj/structure/hull_tiller/T = new(locate(x0, y0, 2))
	var/problem = T.commission("Course", heading)
	naval_check(isnull(problem) && T.craft, "a three by two hull is commissioned bow [dir2text(heading)] ([problem])")
	return T

// A manned bench of oars that never tires, for going astern.
/datum/craft_drive/probe_oars
	kind = "oars"

/datum/craft_drive/probe_oars/ready()
	return TRUE

/datum/craft_drive/probe_oars/push()
	return 100

// The probe says when a passage's hull is driven by sails alone.
var/passage_probe_sails = FALSE
/datum/sea_passage/sails_only()
	return passage_probe_sails

/proc/course_turn_for(datum/craft/P, seconds)
	P.course_last = world.time - seconds * 10
	return P.course_update()

/proc/naval_checks()
	naval_fixture()
	for (var/x = 22, x <= 68, x++)
		for (var/y = 4, y <= 56, y++)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(/turf/floor/beach/water)

	var/obj/structure/hull_tiller/skiff = course_hull(40, 30, EAST)
	var/datum/craft/P = skiff.craft
	naval_check(P.course_free() && P.course_angle() == 90 && isnull(P.course), "a sea hull can sail a free course; square she lies on her facing")
	naval_check(hull_rudder_value("Hard to port") == -2 && hull_rudder_value("Port rudder") == -1 && hull_rudder_value("Rudder amidships") == 0 && hull_rudder_value("Starboard rudder") == 1 && hull_rudder_value("Hard to starboard") == 2, "the helm's rudder orders map port to starboard")

	// ---- The rudder needs way ----
	P.set_rudder(2)
	naval_check(!course_turn_for(P, 3) && isnull(P.course), "at anchor the rudder does nothing")
	P.set_anchor(FALSE)
	naval_check(!course_turn_for(P, 3) && isnull(P.course), "stopped, the rudder does nothing")
	hull_probe_watched = TRUE
	P.set_speed(VESSEL_SPEED_FULL)
	var/full = P.speed
	var/rate = P.course_turn_rate(2)
	naval_check(full > 0 && rate > 0 && P.course_turn_rate(1) == rate / 2, "under way she answers, half as fast with the rudder half over ([rate] deg/s at telegraph [full])")
	P.speed = VESSEL_SPEED_SLOW
	var/slow_rate = P.course_turn_rate(2)
	P.speed = full
	naval_check(slow_rate < rate || full == VESSEL_SPEED_SLOW, "slower, she turns slower ([slow_rate])")
	var/seconds = 27 / rate
	course_turn_for(P, seconds)
	naval_check(P.course == 117 && P.body.heading() == EAST, "hard to starboard swings her course to 117 with her bow still east ([P.course])")
	naval_check(P.course_crossing_ok(EAST) && P.course_crossing_ok(SOUTH) && !P.course_crossing_ok(NORTH) && !P.course_crossing_ok(WEST), "she may cross ahead and to starboard (south), not north or astern")
	var/list/split = P.course_split(10)
	naval_check(split[1] > 8 && split[1] < 9 && split[2] < -4 && split[2] > -5, "her pixels run along 117 degrees ([split[1]], [split[2]])")
	P.set_rudder(0)

	// ---- By pixels, ahead and to the side ----
	var/start_x = skiff.x
	var/start_y = skiff.y
	var/obj/covers/plank = locate(/obj/covers) in locate(42, 31, 2)
	var/obj/structure/railing/built/gunwale/rail = new(locate(42, 31, 2))
	rail.dir = NORTH
	var/obj/item/cargo = new(locate(42, 31, 2))
	var/matrix/cargo_size = matrix()
	cargo_size.Scale(2)
	cargo.transform = cargo_size
	var/mob/living/human/naval_probe/sailor = new(locate(42, 31, 2))
	P.offset_tick()
	var/datum/vehicle_offset/hull/O = P.offset_mover
	naval_check(O && P.course_tilt == 9 && plank.pixel_x && course_turned(plank), "she is drawn turned a third of 27 degrees, floors and all ([P.course_tilt])")
	var/matrix/PM = plank.transform
	var/plank_scale = sqrt(PM.a * PM.a + PM.d * PM.d)
	naval_check(abs(plank_scale - VEHICLE_TILT_SEAM_SCALE) < 0.001, "turned floors are drawn a touch larger so the seams overlap ([plank_scale])")
	naval_check(course_turned(rail), "her gunwale turns with the floor, so her rails meet at the corners")
	var/matrix/CM = cargo.transform
	naval_check(course_turned(cargo) && abs(sqrt(CM.a * CM.a + CM.d * CM.d) - 2) < 0.001, "things on deck turn with her and keep their own size")
	naval_check(vehicle_deck_lean(sailor) == P.course_tilt && course_turned(sailor), "a sailor on her deck leans with it ([vehicle_deck_lean(sailor)])")
	for (var/i = 1 to 160)
		P.offset_tick()
		if (P.turning_to || (skiff.x - start_x >= 4 && start_y - skiff.y >= 1))
			break
	// Put down, laid, dragged and sat down while she is under way: square on her deck, not beside it.
	for (var/i = 1 to 40)
		if (O.ox && O.oy)
			break
		P.offset_tick()
	var/turf/amid = plank.loc
	var/obj/item/dropped_tool = new(amid)
	var/obj/covers/new_plank = hull_lay(amid.x, amid.y)
	var/mob/living/human/naval_probe/dozer = new(amid)
	P.offset_tick()
	naval_check((O.ox || O.oy) && dropped_tool.step_x == plank.step_x && dropped_tool.step_y == plank.step_y, "a tool put down under way lies square on her deck ([dropped_tool.step_x],[dropped_tool.step_y] on [plank.step_x],[plank.step_y])")
	naval_check(new_plank.step_x == plank.step_x && new_plank.step_y == plank.step_y, "a plank laid under way lies square with the others ([new_plank.step_x],[new_plank.step_y])")
	naval_check(dozer.step_x == plank.step_x && dozer.step_y == plank.step_y, "someone set down on her deck under way stands square on it ([dozer.step_x],[dozer.step_y])")
	naval_check(skiff.x > start_x && skiff.y < start_y && P.body.heading() == EAST, "she runs east and south along her course, bow east ([skiff.x - start_x] east, [start_y - skiff.y] south)")
	naval_check((skiff.x - start_x) >= 2 * (start_y - skiff.y), "mostly ahead, as 117 degrees runs")
	P.offset_square()
	naval_check(!plank.pixel_x && !plank.pixel_y && !course_turned(plank) && !P.course_tilt && P.course == 117, "squared, she is drawn square and keeps her course")
	naval_check(!course_turned(rail) && !rail.pixel_x && !rail.pixel_y, "squared, her gunwale is drawn square again")
	CM = cargo.transform
	naval_check(!course_turned(cargo) && CM.a == 2 && CM.e == 2 && !cargo.pixel_x && !cargo.pixel_y, "squared, things on deck go back to how they were drawn")
	naval_check(!vehicle_deck_lean(sailor) && !course_turned(sailor), "squared, the sailor stands square again")
	naval_check(!dropped_tool.step_x && !dropped_tool.step_y && !new_plank.step_x && !new_plank.step_y, "squared, what came aboard under way is square too")
	qdel(rail)
	qdel(cargo)
	qdel(sailor)
	qdel(dropped_tool)
	qdel(new_plank)
	qdel(dozer)

	// ---- Past 45 degrees she comes about ----
	P.set_rudder(2)
	course_turn_for(P, 30 / rate)
	naval_check(P.course == 135 && P.turning_to == SOUTH, "past 45 degrees off her bow the course holds at 135 and she comes about to the south ([P.course], [P.turning_to])")
	P.finish_turn()
	naval_check(P.body.heading() == SOUTH && P.course == 135, "about, her bow is south and her course still 135")
	P.course_draw_now()
	naval_check(P.course_swing_until > world.time && !P.course_tilt, "while she swings about, no course tilt is drawn over the swing ([P.course_swing_until - world.time] ds left, tilt [P.course_tilt])")
	naval_check(P.course_crossing_ok(SOUTH) && P.course_crossing_ok(EAST) && !P.course_crossing_ok(WEST), "now she crosses ahead (south) and to port (east)")

	// ---- Steering to a course ----
	P.steer_course(180)
	naval_check(P.course_rudder_now() == 2 && P.rudder_text() == "coming round", "Head south puts the rudder hard over towards it")
	course_turn_for(P, 60 / rate)
	naval_check(isnull(P.steer_to) && !P.rudder && isnull(P.course) && P.course_angle() == 180, "on her new course the rudder comes amidships and she lies square ([P.course_angle()])")

	// ---- Unwatched hops follow the course ----
	P.course = 150
	P.course_track_x = 0
	P.course_track_y = 0
	var/south = 0
	var/east = 0
	for (var/i = 1 to 20)
		var/way = P.course_hop_dir()
		if (way == SOUTH)
			south++
		else if (way == EAST)
			east++
		P.course_hop_taken(way)
	naval_check(south + east == 20 && east >= 7 && east <= 8 && south >= 12 && south <= 13, "unwatched hops at 150 degrees go about 13 south to 7 east ([south] south, [east] east)")
	naval_check(abs(P.course_track_x) < 1 && abs(P.course_track_y) < 1, "her track never runs a tile off her course")
	hull_probe_watched = FALSE
	P.course_track_x = 0
	P.course_track_y = 0
	start_x = skiff.x
	start_y = skiff.y
	for (var/i = 1 to 6)
		P.sail_hop()
	naval_check(start_y - skiff.y >= 4 && skiff.x - start_x >= 2 && P.body.heading() == SOUTH, "unwatched, six hops carry her south and east, bow south ([start_y - skiff.y] south, [skiff.x - start_x] east)")

	// ---- Saved ----
	P.rudder = -1
	skiff.before_save()
	var/list/state = json_decode(skiff.hull_state)
	naval_check(state["course"] == 150 && state["rudder"] == -1, "her course and rudder are saved")
	P.course_restore(90, 5, null)
	naval_check(P.course == 135 && P.rudder == 2, "a saved course past 45 degrees off her bow comes back held at 45, the rudder within bounds ([P.course])")

	// ---- Ctrl+click from the tiller: steer for a spot ----
	P.course_square()
	P.set_anchor(FALSE)
	P.set_speed(VESSEL_SPEED_FULL)
	var/turf/helm_at = get_turf(skiff)
	var/mob/living/human/naval_probe/helmsman = new(locate(helm_at.x + 1, helm_at.y, 2))
	var/turf/amidships = P.centre()
	var/turf/spot = locate(amidships.x + 10, amidships.y + 10, 2)
	naval_check(steer_spot_tiller_near(helmsman) == skiff, "the helmsman next to the tiller is at her helm")
	var/turf/deck_spot = null
	for (var/turf/D in range(2, helm_at))
		if (D != helm_at && craft_at(D) == P)
			deck_spot = D
			break
	naval_check(deck_spot && !skiff.steer_for_spot(helmsman, deck_spot), "a spot on her own deck is walked to, not steered for")
	naval_check(skiff.steer_for_spot(helmsman, spot) && P.steer_spot == spot && abs(P.steer_to - 45) <= 1, "Ctrl+click on open water steers her for the spot, round to bearing 45 ([P.steer_to])")
	P.set_rudder(1)
	naval_check(isnull(P.steer_spot) && isnull(P.steer_to) && P.rudder == 1, "a rudder order takes the steering back")
	skiff.steer_for_spot(helmsman, spot)
	naval_check(P.passage && P.passage.points.len == 1 && P.passage.points[1] == spot && P.passage.helmsman == helmsman, "over open water the passage is one straight leg")
	P.passage.finish(null)
	P.steer_spot = locate(amidships.x + 1, amidships.y + 2, 2)
	naval_check(!P.steer_spot_update() && isnull(P.steer_spot) && isnull(P.steer_to), "she stops steering for the spot when she comes up on it")
	P.set_anchor(TRUE)
	naval_check(skiff.steer_for_spot(helmsman, spot) && isnull(P.steer_spot), "at anchor the helm refuses to steer for a spot")
	qdel(helmsman)

	// ---- Going astern (hull_astern.dm) ----
	P.set_anchor(FALSE)
	P.course_square()
	naval_check(!P.go_astern() && findtext(P.last_refusal, "only sails") && !P.astern, "with no oars or engine she cannot go astern ([P.last_refusal])")
	var/datum/craft_drive/probe_oars/oars = new
	P.add_drive(oars)
	var/bow = P.body.heading()
	naval_check(P.go_astern() && P.astern && P.speed == VESSEL_SPEED_SLOW, "manned oars back her at slow ahead's pace ([P.speed])")
	naval_check(P.course_hop_dir() == OPPOSITE_DIR(bow) && P.course_crossing_ok(OPPOSITE_DIR(bow)) && !P.course_crossing_ok(bow), "astern she moves stern first, never ahead")
	P.set_speed(VESSEL_SPEED_FULL)
	naval_check(P.speed == VESSEL_SPEED_SLOW && P.astern, "astern she makes no more than slow ahead's pace")
	var/before_astern = P.course_angle()
	P.set_rudder(2)
	course_turn_for(P, 2)
	naval_check(isnum(P.course) && orbit_heading_delta(before_astern, P.course) < 0, "astern, starboard rudder brings her bow round to port ([before_astern] to [P.course])")
	var/list/back = P.course_split(10)
	naval_check(abs(back[1] + 10 * sin(P.course)) < 0.01 && abs(back[2] + 10 * cos(P.course)) < 0.01, "her pixels run back along her course")
	P.set_speed(VESSEL_SPEED_STOP)
	naval_check(!P.astern, "all stop ends going astern")
	P.go_astern()
	P.remove_drive(oars)
	P.sail_trim()
	naval_check(!P.astern && P.speed == VESSEL_SPEED_STOP, "losing her last oars she loses sternway")
	qdel(oars)
	P.course_square()
	P.set_anchor(TRUE)

	// ---- Passages (sea_passage.dm) ----
	P.set_anchor(FALSE)
	var/turf/from = P.centre()
	for (var/y = from.y - 6, y <= from.y + 6, y++)
		new /obj/structure/probe_rock(locate(from.x + 6, y, 2))
	var/turf/behind = locate(from.x + 12, from.y, 2)
	var/datum/sea_passage/route = sea_passage_start(P, null, null, behind)
	var/legs_fit = route && route.points.len >= 2
	if (route)
		var/list/cache = list()
		var/turf/at = from
		cache[at] = TRUE
		for (var/turf/T in route.points)
			if (!route.line_fits(at, T, cache))
				legs_fit = FALSE
			at = T
	naval_check(legs_fit && P.passage == route && P.steer_spot == route.points[1], "a reef in the way: the passage goes round it in clear legs ([route ? route.points.len : 0] legs)")
	var/turf/first = route ? route.points[1] : null
	route.points.Insert(1, locate(from.x + 1, from.y, 2))
	route.update()
	naval_check(route.points[1] == first && P.steer_spot == first, "within two tiles of a turning point the helm steers for the next")
	// Held on the line (sea_passage.dm): set off it, she steers back to it, not straight for the turning point.
	route.leg_from = from
	route.points = list(locate(from.x, from.y + 20, 2))
	route.goal_points = route.points.Copy()
	naval_check(route.course_to_make(from.x, from.y + 5) == 0 && route.course_to_make(from.x + 2, from.y + 5) > 330 && route.course_to_make(from.x - 2, from.y + 5) < 30, "off the line to one side she steers back to it ([route.course_to_make(from.x + 2, from.y + 5)], [route.course_to_make(from.x - 2, from.y + 5)])")
	var/list/place = route.leg_place(from.x + 2, from.y + 5)
	naval_check(abs(place[1] - 5) < 0.01 && abs(place[2] - 2) < 0.01 && abs(place[3] - 20) < 0.01, "she is told five tiles along it and two to starboard ([json_encode(place)])")
	naval_check(!route.run_past(locate(from.x, from.y + 19, 2)) && route.run_past(locate(from.x + 3, from.y + 21, 2)), "past the end of a leg counts as run past")
	P.set_speed(VESSEL_SPEED_FULL)
	route.points = list(locate(from.x + 5, from.y, 2))
	route.goal_points = route.points.Copy()
	route.goals = route.points.Copy()
	route.update()
	naval_check(P.speed == VESSEL_SPEED_SLOW && route.eased, "near the end she eases to slow ahead")
	route.points[1] = from
	route.goal_points[1] = from
	route.anchor_at_end = TRUE
	route.update()
	naval_check(P.speed == VESSEL_SPEED_STOP && P.anchored && !P.passage && QDELETED(route), "at the end she stops and drops anchor when asked")
	P.set_anchor(FALSE)
	route = sea_passage_start(P, null, null, behind)
	P.set_rudder(1)
	naval_check(!P.passage && QDELETED(route) && isnull(P.steer_spot), "a rudder order ends the passage")
	P.set_rudder(0)
	var/wind_before = map.winddirection
	map.winddirection = "East"
	passage_probe_sails = TRUE
	var/turf/upwind = locate(from.x - 20, from.y, 2)
	var/datum/sea_passage/beat = new
	beat.craft = P
	beat.clearance = 1
	var/list/tacks = beat.plot(from, locate(from.x + 4, from.y + 20, 2))
	var/list/upwind_tacks = null
	map.winddirection = "West"
	upwind_tacks = beat.plot(from, upwind)
	var/zigzag = upwind_tacks && upwind_tacks.len >= 3
	if (upwind_tacks)
		var/turf/at = from
		for (var/turf/T in upwind_tacks)
			if (T != upwind_tacks[upwind_tacks.len] && abs(orbit_heading_delta(270, steer_spot_bearing(at, T))) < SAIL_NO_GO_ANGLE)
				zigzag = FALSE
			at = T
	naval_check(tacks && tacks.len == 1, "under sail with the wind across her, the passage is one leg ([tacks ? tacks.len : 0])")
	// What the helm reckons (course_reckoning.dm), the wind out of the west.
	var/list/paces = P.course_paces(list(0, 90, 270))
	naval_check(paces[1] > 0 && paces[1] == paces[2], "with no sail set the wind makes no odds to her pace ([json_encode(paces)])")
	naval_check(isnull(P.course_wind_ring()), "and there is no best heading to show")
	naval_check(zigzag && upwind_tacks[upwind_tacks.len] == upwind, "bound upwind under sail alone, the passage tacks across the wind ([upwind_tacks ? upwind_tacks.len : 0] legs)")
	beat.craft = null
	qdel(beat)
	passage_probe_sails = FALSE
	map.winddirection = wind_before
	for (var/obj/structure/probe_rock/R in world)
		qdel(R)
	P.set_anchor(TRUE)
	naval_check(!P.passage, "dropping anchor ends any passage")

	// ---- Orders from outside the course ----
	P.order_turn(WEST)
	naval_check(isnull(P.course) && !P.rudder, "a quarter turn ordered by an agent or sea event squares her course")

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
