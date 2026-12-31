// Deterministic native BYOND test probe for ship propulsion gating, hydrodynamic
// acceleration and coasting deceleration curves, rudder flow authority, dockside
// warping, and additive tide/weather current coupling.
#include "../probe_support/probe_guard.dm"

/world
	hub = ""
	hub_password = ""
	tick_lag = 0.4
	maxx = 64
	maxy = 64
	maxz = 2
	turf = /turf/floor/beach/water/deep/saltwater
	area = /area/caribbean/nomads/ocean
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/hydro_probe/New()
	return

/mob/living/human/hydro_probe/New()
	return

var/hydro_probe_watched = TRUE
/datum/vehicle_offset/hull/watched()
	return hydro_probe_watched

var/hydro_failures = 0
var/hydro_runtime_error = FALSE

/world/Error(exception/e)
	hydro_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
	return ..()

/proc/hydro_check(condition, label)
	if (!condition)
		hydro_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/hydro_lay(x, y, z = 2)
	var/turf/T = locate(x, y, z)
	var/obj/covers/repairedfloor/ship/C = new(T)
	C.updateturf()
	return C

/proc/hydro_build_hull(x0, y0, length_x, beam_y, hull_name, heading = EAST)
	for (var/x = x0, x < x0 + length_x, x++)
		for (var/y = y0, y < y0 + beam_y, y++)
			hydro_lay(x, y, 2)
	var/obj/structure/hull_tiller/T = new(locate(x0, y0, 2))
	var/err = T.commission(hull_name, heading)
	hydro_check(isnull(err) && T.craft, "commissioned [hull_name] ([length_x]x[beam_y]): [err || "ok"]")
	return T

/proc/hydro_fit_engine(turf/at, fuel_units = 200, bolted = TRUE, running = TRUE)
	var/obj/structure/engine/internal/hotbulb/E = new(at)
	E.anchored = bolted
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/K = new(at)
	K.anchored = TRUE
	if (fuel_units > 0)
		K.reagents.add_reagent("diesel", fuel_units, safety = TRUE)
	E.fueltank = K
	E.on = running
	return E

/proc/hydro_setup_world()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	movementMachine = new
	initialize_chemical_reagents()
	initialize_chemical_reactions()
	map = new /obj/map_metadata/hydro_probe

/proc/hydro_run_checks()
	naval_test_tide_vector = null
	weather_air = null

	// ---- 1. Engineless Slow Ahead (strict propulsion gate: v_rel == 0) ----
	var/obj/structure/hull_tiller/brick_tiller = hydro_build_hull(20, 30, 5, 3, "SteelBrick", EAST)
	var/datum/craft/brick = brick_tiller.craft
	var/start_x = brick_tiller.x
	var/start_y = brick_tiller.y
	brick.set_anchor(FALSE)
	brick.set_speed(VESSEL_SPEED_SLOW)
	hydro_check(brick.telegraph == VESSEL_SPEED_SLOW && brick.max_speed() == VESSEL_SPEED_STOP && brick.speed == VESSEL_SPEED_STOP, "engineless hull rung Slow Ahead has max_speed 0 and speed 0")
	hydro_check(brick.commanded_thrust() == 0 && brick.v_rel == 0 && naval_speed_to_step_delay(brick.v_rel) == NAVAL_STATIONARY_DELAY, "engineless hull commanded thrust is 0 and step delay is NAVAL_STATIONARY_DELAY")
	for (var/i = 1 to 60)
		brick.offset_tick()
	hydro_check(brick.v_rel == 0 && brick_tiller.x == start_x && brick_tiller.y == start_y && !brick_tiller.step_x && !brick_tiller.step_y, "engineless hull at Slow Ahead moves 0 tiles and 0 pixels across 60 ticks")

	// Unbolted, empty-fuel, broken and waterlogged engines all gate thrust to 0.
	var/obj/structure/engine/internal/hotbulb/loose_eng = hydro_fit_engine(locate(21, 31, 2), 100, FALSE, TRUE)
	brick.set_speed(VESSEL_SPEED_FULL)
	hydro_check(brick.thrust() == 0 && brick.commanded_thrust() == 0 && brick.v_rel == 0, "unbolted engine produces 0 thrust")
	loose_eng.anchored = TRUE
	loose_eng.fueltank.reagents.clear_reagents()
	brick.set_speed(VESSEL_SPEED_FULL)
	hydro_check(brick.thrust() == 0 && brick.commanded_thrust() == 0 && brick.v_rel == 0, "zero-fuel engine produces 0 thrust")
	loose_eng.fueltank.reagents.add_reagent("diesel", 100, safety = TRUE)
	loose_eng.broken = TRUE
	brick.set_speed(VESSEL_SPEED_FULL)
	hydro_check(brick.thrust() == 0 && brick.commanded_thrust() == 0 && brick.v_rel == 0, "broken engine produces 0 thrust")
	loose_eng.broken = FALSE
	loose_eng.waterlogged = TRUE
	brick.set_speed(VESSEL_SPEED_FULL)
	hydro_check(brick.thrust() == 0 && brick.commanded_thrust() == 0 && brick.v_rel == 0, "waterlogged engine produces 0 thrust")
	qdel(loose_eng.fueltank)
	qdel(loose_eng)

	// Frame ship strict propulsion gate: no 1.4 ds/tile fallback when unpowered.
	var/obj/structure/vehicleparts/axis/ship/FS = new(locate(12, 15, 2))
	hydro_check(!FS.ship_has_propulsion() && FS.ship_step_delay() == NAVAL_STATIONARY_DELAY, "unpowered modular frame ship returns NAVAL_STATIONARY_DELAY instead of 1.4 ds/tile")
	qdel(FS)

	// ---- 2. Stop -> Full Ahead asymptotic acceleration ramp ----
	var/obj/structure/engine/internal/hotbulb/main_eng = hydro_fit_engine(locate(21, 31, 2), 500, TRUE, TRUE)
	var/obj/structure/engine/internal/hotbulb/aux_eng = hydro_fit_engine(locate(22, 31, 2), 500, TRUE, TRUE)
	brick.set_speed(VESSEL_SPEED_FULL)
	var/v_target = brick.commanded_water_speed()
	hydro_check(brick.speed == VESSEL_SPEED_FULL && abs(v_target - (10 / VESSEL_BASE_DELAY_FULL)) < 0.01 && brick.v_rel == 0, "Full Ahead starts from v_rel == 0 toward terminal speed [v_target] tiles/s")
	var/v_05 = 0
	var/v_15 = 0
	var/v_40 = 0
	var/monotonic_up = TRUE
	var/prev_v = 0
	for (var/step_i = 1 to 100)
		brick.hydro_step(0.05)
		if (brick.v_rel < prev_v - 0.0001 || brick.v_rel > v_target + 0.02)
			monotonic_up = FALSE
		prev_v = brick.v_rel
		if (step_i == 10)
			v_05 = brick.v_rel
		if (step_i == 30)
			v_15 = brick.v_rel
		if (step_i == 80)
			v_40 = brick.v_rel
	var/early_gain = v_05
	var/mid_gain = (v_15 - v_05) / 2
	hydro_check(monotonic_up && v_05 > 0.5 && v_05 < v_15 && v_15 < v_40 && early_gain > mid_gain && abs(prev_v - v_target) < 0.15, "Stop -> Full Ahead ramps monotonically and asymptotically ([round(v_05, 0.01)] -> [round(v_15, 0.01)] -> [round(prev_v, 0.01)] tiles/s)")

	// ---- 3. Full Ahead -> Stop coasting decay & rapid anchor damping ----
	brick.set_speed(VESSEL_SPEED_STOP)
	hydro_check(brick.speed == VESSEL_SPEED_STOP && brick.commanded_thrust() == 0 && brick.v_rel > 5.0 && brick.hop_timer, "Full Ahead -> All Stop cuts thrust to 0 while preserving coasting momentum ([round(brick.v_rel, 0.01)] tiles/s)")
	var/monotonic_down = TRUE
	var/settled_step = 0
	prev_v = brick.v_rel
	for (var/step_j = 1 to 400)
		brick.hydro_step(0.05)
		if (brick.v_rel > prev_v + 0.0001 || brick.v_rel < 0)
			monotonic_down = FALSE
		prev_v = brick.v_rel
		if (brick.v_rel == 0)
			settled_step = step_j
			break
	hydro_check(monotonic_down && settled_step > 20 && brick.v_rel == 0, "Full Ahead -> Stop decays smoothly and snaps cleanly to 0 below epsilon at step [settled_step]")

	// Anchor damping stops a fast hull much faster than free coasting.
	var/obj/structure/hull_anchor/damp_anc = new(locate(21, 31, 2))
	brick.v_rel = v_target
	brick.set_anchor(TRUE)
	var/anchor_steps = 0
	for (var/step_a = 1 to 200)
		brick.hydro_step(0.05)
		if (brick.v_rel == 0)
			anchor_steps = step_a
			break
	hydro_check(anchor_steps > 0 && anchor_steps * 3 < settled_step, "dropping anchor damps v_rel rapidly to 0 ([anchor_steps] steps vs [settled_step] free-coasting steps)")
	brick.set_anchor(FALSE)
	qdel(damp_anc)

	// ---- 4. Rudder flow authority: Slow Ahead tighter turning radius than Full Ahead + Dock Warping ----
	brick.set_speed(VESSEL_SPEED_SLOW)
	brick.v_rel = brick.commanded_water_speed()
	var/v_slow = abs(brick.v_rel)
	var/omega_slow = brick.course_turn_rate(2)
	var/radius_slow = (v_slow * 180) / (3.14159 * max(0.001, omega_slow))

	brick.set_speed(VESSEL_SPEED_FULL)
	brick.v_rel = brick.commanded_water_speed()
	var/v_full = abs(brick.v_rel)
	var/omega_full = brick.course_turn_rate(2)
	var/radius_full = (v_full * 180) / (3.14159 * max(0.001, omega_full))

	hydro_check(omega_slow > 0 && omega_slow < omega_full && radius_slow < radius_full * 0.8, "Slow Ahead has tighter turning radius than Full Ahead (R_slow=[round(radius_slow, 0.1)] < R_full=[round(radius_full, 0.1)] tiles, omega=[round(omega_slow, 0.1)] vs [round(omega_full, 0.1)] deg/s)")

	// Dockside/shallows warping at v_rel == 0 without forward runaway:
	for (var/wx = 18, wx <= 27, wx++)
		for (var/wy = 48, wy <= 54, wy++)
			var/turf/SW = locate(wx, wy, 2)
			SW.ChangeTurf(/turf/floor/beach/water, FALSE, FALSE)
	var/obj/structure/hull_tiller/warp_tiller = hydro_build_hull(20, 50, 4, 2, "DockHull", EAST)
	var/datum/craft/warp_craft = warp_tiller.craft
	var/mob/living/human/hydro_probe/warper = new(locate(21, 50, 2))
	var/obj/item/weapon/compass/comp = new(warper)
	warp_craft.set_anchor(FALSE)
	var/wx0 = warp_tiller.x
	var/wy0 = warp_tiller.y
	warp_tiller.helm_choice(warper, "Head north")
	warp_tiller.helm_choice(warper, "Slow ahead")
	hydro_check(warp_craft.v_rel == 0 && warp_craft.can_dock_warp(), "unpowered crewed hull in shallows enters dockside warping with v_rel == 0")
	for (var/wi = 1 to 160)
		warp_craft.offset_tick()
		if (warp_craft.turning_to)
			warp_craft.finish_turn()
		if (warp_craft.body.heading() == NORTH && isnull(warp_craft.steer_to))
			break
	hydro_check(warp_craft.v_rel == 0 && warp_craft.body.heading() == NORTH && warp_tiller.x == wx0 && warp_tiller.y == wy0, "dockside warping pivots unpowered hull to NORTH without forward runaway (tiller at [warp_tiller.x],[warp_tiller.y])")
	qdel(comp)
	qdel(warper)
	qdel(warp_tiller)

	// ---- 5. Head-tide vs. tail-tide ground speed & unpowered drift ----
	brick.course_square()
	brick.set_anchor(FALSE)
	brick.set_speed(VESSEL_SPEED_HALF)
	brick.v_rel = brick.commanded_water_speed()

	naval_test_tide_vector = list(0.8, 0)
	brick.hydro_step(0.05)
	var/v_rel_tail = brick.v_rel
	var/vg_tail = brick.ground_along_speed()

	naval_test_tide_vector = list(-0.8, 0)
	brick.hydro_step(0.05)
	var/v_rel_head = brick.v_rel
	var/vg_head = brick.ground_along_speed()

	hydro_check(abs(v_rel_tail - v_rel_head) < 0.05 && vg_tail > v_rel_tail + 0.7 && vg_head < v_rel_head - 0.7 && vg_tail > vg_head + 1.5, "water-relative v_rel stays invariant while tail-tide gains ground speed and head-tide loses ground speed (v_rel=[round(v_rel_tail, 0.01)], tail=[round(vg_tail, 0.01)], head=[round(vg_head, 0.01)])")

	qdel(main_eng.fueltank)
	qdel(main_eng)
	qdel(aux_eng.fueltank)
	qdel(aux_eng)
	brick.set_speed(VESSEL_SPEED_STOP)
	brick.v_rel = 0
	naval_test_tide_vector = list(0.6, -0.3)
	brick.hydro_step(0.05)
	hydro_check(brick.v_rel == 0 && abs(brick.v_ground_x - 0.6) < 0.01 && abs(brick.v_ground_y - (-0.3)) < 0.01, "unpowered unanchored hull has v_rel == 0 and drifts gently with environmental vector")

	var/obj/structure/hull_anchor/iron_anc = new(locate(21, 31, 2))
	brick.set_anchor(TRUE)
	brick.hydro_step(0.05)
	hydro_check(brick.env_drift_x == 0 && brick.env_drift_y == 0 && brick.v_ground_x == 0 && brick.v_ground_y == 0 && brick.anchored_tidal_flow() > 0.5, "anchored hull within holding limits has 0 ground drift while preserving tidal rudder flow")
	naval_test_tide_vector = null
	qdel(iron_anc)
	qdel(brick_tiller)

/proc/hydro_run()
	var/caught = null
	try
		hydro_run_checks()
		probe_guard_finish()
	catch(var/exception/e)
		caught = "[e] [e.file]:[e.line]"
		hydro_check(FALSE, "exception [caught]")
	var/verdict = probe_guard_verdict(caught)
	if (verdict)
		hydro_failures = max(1, hydro_failures)
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = hydro_failures, "runtime_error" = hydro_runtime_error, "verdict" = verdict, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		hydro_setup_world()
	catch(var/exception/e)
		hydro_check(FALSE, "setup exception [e] [e.file]:[e.line]")
	hydro_run()
