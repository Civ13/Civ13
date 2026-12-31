#include "../probe_support/probe_guard.dm"

// Black-box acceptance, speed-calibration (real world.time at tick_lag = 0.4),
// weather/water/crewing edge-case, and persistence regression probe across
// boats, built hulls, carriers, frame ships, submarines, submersibles,
// aircraft, gliders, airships, amphibious APCs, land vehicles, and trains.

/world
	hub = ""
	hub_password = ""
	maxx = 120
	maxy = 60
	maxz = 3
	fps = 25
	turf = /turf
	area = /area
	visibility = 0
	sleep_offline = FALSE

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/speed_probe
	building_levels = TRUE
/obj/map_metadata/speed_probe/New()
	return
/obj/map_metadata/speed_probe/is_node_done(faction, node_id)
	return TRUE

/obj/map_metadata/nomads/ocean/speed_probe
	ocean = "pacific"
	building_levels = FALSE
/obj/map_metadata/nomads/ocean/speed_probe/New()
	return

/obj/map_metadata/nomads/barren/speed_probe
	building_levels = FALSE
/obj/map_metadata/nomads/barren/speed_probe/New()
	return

/obj/machinery/calib_dense_block
	name = "heavy machine"
	density = TRUE
	anchored = TRUE

/obj/structure/calib_dense_struct
	name = "heavy bulkhead"
	density = TRUE
	anchored = TRUE

/mob/living/human/speed_probe_pedaler/New(newloc)
	icon_update = FALSE
	..(newloc)
	icon_update = FALSE
	stats = list("stamina" = list(100, 100))
/mob/living/human/speed_probe_pedaler/update_icons()
	return
/mob/living/human/speed_probe_pedaler/handle_hud_list()
	return
/mob/living/human/speed_probe_pedaler/Life()
	return
/mob/living/human/speed_probe_pedaler/ssd_check()
	return FALSE

/mob/living/human/speed_probe
	var/probe_ssd = FALSE

/mob/living/human/speed_probe/handle_hud_list()
	return

/mob/living/human/speed_probe/New(newloc)
	loc = newloc
	species = new /datum/species/human
	body_build = new /datum/body_build
	stats = list("stamina" = list(100, 100))
	icon_update = FALSE
	human_mob_list |= src
/mob/living/human/speed_probe/update_icons()
	return
/mob/living/human/speed_probe/update_hair(update_icons = 1)
	return
/mob/living/human/speed_probe/update_body(update_icons = 1, forced = FALSE)
	return
/mob/living/human/speed_probe/regenerate_icons()
	return
/mob/living/human/speed_probe/ssd_check()
	return probe_ssd
/mob/living/human/speed_probe/can_walk_seabed()
	return TRUE
/mob/living/human/speed_probe/seabed_diving_rating()
	return SEA_ZONE_OPEN

var/calib_failures = 0
var/calib_runtime_error = FALSE
var/calib_ocean_watched = FALSE

/datum/vehicle_offset/hull/watched()
	return calib_ocean_watched

/proc/calib_check(condition, label)
	if (!condition)
		calib_failures++
	probe_guard_check(condition, label)
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
	return condition

/world/Error(exception/e)
	calib_runtime_error = TRUE
	var/msg = "exception in callback: [e] [e.file]:[e.line]"
	probe_guard_fail(msg)
	world.log << "FAIL: [msg]"

// Advance both native sleep-based loops and addtimer()/SStimer loops on real world.time.
/proc/calib_step_ticks(ticks = 1)
	var/datum/subsystem/timer/SS = timer_subsystem()
	for (var/i = 1 to ticks)
		sleep(world.tick_lag)
		if (SS)
			SS.fire(FALSE)

/proc/calib_setup_world()
	config = new
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.destroyed_event = new /decl/observ/destroyed
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	job_master = new /datum/controller/occupations()
	ticker = new
	ticker.current_state = GAME_STATE_PLAYING
	processes.time_of_day = new
	processes.weather = new
	movementMachine = new
	initialize_chemical_reagents()
	initialize_chemical_reactions()
	map = new /obj/map_metadata/speed_probe
	map.ID = MAP_NOMADS_CONTINENTAL
	map.persistence = TRUE
	map.times_of_day = list("Morning", "Evening")
	times_of_day = map.times_of_day
	season = "SUMMER"
	time_of_day = "Morning"
	map.winddirection = "East"
	map.windspeedvar = 2
	game_id = "synthetic-speed-calibration"
	map_storage.record_compiled_dimensions()
	if (!research_nodes.len)
		build_research_tree()

// Build world terrain:
// z1: rock everywhere (enables seabed/water storeys under z2 deep sea)
// z2: x 1..19 dirt (road at y 10..20), x 20 sand shore, x 21..24 shallow water, x 25..120 deep ocean
// z3: open sky everywhere
/proc/calib_build_terrain()
	var/area/caribbean/nomads/semiarid/land_area = new
	var/area/caribbean/nomads/ocean/sea_area = new
	for (var/x = 1 to world.maxx)
		for (var/y = 1 to world.maxy)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall, FALSE, FALSE)
			var/turf/W = locate(x, y, 2)
			if (x <= 19)
				land_area.contents += W
				W.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)
			else if (x == 20)
				land_area.contents += W
				W.ChangeTurf(/turf/floor/beach/sand, FALSE, FALSE)
			else if (x <= 24)
				sea_area.contents += W
				W.ChangeTurf(/turf/floor/beach/water, FALSE, FALSE)
			else
				sea_area.contents += W
				W.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
			var/turf/S = locate(x, y, 3)
			S.ChangeTurf(/turf/sky/building, FALSE, FALSE)

/proc/calib_seat_driver(obj/structure/vehicle/V, mob/living/human/H)
	H.driver = FALSE
	H.driver_vehicle = null
	H.buckled = null
	H.forceMove(V.loc)
	V.ontop |= H
	if (V.dwheel)
		H.put_in_active_hand(V.dwheel)
	V.take_driver_seat(H)

// Measures real world.time ds/tile over target_tiles along dir for unwheeled /obj/structure/vehicle/raft via processmove().
/proc/calib_measure_raft(obj/structure/vehicle/V, dir, target_tiles = 6, max_ds = 180)
	var/start_x = V.x
	var/start_y = V.y
	if (V.driver)
		V.driver.set_dir(dir)
	V.lastmove = world.time
	var/t_first = null
	var/guard = 0
	var/moved = 0
	var/t_start = world.time
	while (moved < target_tiles && (world.time - t_start) < max_ds && guard++ < 600)
		V.processmove(dir)
		var/now_moved = abs(V.x - start_x) + abs(V.y - start_y)
		if (now_moved > 0 && isnull(t_first))
			t_first = world.time
		moved = now_moved
		if (moved >= target_tiles)
			break
		calib_step_ticks(1)
	var/elapsed = isnull(t_first) ? 999 : (world.time - t_first)
	if (moved < target_tiles)
		world.log << "DEBUG raft [V.type] moved=[moved] at=[V.x],[V.y] driver=[V.driver] delay=[V.vehicle_m_delay] check=[V.do_vehicle_check()]"
	return moved >= target_tiles ? (elapsed / max(1, moved - 1)) : 999

// Measures real world.time ds/tile over target_tiles along dir for wheeled/looped /obj/structure/vehicle.
/proc/calib_measure_legacy(obj/structure/vehicle/V, dir, target_tiles = 6, max_ds = 180)
	var/start_x = V.x
	var/start_y = V.y
	if (V.driver)
		V.driver.set_dir(dir)
	var/t0 = world.time
	var/t_first = null
	V.startmovementloop()
	var/guard = 0
	var/moved = 0
	while (moved < target_tiles && (world.time - t0) < max_ds && guard++ < 600)
		var/now_moved = abs(V.x - start_x) + abs(V.y - start_y)
		if (now_moved > 0 && isnull(t_first))
			t_first = world.time
		moved = now_moved
		if (moved >= target_tiles)
			break
		calib_step_ticks(1)
	var/elapsed = isnull(t_first) ? 999 : (world.time - t_first)
	if (moved < target_tiles)
		world.log << "DEBUG legacy [V.type] moved=[moved] at=[V.x],[V.y] moving=[V.moving] driver=[V.driver] delay=[V.vehicle_m_delay] speed=[V.axis ? V.axis.currentspeed : -1]"
	V.stopmovementloop()
	calib_step_ticks(4)
	return moved >= target_tiles ? (elapsed / max(1, moved - 1)) : 999

// Measures real world.time ds/tile for an axis vehicle over target_tiles.
/proc/calib_measure_axis(obj/structure/vehicleparts/axis/A, target_tiles = 6, max_ds = 180)
	var/start_x = A.x
	var/start_y = A.y
	var/t0 = world.time
	var/t_first = null
	A.startmovementloop()
	var/guard = 0
	var/moved = 0
	while (moved < target_tiles && (world.time - t0) < max_ds && guard++ < 600)
		var/now_moved = abs(A.x - start_x) + abs(A.y - start_y)
		if (now_moved > 0 && isnull(t_first))
			t_first = world.time
		moved = now_moved
		if (moved >= target_tiles)
			break
		calib_step_ticks(1)
	var/elapsed = isnull(t_first) ? 999 : (world.time - t_first)
	if (moved < target_tiles)
		world.log << "DEBUG axis [A.type] moved=[moved] at=[A.x],[A.y] moving=[A.moving] delay=[A.vehicle_m_delay] speed=[A.currentspeed]"
	A.stopmovementloop()
	calib_step_ticks(4)
	return moved >= target_tiles ? (elapsed / max(1, moved - 1)) : 999

// Builds a simple 2x3 modular land or ship axis without workshop/research overhead.
/proc/calib_build_modular(x, y, z, axis_type, frame_type, dir_face = EAST, wheels_type = /obj/structure/vehicleparts/movement, engine_type = /obj/structure/engine/internal/diesel)
	for (var/dx = 0 to 1)
		for (var/dy = 0 to 2)
			new frame_type(locate(x + dx, y + dy, z))
	var/obj/structure/engine/internal/E = new engine_type(locate(x, y + 1, z))
	E.anchored = FALSE
	E.maxpower = max(E.maxpower, 500)
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/small/FT = new(locate(x + 1, y + 1, z))
	FT.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
	E.fueltank = FT
	E.connections |= FT
	if (ispath(axis_type, /obj/structure/vehicleparts/axis/ship))
		var/obj/structure/vehicleparts/shipwheel/SW = new(locate(x + 1, y, z))
		SW.anchored = TRUE
	else
		var/obj/structure/bed/chair/drivers/D = new(locate(x + 1, y, z))
		D.anchored = FALSE
		for (var/tx in list(x, x + 1))
			for (var/ty in list(y, y + 2))
				new wheels_type(locate(tx, ty, z))
	var/obj/structure/vehicleparts/axis/A = new axis_type(locate(x, y, z))
	var/why = A.assemble(dir_face)
	calib_check(isnull(why), "assembled [axis_type] ([why])")
	return A

// ---- 1. M1 Helpers & Human Baseline ----
/proc/calib_m1_and_baseline()
	var/mob/living/human/speed_probe/walker = new(locate(10, 10, 2))
	var/walk_ds = walker.get_walk_delay()
	calib_check(walk_ds >= 2.8, "human walk baseline is >= 2.8 ds/tile ([walk_ds])")
	qdel(walker)

	// Wind groundspeed helper checks (set uniform grid wind so bilinear value_at reads 10 m/s)
	var/turf/T = locate(40, 30, 2)
	var/datum/weather_air_grid/G = weather_air_grid()
	for (var/k = 1 to G.wind_x.len)
		G.wind_x[k] = 10 // blowing East (+10 m/s)
		G.wind_y[k] = 0
	var/tailwind = vehicle_wind_groundspeed_factor(EAST, T, 20)
	var/headwind = vehicle_wind_groundspeed_factor(WEST, T, 20)
	calib_check(tailwind < 1 && headwind > 1, "shared wind factor speeds tailwind ([tailwind]) and slows headwind ([headwind])")
	var/drift_dir = vehicle_crosswind_drift_dir(NORTH, T, AIRCRAFT_CROSSWIND_DRIFT_MS)
	calib_check(drift_dir == EAST, "crosswind from west pushes northbound craft east ([drift_dir])")
	for (var/k = 1 to G.wind_x.len)
		G.wind_x[k] = 0
		G.wind_y[k] = 0

	// Glaze traction helper checks
	var/turf/road = locate(10, 15, 2)
	var/ridx = G.cell_of(road)
	for (var/k = 1 to G.temp.len)
		G.temp[k] = -2
	G.glaze_until[ridx] = world.time + 1000
	G.glaze_active_count = 1
	calib_check(weather_glazed_at(road) && vehicle_glaze_traction(road, FALSE) == "glaze", "glazed outdoor road reports glaze traction")
	calib_check(vehicle_glaze_delay_mult(road, TRUE) < vehicle_glaze_delay_mult(road, FALSE), "tracked glaze drag ([vehicle_glaze_delay_mult(road, TRUE)]) is milder than wheeled ([vehicle_glaze_delay_mult(road, FALSE)])")
	G.glaze_until[ridx] = 0
	G.glaze_active_count = 0
	for (var/k = 1 to G.temp.len)
		G.temp[k] = 18
	weather_air = null

// ---- 2. M2 Small Boats, Disconnect Cutoff & Canals ----
/proc/calib_small_boats()
	var/mob/living/human/speed_probe/crew1 = new(locate(22, 10, 2))
	var/mob/living/human/speed_probe/crew2 = new(locate(22, 10, 2))

	// Dugout canoe (in shallow water x=22): solo <= 2.8 ds/tile, 2-crew <= 2.0 ds/tile
	var/obj/structure/vehicle/raft/dugout/dugout = new(locate(22, 10, 2))
	calib_seat_driver(dugout, crew1)
	var/solo_ds = calib_measure_raft(dugout, NORTH, 6)
	calib_check(solo_ds <= 2.85, "dugout solo paddles faster than walking ([solo_ds] ds/tile)")
	dugout.forceMove(locate(22, 10, 2))
	crew1.forceMove(dugout.loc)
	crew2.forceMove(dugout.loc)
	dugout.ontop |= crew2
	var/two_ds = calib_measure_raft(dugout, NORTH, 6)
	calib_check(two_ds <= 2.05 && two_ds < solo_ds, "2-crew dugout beats 2.0 ds/tile and outpaces solo ([two_ds] vs [solo_ds])")
	dugout.ontop -= crew2
	// Dynamic 2-crew update_step_delay() while underway
	dugout.forceMove(locate(22, 10, 2))
	crew1.forceMove(dugout.loc)
	crew2.forceMove(dugout.loc)
	crew1.set_dir(NORTH)
	dugout.startmovementloop()
	var/dyn_solo = dugout.vehicle_m_delay
	crew2.forceMove(dugout.loc)
	dugout.ontop |= crew2
	dugout.update_step_delay()
	var/dyn_two = dugout.vehicle_m_delay
	dugout.ontop -= crew2
	dugout.update_step_delay()
	var/dyn_back = dugout.vehicle_m_delay
	dugout.stopmovementloop()
	calib_check(dyn_two < dyn_solo && dyn_back > dyn_two, "2-crew dugout dynamically updates step delay ([dyn_solo] -> [dyn_two] -> [dyn_back])")
	qdel(dugout)

	// Outrigger canoe: paddle <= 2.4, 400cc motor >= 1.6 ds/tile and faster than paddle
	var/obj/structure/vehicle/raft/dugout/outrigger/out = new(locate(30, 32, 2))
	calib_seat_driver(out, crew1)
	var/out_paddle_ds = calib_measure_raft(out, EAST, 6)
	calib_check(out_paddle_ds <= 2.45, "outrigger paddle beats 2.4 ds/tile ([out_paddle_ds])")
	var/obj/structure/engine/internal/diesel/ob = new(out)
	ob.enginesize = 400
	ob.maxpower *= 0.4
	ob.fuelefficiency *= 0.4
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/small/otank = new(out)
	otank.reagents.add_reagent("diesel", 80, safety = TRUE)
	out.engine = ob
	out.fueltank = otank
	ob.fueltank = otank
	ob.on = TRUE
	out.forceMove(locate(30, 32, 2))
	crew1.forceMove(out.loc)
	var/out_motor_ds = calib_measure_raft(out, EAST, 6)
	calib_check(abs(out.motor_delay() - 1.6) < 0.01 && out_motor_ds >= 1.55 && out_motor_ds <= 1.85 && out_motor_ds < out_paddle_ds, "400cc outrigger motor calibrated to 1.6 ds/tile ([out_motor_ds], delay [out.motor_delay()])")
	qdel(out)

	// Engineless /boat: wheel/attack_self must paddle instead of stranding, and unconscious/dead cutoff must not runtime
	var/obj/structure/vehicle/boat/skiff = new(locate(30, 34, 2))
	calib_seat_driver(skiff, crew1)
	calib_check(!skiff.engine, "plain /boat spawns without an engine")
	skiff.dwheel.attack_self(crew1)
	calib_check(skiff.moving && skiff.axis.currentspeed >= 1, "engineless /boat wheel/attack_self engages paddling rather than stranding")
	skiff.stopmovementloop()
	var/skiff_paddle_ds = calib_measure_legacy(skiff, EAST, 5)
	calib_check(skiff_paddle_ds <= 2.45, "unpowered /boat paddles at <= 2.45 ds/tile ([skiff_paddle_ds])")
	skiff.forceMove(locate(30, 34, 2))
	crew1.forceMove(skiff.loc)
	crew1.set_dir(EAST)
	skiff.startmovementloop()
	crew1.stat = UNCONSCIOUS
	calib_step_ticks(8)
	calib_check(!skiff.moving, "watched /boat cuts off immediately on unconscious driver")
	crew1.stat = CONSCIOUS
	qdel(skiff)
	var/obj/structure/vehicle/boat/skiff_dead = new(locate(30, 34, 2))
	var/mob/living/human/speed_probe/crew_dead = new(skiff_dead.loc)
	calib_seat_driver(skiff_dead, crew_dead)
	crew_dead.set_dir(EAST)
	skiff_dead.startmovementloop()
	crew_dead.stat = DEAD
	calib_step_ticks(8)
	calib_check(!skiff_dead.moving, "watched /boat cuts off cleanly on dead driver without null.driver runtime")
	qdel(crew_dead)
	qdel(skiff_dead)

	// Powered /boat/b400 gears 1..3
	var/obj/structure/vehicle/boat/b400/b400 = new(locate(30, 36, 2))
	calib_step_ticks(8)
	b400.fueltank.reagents.add_reagent("diesel", 80, safety = TRUE)
	b400.engine.on = TRUE
	calib_seat_driver(b400, crew1)
	b400.axis.currentspeed = b400.axis.speedlist.len
	b400.vehicle_m_delay = b400.axis.get_speed()
	var/b400_top_ds = calib_measure_legacy(b400, EAST, 6)
	calib_check(b400_top_ds <= 1.65, "b400 top gear hits <= 1.65 ds/tile ([b400_top_ds])")
	qdel(b400)

	// RHIB: 4 gears preserved after check_enginepower(400), top <= 1.2 ds/tile
	var/obj/structure/vehicle/boat/rhib/premade/rhib = new(locate(30, 38, 2))
	calib_step_ticks(8)
	rhib.axis.check_enginepower(400)
	calib_check(rhib.axis.speedlist.len == 4, "RHIB check_enginepower(400) preserves all 4 gears ([rhib.axis.speedlist.len])")
	rhib.engine.on = TRUE
	calib_seat_driver(rhib, crew1)
	rhib.axis.currentspeed = 4
	rhib.vehicle_m_delay = rhib.axis.get_speed()
	var/rhib_top_ds = calib_measure_legacy(rhib, EAST, 6)
	calib_check(rhib_top_ds <= 1.25, "RHIB top gear hits <= 1.25 ds/tile ([rhib_top_ds])")

	// Immediate disconnect/incapacitation/SSD cutoff on next movement step
	rhib.forceMove(locate(30, 38, 2))
	crew1.forceMove(rhib.loc)
	rhib.axis.currentspeed = 4
	rhib.vehicle_m_delay = rhib.axis.get_speed()
	crew1.set_dir(EAST)
	rhib.startmovementloop()
	crew1.stat = UNCONSCIOUS
	var/x_at_drop = rhib.x
	calib_step_ticks(6)
	calib_check(!rhib.moving && abs(rhib.x - x_at_drop) <= 1, "incapacitated driver halts fast boat immediately without 20ds wait (moved [abs(rhib.x - x_at_drop)])")
	crew1.stat = CONSCIOUS
	rhib.forceMove(locate(30, 38, 2))
	crew1.forceMove(rhib.loc)
	rhib.axis.currentspeed = 4
	rhib.vehicle_m_delay = rhib.axis.get_speed()
	crew1.set_dir(EAST)
	rhib.startmovementloop()
	crew1.ckey = "speed_probe"
	crew1.probe_ssd = TRUE
	calib_step_ticks(8)
	calib_check(!rhib.moving, "watched RHIB cuts off immediately when driver SSDs")
	crew1.probe_ssd = FALSE
	crew1.ckey = null
	qdel(rhib)

	// Sailboat: glides, speed <= 2.4 on reach, swamped_refusal
	var/obj/structure/vehicle/boat/sailboat/sailer = new(locate(30, 40, 2))
	map.winddirection = "North"
	map.windspeedvar = 3
	calib_seat_driver(sailer, crew1)
	crew1.set_dir(EAST)
	sailer.set_dir(EAST)
	sailer.sails_on = TRUE
	sailer.check_sails()
	var/sx0 = sailer.x
	var/st0 = null
	var/swait0 = world.time
	var/sguard = 0
	while (sailer.x - sx0 < 6 && (world.time - swait0) < 120 && sguard++ < 300)
		calib_step_ticks(1)
		if (sailer.x > sx0 && isnull(st0))
			st0 = world.time
	var/sail_ds = (!isnull(st0) && (sailer.x - sx0) >= 6) ? (world.time - st0) / max(1, (sailer.x - sx0) - 1) : 999
	if (sail_ds > 2.45)
		world.log << "DEBUG sailer moved=[sailer.x - sx0] wind=[weather_wind_at(sailer)] dir=[weather_wind_dir_at(sailer)] interval=[sailer.sail_step_interval]"
	calib_check(sail_ds <= 2.45, "sailboat on beam reach sails at <= 2.45 ds/tile ([sail_ds])")
	sailer.sails_on = FALSE
	sailer.check_sails()
	sailer.stopmovementloop()
	sailer.unbuckle_mob()
	crew1.forceMove(sailer.loc)
	crew1.anchored = FALSE
	if (crew1.get_active_hand())
		crew1.drop_from_inventory(crew1.get_active_hand())
	crew1.l_hand = null
	crew1.r_hand = null
	sailer.bilge = 3
	sailer.bilge_water = 3
	var/obj/item/weapon/reagent_containers/glass/bucket/bail_bucket = new(crew1)
	if (crew1.hand)
		crew1.l_hand = bail_bucket
	else
		crew1.r_hand = bail_bucket
	var/bailed = sailer.small_craft_bail(crew1, bail_bucket)
	crew1.l_hand = null
	crew1.r_hand = null
	calib_check(bailed > 0 && sailer.bilge == 0 && sailer.bilge_water == 0, "small_craft_bail() drains both bilge and bilge_water ([bailed], bilge=[sailer.bilge], bilge_water=[sailer.bilge_water], hand=[crew1.get_active_hand() == bail_bucket], ref=[sailer.small_craft_work_refusal(crew1)], rdy=[sailer.small_craft_bucket_ready(bail_bucket)])")
	qdel(bail_bucket)
	calib_seat_driver(sailer, crew1)
	sailer.bilge_water = sailer.max_bilge + 10
	calib_check(sailer.swamped_refusal() && !sailer.sail_step(), "swamped sailboat refuses sail_step()")
	qdel(sailer)
	qdel(crew1)
	qdel(crew2)

// ---- 3. M3 Built Sea Hulls, Carriers & Built Airships ----
/proc/calib_built_hulls_and_airships()
	for (var/x = 40 to 43)
		for (var/y = 20 to 21)
			var/obj/covers/repairedfloor/ship/P = new(locate(x, y, 2))
			P.updateturf()
	var/obj/structure/hull_tiller/tiller = new(locate(40, 20, 2))
	calib_check(isnull(tiller.commission("SpeedWren", EAST)) && tiller.craft, "built hull SpeedWren commissioned")
	var/datum/craft/C = tiller.craft
	var/obj/structure/engine/internal/hotbulb/E = new(locate(41, 20, 2))
	E.anchored = TRUE
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank = new(locate(42, 20, 2))
	tank.anchored = TRUE
	tank.reagents.add_reagent("diesel", 100, safety = TRUE)
	E.fueltank = tank
	E.on = TRUE
	C.set_anchor(FALSE)
	C.set_speed(VESSEL_SPEED_FULL)
	calib_check(C.sail_interval() <= 1.7, "built hull local Full Ahead interval <= 1.7 ds/tile ([C.sail_interval()])")

	// Open-ocean cruise (< 3 min = 1800 ds for 900 tiles -> <= 2.0 ds/tile, calm 0.8-1.2)
	var/obj/map_metadata/continental_map = map
	map = new /obj/map_metadata/nomads/ocean/speed_probe
	var/calm_int = C.ocean_sail_interval(C.sail_interval())
	calib_check(calm_int <= 1.2 && calm_int * 900 < 1800, "built hull calm ocean Full Ahead crosses 900 tiles in < 3 min ([calm_int * 900 / 10] s)")

	// Ocean chunking at 0.8 ds/tile keeps deck walker settled
	var/mob/living/human/speed_probe/deckhand = new(locate(41, 21, 2))
	calib_ocean_watched = TRUE
	C.start_sailing()
	var/start_x = tiller.x
	var/t0 = world.time
	var/guard = 0
	while (tiller.x - start_x < 6 && (world.time - t0) < 80 && guard++ < 250)
		calib_step_ticks(1)
	var/ocean_ds = (tiller.x - start_x) >= 6 ? (world.time - t0) / (tiller.x - start_x) : 999
	calib_check(ocean_ds <= 1.25 && C.body.contains(get_turf(deckhand)), "ocean built hull moves <= 1.25 ds/tile ([ocean_ds]) and carries deckhand cleanly")
	calib_ocean_watched = FALSE
	C.set_speed(VESSEL_SPEED_STOP)
	C.set_anchor(TRUE)

	// Fuel normalization: 6 tiles moved must not spike 20x
	var/fuel_used = 100 - tank.reagents.get_reagent_amount("diesel")
	calib_check(fuel_used > 0 && fuel_used < 10, "normalized engine burn does not spike on smooth stepping ([fuel_used]u)")

	// Carrier ocean cruise check
	var/datum/vessel/carrier/CV = carrier_lay_down(locate(40, 35, 2), EAST)
	calib_check(istype(CV), "turf carrier laid down in ocean")
	CV.bunker(CV.fuel_capacity)
	CV.set_anchor(FALSE)
	CV.set_speed(VESSEL_SPEED_FULL)
	var/cv_per_tile = CV.vessel_step_interval() / (CV.speed * VESSEL_TILES_PER_STEP)
	calib_check(cv_per_tile <= 1.6 && cv_per_tile * 900 < 1800, "turf carrier ocean Full Ahead crosses 900 tiles in < 3 min ([cv_per_tile] ds/tile)")
	CV.stop_sailing()
	CV.set_anchor(TRUE)

	// Built airship speed + real world.time >= 10 consecutive step timing run
	for (var/ax = 40 to 42)
		new /obj/covers/airship_deck(locate(ax, 10, 3))
	var/obj/structure/airship_helm/helm = new(locate(41, 10, 3))
	helm.commission("Zephyr", EAST)
	var/obj/structure/airship_gas_cell/rubber/cell = new(locate(40, 10, 3))
	cell.gas = "helium"
	cell.gas_amount = AIR_DRAUGHT_CELL_GAS
	var/obj/structure/engine/internal/diesel/ae = new(locate(42, 10, 3))
	ae.anchored = TRUE
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/atank = new(locate(42, 10, 3))
	atank.reagents.add_reagent("diesel", 80, safety = TRUE)
	ae.fueltank = atank
	ae.on = TRUE
	var/datum/craft/air/AC = helm.craft
	AC.set_anchor(FALSE)
	AC.set_speed(VESSEL_SPEED_FULL)
	calib_check(AC.sail_interval() <= 1.6, "built airship Full Ahead <= 1.6 ds/tile ([AC.sail_interval()])")

	// Airborne lightning check on gas cells (M5 hook)
	var/datum/craft_body/built/air/AB = AC.body
	calib_check(istype(AB) && AB.placed() && !AB.landed(), "built airship is aloft over deck")
	var/hit = weather_airborne_lightning_target(40, 10)
	calib_check(hit, "airborne lightning helper targets airborne airship cell")

	var/air_x0 = helm.x
	var/air_t_first = null
	var/air_t0 = world.time
	var/air_guard = 0
	AC.start_sailing()
	while (helm.x - air_x0 < 10 && (world.time - air_t0) < 120 && air_guard++ < 350)
		if (helm.x > air_x0 && isnull(air_t_first))
			air_t_first = world.time
		calib_step_ticks(1)
	var/air_moved = helm.x - air_x0
	var/air_ds = (!isnull(air_t_first) && air_moved >= 10) ? (world.time - air_t_first) / max(1, air_moved - 1) : 999
	calib_check(air_moved >= 10 && air_ds <= 1.65, "built airship real-time >= 10 steps holds <= 1.65 ds/tile ([air_ds], moved [air_moved])")
	AC.stop_sailing()
	AC.set_anchor(TRUE)

	map = continental_map
	qdel(deckhand)
	if (tiller.craft)
		tiller.decommission()
	qdel(tiller)
	if (helm.craft)
		helm.decommission()
	qdel(helm)

// ---- 4. M4 Modular Frame Ships, Submarines & Submersibles ----
/proc/calib_ships_and_submarines()
	var/obj/structure/vehicleparts/axis/ship/S = calib_build_modular(32, 46, 2, /obj/structure/vehicleparts/axis/ship, /obj/structure/vehicleparts/frame/ship, EAST)
	S.anchor = FALSE
	S.engine.on = TRUE
	S.currentspeed = 1
	S.vehicle_m_delay = S.get_speed()
	var/ship_g1_ds = calib_measure_axis(S, 5)
	calib_check(ship_g1_ds <= 2.85, "modular frame ship gear 1 beats walking ([ship_g1_ds] ds/tile)")

	// Sail_pace must not mutate speedlist
	var/list/orig_speeds = list()
	for (var/k in 1 to S.speeds)
		orig_speeds += S.speedlist[k]
	var/obj/structure/vehicleparts/movement/sail/mast = new(locate(S.x, S.y, 2))
	S.masts |= mast
	mast.sails = new /obj/item/sail(mast)
	mast.sails_on = TRUE
	S.sail_pace()
	var/mutated = FALSE
	for (var/k in 1 to S.speeds)
		if (S.speedlist[k] != orig_speeds[k])
			mutated = TRUE
	calib_check(!mutated, "ship sail_pace() never mutates speedlist gears")

	// Submarine: surfaced & submerged speeds + emergency_blow safety
	var/obj/structure/vehicleparts/axis/ship/submarine/sub = build_submarine(locate(60, 20, 2), "CalibSub")
	calib_check(istype(sub), "submarine built in deep water")
	if (istype(sub))
		var/obj/structure/engine/internal/SE = sub.engine
		SE.fueltank.reagents.add_reagent(SE.fuels[1], 100, safety = TRUE)
		SE.on = TRUE
		sub.anchor = FALSE
		sub.currentspeed = sub.speeds
		sub.vehicle_m_delay = sub.get_speed()
		var/sub_surf_ds = calib_measure_axis(sub, 5)
		calib_check(sub_surf_ds <= 2.05, "submarine surfaced top gear <= 2.05 ds/tile ([sub_surf_ds])")

		sub.moving = FALSE
		sub.currentspeed = 0
		calib_check(isnull(sub.change_depth(TRUE)) && sub.submerged, "submarine dives to periscope depth")
		sub.currentspeed = sub.speeds
		sub.vehicle_m_delay = sub.get_speed()
		var/sub_dived_ds = calib_measure_axis(sub, 5)
		calib_check(sub_dived_ds <= 2.45, "submarine submerged top gear <= 2.45 ds/tile ([sub_dived_ds])")

		// emergency_blow() safety: empty air_bank refuses, overhead obstacle halts safely, open sea blows cleanly
		var/saved_bank = sub.air_bank
		sub.air_bank = 0
		var/blow_empty = sub.emergency_blow(null)
		calib_check(istext(blow_empty) && sub.submerged, "emergency_blow() refuses when air_bank is empty ([blow_empty])")
		sub.air_bank = saved_bank

		var/turf/block_t = get_turf(sub)
		block_t.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)
		var/blow_blocked = sub.emergency_blow(null)
		calib_check(istext(blow_blocked) && sub.submerged, "emergency_blow() halts safely beneath blocked surface ([blow_blocked])")
		block_t.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)

		var/blow_ok = sub.emergency_blow(null)
		calib_check(!sub.submerged && sub.air_bank < saved_bank, "emergency_blow() surfaces rapidly on open sea using air_bank ([blow_ok])")

		// Submarine closed vs open hatch storm flooding
		var/obj/structure/vehicleparts/frame/ship/steel/submarine/hatch/SH = locate() in sub.frames()
		calib_check(istype(SH), "submarine has hatch frame")
		if (istype(SH))
			var/saved_wind = map.windspeedvar
			map.windspeedvar = 4
			sub.bilge_water = 0
			SH.density = TRUE
			SH.outer_dogged = FALSE
			sub.systems_step(4)
			var/surf_closed_bilge = sub.bilge_water
			sub.change_depth(TRUE)
			sub.systems_step(4)
			var/dive_closed_bilge = sub.bilge_water
			calib_check(surf_closed_bilge == 0 && dive_closed_bilge == 0, "closed submarine hatch (density=TRUE, outer_dogged=FALSE) stays dry in storm ([surf_closed_bilge]/[dive_closed_bilge])")
			sub.change_depth(FALSE)
			SH.density = FALSE
			sub.systems_step(4)
			calib_check(sub.bilge_water > 0, "open submarine hatch (!density) floods in storm ([sub.bilge_water])")
			SH.density = TRUE
			sub.bilge_water = 0
			map.windspeedvar = saved_wind

	// Personal submersible speed (real next_move cadence <= 2.4 ds/tile, surface <= 2.0)
	var/obj/structure/submersible/PS = new(locate(50, 50, 2))
	var/mob/living/human/speed_probe/pilot = new(PS)
	PS.pilot = pilot
	var/ps_start_x = PS.x
	var/ps_t0 = world.time
	var/ps_guard = 0
	while (PS.x - ps_start_x < 5 && (world.time - ps_t0) < 80 && ps_guard++ < 250)
		PS.relaymove(pilot, EAST)
		calib_step_ticks(1)
	var/ps_ds = (PS.x - ps_start_x) >= 5 ? (world.time - ps_t0) / (PS.x - ps_start_x) : 999
	calib_check(ps_ds <= 2.45 && SUBMERSIBLE_MOVE_SURFACE <= 2.0, "personal submersible surface move cadence <= 2.45 ds/tile ([ps_ds])")
	qdel(pilot)
	qdel(PS)

// ---- 5. M5 Aircraft, Glider & Pedal Airship Weather Flight ----
/proc/calib_air_weather()
	var/datum/weather_air_grid/G = weather_air_grid()
	// Strong eastward wind (+12 m/s) across air test strip
	for (var/x = 1 to world.maxx)
		for (var/y = 1 to world.maxy)
			var/turf/T = locate(x, y, 2)
			var/i = G.cell_of(T)
			G.wind_x[i] = 12
			G.wind_y[i] = 0

	var/obj/structure/vehicleparts/axis/aircraft/P = build_light_plane(locate(5, 45, 2))
	var/obj/structure/engine/internal/PE = P.engine
	PE.fueltank.reagents.add_reagent(PE.fuels[1], 100, safety = TRUE)
	PE.on = TRUE
	P.set_flight_state(AIRCRAFT_CRUISE)
	P.currentspeed = P.speeds
	// Headwind (flying WEST against +12 m/s east wind) vs Tailwind (flying EAST)
	P.do_matrix(P.dir, WEST, "left")
	var/head_delay = P.aircraft_step_delay()
	P.do_matrix(P.dir, EAST, "right")
	P.do_matrix(P.dir, EAST, "right")
	var/tail_delay = P.aircraft_step_delay()
	calib_check(tail_delay < head_delay, "aircraft tailwind delay ([tail_delay]) beats headwind delay ([head_delay])")

	// Crosswind drift safety near map edge / obstacle
	P.do_matrix(P.dir, NORTH, "left")
	var/px_edge = P.x
	for (var/step = 1 to 10)
		P.do_vehicle_check()
		P.do_move()
		P.after_aircraft_move()
	calib_check(P.x <= world.maxx && P.y <= world.maxy && P.x >= 1 && P.y >= 1, "crosswind drift never pushes aircraft out of bounds ([P.x],[P.y] from [px_edge])")

	// Freezing rain icing accumulation and warm-air clear
	var/turf/cold_t = get_turf(P)
	var/cidx = G.cell_of(cold_t)
	for (var/k = 1 to G.temp.len)
		G.temp[k] = -3
	G.glaze_until[cidx] = world.time + 1000
	G.glaze_active_count = 1
	for (var/t = 1 to 5)
		P.weather_flight_tick()
	calib_check(P.icing_level > 0, "subzero glazed/freezing flight accumulates icing_level ([P.icing_level])")
	for (var/k = 1 to G.temp.len)
		G.temp[k] = 15
	G.glaze_until[cidx] = 0
	G.glaze_active_count = 0
	P.set_flight_state(AIRCRAFT_LOW)
	for (var/t = 1 to 10)
		P.weather_flight_tick()
	calib_check(P.icing_level == 0, "warm low-altitude flight clears icing_level ([P.icing_level])")

	// ILS-coupled thick-fog landing skips fog_landing_check() gear strain; uncoupled triggers it
	for (var/k = 1 to G.fog.len)
		G.fog[k] = 0.7
	var/gear_cond_before = 0
	for (var/obj/structure/vehicleparts/movement/GW in P.wheels)
		gear_cond_before += GW.condition
	var/ils_fog_hit = P.fog_landing_check(P.z, FALSE, TRUE)
	var/gear_cond_ils = 0
	for (var/obj/structure/vehicleparts/movement/GW in P.wheels)
		gear_cond_ils += GW.condition
	calib_check(!ils_fog_hit && gear_cond_ils == gear_cond_before, "ILS-coupled thick-fog landing skips fog_landing_check() gear strain ([gear_cond_ils] == [gear_cond_before])")
	var/vis_fog_hit = P.fog_landing_check(P.z, FALSE, FALSE)
	var/gear_cond_vis = 0
	for (var/obj/structure/vehicleparts/movement/GW in P.wheels)
		gear_cond_vis += GW.condition
	calib_check(vis_fog_hit && gear_cond_vis < gear_cond_before, "uncoupled thick-fog landing triggers fog_landing_check() warning/strain ([gear_cond_vis] < [gear_cond_before])")
	for (var/k = 1 to G.fog.len)
		G.fog[k] = 0
	for (var/k = 1 to G.wind_x.len)
		G.wind_x[k] = 0
		G.wind_y[k] = 0
	weather_air = null
	map.windspeedvar = 0

	// Glider speed check + real world.time >= 10 consecutive step timing run
	var/obj/structure/vehicleparts/axis/aircraft/glider/GL = build_glider(locate(12, 45, 2))
	calib_check(istype(GL) && GL.gear_interval(GL.speeds) <= 2.8, "glider top speed beats walking ([GL.gear_interval(GL.speeds)] ds/tile)")
	if (istype(GL))
		var/mob/living/human/speed_probe/glider_pilot = new(get_turf(GL))
		GL.driver = glider_pilot
		GL.do_matrix(GL.dir, EAST, "right")
		GL.set_flight_state(AIRCRAFT_CRUISE)
		GL.currentspeed = GL.speeds
		GL.vehicle_m_delay = GL.get_speed()
		var/gl_x0 = GL.x
		var/gl_t_first = null
		var/gl_t0 = world.time
		var/gl_guard = 0
		GL.startmovementloop()
		while (GL.x - gl_x0 < 10 && (world.time - gl_t0) < 120 && gl_guard++ < 350 && GL.moving)
			if (GL.x > gl_x0 && isnull(gl_t_first))
				gl_t_first = world.time
			calib_step_ticks(1)
		var/gl_moved = GL.x - gl_x0
		var/gl_ds = (!isnull(gl_t_first) && gl_moved >= 10) ? (world.time - gl_t_first) / max(1, gl_moved - 1) : 999
		calib_check(gl_moved >= 10 && GL.moving && gl_ds <= 2.85, "glider real-time >= 10 consecutive steps holds <= 2.85 ds/tile ([gl_ds], moved [gl_moved])")
		GL.stopmovementloop()
		qdel(glider_pilot)

	// Pedal airship wind, speed check & real world.time >= 10 consecutive step timing run (zero ULP drop)
	var/obj/structure/vehicle/bicycle/airship/PA = new(locate(15, 25, 2))
	var/pa_delay = PA.airship_flight_delay(PA.pedal_fastest, EAST)
	calib_check(pa_delay <= 2.8, "pedal airship calibrated flight delay <= 2.8 ds/tile ([pa_delay])")
	PA.set_aloft(TRUE)
	PA.float_to(locate(15, 25, 3))
	var/mob/living/human/speed_probe_pedaler/pa_pilot = new(PA.loc)
	pa_pilot.set_dir(EAST)
	PA.dir = EAST
	PA.MouseDrop_T(pa_pilot, pa_pilot)
	var/obj/item/vehicleparts/wheel/handle/bicycle/airship/pa_tiller = pa_pilot.get_active_hand()
	PA.update_flight_visuals()
	pa_pilot.set_dir(EAST)
	if (istype(pa_tiller))
		pa_tiller.attack_self(pa_pilot)
	var/pa_x0 = PA.x
	var/pa_t_first = null
	var/pa_t0 = world.time
	var/pa_guard = 0
	while (PA.x - pa_x0 < 10 && (world.time - pa_t0) < 120 && pa_guard++ < 350 && PA.moving)
		if (PA.x > pa_x0 && isnull(pa_t_first))
			pa_t_first = world.time
		calib_step_ticks(1)
	var/pa_moved = PA.x - pa_x0
	var/pa_ds = (!isnull(pa_t_first) && pa_moved >= 10) ? (world.time - pa_t_first) / max(1, pa_moved - 1) : 999
	calib_check(pa_moved >= 10 && PA.moving && pa_ds <= 2.85, "pedal airship real-time >= 10 consecutive steps holds without ULP drop ([pa_ds] ds/tile, moved [pa_moved], tiller=[istype(pa_tiller)], ready=[PA.rider_ready()], aloft=[PA.aloft])")
	PA.stopmovementloop()
	PA.set_aloft(FALSE)
	qdel(PA)
	qdel(pa_pilot)

	// Piloted helicopter: can_run_unmanned() == FALSE while airborne, collective stays intact across tick/cutoff
	var/obj/structure/car_workshop/hangar/HG = new(locate(2, 2, 2))
	HG.stock = list("steel" = 200, "wood" = 200, "aluminium" = 200, "glass" = 200, "cloth" = 200, "cable" = 200, "wheels" = 4)
	var/obj/structure/vehicleparts/axis/aircraft/helicopter/huey/heli = HG.complete_assembly("Helicopter")
	calib_check(istype(heli), "hangar assembles Helicopter")
	if (istype(heli))
		var/obj/structure/engine/internal/HE = heli.engine
		HE.fueltank.reagents.add_reagent(HE.fuels[1], 100, safety = TRUE)
		HE.on = TRUE
		var/mob/living/human/speed_probe/heli_pilot = new(get_turf(heli))
		var/obj/structure/bed/chair/drivers/hchair = locate(/obj/structure/bed/chair/drivers) in range(4, heli)
		if (hchair)
			hchair.buckle_mob(heli_pilot)
		heli.driver = heli_pilot
		heli.rotor_rpm = HELICOPTER_ROTOR_FLIGHT
		heli.set_flight_state(AIRCRAFT_LOW)
		heli.set_collective(1, heli_pilot)
		calib_check(!heli.can_run_unmanned(), "helicopter can_run_unmanned() is FALSE")
		heli.enforce_driver_cutoff()
		heli.vehicle_offset_tick()
		calib_check(heli.collective == 1 && heli.driver == heli_pilot, "piloted airborne helicopter keeps collective ([heli.collective]) across cutoff/tick")
		if (hchair)
			hchair.unbuckle_mob()
		qdel(heli_pilot)
		for (var/obj/HO in heli.components.Copy())
			qdel(HO)
		qdel(heli)
	for (var/hx = 3 to 10)
		for (var/hy = 3 to 10)
			for (var/atom/movable/HM in locate(hx, hy, 2))
				qdel(HM)
	qdel(HG)
	map.windspeedvar = 2

// ---- 6. M6 Amphibious APCs, Black Ice Traction & Persistence ----
/proc/calib_land_amphibious_and_persistence()
	// Verify amphibious flag on all 5 APC types (bmd1 axis + 4 assembled premade APCs)
	var/obj/structure/vehicleparts/axis/heavy/bmd1/bmd1_axis = new(locate(5, 10, 2))
	calib_check(bmd1_axis.amphibious, "/obj/structure/vehicleparts/axis/heavy/bmd1 has amphibious = TRUE")
	qdel(bmd1_axis)
	var/obj/structure/car_workshop/W = new(locate(15, 18, 2))
	for (var/apc_type in list(/obj/effects/premadevehicles/apc/mtlb, /obj/effects/premadevehicles/apc/m113, /obj/effects/premadevehicles/apc/bmd2))
		var/obj/effects/premadevehicles/apc/bp = new apc_type(null, TRUE)
		var/obj/structure/vehicleparts/axis/built_apc = W.assemble_layout(bp, 4)
		qdel(bp)
		calib_check(istype(built_apc) && built_apc.amphibious, "[apc_type] assembles with amphibious = TRUE")
		if (built_apc)
			for (var/obj/O in built_apc.components.Copy())
				qdel(O)
			qdel(built_apc)
		for (var/bx = 16 to 20)
			for (var/by = 19 to 23)
				for (var/atom/movable/O in locate(bx, by, 2))
					qdel(O)

	// BTR-80 shore-to-water swim, straddling, and flooding on open door
	var/obj/effects/premadevehicles/apc/btr80/BTR_bp = new(null, TRUE)
	var/obj/structure/vehicleparts/axis/APC = W.assemble_layout(BTR_bp, 4)
	qdel(BTR_bp)
	qdel(W)
	calib_check(istype(APC) && APC.amphibious, "assembled BTR-80 is amphibious")
	if (istype(APC))
		APC.do_matrix(APC.dir, EAST, "right")
		var/obj/structure/engine/internal/APCE = APC.engine
		APCE.fueltank.reagents.add_reagent(APCE.fuels[1], 100, safety = TRUE)
		APCE.on = TRUE
		// Drive across x=20 sand -> x=21 shallow -> x=25 deep water
		APC.moving = TRUE
		APC.currentspeed = 2
		var/entered_deep = FALSE
		for (var/step = 1 to 14)
			if (APC.do_vehicle_check())
				APC.do_move()
			for (var/obj/structure/vehicleparts/frame/F in APC.components)
				if (istype(get_turf(F), /turf/floor/beach/water/deep))
					entered_deep = TRUE
		calib_check(entered_deep, "amphibious APC crosses shore into deep water")
		calib_check(APC.do_matrix(EAST, SOUTH, "right"), "amphibious APC turns cleanly in deep water")
		// Breakers rejection
		var/obj/structure/vehicleparts/frame/first_f = locate(/obj/structure/vehicleparts/frame) in APC.components
		var/turf/ahead = first_f ? get_step(first_f, APC.dir) : null
		if (ahead)
			ahead.ChangeTurf(/turf/floor/beach/water/deep/saltwater/breakers, FALSE, FALSE)
			calib_check(!APC.do_vehicle_check(), "amphibious APC refuses breakers")
			ahead.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)

		// Open door over deep water -> flooding
		var/obj/structure/vehicleparts/frame/door_frame = null
		for (var/obj/structure/vehicleparts/frame/F in APC.components)
			if (length(F.opening_walls()))
				door_frame = F
				break
		if (door_frame)
			door_frame.set_doors_open(TRUE)
		APC.do_vehicle_check()
		calib_check(APC.amphibious_flooded || !APC.moving, "open door over deep water triggers amphibious flooding / stall")

		// Persistence before_save/after_load & extraction_vehicle_codec round-trip
		for (var/obj/structure/vehicleparts/frame/DF in APC.components)
			if (length(DF.opening_walls()))
				DF.set_doors_open(FALSE)
		APC.amphibious_flooded = FALSE
		APC.moving = FALSE
		APC.currentspeed = 0
		APC.movement_processes = 0
		APC.driver = null
		if (APC.engine)
			APC.engine.on = FALSE
		APC.skid_cooldown = world.time + 50
		calib_check(APC.persistence_runtime_var("skid_cooldown") && APC.persistence_runtime_var("amphibious_flooded"), "skid_cooldown and amphibious_flooded are excluded from persistence")
		APC.before_save()
		APC.after_load()
		if (APC.engine)
			APC.engine.on = TRUE
		APC.moving = TRUE
		APC.currentspeed = 1
		calib_check(APC.amphibious && APC.do_vehicle_check(), "APC survives before_save/after_load and retains deep-water do_vehicle_check()")
		APC.moving = FALSE
		APC.currentspeed = 0
		if (APC.engine)
			APC.engine.on = FALSE
		var/datum/extraction_vehicle_transfer/t = new
		t.ignore_ground = TRUE
		t.deck_cargo = TRUE
		t.capture(APC, TRUE, TRUE)
		var/datum/extraction_vehicle_codec/codec = new
		codec.ignore_ground = TRUE
		var/list/rec = codec.encode(APC, t)
		calib_check(islist(rec) && codec.validate(rec), "extraction_vehicle_codec encodes & validates amphibious APC ([t.last_error || codec.last_error || "ok"])")
		for (var/obj/O in t.cargo)
			qdel(O)
		for (var/obj/O in t.parts - t.cargo)
			if (O != APC)
				qdel(O)
		qdel(APC)
		var/obj/structure/vehicleparts/axis/decoded = codec.decode(rec, locate(10, 28, 2))
		calib_check(istype(decoded) && decoded.amphibious && !decoded.skid_cooldown && !decoded.amphibious_flooded, "decoded APC restores amphibious without leaking tmp skid_cooldown/amphibious_flooded")
		if (istype(decoded))
			var/obj/structure/engine/internal/DE = decoded.engine
			if (DE && DE.fueltank)
				DE.on = TRUE
			decoded.moving = TRUE
			decoded.currentspeed = 1
			calib_check(decoded.do_vehicle_check() && decoded.do_move(), "decoded APC retains restored land mobility")

			// Blown-off door (wall[5] <= 0 || wall[7] via breach_wall()) fails amphibious_hull_sealed()
			var/obj/structure/vehicleparts/frame/dec_door = null
			for (var/obj/structure/vehicleparts/frame/DF in decoded.components)
				if (length(DF.opening_walls()))
					dec_door = DF
					break
			calib_check(istype(dec_door), "decoded APC has door frame")
			if (istype(dec_door))
				var/door_side = null
				var/list/dwall = null
				for (var/s in list("front", "back", "left", "right"))
					var/list/w = dec_door.wall_list(s)
					if (w && w.len >= 7 && w[6])
						door_side = s
						dwall = w
						break
				var/list/orig_wall = dwall.Copy()
				dec_door.set_wall_list(door_side, dec_door.breach_wall(door_side, dwall))
				calib_check(!decoded.amphibious_hull_sealed(), "blown-off door via breach_wall() fails amphibious_hull_sealed()")
				if (dec_door.breached_walls)
					dec_door.breached_walls.Cut()
				dec_door.set_wall_list(door_side, orig_wall)
				calib_check(decoded.amphibious_hull_sealed(), "repaired door restores amphibious_hull_sealed()")

			// amphibious_flood_fail() must never evacuate crew onto dense /obj/structure or /obj/machinery
			var/obj/structure/car_workshop/FW = new(locate(25, 28, 2))
			var/obj/effects/premadevehicles/apc/btr80/FB_bp = new(null, TRUE)
			var/obj/structure/vehicleparts/axis/flood_apc = FW.assemble_layout(FB_bp, 4)
			qdel(FB_bp)
			qdel(FW)
			calib_check(istype(flood_apc) && flood_apc.amphibious_over_deep_water(), "freshly assembled BTR-80 over deep water ready for flood evacuation check")
			var/list/blockers = list()
			for (var/turf/BT in range(2, get_turf(flood_apc)))
				if (BT == get_turf(flood_apc) || (locate(/obj/structure/vehicleparts/frame) in BT))
					continue
				if (BT.x == flood_apc.x + 2 && BT.y == flood_apc.y)
					continue // leave 1 clear water tile
				if ((BT.x + BT.y) % 2 == 0)
					blockers += new /obj/machinery/calib_dense_block(BT)
				else
					blockers += new /obj/structure/calib_dense_struct(BT)
			var/mob/living/human/speed_probe/evac_crew = new(get_turf(flood_apc))
			flood_apc.transporting |= evac_crew
			flood_apc.amphibious_flood_fail()
			var/turf/et = get_turf(evac_crew)
			var/has_dense_mach = FALSE
			var/has_dense_struct = FALSE
			for (var/obj/machinery/OM in et)
				if (OM.density)
					has_dense_mach = TRUE
			for (var/obj/structure/OS in et)
				if (OS.density)
					has_dense_struct = TRUE
			calib_check(flood_apc.amphibious_flooded && !has_dense_mach && !has_dense_struct, "amphibious_flood_fail() never evacuates crew onto dense structure or machinery")
			qdel(evac_crew)
			for (var/obj/B in blockers)
				qdel(B)

	// Negative control: standard /car blocked from deep water
	var/obj/structure/vehicleparts/axis/car/roadcar = calib_build_modular(24, 15, 2, /obj/structure/vehicleparts/axis/car, /obj/structure/vehicleparts/frame, EAST)
	roadcar.engine.on = TRUE
	roadcar.moving = TRUE
	roadcar.currentspeed = 1
	calib_check(!roadcar.do_vehicle_check(), "standard /car is blocked from entering deep water")

	// Black ice traction on roadcar vs tracked t34
	var/datum/weather_air_grid/G = weather_air_grid()
	for (var/k = 1 to G.temp.len)
		G.temp[k] = -4
	for (var/x = 4 to 18)
		var/turf/rt = locate(x, 12, 2)
		rt.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
		var/idx = G.cell_of(rt)
		G.glaze_until[idx] = world.time + 1000
	G.glaze_active_count = 15
	var/obj/structure/vehicleparts/axis/car/icecar = calib_build_modular(5, 12, 2, /obj/structure/vehicleparts/axis/car, /obj/structure/vehicleparts/frame, EAST)
	icecar.engine.on = TRUE
	icecar.currentspeed = icecar.speeds
	icecar.moving = TRUE
	icecar.do_vehicle_check()
	icecar.do_move()
	calib_check(icecar.on_glaze_surface() && icecar.terrain_speed_factor() > 1 && icecar.get_speed() > icecar.gear_delay(icecar.speeds), "wheeled car on black ice suffers glaze traction drag (factor [icecar.terrain_speed_factor()], delay [icecar.get_speed()] vs [icecar.gear_delay(icecar.speeds)])")

	// glaze_lateral_skid_check() refuses dense /obj/machinery obstacles on both sides
	var/list/skid_blocks = list()
	for (var/obj/structure/vehicleparts/frame/IF in icecar.components)
		for (var/sdir in list(NORTH, SOUTH))
			var/turf/ST = get_step(IF, sdir)
			if (ST && !(locate(/obj/structure/vehicleparts/frame) in ST))
				skid_blocks += new /obj/machinery/calib_dense_block(ST)
	var/ice_y0 = icecar.y
	var/skidded_into_machinery = FALSE
	for (var/attempt = 1 to 20)
		icecar.skid_cooldown = 0
		if (icecar.glaze_lateral_skid_check() || icecar.y != ice_y0)
			skidded_into_machinery = TRUE
			break
	calib_check(!skidded_into_machinery && icecar.y == ice_y0, "glaze_lateral_skid_check() refuses dense /obj/machinery lateral obstacles")
	for (var/obj/MB in skid_blocks)
		qdel(MB)
	weather_air = null

// ---- 7. Unified Track B Weather, Medium, and Subsystem Physics ----
/proc/calib_unified_weather_and_mediums()
	// 7.1 River current vector coupling & speed/yaw helpers
	var/datum/river_flow/RF = new
	RF.z_level = 2
	var/row_e = ""
	for (var/rx = 1 to world.maxx)
		row_e += "e"
	for (var/ry = 1 to world.maxy)
		RF.rows += row_e
	var/old_rf = map.river_flow_cache
	var/old_rf_loaded = map.river_flow_loaded
	map.river_flow_cache = RF
	map.river_flow_loaded = TRUE
	var/turf/river_t = locate(35, 35, 2)
	river_t.ChangeTurf(/turf/floor/beach/water/deep, FALSE, FALSE)
	var/list/rv = river_current_vector_at(river_t)
	var/down_f = water_medium_speed_factor(river_t, 90, 2, FALSE)
	var/up_f = water_medium_speed_factor(river_t, 270, 2, FALSE)
	var/cross_yaw = river_yaw_rate(river_t, 0, 2)
	calib_check(islist(rv) && rv[1] > 0 && down_f > 1 && up_f < 1 && cross_yaw != 0, "river_current_vector_at() couples downstream/upstream speed ([down_f]/[up_f]) and cross-current yaw ([cross_yaw])")
	map.river_flow_cache = old_rf
	map.river_flow_loaded = old_rf_loaded
	qdel(RF)

	// 7.2 Progressive bilge mass drag (+0.4 ds per bucketful, capped at 9)
	var/obj/structure/vehicle/raft/dugout/bilge_boat = new(locate(35, 35, 2))
	bilge_boat.bilge = 0
	var/b0 = bilge_boat.bilge_drag_delay()
	bilge_boat.bilge = 5
	var/b5 = bilge_boat.bilge_drag_delay()
	bilge_boat.bilge = 15
	var/b15 = bilge_boat.bilge_drag_delay()
	calib_check(b0 == 0 && abs(b5 - 2) < 0.05 && abs(b15 - 3.6) < 0.05, "progressive bilge_drag_delay() scales 0/2.0/3.6 ds for 0/5/15 bucketfuls ([b0]/[b5]/[b15])")
	qdel(bilge_boat)

	// 7.3 Submarine depth decoupling & cubic submerged battery curve
	var/datum/weather_air_grid/G = weather_air_grid()
	for (var/k = 1 to G.wind_x.len)
		G.wind_x[k] = 10
		G.wind_y[k] = 0
	var/obj/structure/vehicleparts/axis/ship/submarine/sub2 = build_submarine(locate(80, 20, 2), "CalibSubUnified")
	calib_check(istype(sub2), "unified submarine built for depth/battery checks")
	if (istype(sub2))
		sub2.anchor = FALSE
		var/dive_err = sub2.change_depth(TRUE)
		var/sub_turn = sub2.ship_sea_turn()
		sub2.currentspeed = 1
		var/c1 = sub2.submerged_tile_battery_cost()
		sub2.currentspeed = 2
		var/c2 = sub2.submerged_tile_battery_cost()
		sub2.currentspeed = 3
		var/c3 = sub2.submerged_tile_battery_cost()
		calib_check(sub2.submerged && sub_turn == 0 && c1 < c2 && c2 < c3, "submerged submarine decouples surface yaw ([sub_turn]) and applies cubic battery draw ([c1]/[c2]/[c3], err=[dive_err])")
		sub2.change_depth(FALSE)
		for (var/obj/SO in sub2.components.Copy())
			qdel(SO)
		qdel(sub2)

	// 7.4 Wing-ice stall gear escalation (icing_level >= 4 raises stall_gear)
	var/obj/structure/vehicleparts/axis/aircraft/ice_plane = build_light_plane(locate(10, 45, 2))
	calib_check(istype(ice_plane), "light plane built for wing-ice stall gear check")
	if (istype(ice_plane))
		ice_plane.icing_level = 0
		ice_plane.aero_gears()
		var/base_stall = ice_plane.stall_gear
		ice_plane.icing_level = 4
		ice_plane.aero_gears()
		var/iced_stall = ice_plane.stall_gear
		calib_check(iced_stall > base_stall, "heavy wing icing (icing_level=4) raises stall_gear ([base_stall] -> [iced_stall])")
		for (var/obj/PO in ice_plane.components.Copy())
			qdel(PO)
		qdel(ice_plane)

	// 7.5 Glider ground_z() projection & upslope wind ridge lift
	var/obj/structure/vehicleparts/axis/aircraft/glider/ridge_glider = build_glider(locate(12, 40, 2))
	calib_check(istype(ridge_glider), "glider built for ground_z() ridge lift check")
	if (istype(ridge_glider))
		ridge_glider.aircraft_move_to_level(3)
		ridge_glider.set_flight_state(AIRCRAFT_LOW)
		ridge_glider.altitude = 4
		var/turf/gt = ridge_glider.aircraft_ground_turf()
		var/turf/gt_up = gt ? get_step(gt, EAST) : null
		var/turf/gt_down = gt ? get_step(gt, WEST) : null
		var/old_th_file = map.terrain_height_file
		var/old_th_cache = map.terrain_heights_cache
		var/datum/terrain_heights/TH = new
		TH.maxx = world.maxx
		TH.maxy = world.maxy
		var/list/z2_rows = list()
		var/flat_row = ""
		for (var/tx = 1 to world.maxx)
			flat_row += "0"
		for (var/ty = 1 to world.maxy)
			z2_rows += flat_row
		TH.rows_by_z["2"] = z2_rows
		map.terrain_height_file = "probe_ridge"
		map.terrain_heights_cache = TH
		if (gt && gt_up && gt_down)
			gt.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)
			gt_up.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)
			gt_down.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)
			TH.set_level(gt_down.x, gt_down.y, 2, 0)
			TH.set_level(gt.x, gt.y, 2, 2)
			TH.set_level(gt_up.x, gt_up.y, 2, 5)
		for (var/k = 1 to G.wind_x.len)
			G.wind_x[k] = 8
			G.wind_y[k] = 0
		var/ridge_lift = ridge_glider.glider_atmospheric_lift()
		calib_check(gt && gt.z == 2 && ridge_lift > 0, "glider on z=3 projects aircraft_ground_turf() to z=2 and gets upslope ridge lift ([ridge_lift])")
		map.terrain_height_file = old_th_file
		map.terrain_heights_cache = old_th_cache
		qdel(TH)
		for (var/obj/GO in ridge_glider.components.Copy())
			qdel(GO)
		qdel(ridge_glider)

	// 7.6 Helicopter density-altitude climb penalty (hot + loaded)
	var/obj/structure/car_workshop/hangar/HG2 = new(locate(2, 2, 2))
	HG2.stock = list("steel" = 200, "wood" = 200, "aluminium" = 200, "glass" = 200, "cloth" = 200, "cable" = 200, "wheels" = 4)
	var/obj/structure/vehicleparts/axis/aircraft/helicopter/huey/da_heli = HG2.complete_assembly("Helicopter")
	calib_check(istype(da_heli), "helicopter built for density-altitude climb check")
	if (istype(da_heli))
		for (var/k = 1 to G.temp.len)
			G.temp[k] = 15
		da_heli.flight_load = 1.3
		da_heli.flight_load_checked_at = world.time
		da_heli.altitude = 4
		var/cool_pen = da_heli.density_altitude_climb_penalty()
		for (var/k = 1 to G.temp.len)
			G.temp[k] = 36
		var/hot_pen = da_heli.density_altitude_climb_penalty()
		calib_check(cool_pen == 0 && hot_pen == 1, "helicopter density_altitude_climb_penalty() activates when hot & loaded ([cool_pen] -> [hot_pen])")
		for (var/obj/HO in da_heli.components.Copy())
			qdel(HO)
		qdel(da_heli)
	for (var/hx = 3 to 10)
		for (var/hy = 3 to 10)
			for (var/atom/movable/HM in locate(hx, hy, 2))
				qdel(HM)
	qdel(HG2)

	// 7.7 Sub-zero cold cranking & hand-crank degradation
	var/obj/structure/vehicleparts/axis/car/cold_car = calib_build_modular(6, 16, 2, /obj/structure/vehicleparts/axis/car, /obj/structure/vehicleparts/frame, EAST)
	for (var/k = 1 to G.temp.len)
		G.temp[k] = 20
	var/warm_need = cold_car.cold_start_charge_needed()
	cold_car.battery_charge = warm_need
	var/warm_can = cold_car.battery_can_start()
	for (var/k = 1 to G.temp.len)
		G.temp[k] = -20
	var/cold_need = cold_car.cold_start_charge_needed()
	var/cold_can = cold_car.battery_can_start()
	var/cold_crank = cold_car.cold_hand_crank_chance(60)
	calib_check(warm_can && !cold_can && cold_need > warm_need && cold_crank < 60, "sub-zero cold cranking raises required starter charge ([warm_need] -> [cold_need]) and lowers hand-crank chance ([cold_crank])")

	// 7.8 Low-clearance car fording stall vs amphibious exemption
	var/turf/ford_t = locate(26, 26, 2)
	ford_t.ChangeTurf(/turf/floor/beach/water, FALSE, FALSE)
	var/obj/structure/vehicleparts/axis/car/ford_car = calib_build_modular(26, 26, 2, /obj/structure/vehicleparts/axis/car, /obj/structure/vehicleparts/frame, EAST)
	ford_car.engine.on = TRUE
	ford_car.moving = TRUE
	ford_car.currentspeed = 3
	var/stalled = ford_car.check_fording_stall(TRUE)
	calib_check(stalled && !ford_car.engine.on && !ford_car.moving && ford_car.currentspeed == 0 && ford_car.offset_quiet_stop, "low-clearance wheeled /car stalls in deep water at speed (stalled=[stalled])")
	var/obj/structure/vehicleparts/axis/heavy/bmd1/amph_ex = new(ford_t)
	amph_ex.moving = TRUE
	amph_ex.currentspeed = 3
	calib_check(!amph_ex.check_fording_stall(), "amphibious APC is exempt from check_fording_stall()")
	qdel(amph_ex)
	for (var/obj/FO in ford_car.components.Copy())
		qdel(FO)
	qdel(ford_car)
	for (var/obj/CO in cold_car.components.Copy())
		qdel(CO)
	qdel(cold_car)

	// 7.9 Mars / barren rover cold battery draw & dust-storm drag
	var/obj/map_metadata/saved_map_r = map
	var/obj/map_metadata/nomads/barren/speed_probe/barren_m = new
	map = barren_m
	var/obj/structure/vehicleparts/axis/car/rover_sealed/rov = new(locate(10, 10, 2))
	var/obj/structure/engine/internal/electric_drive/rev = new(locate(10, 10, 2))
	rov.engine = rev
	var/saved_bcold = barren_cold_seconds
	var/saved_bdust = barren_dust_seconds
	barren_cold_seconds = 0
	barren_dust_seconds = 0
	var/rov_fuel_norm = rov.drive_fuel_per_tile()
	var/rov_drag_norm = rov.terrain_speed_factor()
	barren_cold_seconds = 60
	barren_dust_seconds = 60
	var/rov_fuel_cold = rov.drive_fuel_per_tile()
	var/rov_drag_dust = rov.terrain_speed_factor()
	calib_check(rov_fuel_cold > rov_fuel_norm && rov_drag_dust > rov_drag_norm, "barren rover cold raises battery draw ([rov_fuel_norm] -> [rov_fuel_cold]) and dust raises drag ([rov_drag_norm] -> [rov_drag_dust])")
	barren_cold_seconds = saved_bcold
	barren_dust_seconds = saved_bdust
	qdel(rev)
	qdel(rov)
	map = saved_map_r
	qdel(barren_m)

	// 7.10 Frost / snow-covered & glazed rail grip on locomotives
	var/turf/floor/rail_t = locate(14, 14, 2)
	rail_t.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	rail_t = locate(14, 14, 2)
	var/ridx = G.cell_of(rail_t)
	G.glaze_until[ridx] = 0
	G.glaze_active_count = 0
	for (var/k = 1 to G.temp.len)
		G.temp[k] = 15
	var/obj/structure/trains/locomotive/loco = new(rail_t)
	loco.sanding = 0
	rail_t.weather_snow = 0
	var/grip_dry = loco.rail_grip()
	rail_t.weather_snow = 3
	var/grip_snow = loco.rail_grip()
	for (var/k = 1 to G.temp.len)
		G.temp[k] = -4
	G.glaze_until[ridx] = world.time + 1000
	G.glaze_active_count = 1
	var/grip_glaze = loco.rail_grip()
	loco.sanding = 1
	var/grip_sand = loco.rail_grip()
	calib_check(grip_dry == 1 && grip_snow < 1 && grip_glaze < grip_snow && grip_sand == 1, "locomotive rail_grip() scales dry/snow/glaze/sand ([grip_dry]/[grip_snow]/[grip_glaze]/[grip_sand])")
	rail_t.weather_snow = 0
	G.glaze_until[ridx] = 0
	G.glaze_active_count = 0
	qdel(loco)
	weather_air = null

/proc/calib_run()
	var/caught = null
	try
		calib_build_terrain()
		calib_m1_and_baseline()
		calib_small_boats()
		calib_built_hulls_and_airships()
		calib_ships_and_submarines()
		calib_air_weather()
		calib_land_amphibious_and_persistence()
		calib_unified_weather_and_mediums()
		probe_guard_finish()
	catch(var/exception/e)
		caught = "[e] [e.file]:[e.line]"
		calib_check(FALSE, "exception [caught]")
	var/verdict = probe_guard_verdict(caught)
	if (verdict)
		calib_failures = max(1, calib_failures)
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = calib_failures, "runtime_error" = calib_runtime_error, "verdict" = verdict, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		calib_setup_world()
		calib_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		calib_check(FALSE, "setup exception [e] [e.file]:[e.line]")
	calib_run()
