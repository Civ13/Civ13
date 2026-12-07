// Free heading and drift in orbit (code/modules/space/orbit_drift.dm,
// docs/orbit-drift.md): headings normalise and turn the sprite, a push sets a
// velocity that coasts at any angle across tile crossings, the top speed
// holds, a brake takes speed straight off the motion, a dense wall stops the
// drift flush with its tile and tells the drifter, an RCS turn stops by itself
// on the asked heading, a save squares it, and stop_dead leaves it at rest.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 40
	maxz = 1
	turf = /turf/floor/space/orbit
	area = /area/caribbean/nomads/orbit
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/nomads/orbit/probe/New()
	return
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/obj/structure/drift_probe_body
	name = "probe body"
	anchored = TRUE
	density = TRUE
	var/bumps = 0
	var/bump_dir = 0
	var/stops = 0

/obj/structure/drift_probe_body/orbit_drift_bumped(dir, speed)
	bumps++
	bump_dir = dir

/obj/structure/drift_probe_body/orbit_drift_stopped()
	stops++

/obj/structure/drift_probe_wall
	name = "probe wall"
	anchored = TRUE
	density = TRUE

// The body's absolute pixel position.
/proc/drift_probe_px(atom/movable/A)
	return list(A.x * 32 + A.step_x, A.y * 32 + A.step_y)

/proc/naval_checks()
	naval_check(orbit_heading_normal(370) == 10 && orbit_heading_normal(-10) == 350 && orbit_heading_normal(359.6) == 0, "headings wrap to 0-359")
	naval_check(orbit_heading_delta(350, 10) == 20 && orbit_heading_delta(10, 350) == -20, "heading differences take the short way round")
	naval_check(orbit_heading_cardinal(3) == NORTH && orbit_heading_cardinal(357) == NORTH && orbit_heading_cardinal(92) == EAST && !orbit_heading_cardinal(45), "a heading within 5 degrees of a cardinal is square")
	naval_check(orbit_heading_name(45) == "north-east" && orbit_heading_name(180) == "south", "headings have compass names")

	var/obj/structure/drift_probe_body/B = new(locate(10, 10, 1))
	B.set_orbit_heading(90)
	var/matrix/M = B.transform
	naval_check(B.orbit_heading == 90 && abs(round(M.b, 0.01)) == 1 && round(M.b, 0.01) == -round(M.d, 0.01) && abs(round(M.a, 0.01)) < 0.01, "a heading turns the sprite clockwise")
	B.set_orbit_heading(0)
	M = B.transform
	naval_check(M.a == 1 && M.e == 1 && !M.b && !M.d, "heading north draws it upright")

	var/datum/vehicle_offset/drift/D = B.drift_body()
	naval_check(D && D == B.orbit_body_drift && D.still() && (B in D.footprint), "a drift carries its body")
	D.push(32, 45)
	naval_check(abs(D.vel_x - D.vel_y) < 0.01 && D.vel_x > 22 && D.vel_x < 23, "a push at 45 degrees splits evenly between east and north")
	var/list/before = drift_probe_px(B)
	D.drift_step(2)
	var/list/after = drift_probe_px(B)
	naval_check(abs((after[1] - before[1]) - 45) <= 1 && abs((after[2] - before[2]) - 45) <= 1, "two seconds of drift move it about 45 px each way")
	naval_check(B.x == 11 && B.y == 11 && abs(B.step_x) <= 16 && abs(B.step_y) <= 16, "and it is filed on the tile under its centre")
	D.drift_step(2)
	naval_check(abs(D.speed() - 32) < 0.01, "it coasts without slowing")
	D.push(1000, 45)
	naval_check(abs(D.speed() - ORBIT_DRIFT_MAX_SPEED) < 0.01, "the top speed holds")
	var/took = D.brake(40)
	naval_check(took == 40 && abs(D.speed() - (ORBIT_DRIFT_MAX_SPEED - 40)) < 0.01 && abs(D.vel_x - D.vel_y) < 0.01, "a brake takes speed straight off the motion")
	D.brake(1000)
	naval_check(D.speed() == 0, "and can stop it")

	D.stop_dead()
	naval_check(!B.step_x && !B.step_y && D.still(), "stopping dead squares it on its tile")
	var/tx = B.x + 3
	new /obj/structure/drift_probe_wall(locate(tx, B.y, 1))
	D.push(64, 90)
	for (var/i in 1 to 10)
		D.drift_step(0.5)
	naval_check(B.x == tx - 1 && B.step_x <= 0 && B.bumps >= 1 && B.bump_dir == EAST && !D.vel_x, "a wall stops the drift flush and tells the drifter")
	D.push(16, 0)
	var/y0 = B.y
	D.drift_step(4)
	naval_check(B.y == y0 + 2 && B.x == tx - 1, "it can still drift along the wall")

	D.stop_dead()
	B.set_orbit_heading(10)
	D.heading_float = 10
	D.turn_by(80, 40)
	D.drift_step(1)
	naval_check(B.orbit_heading == 50 && D.spin == 40, "an RCS turn turns at its rate")
	D.drift_step(5)
	naval_check(B.orbit_heading == 90 && !D.spin && !D.turn_left && D.still(), "and stops by itself on the asked heading")
	D.turn_by(-100, 50)
	D.drift_step(3)
	naval_check(B.orbit_heading == 350 && !D.spin, "a turn the other way wraps past north")
	D.twist(20)
	D.drift_step(1)
	naval_check(B.orbit_heading == 10 && D.spin == 20, "a free spin keeps turning")
	D.twist(1000)
	naval_check(D.spin == ORBIT_DRIFT_MAX_SPIN, "within the top spin")
	D.stop_spin()
	naval_check(!D.spin && D.still(), "and stops when stopped")

	D.push(20, 180)
	D.drift_step(0.5)
	naval_check(B.step_y < 0, "it is drawn between tiles while drifting")
	var/hx = B.x
	var/hy = B.y
	D.snap()
	naval_check(!B.step_x && !B.step_y && B.x == hx && B.y == hy, "a save squares it on the tile it is filed on")
	naval_check(D.speed() > 19, "and keeps the drift for after the save")

	var/obj/structure/drift_probe_body/C = new(locate(30, 30, 1))
	var/datum/vehicle_offset/drift/E = C.drift_body()
	E.push(10, 270)
	E.drift_tick()
	naval_check(E.drift_timer && (E in orbit_drift_bodies), "a timed drift keeps stepping while it moves")
	E.stop_dead()
	naval_check(!E.drift_timer && !(E in orbit_drift_bodies), "and stops stepping at rest")
	qdel(C)
	naval_check(!(E in orbit_drift_bodies) && !C.orbit_body_drift, "deleting the body drops its drift")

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
		map = new /obj/map_metadata/nomads/orbit/probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
