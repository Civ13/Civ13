// Sea currents and swell (code/modules/naval/sea_currents.dm): the sea is
// still until the weather runs; then deep salt water carries a current and the
// wind sets the surface, fresh water and sand none; running with the current
// is faster and against it slower; across the bow it swings her the way it
// sets; a fresh wind raises a swell that yaws her on the beam and slows her
// head to sea; a frame ship amidships and a built hull both wander off their
// heading in it.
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

/datum/craft/max_speed()
	return drives.len ? ..() : VESSEL_SPEED_FULL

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
	var/turf/deep = locate(45, 30, 2)
	var/turf/sand = locate(10, 30, 2)
	var/turf/fresh = locate(60, 50, 2)
	fresh.ChangeTurf(/turf/floor/beach/water/deep)
	fresh = locate(60, 50, 2)

	// ---- Still until the weather runs ----
	weather_air = null
	naval_check(!sea_motion_on() && isnull(sea_current_at(deep)) && !sea_yaw_rate(deep, 0, 1) && sea_speed_factor(deep, 0, 1) == 1, "the sea is still until the weather runs")
	weather_air_grid()
	sea_current_phase = 0
	naval_check(sea_motion_on(), "with the weather running the sea moves")

	// ---- Where there is a current ----
	var/list/c = sea_current_at(deep)
	naval_check(islist(c) && (c[1] || c[2]), "deep salt water carries a current ([c ? "[c[1]],[c[2]]" : "none"])")
	naval_check(isnull(sea_current_at(sand)) && isnull(sea_current_at(fresh)), "sand and fresh water carry none")
	// The strongest steady current anywhere is 0.15 tiles a second, and the wind adds a little.
	var/turf/best = deep
	var/best_speed = 0
	var/fastest = 0
	for (var/x = 25, x <= 68, x += 3)
		for (var/y = 5, y <= 55, y += 3)
			var/turf/T = locate(x, y, 2)
			var/list/v = sea_current_at(T)
			var/s = sqrt(v[1] * v[1] + v[2] * v[2])
			fastest = max(fastest, s)
			if (s > best_speed)
				best_speed = s
				best = T
	naval_check(fastest <= 0.2, "the current is never stronger than a slow drift ([fastest] tiles a second)")
	c = sea_current_at(best)
	var/sets = orbit_heading_normal(90 - arctan(c[1], c[2])) // where it sets, clockwise from north
	naval_check(best_speed > 0.05, "somewhere the current runs well ([best_speed] at [best.x],[best.y], setting [sets])")

	// ---- With, against and across ----
	var/with = sea_speed_factor(best, sets, 1)
	var/against = sea_speed_factor(best, sets + 180, 1)
	naval_check(with > 1.04 && against < 0.96, "running with it she is faster, against it slower ([with], [against])")
	var/cross_left = sea_yaw_rate(best, sets - 90, 1)
	var/cross_right = sea_yaw_rate(best, sets + 90, 1)
	naval_check(cross_left > 0 && cross_right < 0, "across her bow it swings her the way it sets ([cross_left], [cross_right])")
	naval_check(abs(sea_yaw_rate(best, sets, 1)) < 0.01, "dead ahead or astern it does not swing her")
	naval_check(abs(sea_yaw_rate(best, sets - 90, 0.5)) >= abs(cross_left), "the slower she goes, the harder it swings her")
	naval_check(abs(sea_yaw_rate(best, sets - 90, 0.01)) <= 1.5, "it never swings her faster than one and a half degrees a second")
	naval_check(sea_speed_factor(best, sets, 0.01) <= 1.5 && sea_speed_factor(best, sets + 180, 0.01) >= 0.5, "nor more than halves or adds half to her pace")

	// ---- The swell ----
	naval_check(!sea_swell_at(deep), "in a light breeze there is no swell")
	map.windspeedvar = 4
	weather_air.settle_wind(TRUE)
	var/swell = sea_swell_at(deep)
	naval_check(swell >= 2 && !sea_swell_at(sand) && !sea_swell_at(fresh), "a strong wind raises a swell at sea, none ashore or on fresh water ([swell])")
	// Head to sea (into an east wind) is slower than running before it.
	// Shallow salt water: the wind's set and the swell, no steady current.
	var/turf/shoal = locate(30, 50, 2)
	shoal.ChangeTurf(/turf/floor/beach/water/shallowsaltwater)
	shoal = locate(30, 50, 2)
	var/head = sea_speed_factor(shoal, 90, 1)
	var/run = sea_speed_factor(shoal, 270, 1)
	naval_check(head < run, "head to sea she is slower than running before it ([head], [run])")
	// On the beam the swell yaws her back and forth; head on it does not.
	var/beam_a = sea_yaw_rate(shoal, 0, 1)
	var/ahead_a = sea_yaw_rate(shoal, 90, 1)
	var/swell_sum = 0
	var/swell_most = 0
	for (var/k = 0 to 15)
		var/ahead_rate = sea_yaw_rate(shoal, 0, 1, k * 5) // one swell in 80 deciseconds
		swell_sum += ahead_rate / 16
		swell_most = max(swell_most, abs(ahead_rate))
	naval_check(swell_most > 1 && abs(swell_sum) < swell_most / 2, "over a whole swell the bow comes back: the way ahead is told by its moment ([swell_sum] of [swell_most])")
	sleep(20)
	var/beam_b = sea_yaw_rate(shoal, 0, 1)
	var/ahead_b = sea_yaw_rate(shoal, 90, 1)
	naval_check(abs(beam_a - beam_b) > 0.5, "on the beam the swell yaws her this way and that ([beam_a], [beam_b])")
	naval_check(abs(ahead_a - ahead_b) < 0.01, "head to sea it does not yaw her ([ahead_a], [ahead_b])")
	map.windspeedvar = 1
	weather_air.settle_wind(TRUE)

	// ---- A frame ship amidships wanders off her heading ----
	// Where the current runs most across a northward bow (keep clear of the 60-tile north edge).
	var/turf/beam_spot = deep
	var/beam_most = 0
	for (var/x = 25, x <= 65, x += 2)
		for (var/y = 5, y <= 30, y += 2)
			var/turf/T = locate(x, y, 2)
			var/list/v = sea_current_at(T)
			if (abs(v[1]) > beam_most)
				beam_most = abs(v[1])
				beam_spot = T
	c = sea_current_at(beam_spot)
	var/obj/structure/vehicleparts/axis/ship/S = steer_ship(beam_spot.x, beam_spot.y)
	S.anchor = FALSE
	for (var/obj/structure/vehicleparts/movement/sail/M in S.masts)
		M.sails_on = TRUE
	S.moving = TRUE
	S.currentspeed = 0
	var/across = c[1] * cos(0) - c[2] * sin(0)
	steer_sail(S, 50)
	var/h = S.steer_angle()
	var/off = orbit_heading_delta(0, h)
	naval_check(S.rudder == 0 && off && (off > 0) == (across > 0), "a frame ship amidships is swung off north the way the current sets ([h], across [across])")
	naval_check(S.ship_sea_speed() != 1, "her pace is changed by it ([S.ship_sea_speed()])")
	naval_check(S.ship_sea_turn() && S.steer_turn_way(), "amidships the sea's swing turns her")
	S.steer_align = 90
	naval_check(S.steer_turn_way() == 0, "a Ctrl order to line up holds the sea's swing, so it is not cancelled")
	S.steer_align = null
	S.moving = FALSE
	S.stopmovementloop()
	S.steer_square()
	for (var/atom/movable/AM in S.components)
		qdel(AM)
	qdel(S)

	// ---- A built hull too ----
	for (var/x = 22, x <= 30, x++)
		for (var/y = 4, y <= 12, y++)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(/turf/floor/beach/water/shallowsaltwater)
	var/obj/structure/hull_tiller/skiff = course_hull(25, 7, NORTH)
	var/datum/craft/P = skiff.craft
	P.set_anchor(FALSE)
	P.set_speed(VESSEL_SPEED_FULL)
	// An east wind sets the surface west, across her bow: she is swung to port.
	var/yaw = P.course_sea_yaw()
	naval_check(yaw < 0, "a built hull heading north in an east wind's set is swung to port ([yaw])")
	P.course_last = world.time - 450
	P.course_update()
	naval_check(isnum(P.course) && orbit_heading_delta(0, P.course) < 0, "and her course drifts off north with the rudder amidships ([P.course])")
	naval_check(abs(P.course_sea_speed() - 1) < 0.05, "beam on to the set, her pace barely changes ([P.course_sea_speed()])")
	// Bow into the set she is slowed. Backing from there she goes with it, and her pace is reckoned the same way she moves (hull_astern.dm).
	P.course = 90
	P.course_float = 90
	var/into = P.course_sea_speed()
	P.astern = TRUE
	naval_check(into < 1 && P.course_sea_speed() > 1, "ahead into the set she is slowed, astern with it she is carried on ([into], [P.course_sea_speed()])")
	P.speed = VESSEL_SPEED_SLOW
	var/list/still = list()
	var/air = weather_air
	still += P.course_pace_now()
	var/factor = P.course_sea_speed()
	weather_air = null
	still += P.course_pace_now()
	weather_air = air
	naval_check(abs(still[1] / still[2] - factor) < 0.02, "and HELM's pace says so ([still[1]] for [still[2]] on a still sea, [factor])")
	P.astern = FALSE
	// Sails are reckoned in the wind of the place asked about: here it blows from the east, far off from the west (course_reckoning.dm).
	var/obj/structure/vehicleparts/movement/sail/mast = new(locate(25, 7, 2))
	mast.sails = TRUE
	var/datum/craft_drive/fitted/sail/rig = new(mast)
	P.add_drive(rig)
	var/turf/away = locate(world.maxx - 2, world.maxy - 2, 2)
	var/list/winds = weather_air.wind_x
	weather_air.wind_x = winds.Copy()
	for (var/i = 1 to winds.len)
		if ((i - 1) % weather_air.cols >= weather_air.cols / 2)
			weather_air.wind_x[i] = 10
	naval_check(weather_wind_dir_at(P.body.origin()) == EAST && weather_wind_dir_at(away) == WEST, "the wind blows from the east on her and from the west far off ([weather_wind_dir_at(P.body.origin())], [weather_wind_dir_at(away)])")
	P.reckon_angle = 90
	var/here_push = rig.push()
	P.reckon_at = away
	naval_check(rig.push() > here_push, "a sail that draws nothing eastward here fills there ([here_push], [rig.push()])")
	P.course_step_on(90, away)
	naval_check(isnull(P.reckon_at) && isnull(P.reckon_angle), "and after that she is asked about her own wind again")
	weather_air.wind_x = winds
	P.remove_drive(rig)
	qdel(rig)
	qdel(mast)
	P.course_square()
	P.set_speed(VESSEL_SPEED_FULL)
	// Stopped and under way again, the time she lay still turns her no more.
	P.set_speed(0)
	P.course_last = world.time - 600
	P.set_speed(VESSEL_SPEED_FULL)
	naval_check(isnull(P.course_last), "getting under way afresh restarts her course clock")
	weather_air = null
	naval_check(!P.course_sea_yaw() && P.course_sea_speed() == 1, "with the weather stopped the sea leaves her alone")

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
