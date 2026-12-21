// Bearings at sea without a compass (code/modules/naval/sea_bearings.dm):
// where the map turns on camera alignment, a hull or frame ship with no
// compass aboard reads bow-up (HELM, chart, tiller status, contact lines and
// the Status tab's wind); a compass on deck or in a pocket aboard brings the
// compass words back; with the rule off nothing changes.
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
// Nobody has a client here: a player is always near.
/datum/vehicle_offset/axis/watched()
	return TRUE
/datum/vehicle_offset/hull/watched()
	return TRUE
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

/obj/structure/vehicleparts/axis/ship/probe
/mob/living/human/naval_probe/agent

// A 2 by 3 ship of frames facing north with a wheel and one rigged mast, her south-west corner at x,y on the sea.
/proc/steer_ship(x, y)
	for (var/dx = 0, dx < 2, dx++)
		for (var/dy = 0, dy < 3, dy++)
			new /obj/structure/vehicleparts/frame/ship(locate(x + dx, y + dy, 2))
	var/obj/structure/vehicleparts/shipwheel/W = new(locate(x + 1, y, 2))
	W.anchored = TRUE
	new /obj/structure/vehicleparts/movement/sail/premade(locate(x, y + 1, 2))
	var/obj/structure/vehicleparts/axis/ship/A = new(locate(x, y, 2))
	var/why = A.assemble(NORTH)
	naval_check(isnull(why), "ship assembled ([why])")
	return A

/proc/steer_sail(obj/structure/vehicleparts/axis/ship/S, ticks)
	for (var/i = 1 to ticks)
		S.movement_processes = 0
		S.steer_last = world.time - world.tick_lag
		S.movementloop()

/proc/steer_px(atom/movable/A)
	return list(A.x * world.icon_size + A.step_x, A.y * world.icon_size + A.step_y)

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

/proc/course_hull(x0, y0, heading)
	for (var/x = x0, x <= x0 + 2, x++)
		hull_lay(x, y0)
		hull_lay(x, y0 + 1)
	var/obj/structure/hull_tiller/T = new(locate(x0, y0, 2))
	var/problem = T.commission("Course", heading)
	naval_check(isnull(problem) && T.craft, "a three by two hull is commissioned bow [dir2text(heading)] ([problem])")
	return T

/proc/naval_checks()
	naval_fixture()
	map.winddirection = "East"
	map.windspeedvar = 1
	for (var/x = 22, x <= 40, x++)
		for (var/y = 4, y <= 20, y++)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(/turf/floor/beach/water/shallowsaltwater)

	// ---- Words for a sailor ----
	naval_check(sea_side_words(0, 0) == "dead ahead" && sea_side_words(0, 45) == "off the starboard bow" && sea_side_words(0, 270) == "on the port beam" && sea_side_words(90, 225) == "on the starboard quarter" && sea_side_words(0, 180) == "astern", "bearings are told against the bow")
	var/list/o = sea_bow_offset(90, 0, 5)
	naval_check(o[1] == -5 && o[2] == 0, "5 north of a ship heading east is 5 to port ([o[1]], [o[2]])")
	o = sea_bow_offset(0, 3, 4)
	naval_check(o[1] == 3 && o[2] == 4, "heading north the offsets stand as they are")
	naval_check(sea_bow_up_word(90, 0) == "west" && sea_bow_up_word(90, 90) == "north", "on a bow-up page what lies to port is drawn west")

	var/obj/structure/hull_tiller/tiller = course_hull(25, 7, EAST)
	var/datum/craft/P = tiller.craft
	var/mob/living/human/naval_probe/sailor = new(locate(26, 8, 2))

	// ---- Rule off: nothing changes ----
	map.camera_alignment = FALSE
	naval_check(!sea_bow_up_rule() && P.heading_known() && ("Head north" in tiller.mfd_helm_controls()), "with the rule off the helm keeps its compass orders")
	var/list/R = tiller.mfd_helm(sailor)
	naval_check(!R["relative"] && R["heading"] == "east" && R["wind_from"] == "east", "and HELM reads her compass heading and the wind's ([R["heading"]], [R["wind_from"]])")
	naval_check(isnull(sea_status_wind(sailor)), "and the Status tab shows the map's wind")
	naval_check(findtext(tiller.status_text(), "bow to the east"), "and her description gives her heading")

	// ---- Rule on, no compass ----
	map.camera_alignment = TRUE
	naval_check(sea_bow_up_rule() && !P.heading_known(), "with the rule on and no compass aboard her heading is unknown")
	naval_check(!("Head north" in tiller.mfd_helm_controls()) && ("Hard to port" in tiller.mfd_helm_controls()), "the helm offers the rudder but no compass headings")
	R = tiller.mfd_helm(sailor)
	naval_check(R["relative"] && R["heading"] == "north" && R["wind_from"] == "north" && R["wind_side"] == "dead ahead", "HELM reads bow-up, the east wind dead ahead of her east-going bow ([R["heading"]], [R["wind_from"]], [R["wind_side"]])")
	naval_check(!findtext(tiller.status_text(), "bow to the"), "her description gives no heading")
	var/list/C = tiller.mfd_chart()
	naval_check(!C["afloat"] || (C["relative"] && C["heading"] == "north"), "the chart page is plotted bow-up ([C["afloat"]], [C["heading"]])")
	var/wind = sea_status_wind(sailor)
	naval_check(wind == "A light breeze dead ahead.", "the Status tab tells the wind against her bow ([wind])")
	var/mob/living/human/naval_probe/swimmer = new(locate(35, 15, 2))
	wind = sea_status_wind(swimmer)
	naval_check(wind == "A light breeze.", "a swimmer at sea is told the wind with no direction ([wind])")
	var/mob/living/human/naval_probe/walker = new(locate(10, 10, 2))
	naval_check(isnull(sea_status_wind(walker)), "ashore the Status tab shows the map's wind")
	var/list/lines = sea_boat_contacts(locate(30, 10, 2), 20, null, 90)
	naval_check(islist(lines), "contact lines take her bow")

	// ---- A compass aboard ----
	var/obj/item/weapon/compass/K = new(locate(27, 7, 2))
	naval_check(P.heading_known() && ("Head north" in tiller.mfd_helm_controls()), "a compass lying on her deck brings back the compass orders")
	R = tiller.mfd_helm(sailor)
	naval_check(!R["relative"] && R["heading"] == "east", "and HELM's compass heading")
	K.forceMove(sailor)
	naval_check(P.heading_known(), "so does one in a sailor's pocket aboard")
	naval_check(isnull(sea_status_wind(sailor)), "and its holder sees the map's wind")
	K.forceMove(locate(10, 10, 2))
	naval_check(!P.heading_known(), "left ashore it tells her nothing")
	var/obj/item/weapon/storage/backpack/pack = new(locate(27, 7, 2))
	K.forceMove(pack)
	naval_check(P.heading_known(), "a compass packed in a bag left on her deck still counts")
	naval_check(sea_heading_known_to(sailor), "and anyone aboard her can tell north")
	K.forceMove(locate(10, 10, 2))
	qdel(pack)

	// ---- Look Around aboard ----
	var/turf/deck = locate(26, 8, 2)
	naval_check(room_exit_direction(NORTH, deck) == "port" && room_exit_direction(EAST, deck) == "forward" && room_exit_direction(WEST, deck) == "aft" && room_exit_direction(SOUTH, deck) == "starboard", "Look Around names her ways out from the bow ([room_exit_direction(NORTH, deck)])")
	var/datum/craft/held = craft_at(deck)
	held.course = 135
	naval_check(room_exit_direction(NORTH, deck) == "port", "on a course off her facing the words still follow her deck ([room_exit_direction(NORTH, deck)])")
	held.course = null
	naval_check(context_room_dir_word(deck, locate(28, 10, 2)) == "forward to port", "the room display points from the bow too ([context_room_dir_word(deck, locate(28, 10, 2))])")
	naval_check(room_exit_direction(NORTH, locate(10, 10, 2)) == "north", "ashore Look Around keeps the compass words")
	K.forceMove(deck)
	naval_check(room_exit_direction(NORTH, deck) == "north", "with a compass aboard so does her deck")
	K.forceMove(locate(10, 10, 2))
	map.camera_alignment = FALSE
	naval_check(room_exit_direction(NORTH, deck) == "north", "with the rule off her deck keeps the compass words")
	map.camera_alignment = TRUE

	// ---- A frame ship going astern still points her bow ----
	var/obj/structure/vehicleparts/axis/ship/FS = steer_ship(50, 20)
	naval_check(!FS.heading_known() && sea_hidden_bow_at(locate(50, 21, 2)) == 0, "a frame ship's hidden bow is her facing ([sea_hidden_bow_at(locate(50, 21, 2))])")
	FS.reverse = TRUE
	naval_check(sea_hidden_bow_at(locate(50, 21, 2)) == 0 && room_exit_direction(NORTH, locate(50, 21, 2)) == "forward", "going astern her bow and Look Around stay the same ([sea_hidden_bow_at(locate(50, 21, 2))])")
	FS.reverse = FALSE

	// ---- The camera that follows the vessel (sea_view.dm) ----
	naval_check(sea_view_key_world_dir(NORTH, NORTH) == NORTH && sea_view_key_world_dir(NORTH, EAST) == EAST && sea_view_key_world_dir(WEST, EAST) == NORTH && sea_view_key_world_dir(EAST, WEST) == NORTH && sea_view_key_world_dir(NORTH, SOUTH) == SOUTH, "movement keys go the way they point on a turned screen")
	var/turf/view_deck = locate(50, 21, 2)
	naval_check(sea_vessel_at(view_deck) == FS && sea_vessel_facing(FS) == NORTH && isnull(sea_vessel_at(locate(60, 40, 2))), "the vessel under a deck tile is found, and none on open water")
	var/datum/sea_view/V = new
	naval_check(V.camera_up(view_deck) == 0, "aboard, the screen shows her bow up by default")
	V.turn_view(view_deck, 1)
	naval_check(V.picked == 90 && V.camera_up(view_deck) == 270, "turning the view clockwise aboard draws her bow to the right: west at the top ([V.picked], [V.camera_up(view_deck)])")
	var/turf/swim = locate(60, 40, 2)
	naval_check(V.camera_up(swim) == 270, "off her in the water the camera keeps its angle ([V.camera_up(swim)])")
	V.turn_view(swim, 1)
	naval_check(V.camera_up(swim) == 180, "off a vessel, turning the view clockwise brings what lay left to the top ([V.camera_up(swim)])")
	V.turn_view(swim, -1)
	naval_check(V.camera_up(locate(5, 5, 2)) == 270, "ashore the camera still keeps its angle ([V.camera_up(locate(5, 5, 2))])")
	FS.dir = EAST
	naval_check(V.camera_up(view_deck) == 0, "a ship facing east drawn bow right puts north at the top ([V.camera_up(view_deck)])")
	V.picked = 0
	naval_check(V.camera_up(view_deck) == 90, "a ship facing east drawn bow up puts east at the top ([V.camera_up(view_deck)])")
	FS.steer_facing = TRUE
	FS.steer_side = SOUTH
	naval_check(V.camera_up(view_deck) == 180, "while she faces the way of a tile step the camera keeps her own facing ([V.camera_up(view_deck)])")
	FS.steer_facing = FALSE
	FS.dir = NORTH
	var/datum/sea_view/fresh = new
	var/first = fresh.camera_up(locate(5, 5, 2))
	naval_check(first in list(0, 90, 180, 270), "a new arrival's camera starts at a quarter turn ([first])")
	var/mob/living/human/naval_probe/view_walker = new(locate(5, 5, 2))
	naval_check(camera_align_applies(view_walker), "the camera rule applies to a living body where the map turns it on")
	// ---- Between the quarters: the map turned back by her drawn tilt ----
	FS.steer_tilt = 12
	naval_check(sea_vessel_tilt(FS) == 12 && sea_vessel_tilt(null) == 0, "her drawn tilt is read for the map turn ([sea_vessel_tilt(FS)])")
	var/datum/orbit_map_turn/sea/sea_turn = new(null)
	naval_check(sea_turn.clicks == "client" && sea_turn.centre == "middle" && !sea_turn.tell, "the sea map turn leaves clicks to the client and turns about the middle of the view")
	// She comes about a quarter to port: the view turns its quarter at once, so the map starts turned back by it and swings round with her.
	sea_turn.swing(null, 90, 6)
	naval_check(sea_turn.angle == 0 && sea_turn.angle_from == -90 && sea_turn.turn_time == 6 && sea_turn.swing_until == world.time + 6, "a quarter turn draws the map from the old quarter round to the new one over her swing ([sea_turn.angle_from] to [sea_turn.angle] in [sea_turn.turn_time])")
	sea_turn.draw(null, -sea_vessel_tilt(FS))
	naval_check(sea_turn.angle == -12 && sea_turn.angle_now() == -12, "the map is turned back by her tilt, so her decks stay square on the screen ([sea_turn.angle])")
	// A player 2.5 tiles aft of her middle sees her middle the same place on the screen on both sides of a quarter turn: leaning 15 to starboard facing north, then 15 to port facing east.
	var/mob/living/human/naval_probe/aft_rider = new(locate(6, 6, 2))
	var/list/seen = list()
	for (var/list/side in list(list(NORTH, 15, 0, -80), list(EAST, -15, -80, 0)))
		var/t = side[2]
		var/rx = side[3]
		var/ry = side[4]
		// Her lean about her middle shifts him off his tile; the camera stands on his tile.
		aft_rider.pixel_x = round(rx * cos(t) + ry * sin(t) - rx, 1)
		aft_rider.pixel_y = round(-rx * sin(t) + ry * cos(t) - ry, 1)
		var/list/at = sea_map_turn_rider_at(aft_rider, side[1])
		var/matrix/T = sea_turn.matrix_at(-t, at[1], at[2], 0, 0)
		// Her middle from his tile, on a screen whose top is her bow.
		var/a = dir2angle(side[1])
		var/mx = round(-rx * cos(a) + ry * sin(a), 1)
		var/my = round(-rx * sin(a) - ry * cos(a), 1)
		seen += list(list(T.a * mx + T.b * my + T.c, T.d * mx + T.e * my + T.f))
	var/list/s1 = seen[1]
	var/list/s2 = seen[2]
	naval_check(abs(s1[1] - s2[1]) <= 2 && abs(s1[2] - s2[2]) <= 2, "her middle stays put on an aft rider's screen across a quarter turn ([round(s1[1])],[round(s1[2])] then [round(s2[1])],[round(s2[2])])")
	qdel(aft_rider)
	qdel(sea_turn)
	FS.steer_tilt = 0
	map.camera_alignment = FALSE
	naval_check(!camera_align_applies(view_walker), "with the rule off the camera stays north-up")
	map.camera_alignment = TRUE
	var/obj/item/turret_controls/gun_keys = new(view_walker)
	gun_keys.is_rotating = TRUE
	gun_keys.rotating_dir = 1
	view_walker.movement_eastwest = EAST
	camera_align_let_go(view_walker)
	naval_check(!gun_keys.is_rotating && !gun_keys.rotating_dir && isnull(view_walker.movement_eastwest), "a turn of the view stops a held turret rotation and lets go of the held keys")
	qdel(gun_keys)

	// ---- Other vehicles: a car's body and a one-tile vehicle (plan phase 7) ----
	var/turf/road = locate(6, 6, 2)
	var/obj/structure/vehicleparts/axis/heavy/car_axis = new(road)
	var/obj/structure/vehicleparts/frame/car_floor = new(road)
	car_floor.axis = car_axis
	car_axis.dir = WEST
	naval_check(camera_vehicle_at(road) == car_axis && isnull(sea_vessel_at(road)) && sea_vessel_facing(car_axis) == WEST, "the camera finds a car under its rider, though she is no vessel")
	var/datum/sea_view/car_view = new
	naval_check(car_view.camera_up(road) == 270, "aboard a car facing west, west is at the top ([car_view.camera_up(road)])")
	car_axis.steer_tilt = 10
	naval_check(sea_vessel_tilt(car_axis) == 10, "a car's drawn turn is read for the map turn ([sea_vessel_tilt(car_axis)])")
	car_axis.steer_tilt = 0
	var/turf/apron = locate(7, 7, 2)
	var/obj/structure/vehicleparts/axis/aircraft/plane_axis = new(apron)
	var/obj/structure/vehicleparts/frame/plane_floor = new(apron)
	plane_floor.axis = plane_axis
	plane_axis.dir = EAST
	naval_check(camera_vehicle_at(apron) == plane_axis && sea_vessel_facing(plane_axis) == EAST, "an aircraft turns its crew's camera too")
	view_walker.forceMove(apron)
	naval_check(camera_vehicle_at(view_walker) == plane_axis, "a body in the aircraft's frame follows it")
	plane_floor.storey_fitting = 2
	naval_check(isnull(camera_vehicle_at(view_walker)), "a frame on another storey over a body's head does not turn their camera")
	plane_floor.storey_fitting = 0
	var/obj/structure/vehicle/raft/canoe = new(locate(60, 40, 2))
	canoe.steer_heading = 100
	canoe.steer_tilt = 10
	view_walker.forceMove(canoe.loc)
	view_walker.buckled = canoe
	canoe.driver = view_walker
	naval_check(camera_vehicle_at(view_walker) == canoe && sea_vessel_facing(canoe) == EAST && sea_vessel_tilt(canoe) == 10, "a rider follows the one-tile vehicle they sit in, by its heading ([sea_vessel_facing(canoe)])")
	canoe.dir = SOUTH
	naval_check(sea_vessel_facing(canoe) == EAST, "facing the way of a tile step does not swing the camera")
	naval_check(camera_drives_free(view_walker) == canoe.free_steer && !camera_drives_free(new /mob/living/human/naval_probe(locate(5, 5, 2))), "only the driver of a freely steering vehicle keeps keys on the screen")
	if (canoe.free_steer)
		view_walker.movement_eastwest = EAST
		camera_align_let_go(view_walker)
		naval_check(view_walker.movement_eastwest == EAST, "a turn of the view keeps a driver's held turn key")
	view_walker.movement_eastwest = null
	canoe.driver = null
	view_walker.buckled = null
	qdel(canoe)
	var/turf/rail = locate(8, 8, 2)
	var/obj/structure/trains/wagon = new(rail)
	wagon.dir = SOUTH
	naval_check(camera_vehicle_at(rail) == wagon && sea_vessel_facing(wagon) == SOUTH && sea_vessel_tilt(wagon) == 0, "a railway car under a rider turns the camera with it ([sea_vessel_facing(wagon)])")
	qdel(wagon)
	qdel(plane_floor)
	qdel(plane_axis)
	qdel(car_floor)
	qdel(car_axis)
	qdel(view_walker)

	// ---- A Ctrl+click walk on a vessel's deck follows her (click_route.dm) ----
	var/turf/deck_from = locate(50, 20, 2)
	var/turf/deck_to = locate(51, 22, 2)
	naval_check(!click_route_hazard_turf(deck_to) && click_route_hazard_turf(locate(60, 40, 2)), "deep water is walkable under a deck and a hazard without one")
	var/mob/living/simple_animal/deck_walker = new(deck_from)
	var/obj/structure/vehicleparts/frame/goal_frame = click_route_deck_anchor(deck_walker, deck_to)
	naval_check(istype(goal_frame) && goal_frame.loc == deck_to && isnull(click_route_deck_anchor(deck_walker, locate(5, 5, 2))), "a deck spot on her own vessel is anchored to her frame there, and a spot ashore is not")
	var/datum/click_route/walk = new(deck_walker, deck_to, list(deck_to))
	walk.deck_anchor = goal_frame
	walk.deck_seen = deck_to
	goal_frame.loc = locate(51, 23, 2)
	walk.deck_moved()
	naval_check(walk.goal == locate(51, 23, 2) && walk.deck_seen == walk.goal, "when she moves the walk follows the deck spot to its new tile ([walk.goal ? "[walk.goal.x],[walk.goal.y]" : "none"], [walk.result])")
	goal_frame.loc = deck_to
	walk.finish(null)
	qdel(deck_walker)
	// A view turned a quarter (client.dir EAST) is sent a joined floor's picture turned with it, about the tile's middle.
	var/turf/floor/edged = null
	for (var/turf/floor/F in block(locate(1, 1, 2), locate(world.maxx, world.maxy, 2)))
		edged = F
		break
	if (edged)
		var/matrix/T = matrix()
		T.Turn(-dir2angle(EAST))
		var/image/I = turned_ground_image(edged, T)
		naval_check(I.override && I.loc == edged && abs(I.transform.b - sin(-90)) < 0.001 && abs(I.transform.a) < 0.001 && !I.transform.c && !I.transform.f && I.icon && I.icon_state == "", "a turned view draws a joined floor turned a quarter back about its middle ([I.transform.a],[I.transform.b],[I.transform.c],[I.transform.f])")
	else
		naval_check(FALSE, "the fixture has a floor to turn")
	// An edge laid on a tile's north side is sent as that one picture, and a picture with one direction is not lost.
	var/image/fringe = image('icons/turf/floors.dmi', "grass_edges", dir = NORTH)
	edged.overlays += fringe
	var/image/fringed = turned_ground_image(edged, matrix())
	var/mutable_appearance/laid = null
	for (var/piece in fringed.overlays)
		laid = new(piece)
	var/icon/north_edge = laid ? icon(laid.icon) : null
	var/same = !!north_edge
	var/filled = 0
	var/icon/want_edge = icon('icons/turf/floors.dmi', "grass_edges", NORTH)
	for (var/px = 1, px <= 32, px++)
		for (var/py = 1, py <= 32, py++)
			var/edge_px = north_edge ? north_edge.GetPixel(px, py) : null
			if (edge_px)
				filled++
			if (edge_px != want_edge.GetPixel(px, py))
				same = FALSE
	edged.overlays -= fringe
	var/icon/sea_cut = turned_ground_cut('icons/turf/beach.dmi', "seadeep", EAST)
	naval_check(same && filled && laid.dir == SOUTH && laid.icon_state == "", "its edge is sent cut to the side it is laid on ([filled] pixels)")
	naval_check(sea_cut.GetPixel(16, 16), "a floor with one direction keeps its picture whichever way it faces")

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
