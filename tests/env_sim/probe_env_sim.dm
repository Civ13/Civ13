// Integrated headless native probe and 100-room O(zones) performance benchmark
// for Civ13 env_sim (atmospherics, underwater hydrostatics, solar radiation, gravity).
// Compiled without maps by tests/env_sim/run_probe.py on pinned BYOND 516.1694.
#include "../probe_support/probe_guard.dm"

/obj/map_metadata/env_sim_probe
	var/z1_ambient = ENV_AMBIENT_ORBIT_VACUUM
	var/z2_ambient = ENV_AMBIENT_ORBIT_VACUUM
	var/z3_ambient = ENV_AMBIENT_OCEAN_SHELF
	var/z4_ambient = ENV_AMBIENT_MARS_THIN
	var/datum/env_rad_profile/z1_rad = null
	var/datum/env_rad_profile/z3_rad = null
	var/sim_active = TRUE
	var/start_aired = TRUE

/obj/map_metadata/env_sim_probe/New()
	return

/obj/map_metadata/env_sim_probe/rooms_start_aired()
	return start_aired

/obj/map_metadata/env_sim_probe/env_sim_enabled(z = 0)
	return sim_active

/obj/map_metadata/env_sim_probe/env_ambient_profile_at(turf/T, storey = 0)
	if (!T)
		return ENV_AMBIENT_EARTH
	switch (T.z)
		if (1)
			return z1_ambient
		if (2)
			return z2_ambient
		if (3)
			return z3_ambient
		if (4)
			return z4_ambient
	return ENV_AMBIENT_EARTH

/obj/map_metadata/env_sim_probe/env_rad_profile_at(z = 0)
	if (z == 1)
		return z1_rad
	if (z == 3)
		return z3_rad
	return null

/obj/map_metadata/env_sim_probe/env_gravity_at(turf/T, storey = 0)
	return null

/world
	hub = ""
	hub_password = ""
	maxx = 35
	maxy = 35
	maxz = 4
	fps = 20
	visibility = 0
	turf = /turf/floor/space/orbit
	area = /area/caribbean/nomads/orbit

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Topic(T, addr, master, key)
	return "env_sim probe has no remote operations."

/world/Error(exception/e, datum/e_src)
	var/msg = istype(e) ? "runtime [e] on [e.file]:[e.line]" : "runtime [e]"
	world.log << "Runtime error: [msg]"
	probe_guard_fail(msg)

/proc/env_probe_check(ok, label)
	return probe_guard_check(ok, label)

/proc/env_probe_flush_dirty(datum/subsystem/env_atmos/SSa)
	var/guard = 0
	while (length(SSa.dirty_cells) && guard < 32)
		SSa.step_once(1)
		guard++

/proc/env_probe_build_rect_room(x1, y1, x2, y2, z, wall_type = /turf/wall/sub_bulkhead/hull, floor_type = /turf/floor/plating)
	for (var/turf/T in block(locate(x1, y1, z), locate(x2, y2, z)))
		if (T.x == x1 || T.x == x2 || T.y == y1 || T.y == y2)
			T.ChangeTurf(wall_type, FALSE, FALSE)
		else
			T.ChangeTurf(floor_type, FALSE, FALSE)
	env_probe_flush_dirty(env_atmos_ss())

/world/New()
	OpenPort("none")
	var/error = null
	var/list/bench_metrics = null
	try
		generate_gameid()
		if (!config)
			config = new
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new /decl/observ/moved
		GLOB.dir_set_event = new /decl/observ/dir_set
		GLOB.destroyed_event = new /decl/observ/destroyed
		GLOB.name_set_event = new /decl/observ/name_set
		GLOB.stat_set_event = new /decl/observ/stat_set
		GLOB.nanomanager = new /datum/nanomanager
		movementMachine = new
		// Verify opt-in default on base /obj/map_metadata before assigning our probe map.
		var/obj/map_metadata/base_meta = new
		env_probe_check(base_meta.env_sim_enabled() == FALSE, "base /obj/map_metadata env_sim_enabled() defaults FALSE")
		qdel(base_meta)

		var/obj/map_metadata/env_sim_probe/M = new
		M.ID = MAP_NOMADS_CONTINENTAL
		map = M
		season = "SUMMER"
		env_probe_check(core_hooks().env_sim_enabled(1) == TRUE, "core_hooks().env_sim_enabled(1) reflects active probe map")

		env_probe_sealed_split_merge_persist()
		env_probe_orbital_station(M)
		env_probe_underwater_base(M)
		env_probe_planetary_exteriors(M)
		env_probe_radiation_and_cme(M)
		env_probe_gravity_and_drift(M)
		env_probe_sol_zero_unpressurized(M)
		bench_metrics = env_probe_100_room_benchmark()

		probe_guard_finish()
	catch (var/exception/E)
		error = "[E.name] ([E.file]:[E.line])"
	error = probe_guard_verdict(error)
	var/list/payload = list(
		"passed" = isnull(error),
		"verdict" = error,
		"checks" = probe_guard_checks,
		"byond_version" = world.byond_version,
		"byond_build" = world.byond_build,
		"benchmark" = bench_metrics,
	)
	text2file(json_encode(payload), "result.json")
	text2file(error ? "FAIL: [error]\n" : "PASS: [probe_guard_checks] checks\n", "env_sim_result.txt")
	del(world)

// 1. Sealed room, molar/thermal conservation, door split/merge, persistence roundtrip.
/proc/env_probe_sealed_split_merge_persist()
	var/datum/subsystem/env_atmos/SSa = env_atmos_ss()
	// Two-room orbital habitat at (2,2)-(11,7) on z=1, dividing wall at x=6 with door at (6,4).
	env_probe_build_rect_room(2, 2, 11, 7, 1, /turf/wall/sub_bulkhead/hull, /turf/floor/habitat)
	for (var/y in 3 to 6)
		locate(6, y, 1).ChangeTurf(/turf/wall/sub_bulkhead/hull, FALSE, FALSE)
	var/turf/door_t = locate(6, 4, 1)
	door_t.ChangeTurf(/turf/floor/habitat, FALSE, FALSE)
	var/obj/structure/simple_door/key_door/anyone/singledoor/D = new(door_t)
	D.density = TRUE
	D.state = FALSE
	env_atmos_barrier_changed(door_t, 0)
	SSa.step_once(1)

	var/turf/ext_t = locate(1, 1, 1)
	env_probe_check(isnull(env_zone_at(ext_t, 0, TRUE)) && isnull(ext_t.env_zone), "orbital vacuum exterior holds null zone (0 alloc)")

	var/datum/env_zone/west = env_zone_at(locate(4, 4, 1), 0, TRUE)
	var/datum/env_zone/east = env_zone_at(locate(8, 4, 1), 0, TRUE)
	env_probe_check(istype(west) && istype(east) && west != east, "closed door separates west and east zones")
	env_probe_check(west.tile_count == 12 && east.tile_count == 16 && west.sealed && east.sealed, "sealed room tile counts match interior geometry")
	env_probe_check(abs(west.pressure_kpa() - ENV_ONE_ATM_KPA) < 1 && abs(east.pressure_kpa() - ENV_ONE_ATM_KPA) < 1, "sealed rooms initialize at 1 atm")

	// Persistence roundtrip (pure scalars, JSON-safe, no world.time or datum refs).
	west.add_gas(5, 0, 2, 0.5, ENV_T20C + 15)
	var/list/saved = west.to_list()
	var/encoded = json_encode(saved)
	env_probe_check(istext(encoded) && length(encoded) > 10, "zone to_list encodes cleanly to JSON")
	var/datum/env_zone/restored = new
	restored.from_list(json_decode(encoded))
	env_probe_check(abs(restored.mol_o2 - west.mol_o2) < 0.01 && abs(restored.mol_co2 - west.mol_co2) < 0.01 && abs(restored.mol_toxic - west.mol_toxic) < 0.01 && abs(restored.temp_k - west.temp_k) < 0.01, "zone from_list restores exact saved gas and temperature")
	qdel(restored)

	// Merge and split molar conservation across door cycle.
	var/moles_split = west.total_moles() + east.total_moles()
	D.density = FALSE
	D.state = TRUE
	compartment_barrier_changed(door_t, 0)
	SSa.step_once(1)
	var/datum/env_zone/merged = env_zone_at(locate(4, 4, 1), 0, TRUE)
	var/datum/env_zone/merged_e = env_zone_at(locate(8, 4, 1), 0, TRUE)
	env_probe_check(merged && merged == merged_e && merged.tile_count == 29, "opening door merges both rooms and doorway into 29-tile zone (w=[merged?.tile_count], e=[merged_e?.tile_count])")
	env_probe_check(merged.total_moles() >= moles_split - 0.1, "opening door conserves combined gas moles")

	D.density = TRUE
	D.state = FALSE
	compartment_barrier_changed(door_t, 0)
	SSa.step_once(1)
	west = env_zone_at(locate(4, 4, 1), 0, TRUE)
	east = env_zone_at(locate(8, 4, 1), 0, TRUE)
	env_probe_check(west && east && west != east && west.tile_count == 12 && east.tile_count == 16, "closing door cleanly re-splits rooms")
	env_probe_check(abs(west.pressure_kpa() - east.pressure_kpa()) < 1, "split rooms preserve uniform equilibrium pressure")

	for (var/i in 1 to 10)
		SSa.step_once(1)
	env_probe_check(!west.active && !east.active, "steady-state sealed rooms sleep at 0 active ticks")

// 2. Orbital station breach + vent/scrubber/thermal/canister/alarm + vacuum airlock + EVA exposure.
/proc/env_probe_orbital_station(obj/map_metadata/env_sim_probe/M)
	var/datum/subsystem/env_atmos/SSa = env_atmos_ss()
	var/turf/east_t = locate(8, 4, 1)
	var/turf/hull_t = locate(11, 4, 1)
	var/datum/env_zone/east = env_zone_at(east_t, 0, TRUE)
	var/p_start = east.pressure_kpa()

	// Breach east hull to orbital vacuum and verify depressurization + alarm hazard.
	var/obj/machinery/env_atmos_alarm/alarm = new(locate(9, 6, 1))
	hull_t.ChangeTurf(/turf/floor/space/orbit, FALSE, FALSE)
	compartment_barrier_changed(hull_t, 0)
	for (var/i in 1 to 25)
		SSa.step_once(1)
	east = env_zone_at(east_t, 0, TRUE)
	env_probe_check(east && east.pressure_kpa() < p_start * 0.5, "orbital hull breach depressurizes east room")
	var/alarm_state = alarm.evaluate_zone(east)
	env_probe_check(alarm_state && alarm_state != "nominal", "env_atmos_alarm detects breached low-pressure room")

	// Patch hull and exercise vent, scrubber, thermal regulator, and gas canister.
	hull_t.ChangeTurf(/turf/wall/sub_bulkhead/hull, FALSE, FALSE)
	compartment_barrier_changed(hull_t, 0)
	SSa.step_once(1)
	east = env_zone_at(east_t, 0, TRUE)
	var/p_patched = east.pressure_kpa()

	var/datum/env_pipe_net/supply_net = new
	supply_net.volume_m3 = 20
	supply_net.add_gas(1000, 3800, 0, 0, ENV_T20C)
	var/obj/machinery/env_vent/vent = new(locate(8, 3, 1))
	vent.connect_pipe_net(supply_net)
	for (var/i in 1 to 15)
		vent.env_step(1)
	env_probe_check(east.pressure_kpa() > p_patched + 5, "env_vent repressurizes patched room from pipe net")

	east.add_gas(0, 0, 100, 20, ENV_T20C)
	var/co2_before = east.mol_co2
	var/tox_before = east.mol_toxic
	var/obj/machinery/env_scrubber/scrub = new(locate(9, 3, 1))
	for (var/i in 1 to 15)
		scrub.env_step(1)
	env_probe_check(east.mol_co2 < co2_before && east.mol_toxic < tox_before, "env_scrubber removes CO2 and toxic gas")

	east.temp_k = 240
	var/obj/machinery/env_thermal_regulator/therm = new(locate(10, 3, 1))
	for (var/i in 1 to 15)
		therm.env_step(1)
	env_probe_check(east.temp_k > 245, "env_thermal_regulator warms cold zone toward target temperature")

	var/o2_before_can = east.mol_o2
	var/obj/structure/env_canister/o2/can = new(locate(7, 3, 1))
	can.release_to_zone(east, 10)
	env_probe_check(east.mol_o2 > o2_before_can, "env_canister releases stored O2 into zone")

	// Vacuum airlock chamber at (15,2)-(19,6) on z=1.
	env_probe_build_rect_room(15, 2, 19, 6, 1, /turf/wall/sub_bulkhead/hull, /turf/floor/habitat)
	var/turf/lock_in = locate(15, 4, 1)
	var/turf/lock_mid = locate(17, 4, 1)
	var/turf/lock_out = locate(19, 4, 1)
	lock_in.ChangeTurf(/turf/floor/habitat, FALSE, FALSE)
	lock_out.ChangeTurf(/turf/floor/habitat, FALSE, FALSE)
	var/obj/structure/simple_door/key_door/anyone/singledoor/d_in = new(lock_in)
	var/obj/structure/simple_door/key_door/anyone/singledoor/d_out = new(lock_out)
	d_in.density = TRUE
	d_in.state = FALSE
	d_out.density = TRUE
	d_out.state = FALSE
	env_atmos_barrier_changed(lock_in, 0)
	env_atmos_barrier_changed(lock_out, 0)
	SSa.step_once(1)
	var/obj/machinery/env_airlock_controller/vac_ctrl = new(lock_mid)
	vac_ctrl.set_mode("vacuum")
	vac_ctrl.link_components(env_zone_at(lock_mid, 0, TRUE), d_in, d_out, null, null, locate(20, 4, 1))
	vac_ctrl.cycle_out()
	for (var/i in 1 to 30)
		vac_ctrl.env_step(1)
	env_probe_check(d_out.state && !d_in.state, "vacuum airlock controller depressurizes chamber and opens outer door while inner stays sealed")
	vac_ctrl.cycle_in()
	for (var/i in 1 to 30)
		vac_ctrl.env_step(1)
	env_probe_check(d_in.state && !d_out.state, "vacuum airlock controller repressurizes chamber and opens inner door")
	// Close airlock doors cleanly after cycle verification so z=1 settles cleanly.
	vac_ctrl.fsm.close_doors()
	vac_ctrl.env_step(1)
	env_probe_flush_dirty(SSa)

	// EVA exposure: unsuited human takes damage in orbital vacuum; pressure-suited human with breathing tank is protected.
	var/turf/vac_t = locate(1, 5, 1)
	var/mob/living/human/unsuited = new(vac_t)
	var/oxy_before = unsuited.getOxyLoss()
	var/handled = env_atmos_exposure_step(unsuited, vac_t)
	env_probe_check(handled && unsuited.getOxyLoss() > oxy_before, "unsuited human suffers hypoxia/barotrauma in orbital vacuum")
	var/vac_temp = env_atmos_temperature_c(vac_t, 0)
	env_probe_check(!isnull(vac_temp) && vac_temp < -200, "env_atmos_temperature_c reports cosmic background cold in orbital vacuum")

	var/mob/living/human/eva = new(vac_t)
	var/obj/item/clothing/suit/pressure_suit/suit = new(eva)
	var/obj/item/clothing/head/pressure_helmet/helm = new(eva)
	var/obj/item/env_breathing_tank/btank = new(eva)
	btank.active = TRUE
	eva.wear_suit = suit
	eva.head = helm
	eva.back = btank
	var/eva_oxy_before = eva.getOxyLoss()
	env_atmos_exposure_step(eva, vac_t)
	env_probe_check(eva.getOxyLoss() == eva_oxy_before, "sealed pressure suit + active breathing tank protects human in vacuum")

	qdel(unsuited)
	qdel(eva)
	qdel(vent)
	qdel(scrub)
	qdel(therm)
	qdel(can)
	qdel(alarm)
	qdel(vac_ctrl)
	qdel(supply_net)

// 3. Underwater base: shelf/deep hydrostatic crush, air-pocket compression, bilge pump, wet/dry airlock, drowning/diving tank.
/proc/env_probe_underwater_base(obj/map_metadata/env_sim_probe/M)
	var/datum/subsystem/env_atmos/SSa = env_atmos_ss()
	M.z3_ambient = ENV_AMBIENT_OCEAN_SHELF
	var/turf/sea_t = locate(1, 1, 3)
	env_probe_check(env_hydrostatic_kpa(sea_t, 0) >= 250, "shelf ocean hydrostatic pressure is ~300 kPa")

	// Build underwater room on z=3 at (4,4)-(9,9) using habitat_shell (1500 kPa rating) + sub_deck.
	env_probe_build_rect_room(4, 4, 9, 9, 3, /turf/wall/habitat_shell, /turf/floor/sub_deck)
	var/turf/uw_in = locate(6, 6, 3)
	var/datum/env_zone/uw = env_zone_at(uw_in, 0, TRUE)
	env_probe_check(istype(uw) && uw.sealed && uw.water_tiles == 0, "underwater habitat builds dry sealed zone")
	var/p_dry = uw.pressure_kpa()

	// Switch to deep ocean (3000 kPa > 1500 kPa hull rating): automatic hydrostatic hull crush springs leak & compresses air pocket!
	M.z3_ambient = ENV_AMBIENT_OCEAN_DEEP
	env_probe_check(env_hydrostatic_kpa(sea_t, 0) >= 2500, "deep ocean hydrostatic pressure is ~3000 kPa")
	uw.ambient_profile_id = ENV_AMBIENT_OCEAN_DEEP
	uw.wake()
	for (var/i in 1 to 15)
		SSa.step_once(1)
	uw = env_zone_at(uw_in, 0, TRUE)
	env_probe_check(istype(uw) && istype(uw.hull_leak_portal) && uw.water_tiles > 0 && uw.pressure_kpa() > p_dry, "deep ocean crushes over-depth hull, creating leak and compressing trapped air pocket (hull=[uw?.hull_rating_kpa], leak=[istype(uw?.hull_leak_portal)], water=[uw?.water_tiles], p=[uw?.pressure_kpa()], p_dry=[p_dry])")

	// Return to shelf depth (300 kPa <= 1500 kPa) and drain water with env_bilge_pump.
	M.z3_ambient = ENV_AMBIENT_OCEAN_SHELF
	uw.ambient_profile_id = ENV_AMBIENT_OCEAN_SHELF
	uw.wake()
	SSa.step_once(1)
	var/water_before_pump = uw.water_tiles
	var/obj/machinery/env_bilge_pump/bilge = new(locate(6, 5, 3))
	for (var/i in 1 to 20)
		bilge.env_step(1)
	env_probe_check(uw.water_tiles < water_before_pump, "env_bilge_pump drains flooded underwater zone")

	// Wet/dry airlock cycle at (14,4)-(18,8) on z=3.
	M.z3_ambient = ENV_AMBIENT_OCEAN_SHELF
	env_probe_build_rect_room(14, 4, 18, 8, 3, /turf/wall/sub_bulkhead/hull, /turf/floor/sub_deck)
	var/turf/w_in = locate(14, 6, 3)
	var/turf/w_mid = locate(16, 6, 3)
	var/turf/w_out = locate(18, 6, 3)
	w_in.ChangeTurf(/turf/floor/sub_deck, FALSE, FALSE)
	w_out.ChangeTurf(/turf/floor/sub_deck, FALSE, FALSE)
	var/obj/structure/simple_door/habitat_hatch/wd_in = new(w_in)
	var/obj/structure/simple_door/habitat_hatch/wd_out = new(w_out)
	wd_in.density = TRUE
	wd_in.state = FALSE
	wd_out.density = TRUE
	wd_out.state = FALSE
	env_atmos_barrier_changed(w_in, 0)
	env_atmos_barrier_changed(w_out, 0)
	SSa.step_once(1)
	var/obj/machinery/env_airlock_controller/wet_ctrl = new(w_mid)
	wet_ctrl.set_mode("wet_dry")
	wet_ctrl.link_components(env_zone_at(w_mid, 0, TRUE), wd_in, wd_out, null, null, locate(19, 6, 3))
	wet_ctrl.cycle_out()
	for (var/i in 1 to 30)
		wet_ctrl.env_step(1)
	env_probe_check(wd_out.state && !wd_in.state, "wet/dry airlock floods chamber and opens outer hatch")
	wet_ctrl.cycle_in()
	for (var/i in 1 to 30)
		wet_ctrl.env_step(1)
	env_probe_check(wd_in.state && !wd_out.state, "wet/dry airlock drains chamber and opens inner hatch")
	// Close wet/dry airlock doors cleanly after cycle verification so z=3 settles cleanly.
	wet_ctrl.fsm.close_doors()
	wet_ctrl.env_step(1)
	env_probe_flush_dirty(SSa)

	// Drowning vs diving tank protection in flooded zone.
	uw.add_water(uw.tile_count, 285)
	var/mob/living/human/swimmer = new(uw_in)
	var/swim_oxy = swimmer.getOxyLoss()
	env_atmos_exposure_step(swimmer, uw_in)
	env_probe_check(swimmer.getOxyLoss() > swim_oxy, "unprotected human drowns in fully flooded underwater zone")

	var/mob/living/human/diver = new(uw_in)
	var/obj/item/clothing/suit/pressure_suit/dsuit = new(diver)
	dsuit.depth_rating = SEA_ZONE_DEEP
	var/obj/item/clothing/head/pressure_helmet/dhelm = new(diver)
	var/obj/item/env_breathing_tank/scuba/dtank = new(diver)
	dtank.active = TRUE
	diver.wear_suit = dsuit
	diver.head = dhelm
	diver.back = dtank
	var/diver_oxy = diver.getOxyLoss()
	env_atmos_exposure_step(diver, uw_in)
	env_probe_check(diver.getOxyLoss() == diver_oxy, "diving suit + active env_breathing_tank prevents drowning underwater")

	qdel(swimmer)
	qdel(diver)
	qdel(bilge)
	qdel(wet_ctrl)

// 4. Planetary Mars/cryo/toxic exteriors: 0 per-turf zone allocations + accurate ambient exposure.
/proc/env_probe_planetary_exteriors(obj/map_metadata/env_sim_probe/M)
	var/list/profiles = list(ENV_AMBIENT_MARS_THIN, ENV_AMBIENT_CRYO_PLANET, ENV_AMBIENT_TOXIC_PLANET)
	for (var/pid in profiles)
		M.z4_ambient = pid
		for (var/x in 2 to 6)
			var/turf/T = locate(x, 2, 4)
			env_probe_check(isnull(env_zone_at(T, 0, TRUE)) && isnull(T.env_zone), "planetary exterior [pid] keeps null env_zone (0 alloc)")
		var/tc = env_atmos_temperature_c(locate(2, 2, 4), 0)
		env_probe_check(!isnull(tc), "planetary exterior [pid] returns ambient temperature")
		if (pid == ENV_AMBIENT_MARS_THIN)
			env_probe_check(abs(env_gravity_at(null, locate(2, 2, 4), 0) - ENV_GRAVITY_MARS) < 0.01, "Mars exterior resolves 0.38 G")
		if (pid == ENV_AMBIENT_CRYO_PLANET)
			env_probe_check(tc < -100, "cryo planet exterior is below -100 C")
		if (pid == ENV_AMBIENT_TOXIC_PLANET)
			var/mob/living/human/victim = new(locate(2, 2, 4))
			var/tox_before = victim.getToxLoss()
			env_atmos_exposure_step(victim, locate(2, 2, 4))
			env_probe_check(victim.getToxLoss() > tox_before, "toxic planet exterior inflicts toxin damage")
			qdel(victim)

			// Regression (#37 Finding #1): dry airlock cycling out to high-pressure (140 kPa) toxic exterior
			// must pump chamber UP to exterior pressure instead of hanging in ENV_AIRLOCK_CYCLING_OUT.
			var/datum/subsystem/env_atmos/SSa = env_atmos_ss()
			env_probe_build_rect_room(10, 2, 14, 6, 4, /turf/wall/sub_bulkhead/hull, /turf/floor/habitat)
			var/turf/hp_in_t = locate(10, 4, 4)
			var/turf/hp_mid_t = locate(12, 4, 4)
			var/turf/hp_out_t = locate(14, 4, 4)
			hp_in_t.ChangeTurf(/turf/floor/habitat, FALSE, FALSE)
			hp_out_t.ChangeTurf(/turf/floor/habitat, FALSE, FALSE)
			var/obj/structure/simple_door/habitat_hatch/hp_in = new(hp_in_t)
			var/obj/structure/simple_door/habitat_hatch/hp_out = new(hp_out_t)
			hp_in.density = TRUE
			hp_in.state = FALSE
			hp_out.density = TRUE
			hp_out.state = FALSE
			env_atmos_barrier_changed(hp_in_t, 0)
			env_atmos_barrier_changed(hp_out_t, 0)
			env_probe_flush_dirty(SSa)
			var/datum/env_zone/hp_ch = env_zone_at(hp_mid_t, 0, TRUE)
			var/obj/machinery/env_airlock_controller/hp_ctrl = new(hp_mid_t)
			hp_ctrl.set_mode("vacuum")
			hp_ctrl.link_components(hp_ch, hp_in, hp_out, null, null, locate(15, 4, 4))
			hp_ctrl.cycle_out()
			for (var/hp_i in 1 to 30)
				hp_ctrl.env_step(1)
			env_probe_check(hp_out.state && !hp_in.state && hp_ctrl.fsm.state == ENV_AIRLOCK_OPEN_OUT && hp_ch.pressure_kpa() >= 135, "high-pressure planetary airlock pumps up to 140 kPa toxic exterior without hanging (state=[hp_ctrl.fsm.state], p=[round(hp_ch.pressure_kpa(), 0.1)])")
			hp_ctrl.cycle_in()
			for (var/hp_j in 1 to 30)
				hp_ctrl.env_step(1)
			env_probe_check(hp_in.state && !hp_out.state && hp_ctrl.fsm.state == ENV_AIRLOCK_OPEN_IN, "high-pressure planetary airlock depressurizes back to 1 atm and opens inner hatch")
			hp_ctrl.fsm.close_doors()
			hp_ctrl.env_step(1)
			env_probe_flush_dirty(SSa)
			qdel(hp_ctrl)

// 5. Solar wind + CME + shielding + local emitter + dosimeter + human.rad_act().
/proc/env_probe_radiation_and_cme(obj/map_metadata/env_sim_probe/M)
	var/datum/env_rad_profile/orb_rad = new
	orb_rad.base_solar_flux = 15
	orb_rad.cme_multiplier = 8
	orb_rad.mag_shield = 0
	orb_rad.atmo_shield = 0
	M.z1_rad = orb_rad
	M.z3_rad = orb_rad

	var/datum/subsystem/env_radiation/SSr = env_radiation_ss()
	var/turf/ext_orb = locate(1, 10, 1)
	var/turf/in_room = locate(4, 4, 1)
	var/turf/sea_t = locate(1, 1, 3)

	SSr.force_solar_state(ENV_SOLAR_CALM, 100)
	var/list/r_calm = env_rad_sample_at(ext_orb, 0)
	SSr.force_solar_state(ENV_SOLAR_CME_STORM, 100)
	var/list/r_storm = env_rad_sample_at(ext_orb, 0)
	env_probe_check(r_storm["solar_rate"] > r_calm["solar_rate"] * 2, "CME storm escalates orbital solar radiation")

	var/datum/env_zone/west = env_zone_at(in_room, 0, TRUE)
	env_rad_compute_zone_shield(west)
	var/list/r_shielded = env_rad_sample_at(in_room, 0)
	env_probe_check(r_shielded["solar_rate"] < r_storm["solar_rate"], "sealed hull room attenuates solar CME radiation")

	M.z3_ambient = ENV_AMBIENT_OCEAN_SHELF
	var/list/r_underwater = env_rad_sample_at(sea_t, 0)
	env_probe_check(r_underwater["solar_rate"] < r_storm["solar_rate"] * 0.1, "ocean water column heavily attenuates solar CME radiation")

	// Localized inverse-square source + personal dosimeter + human.rad_act().
	SSr.force_solar_state(ENV_SOLAR_CALM, 0)
	var/datum/env_rad_source/emitter = new
	emitter.x = 4
	emitter.y = 4
	emitter.z = 1
	emitter.storey = 0
	emitter.intensity = 120
	emitter.radius = 6
	emitter.active = TRUE
	env_rad_register_source(emitter)
	var/loc_near = env_rad_sample_at(locate(4, 4, 1), 0)["local_rate"]
	var/loc_mid = env_rad_sample_at(locate(5, 4, 1), 0)["local_rate"]
	env_probe_check(loc_near > loc_mid && loc_mid > 0, "local radiation emitter decays with distance")

	var/obj/item/env_dosimeter/geiger = new(locate(4, 4, 1))
	var/reading = geiger.sample_now()
	env_probe_check(reading > 0, "env_dosimeter samples smoothed radiation reading")

	var/mob/living/human/rad_mob = new(locate(4, 4, 1))
	var/rad_before = rad_mob.radiation
	var/applied = env_radiation_exposure_step(rad_mob, locate(4, 4, 1))
	env_probe_check(applied > 0 && rad_mob.radiation > rad_before, "env_radiation_exposure_step routes dose into human.rad_act()")

	env_rad_unregister_source(emitter)
	qdel(emitter)
	qdel(geiger)
	qdel(rad_mob)
	M.z1_rad = null
	M.z3_rad = null
	qdel(orb_rad)

// 6. Gravity + generator + has_gravity() + magboots + zero-G drift.
/proc/env_probe_gravity_and_drift(obj/map_metadata/env_sim_probe/M)
	var/turf/room_t = locate(4, 4, 1)
	var/turf/ext_t = locate(1, 10, 1)
	var/datum/env_zone/west = env_zone_at(room_t, 0, TRUE)
	env_gravity_set_z(1, null)
	env_gravity_set_zone(west, null)

	env_probe_check(env_gravity_at(null, ext_t, 0) == 0 && !has_gravity(null, ext_t), "orbital exterior has 0 G and has_gravity() == FALSE")

	var/obj/machinery/env_gravity_generator/gen = new(locate(3, 3, 1))
	gen.scope = ENV_GRAV_SCOPE_ZONE
	gen.target_gravity = ENV_GRAVITY_EARTH
	gen.set_active(TRUE)
	env_probe_check(abs(env_gravity_at(null, room_t, 0) - ENV_GRAVITY_EARTH) < 0.01 && has_gravity(null, room_t), "zone gravity generator enables 1.0 G inside room and has_gravity() == TRUE")
	env_probe_check(!has_gravity(null, ext_t), "zone gravity generator does not leak gravity to exterior")
	gen.set_active(FALSE)
	env_probe_check(!has_gravity(null, room_t), "disabling gravity generator returns room to 0 G")

	// Regression (#37 Finding #2): zone-scoped gravity generator across topology merge + split + disable/Destroy.
	var/datum/subsystem/env_atmos/SSa = env_atmos_ss()
	var/turf/east_t = locate(8, 4, 1)
	var/turf/part_t = locate(6, 4, 1)
	var/obj/structure/simple_door/part_door = locate() in part_t
	env_probe_check(istype(part_door), "dividing door present for gravity generator split regression")
	// Merge west + east, then enable zone-scoped gravity generator in west.
	part_door.density = FALSE
	part_door.state = TRUE
	compartment_barrier_changed(part_t, 0)
	env_probe_flush_dirty(SSa)
	gen.set_active(TRUE)
	env_probe_check(has_gravity(null, room_t) && has_gravity(null, east_t), "zone gravity generator covers merged room before split")
	// Split rooms back apart: east (no generator) must drop to 0 G; west (with generator) keeps 1.0 G.
	part_door.density = TRUE
	part_door.state = FALSE
	compartment_barrier_changed(part_t, 0)
	env_probe_flush_dirty(SSa)
	SSa.step_once(1)
	env_probe_check(!has_gravity(null, east_t) && env_gravity_at(null, east_t, 0) == 0, "split-off room without gravity generator does not inherit permanent artificial gravity (east_g=[env_gravity_at(null, east_t, 0)])")
	env_probe_check(abs(env_gravity_at(null, room_t, 0) - ENV_GRAVITY_EARTH) < 0.01, "generator room keeps 1.0 G after topology split (west_g=[env_gravity_at(null, room_t, 0)])")
	// Disabling generator after topology rebuild must cleanly clear rebuilt zone gravity.
	gen.set_active(FALSE)
	env_probe_check(!has_gravity(null, room_t) && env_gravity_at(null, room_t, 0) == 0, "disabling gravity generator after topology rebuild clears rebuilt zone to 0 G (west_g=[env_gravity_at(null, room_t, 0)])")
	// Re-enable, rebuild topology again, then Destroy() generator -> must also clear cleanly to 0 G.
	gen.set_active(TRUE)
	part_door.density = FALSE
	part_door.state = TRUE
	compartment_barrier_changed(part_t, 0)
	env_probe_flush_dirty(SSa)
	part_door.density = TRUE
	part_door.state = FALSE
	compartment_barrier_changed(part_t, 0)
	env_probe_flush_dirty(SSa)
	SSa.step_once(1)
	env_probe_check(has_gravity(null, room_t) && !has_gravity(null, east_t), "re-enabled generator preserves west 1.0 G and east 0 G after second split")
	qdel(gen)
	env_probe_check(!has_gravity(null, room_t) && env_gravity_at(null, room_t, 0) == 0, "qdel(gravity_generator) after topology rebuild clears rebuilt zone to 0 G (west_g=[env_gravity_at(null, room_t, 0)])")

	// Zero-G drift + magboots auto-stop.
	var/datum/subsystem/env_gravity/SSg = env_gravity_ss()
	var/mob/living/human/floater = new(locate(22, 15, 1))
	var/start_x = floater.x
	env_gravity_start_drift(floater, EAST)
	SSg.step_once()
	env_probe_check(floater.x == start_x + 1, "zero-G drift moves unanchored human in open space")

	var/obj/item/clothing/shoes/magboots/boots = new(floater)
	boots.magpulse = TRUE
	floater.shoes = boots
	SSg.step_once()
	var/g_ticks_idle = SSg.ticks_active
	env_probe_check(!length(SSg.drifters) && SSg.step_once() == 0 && SSg.ticks_active == g_ticks_idle, "active magboots traction auto-stops zero-G drift and idles queue at 0")
	qdel(floater)

// 6b. Sol Zero unpressurized printed room, breach_portals room_leaks, air_unit env_step, persistence bridge & methalox CO2.
/proc/env_probe_sol_zero_unpressurized(obj/map_metadata/env_sim_probe/M)
	var/datum/subsystem/env_atmos/SSa = env_atmos_ss()
	var/prev_aired = M.start_aired
	M.start_aired = FALSE

	// Build a 3x3 printed room on z=4 (Mars thin ambient) at (22..24, 22..24, 4) with 1 open breach at (23, 21, 4).
	for (var/turf/T in block(locate(20, 20, 4), locate(26, 26, 4)))
		T.ChangeTurf(/turf/floor/dirt/dust/regolith, FALSE, FALSE)
	for (var/x in 21 to 25)
		for (var/y in 21 to 25)
			var/turf/T = locate(x, y, 4)
			if (x == 21 || x == 25 || y == 21 || y == 25)
				if (x == 23 && y == 21)
					continue // leave 1 open breach on south wall
				T.ChangeTurf(/turf/wall/printed, FALSE, FALSE)
			else
				T.ChangeTurf(/turf/floor/printed, FALSE, FALSE)
				new /obj/roof/printed(T)
	env_probe_flush_dirty(SSa)

	var/turf/mid = locate(23, 23, 4)
	var/datum/env_zone/Z = env_zone_at(mid, 0, TRUE)
	var/list/leaks = room_leaks(mid, 0)
	env_probe_check(istype(Z) && Z.total_moles() == 0 && !Z.sealed && length(leaks) == 1 && leaks[1][1] == locate(23, 21, 4), "Sol Zero unpressurized printed room starts at 0 moles and room_leaks() finds breach portal")

	// Seal the breach and verify room starts unpressurized at exterior ambient temp.
	locate(23, 21, 4).ChangeTurf(/turf/wall/printed, FALSE, FALSE)
	env_atmos_barrier_changed(locate(23, 21, 4), 0)
	env_probe_flush_dirty(SSa)
	Z = env_zone_at(mid, 0, TRUE)
	var/datum/env_ambient_profile/ext_p = env_profile_at(locate(20, 20, 4), 0)
	env_probe_check(istype(Z) && Z.sealed && !length(room_leaks(mid, 0)) && Z.pressure_kpa() < 1 && istype(ext_p) && abs(Z.temp_k - ext_p.temp_k) < 1, "sealed Sol Zero printed room starts vacuum at exterior ambient temperature")

	// Printed air unit pressurizes & warms the env_zone while spending bottle and battery.
	var/obj/structure/life_support/air_unit/AU = new(mid)
	var/bottle_before = AU.bottle
	var/bat_before = AU.battery
	for (var/step in 1 to 120)
		AU.env_step(1)
	env_probe_check(AU.room_state() == "good" && env_zone_breathable(Z) && AU.bottle < bottle_before && AU.battery < bat_before, "printed air_unit pressurizes and warms env_sim zone to good state ([round(Z.pressure_kpa(), 0.1)] kPa, [round(Z.temp_k - 273.15, 0.1)] C)")

	// Room-air persistence save/load roundtrip.
	var/list/saved_air = sol_zero_room_air_save(mid, 0)
	var/o2_saved = Z.mol_o2
	var/n2_saved = Z.mol_n2
	var/tk_saved = Z.temp_k
	Z.remove_gas(Z.total_moles())
	Z.temp_k = ext_p.temp_k
	env_probe_check(islist(saved_air) && saved_air["kind"] == "env_sim" && sol_zero_room_air_load(mid, saved_air, 0), "sol_zero_room_air_save/load succeeds on env_sim zone")
	env_probe_check(abs(Z.mol_o2 - o2_saved) < 0.01 && abs(Z.mol_n2 - n2_saved) < 0.01 && abs(Z.temp_k - tk_saved) < 0.01, "sol_zero_room_air_load restores exact O2, N2 and temperature")

	// Methalox plant draws CO2 from a sealed env_sim zone.
	Z.add_gas(0, 0, 5, 0, Z.temp_k)
	var/obj/structure/reagent_dispensers/propellant_plant/methalox/MP = new(locate(22, 23, 4))
	var/co2_before = Z.mol_co2
	env_probe_check(MP.co2_source() == Z && MP.feedstock_ready(), "methalox plant recognizes sealed env_sim zone as CO2 source")
	MP.use_feedstock()
	env_probe_check(Z.mol_co2 < co2_before - 0.5, "methalox plant consumes CO2 from sealed env_sim zone")
	qdel(MP)
	qdel(AU)
	M.start_aired = prev_aired

// 7. 100-room O(zones) performance benchmark on z=2 (10x10 grid of 2x2 sealed rooms).
/proc/env_probe_100_room_benchmark()
	var/datum/subsystem/env_atmos/SSa = env_atmos_ss()
	// Lay 10x10 grid of 2x2 sealed rooms across (1..31, 1..31, 2): walls at (x-1)%3==0 or (y-1)%3==0.
	for (var/x in 1 to 31)
		for (var/y in 1 to 31)
			var/turf/T = locate(x, y, 2)
			if (((x - 1) % 3) == 0 || ((y - 1) % 3) == 0)
				T.ChangeTurf(/turf/wall/sub_bulkhead/hull, FALSE, FALSE)
			else
				T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	env_probe_flush_dirty(SSa)

	var/list/rooms = list()
	for (var/rx in 0 to 9)
		for (var/ry in 0 to 9)
			var/turf/seed = locate(2 + rx * 3, 2 + ry * 3, 2)
			var/datum/env_zone/Z = env_zone_at(seed, 0, TRUE)
			if (istype(Z))
				rooms[Z] = TRUE
	env_probe_check(rooms.len == 100, "100-room benchmark built exactly 100 distinct sealed zones (got [rooms.len])")

	// Converge all zones to steady state and assert 0 active zones.
	for (var/c in 1 to 25)
		SSa.step_once(1)
	var/steady_active = length(SSa.active_zones)
	var/active_diag = ""
	if (steady_active)
		for (var/datum/env_zone/AZ in SSa.active_zones)
			active_diag += "[AZ.id](z=[AZ.z],tiles=[AZ.tile_count],sealed=[AZ.sealed],portals=[length(AZ.portals)],devs=[length(AZ.devices)],p=[round(AZ.pressure_kpa(),0.1)],w=[round(AZ.water_tiles,0.1)],amb=[AZ.ambient_profile_id]) "
	env_probe_check(steady_active == 0, "100 converged sealed rooms sleep at 0 active zones (got [steady_active]: [active_diag])")

	// Measure 200 steps at 0 active zones (steady-state idle): ticks_active must stay 0!
	var/ticks_before_idle = SSa.ticks_active
	sleep(1)
	var/u0 = world.tick_usage
	for (var/i in 1 to 200)
		SSa.step_once(1)
	var/idle_ms = max(0, (world.tick_usage - u0) * world.tick_lag)
	var/idle_active_ticks = SSa.ticks_active - ticks_before_idle
	env_probe_check(idle_active_ticks == 0, "200 steady-state steps across 100 sleeping rooms perform 0 active ticks (got [idle_active_ticks])")

	// Single-door dirty topology rebuild touches ONLY the two adjacent rooms, not all 100 rooms.
	var/turf/part_wall = locate(4, 2, 2)
	sleep(1)
	var/u_topo = world.tick_usage
	part_wall.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	env_atmos_barrier_changed(part_wall, 0)
	SSa.step_once(1)
	var/single_door_ms = max(0, (world.tick_usage - u_topo) * world.tick_lag)
	var/datum/env_zone/joined = env_zone_at(locate(2, 2, 2), 0, TRUE)
	env_probe_check(joined && joined == env_zone_at(locate(5, 2, 2), 0, TRUE) && joined.tile_count == 9, "single partition open merges only the 2 adjacent rooms (9 tiles)")
	// Close it back so all 100 rooms are separate again.
	part_wall.ChangeTurf(/turf/wall/sub_bulkhead/hull, FALSE, FALSE)
	env_atmos_barrier_changed(part_wall, 0)
	for (var/c2 in 1 to 10)
		SSa.step_once(1)

	// Perturb 1 room via breach portal and measure 50 steps -> active_zones == 1.
	var/turf/breach1 = locate(2, 1, 2)
	breach1.ChangeTurf(/turf/floor/space/orbit, FALSE, FALSE)
	env_atmos_barrier_changed(breach1, 0)
	SSa.step_once(1)
	var/active_1 = length(SSa.active_zones)
	env_probe_check(active_1 == 1, "1 breached room activates exactly 1 zone out of 100 (got [active_1])")
	sleep(1)
	var/u1 = world.tick_usage
	for (var/i in 1 to 50)
		SSa.step_once(1)
	var/one_active_ms = max(0, (world.tick_usage - u1) * world.tick_lag)

	// Re-seal room 1, then breach 10 fresh pressurized perimeter rooms along y=31 -> active_zones == 10.
	breach1.ChangeTurf(/turf/wall/sub_bulkhead/hull, FALSE, FALSE)
	env_atmos_barrier_changed(breach1, 0)
	for (var/c3 in 1 to 10)
		SSa.step_once(1)
	for (var/rx in 0 to 9)
		var/turf/bt = locate(2 + rx * 3, 31, 2)
		bt.ChangeTurf(/turf/floor/space/orbit, FALSE, FALSE)
		env_atmos_barrier_changed(bt, 0)
	SSa.step_once(1)
	var/active_10 = length(SSa.active_zones)
	env_probe_check(active_10 == 10, "10 breached rooms activate exactly 10 zones out of 100 (got [active_10])")
	sleep(1)
	var/u10 = world.tick_usage
	for (var/i in 1 to 50)
		SSa.step_once(1)
	var/ten_active_ms = max(0, (world.tick_usage - u10) * world.tick_lag)

	// Prove O(active zones): idle cost is tiny and single-room step does not scale with all 100 rooms.
	env_probe_check(idle_ms < 50, "200 idle ticks across 100 sleeping rooms stay below 50 ms ([idle_ms] ms)")
	env_probe_check(one_active_ms < 200 && ten_active_ms < 500, "active-zone stepping stays well within tick budget (1-active=[one_active_ms]ms, 10-active=[ten_active_ms]ms)")

	return list(
		"rooms_built" = rooms.len,
		"total_grid_turfs" = 31 * 31,
		"steady_active_zones" = steady_active,
		"idle_active_ticks_over_200_steps" = idle_active_ticks,
		"idle_200steps_ms" = idle_ms,
		"single_door_rebuild_ms" = single_door_ms,
		"active_zones_1_breach" = active_1,
		"one_active_50steps_ms" = one_active_ms,
		"active_zones_10_breaches" = active_10,
		"ten_active_50steps_ms" = ten_active_ms,
	)
