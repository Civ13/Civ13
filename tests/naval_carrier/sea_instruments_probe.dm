// Finding north at sea era by era (code/modules/naval/sea_heading_instruments.dm):
// heading words by precision, the needle, the sky, the log line, the radio
// direction finder, and every heading instrument telling her crew her heading
// where the map hides north at sea.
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

	// ---- Words ----
	naval_check(sea_heading_words(47, 45) == "northeast" && sea_heading_words(30, 22.5) == "north-northeast" && sea_heading_words(47, 11.25) == "045 degrees" && sea_heading_words(47, 1) == "047 degrees" && sea_heading_words(359.6, 1) == "000 degrees", "headings are told as finely as the instrument allows")
	naval_check(sea_person_side_words(0, 0) == "straight ahead" && sea_person_side_words(0, 90) == "to your right" && sea_person_side_words(90, 0) == "to your left" && sea_person_side_words(0, 180) == "behind you" && sea_person_side_words(0, 315) == "ahead and to your left", "north is told against the way you face")
	naval_check(sea_heading_precision(new /obj/item/navigation_instrument/lodestone) == 45 && sea_heading_precision(new /obj/item/weapon/compass) == 22.5 && sea_heading_precision(new /obj/item/navigation_instrument/binnacle) == 11.25 && sea_heading_precision(new /obj/item/weapon/compass/modern) == 5 && sea_heading_precision(new /obj/item/navigation_instrument/gyrocompass) == 1, "each instrument is finer than the one before it")
	naval_check(!sea_heading_precision(new /obj/item/navigation_instrument/log_line) && !sea_heading_precision(new /obj/item/navigation_instrument/sextant) && !sea_heading_precision(new /obj/item/navigation_instrument/direction_finder), "the log, the sextant and the direction finder give no heading")

	// ---- Ashore ----
	var/mob/living/human/naval_probe/walker = new(locate(10, 10, 2))
	walker.dir = EAST
	var/text = sea_heading_reading(walker, 45, "the needle")
	naval_check(text == "By the needle, north lies to your left: you face east.", "ashore the needle tells north against the way you face ([text])")
	time_of_day = "Midday"
	naval_check(sea_sky_guide() == "the sun", "by day the sky's guide is the sun")
	time_of_day = "Night"
	naval_check(sea_sky_guide() == "the pole star", "by night it is the pole star")
	time_of_day = "Midday"

	// ---- Aboard ----
	var/obj/structure/hull_tiller/tiller = course_hull(25, 7, EAST)
	var/datum/craft/P = tiller.craft
	var/mob/living/human/naval_probe/sailor = new(locate(26, 8, 2))
	text = sea_heading_reading(sailor, 22.5, "the needle")
	naval_check(text == "By the needle, she heads east.", "aboard the needle tells her heading ([text])")
	map.camera_alignment = TRUE
	naval_check(!P.heading_known(), "with the rule on and nothing aboard her heading is unknown")
	for (var/path in list(/obj/item/navigation_instrument/lodestone, /obj/item/navigation_instrument/binnacle, /obj/item/navigation_instrument/gyrocompass))
		var/obj/item/I = new path(locate(27, 7, 2))
		naval_check(P.heading_known(), "[I.name] on her deck tells her heading")
		qdel(I)
	naval_check(!P.heading_known(), "and with it gone she is lost again")
	var/obj/item/navigation_instrument/log_line/L = new(locate(27, 7, 2))
	naval_check(!P.heading_known(), "a log line tells no heading")
	var/list/log = sea_log_reading(sailor)
	naval_check(islist(log) && log[1] == 0, "stopped, the log reads no way ([log ? log[1] : "none"])")
	P.speed = 1
	P.anchored = FALSE
	log = sea_log_reading(sailor)
	naval_check(islist(log) && log[1] > 0, "under way, it reads her speed in knots ([log ? log[1] : "none"]])")
	P.speed = 0
	naval_check(isnull(sea_log_reading(walker)), "ashore there is no log to read")
	qdel(L)

	// ---- Radio bearings ----
	var/obj/structure/radio/R = new(locate(60, 8, 2))
	R.transmitter = TRUE
	R.transmitter_on = TRUE
	R.on = TRUE
	R.freq = 240
	sea_rdf_heard(R)
	var/obj/structure/radio/quiet = new(locate(26, 40, 2))
	quiet.transmitter = TRUE
	var/list/found = sea_radio_bearings(get_turf(sailor))
	naval_check(found.len == 1 && found[1][1] == 240 && found[1][2] == 90, "the direction finder hears the station on the air east of her, not the silent one ([found.len], [found.len ? found[1][2] : "-"])")
	var/obj/structure/radio/near = new(locate(26, 18, 2))
	near.transmitter = TRUE
	near.transmitter_on = TRUE
	near.on = TRUE
	near.freq = 180
	sea_rdf_heard(near)
	found = sea_radio_bearings(get_turf(sailor))
	naval_check(found.len == 2 && found[1][1] == 180 && found[1][2] == 0, "nearest station first ([found.len ? found[1][1] : "-"])")
	near.freq = 200
	found = sea_radio_bearings(get_turf(sailor))
	naval_check(found.len == 2 && found[1][1] == 180, "a station retuned since it spoke is told on the frequency it was heard on")
	qdel(near)
	found = sea_radio_bearings(get_turf(sailor))
	naval_check(found.len == 1 && found[1][1] == 240, "a destroyed station drops out of the list")
	map.camera_alignment = FALSE
	naval_check(dir2text(angle2dir(340)) == "north" && dir2text(angle2dir(-10)) == "north" && dir2text(angle2dir(330)) == "northwest", "eight-point readings wrap at north")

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
