// Showcase render of the free heading and drift work in orbit
// (code/modules/space/orbit_drift.dm, orbit_pods.dm, orbit_satellites.dm,
// orbit_attitude.dm; docs/orbit-drift.md). It is evidence, not a test: it
// builds a small scene on a vacuum plane, steps the real drift and attitude
// code and writes one PNG a frame, so the frames can be stitched into a video
// for review. Writes only when CIV13_PROBE_RENDER_DIR names a directory.
//
// Atoms are drawn from their own appearance, like
// tests/visible_connections/render.dm, with two additions this work needs:
// a body's pixel offset between tiles (step_x and step_y) and its heading,
// which turns the sprite.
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
var/showcase_frames = 0
var/showcase_runtime_error = FALSE
/world/Error(exception/e)
	showcase_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// ---------------------------------------------------------------- renderer

/proc/showcase_dir()
	var/dir = world.GetConfig("env", "CIV13_PROBE_RENDER_DIR")
	return length(dir) ? dir : null

/proc/showcase_icon(X, inherited_color, spin)
	var/f = X:icon
	var/s = X:icon_state
	if (!f || !(s in icon_states(f)))
		return null
	var/icon/I = null
	if (X:dir && X:dir != SOUTH)
		I = icon(f, s, X:dir, 1)
		if (!I || !length(icon_states(I)))
			I = null
	if (!I)
		I = icon(f, s, SOUTH, 1)
		if (!I || !length(icon_states(I)))
			I = icon(f, s, null, 1)
	var/c = X:color
	if (!c && !(X:appearance_flags & RESET_COLOR))
		c = inherited_color
	if (istext(c))
		I.Blend(c, ICON_MULTIPLY)
	if (spin)
		// A heading turns the sprite clockwise, so the icon turns the other way.
		I.Turn(-spin)
	return I

// Each drawn part: list(layer, appearance, x, y, inherited colour, spin).
/proc/showcase_add(list/parts, X, layer, px, py, c, spin)
	var/entry = list(layer, X, px, py, c, spin)
	var/i = 1
	while (i <= parts.len && parts[i][1] <= layer)
		i++
	parts.Insert(i, null)
	parts[i] = entry

/proc/showcase_collect(list/parts, atom/A, px, py, order, spin)
	var/c = istext(A.color) ? A.color : null
	var/base = A.layer + order
	var/n = 0
	for (var/U in A.underlays)
		showcase_add(parts, U, U:layer > 0 ? U:layer : base - 0.00001 * (A.underlays.len - n++), px + A.pixel_x, py + A.pixel_y, c, spin)
	showcase_add(parts, A, base, px, py, null, spin)
	n = 0
	for (var/O in A.overlays)
		showcase_add(parts, O, O:layer > 0 ? O:layer : base + 0.00001 * ++n, px + A.pixel_x, py + A.pixel_y, c, spin)

/// Returns the heading an atom's sprite is drawn turned by, or 0.
/proc/showcase_spin(atom/A)
	if (istype(A, /obj/structure))
		var/obj/structure/S = A
		return S.orbit_heading
	return 0

/// Renders the window from (x1, y1) to (x2, y2) on z into name.png in the render directory.
/proc/showcase_frame(x1, y1, x2, y2, z, name)
	var/dir = showcase_dir()
	if (!dir)
		return FALSE
	var/icon/canvas = icon('icons/32x32.dmi', "nothing")
	canvas.Scale((x2 - x1 + 1) * 32, (y2 - y1 + 1) * 32)
	var/list/parts = list()
	var/order = 0
	for (var/turf/T in block(locate(x1, y1, z), locate(x2, y2, z)))
		showcase_collect(parts, T, (T.x - x1) * 32, (T.y - y1) * 32, -100, 0)
		for (var/atom/movable/AM in T)
			if (AM.invisibility || !AM.icon)
				continue
			showcase_collect(parts, AM, (AM.x - x1) * 32 + AM.step_x, (AM.y - y1) * 32 + AM.step_y, 0.0000001 * ++order, showcase_spin(AM))
	for (var/list/P in parts)
		var/icon/I = showcase_icon(P[2], P[5], P[6])
		if (I)
			canvas.Blend(I, ICON_OVERLAY, P[3] + P[2]:pixel_x + 1, P[4] + P[2]:pixel_y + 1)
	fcopy(canvas, "[dir]/[name].png")
	showcase_frames++
	return TRUE

// ---------------------------------------------------------------- scenes

// The window the scenes are drawn in: 20 x 14 tiles around the middle.
#define SHOW_X1 6
#define SHOW_Y1 10
#define SHOW_X2 25
#define SHOW_Y2 23

/proc/showcase_shot(name, i)
	showcase_frame(SHOW_X1, SHOW_Y1, SHOW_X2, SHOW_Y2, 1, "[name]-[i < 10 ? "00" : (i < 100 ? "0" : "")][i]")

// A few trusses, so the scene has a station to fly around.
/proc/showcase_truss(x, y, count, step_dir)
	var/turf/T = locate(x, y, 1)
	for (var/i in 1 to count)
		if (!T)
			return
		new /obj/structure/orbit_truss(T)
		T = get_step(T, step_dir)

// Scene 1: a module pod turns on its thrusters, pushes off at an angle,
// coasts between tiles and brakes to a stop.
/proc/showcase_pod_scene()
	var/obj/structure/orbit_pod/P = new(locate(10, 14, 1))
	P.set_kind("quarters", /obj/structure/habitat_core)
	P.propellant = 100
	var/datum/vehicle_offset/drift/D = P.drift_body()
	var/i = 0
	for (var/f in 1 to 6)
		showcase_shot("pod", i++)
	D.heading_float = P.orbit_heading
	D.turn_by(55, 40)
	for (var/f in 1 to 14)
		D.drift_step(0.25)
		showcase_shot("pod", i++)
	D.push(40, P.orbit_heading)
	for (var/f in 1 to 34)
		D.drift_step(0.25)
		showcase_shot("pod", i++)
	D.brake(1000)
	D.stop_dead()
	for (var/f in 1 to 6)
		showcase_shot("pod", i++)
	qdel(P)

// Scene 2: a satellite points at the world below, a pod drifts into it, it
// spins off pointing, and its attitude hold brings it back.
/proc/showcase_satellite_scene()
	var/list/payload = list("v" = 1, "kind" = "freight", "id" = "sat-showcase-1", "party" = "civ:gaia:Alpha", "from" = "gaia", "at" = list(5, 5, 1), "cargo" = list(), "satellite" = "weather")
	var/obj/structure/orbit_satellite/S = orbit_satellite_arrive(payload)
	if (!S)
		return
	S.forceMove(locate(18, 17, 1))
	S.set_orbit_heading(180)
	var/datum/vehicle_offset/drift/SD = S.drift_body()
	var/obj/structure/orbit_pod/P = new(locate(10, 17, 1))
	P.set_kind("quarters", /obj/structure/habitat_core)
	P.propellant = 100
	P.set_orbit_heading(90)
	var/datum/vehicle_offset/drift/PD = P.drift_body()
	var/i = 0
	for (var/f in 1 to 6)
		showcase_shot("sat", i++)
	PD.push(48, 90)
	for (var/f in 1 to 20)
		PD.drift_step(0.25)
		showcase_shot("sat", i++)
	PD.brake(1000)
	PD.stop_dead()
	S.hold = FALSE
	S.knock(10, 90, 30)
	for (var/f in 1 to 16)
		SD.drift_step(0.25)
		showcase_shot("sat", i++)
	S.hold = TRUE
	S.correct(FALSE)
	for (var/f in 1 to 28)
		SD.drift_step(0.25)
		showcase_shot("sat", i++)
	for (var/f in 1 to 6)
		showcase_shot("sat", i++)
	qdel(P)
	qdel(S)

// Scene 3: the attitude gear of a station, with its jets firing as the hold
// works. The numbers are written beside the frames by the stitcher.
/proc/showcase_attitude_scene()
	var/party = "civ:gaia:Alpha"
	showcase_truss(12, 16, 8, EAST)
	showcase_truss(16, 13, 7, NORTH)
	var/obj/structure/orbit_rcs_jets/J = new(locate(12, 16, 1))
	J.propellant = 100
	var/obj/structure/orbit_gyroscope/G = new(locate(19, 16, 1))
	G.icon_state = "gyroscope_on"
	var/i = 0
	var/list/readings = list()
	orbit_set_attitude(party, 0, 0)
	orbit_set_attitude_hold(party, FALSE)
	orbit_set_attitude(party, 0, 12)
	for (var/f in 1 to 16)
		orbit_attitude_step(party, 2)
		readings += "[round(orbit_attitude_error(party), 0.1)] [round(orbit_attitude_rate(party), 0.1)] 0"
		showcase_shot("att", i++)
	orbit_set_attitude_hold(party, TRUE)
	for (var/f in 1 to 28)
		orbit_attitude_step(party, 1)
		G.icon_state = "gyroscope_on"
		readings += "[round(orbit_attitude_error(party), 0.1)] [round(orbit_attitude_rate(party), 0.1)] 1"
		showcase_shot("att", i++)
		J.icon_state = "rcs_jets"
	var/dir = showcase_dir()
	if (dir)
		text2file(jointext(readings, "\n"), "[dir]/att-readings.txt")
	qdel(J)
	qdel(G)

/proc/showcase_run()
	try
		showcase_pod_scene()
		showcase_satellite_scene()
		showcase_attitude_scene()
	catch (var/exception/e)
		showcase_runtime_error = TRUE
		world.log << "showcase exception [e] [e.file]:[e.line]"
	world.log << "[showcase_runtime_error ? "FAIL" : "PASS"]: showcase frames=[showcase_frames]"
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = showcase_runtime_error ? 1 : 0, "runtime_error" = showcase_runtime_error, "frames" = showcase_frames, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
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
	catch (var/exception/e)
		showcase_runtime_error = TRUE
		world.log << "exception [e] [e.file]:[e.line]"
	spawn(0)
		showcase_run()

#undef SHOW_X1
#undef SHOW_Y1
#undef SHOW_X2
#undef SHOW_Y2
