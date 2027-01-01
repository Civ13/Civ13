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

	// ---- 6. Dead Slow Ahead precision docking creep & sub-half-tile stopping ----
	var/obj/structure/hull_tiller/creep_tiller = hydro_build_hull(18, 20, 5, 3, "CreepLaunch", EAST)
	var/datum/craft/creep = creep_tiller.craft
	var/obj/structure/engine/internal/hotbulb/creep_eng = hydro_fit_engine(locate(19, 21, 2), 400, TRUE, TRUE)
	var/mob/living/human/hydro_probe/skipper = new(locate(18, 20, 2))
	creep.set_anchor(FALSE)

	creep_tiller.helm_choice(skipper, "Slow ahead")
	var/v_cmd_slow = creep.commanded_water_speed()
	creep_tiller.helm_choice(skipper, "Dead slow ahead")
	var/v_cmd_dead_slow = creep.commanded_water_speed()
	var/list/mfd_r = creep_tiller.mfd_reading("HELM", skipper, null)
	hydro_check(creep.dead_slow && creep.speed == VESSEL_SPEED_SLOW && abs(v_cmd_dead_slow - (10 / VESSEL_BASE_DELAY_DEAD_SLOW)) < 0.01 && v_cmd_dead_slow < v_cmd_slow * 0.40 && findtext(creep_tiller.status_text(), "dead slow ahead") && mfd_r["dead_slow"] && ("Dead slow ahead" in mfd_r["controls"]), "Dead Slow Ahead commands [round(v_cmd_dead_slow, 0.01)] tiles/s (<40% of Slow Ahead [round(v_cmd_slow, 0.01)] tiles/s) and updates tiller status + HELM MFD")

	var/cx_start = creep_tiller.x
	for (var/ci = 1 to 120)
		creep.offset_tick()
		if (creep_tiller.x >= cx_start + 2)
			break
	var/x_at_stop_ring = creep_tiller.x + (creep_tiller.step_x / 32)
	hydro_check(creep_tiller.x == cx_start + 2 && creep.v_rel > 0.8 && creep.v_rel <= v_cmd_dead_slow + 0.05, "Dead Slow Ahead creeps forward 2 tiles smoothly without overshooting (x=[creep_tiller.x], v_rel=[round(creep.v_rel, 0.02)] tiles/s)")

	creep_tiller.helm_choice(skipper, "All stop")
	for (var/si = 1 to 80)
		creep.offset_tick()
		if (!creep.hop_timer && creep.v_rel == 0)
			break
	var/x_settled = creep_tiller.x + (creep_tiller.step_x / 32)
	hydro_check(!creep.dead_slow && creep.v_rel == 0 && (x_settled - x_at_stop_ring) < 0.55, "Dead Slow Ahead -> All Stop settles within half a tile (overshoot=[round(x_settled - x_at_stop_ring, 0.02)] tiles)")

	// Switching via HELM MFD order to Dead slow ahead and back to Slow ahead clears dead_slow cleanly.
	var/datum/mfd/mfd_view = new
	hydro_check(isnull(creep_tiller.mfd_order("HELM", "control", "Dead slow ahead", skipper, mfd_view)) && creep.dead_slow && creep.speed == VESSEL_SPEED_SLOW, "HELM MFD control rings Dead slow ahead")
	hydro_check(isnull(creep_tiller.mfd_order("HELM", "control", "Slow ahead", skipper, mfd_view)) && !creep.dead_slow && creep.speed == VESSEL_SPEED_SLOW && abs(creep.commanded_water_speed() - v_cmd_slow) < 0.01, "ringing Slow ahead clears dead_slow and restores full Slow Ahead speed")
	creep.set_speed(VESSEL_SPEED_STOP)
	creep.v_rel = 0
	qdel(mfd_view)

	// ---- 7. Slow Astern clearance with solid pier/shore directly ahead and alongside ----
	// Place solid dry land directly 1 tile EAST (ahead of bow at x = creep_tiller.x + 5).
	var/bow_front_x = creep_tiller.x + 5
	var/list/pier_ahead = list()
	for (var/py = 19, py <= 23, py++)
		var/turf/PT = locate(bow_front_x, py, 2)
		PT.ChangeTurf(/turf/floor/beach/sand, FALSE, FALSE)
		pier_ahead += PT

	// 7a. From dead stop flush against land ahead + onshore tide pushing +0.35 tiles/s EAST into the land ahead:
	naval_test_tide_vector = list(0.35, 0)
	var/ast_x0 = creep_tiller.x
	creep_tiller.helm_choice(skipper, "Slow astern")
	hydro_check(creep.astern && creep.speed == VESSEL_SPEED_SLOW, "hull nosed against land ahead accepts Slow Astern order")
	for (var/ai = 1 to 140)
		creep.offset_tick()
		if (creep_tiller.x <= ast_x0 - 2)
			break
	hydro_check(creep.astern && creep.speed == VESSEL_SPEED_SLOW && creep_tiller.x <= ast_x0 - 2 && creep.v_rel < -1.0, "Slow Astern backs cleanly off leeward land ahead despite +0.35 tiles/s onshore current (x: [ast_x0] -> [creep_tiller.x], v_rel=[round(creep.v_rel, 0.02)])")

	// 7b. Coasting forward (v_rel = +2.2 tiles/s EAST) directly into the pier ahead when captain rings Slow Astern:
	naval_test_tide_vector = null
	creep.set_speed(VESSEL_SPEED_STOP)
	creep.v_rel = 0
	creep.offset_square()
	// Move back flush against bow_front_x - 5 (bow at bow_front_x - 1, land at bow_front_x).
	creep.body.move_to(bow_front_x - 5, 20, EAST)
	creep.v_rel = 2.2
	creep.hydro_active = TRUE
	creep_tiller.helm_choice(skipper, "Slow astern")
	for (var/bi = 1 to 120)
		creep.offset_tick()
		if (creep_tiller.x <= bow_front_x - 7)
			break
	hydro_check(creep.astern && creep.speed == VESSEL_SPEED_SLOW && creep_tiller.x <= bow_front_x - 7 && creep.v_rel < -1.0, "ringing Slow Astern while still coasting forward into land ahead brakes against the fender and backs away without All Stop (x=[creep_tiller.x], v_rel=[round(creep.v_rel, 0.02)])")

	// 7c. Lateral quay wall alongside starboard beam (y = 19) with cross-tide pushing SOUTH into quay while backing WEST:
	var/list/quay_side = list()
	for (var/qx = creep_tiller.x - 4, qx <= creep_tiller.x + 5, qx++)
		var/turf/QT = locate(qx, 19, 2)
		QT.ChangeTurf(/turf/floor/beach/sand, FALSE, FALSE)
		quay_side += QT
	creep.set_speed(VESSEL_SPEED_STOP)
	creep.v_rel = 0
	creep.offset_square()
	naval_test_tide_vector = list(0, -0.35)
	var/lat_x0 = creep_tiller.x
	creep_tiller.helm_choice(skipper, "Slow astern")
	for (var/li = 1 to 120)
		creep.offset_tick()
		if (creep_tiller.x <= lat_x0 - 2)
			break
	hydro_check(creep.astern && creep.speed == VESSEL_SPEED_SLOW && creep_tiller.x <= lat_x0 - 2 && creep_tiller.y == 20, "Slow Astern slides smoothly along a lateral quay wall under cross-current without All Stop (x: [lat_x0] -> [creep_tiller.x])")
	naval_test_tide_vector = null

	// 7d. Genuine obstacle ASTERN (WEST of stern) still triggers All Stop with 'astern at' refusal wording:
	var/stern_block_x = creep_tiller.x - 1
	var/turf/ST = locate(stern_block_x, 20, 2)
	ST.ChangeTurf(/turf/floor/beach/sand, FALSE, FALSE)
	for (var/di = 1 to 40)
		creep.offset_tick()
		if (creep.speed == VESSEL_SPEED_STOP)
			break
	hydro_check(creep.speed == VESSEL_SPEED_STOP && !creep.astern && findtext(creep.last_refusal, "astern at [stern_block_x],20"), "genuine obstacle behind the stern stops Slow Astern with 'astern at' refusal ([creep.last_refusal])")

	ST.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	for (var/turf/PT in pier_ahead)
		PT.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	for (var/turf/QT in quay_side)
		QT.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	qdel(creep_eng.fueltank)
	qdel(creep_eng)
	qdel(skipper)
	qdel(creep_tiller)

	// ---- 8. Modular frame ship Dead Slow Ahead & Reverse away from land/grace-wall ahead ----
	var/list/mod_frames = list()
	for (var/fx = 29, fx <= 31, fx++)
		for (var/fy = 12, fy <= 13, fy++)
			mod_frames += new /obj/structure/vehicleparts/frame/ship(locate(fx, fy, 2))
	var/obj/structure/vehicleparts/shipwheel/mod_wheel = new(locate(31, 12, 2))
	mod_wheel.anchored = TRUE
	new /obj/structure/vehicleparts/movement/sail/premade(locate(29, 13, 2))
	var/obj/structure/vehicleparts/axis/ship/mod_ship = new(locate(30, 12, 2))
	var/asm_err = mod_ship.assemble(EAST)
	hydro_check(isnull(asm_err), "modular frame ship assembled facing EAST ([asm_err || "ok"])")
	var/obj/structure/engine/internal/diesel/mod_eng = new(locate(30, 12, 2))
	mod_eng.maxpower = 400
	mod_eng.anchored = TRUE
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/mod_tank = new(locate(30, 12, 2))
	mod_tank.anchored = TRUE
	mod_tank.reagents.add_reagent("diesel", 200, safety = TRUE)
	mod_eng.fueltank = mod_tank
	mod_eng.on = TRUE
	mod_ship.engine = mod_eng
	mod_ship.components |= mod_eng
	mod_ship.anchor = FALSE
	var/mob/living/human/hydro_probe/helmsman = new(get_turf(mod_wheel))

	// Dead Slow Ahead via modular shipwheel:
	mod_wheel.wheel_order(helmsman, list("set_dead_slow" = "1"))
	hydro_check(mod_ship.dead_slow && mod_ship.moving && mod_ship.currentspeed == 1 && mod_wheel.speed2text() == "Dead Slow Ahead" && mod_ship.ship_step_delay() == VESSEL_BASE_DELAY_DEAD_SLOW - 1, "modular frame ship wheel sets Dead Slow Ahead at [VESSEL_BASE_DELAY_DEAD_SLOW] ds/tile ([mod_ship.ship_step_delay() + 1])")

	// Place solid land AND a grace-wall blocking area 1 tile EAST (ahead of current bow) while water WEST (astern) is clear:
	var/bow_ahead_x = mod_ship.x + 2
	var/list/ahead_mod_turfs = list(locate(bow_ahead_x, 12, 2), locate(bow_ahead_x, 13, 2))
	var/area/caribbean/no_mans_land/invisible_wall/grace_area = locate(/area/caribbean/no_mans_land/invisible_wall) || new /area/caribbean/no_mans_land/invisible_wall
	var/area/old_ahead_area = null
	for (var/turf/AT in ahead_mod_turfs)
		if (!old_ahead_area)
			old_ahead_area = AT.loc
		AT.ChangeTurf(/turf/floor/beach/sand, FALSE, FALSE)
		grace_area.contents.Add(AT)
	map.caribbean_blocking_area_types = list(/area/caribbean/no_mans_land/invisible_wall)

	mod_wheel.wheel_order(helmsman, list("set_reversed" = "1"))
	var/mod_x_before = mod_ship.x
	var/rev_check_ok = mod_ship.do_vehicle_check()
	var/rev_move_ok = rev_check_ok && mod_ship.do_move()
	hydro_check(mod_ship.reverse && !mod_ship.dead_slow && rev_check_ok && rev_move_ok && mod_ship.x == mod_x_before - 1, "modular frame ship in reverse backs away cleanly with land and grace-wall directly ahead of bow (x: [mod_x_before] -> [mod_ship.x])")

	map.caribbean_blocking_area_types = list()
	for (var/turf/AT in ahead_mod_turfs)
		if (old_ahead_area)
			old_ahead_area.contents.Add(AT)
		AT.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	mod_ship.stopmovementloop()
	qdel(helmsman)
	qdel(mod_tank)
	qdel(mod_eng)
	qdel(mod_ship)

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
