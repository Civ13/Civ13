// Sol Zero Outpost & Room-Air Persistence Probe
// Tests deterministic JSON capture, full wipe, and restore across Kettles, Looms,
// printed rooms (floors, walls, windows, frames, hatches, roofs), air units,
// Colony Beacons, printed fixtures, map Sol/milestones/squads, and room atmosphere
// under BOTH env_sim zones and compartments ledgers.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 26
	maxz = 1
	turf = /turf/floor/dirt/dust/regolith
	area = /area/caribbean/nomads/barren
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/pers_failures = 0
var/pers_runtimes = 0

/world/Error(exception/e)
	pers_runtimes++
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/pers_check(condition, label)
	if (!condition)
		pers_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/obj/map_metadata/pers_comp_probe/New()
	return
/obj/map_metadata/pers_comp_probe/room_compartments()
	return TRUE
/obj/map_metadata/pers_comp_probe/rooms_start_aired()
	return FALSE
/obj/map_metadata/pers_comp_probe/env_sim_enabled(z = 0)
	return FALSE

/proc/pers_put(path, x, y)
	var/obj/item/stack/printed/P = new path(null, 1)
	return P.place_on(locate(x, y, 1))

/proc/pers_build_room(cx, cy)
	for (var/x in cx - 1 to cx + 1)
		for (var/y in cy - 1 to cy + 1)
			pers_put(/obj/item/stack/printed/floor, x, y)
	for (var/y in cy - 1 to cy + 1)
		pers_put(/obj/item/stack/printed/wall, cx - 2, y)
		pers_put(/obj/item/stack/printed/wall, cx + 2, y)
	for (var/x in cx - 1 to cx + 1)
		pers_put(/obj/item/stack/printed/wall, x, cy + 2)
		pers_put(/obj/item/stack/printed/wall, x, cy - 2)
	// Replace west middle wall with a window and south middle wall with a hatch.
	var/turf/wall/printed/ww = locate(cx - 2, cy, 1)
	if (istype(ww))
		qdel(ww.lift_piece())
	pers_put(/obj/item/stack/printed/window, cx - 2, cy)
	var/turf/wall/printed/sw = locate(cx, cy - 2, 1)
	if (istype(sw))
		qdel(sw.lift_piece())
	pers_put(/obj/item/stack/printed/hatch, cx, cy - 2)
	for (var/x in cx - 1 to cx + 1)
		for (var/y in cy - 1 to cy + 1)
			pers_put(/obj/item/stack/printed/roof, x, y)

/proc/pers_env_sim_roundtrip_checks()
	var/obj/map_metadata/nomads/barren/landing_party/LP = map
	pers_check(istype(LP) && core_hooks().env_sim_enabled(1), "Sol Zero runs with env_sim enabled for persistence round-trip")

	// 1. Deploy Kettle with custom upkeep, tanks, hull damage, leaf, cabin air and crew_id.
	var/obj/structure/landed_lander/kettle/K = new(locate(8, 8, 1))
	K.lander_id = "sol0-alpha-1"
	K.crew_id = "alpha"
	K.crew_name = "Alpha"
	K.deploy()
	K.leg_condition = 72
	K.bell_condition = 84
	K.power_seconds = 6400
	K.cell_emergency = TRUE
	K.systems_on = list("oxygen", "scrubber", "heater", "cell")
	var/obj/structure/bulk_tank/ox_t = K.part_at(-2, 2, /obj/structure/bulk_tank)
	if (ox_t)
		ox_t.draw(ox_t.level())
		ox_t.fill("oxygen", 275)
	var/obj/structure/bulk_tank/w_t = K.part_at(2, 2, /obj/structure/bulk_tank)
	if (w_t)
		w_t.draw(w_t.level())
		w_t.fill("water", 135)
	var/obj/structure/bulk_tank/m_sw = K.part_at(-2, -2, /obj/structure/bulk_tank)
	if (m_sw)
		m_sw.draw(m_sw.level())
		m_sw.fill("methalox", 95)
	var/obj/structure/bulk_tank/m_se = K.part_at(2, -2, /obj/structure/bulk_tank)
	if (m_se)
		m_se.draw(m_se.level())
		m_se.fill("methalox", 85)
	var/obj/structure/lander_hull/dmg_p = K.panel_on(locate(8, 10, 1))
	if (dmg_p)
		dmg_p.condition = 45
	var/obj/structure/lander_leaf/leaf = new(locate(11, 8, 1))
	leaf.dir = EAST
	K.invalidate_parts()

	// 2. Unfolded Loom with custom stock, queue, active print and tab.
	var/obj/structure/print_loom/L = new(locate(12, 6, 1))
	L.unfold(EAST)
	L.grit = 37
	L.metal = 14
	L.charge = 155
	L.lander_draw = FALSE
	L.queue = list("wall", "roof")
	L.printing = "floor"
	L.layers = 7
	L.ui_tab = "util"

	// 3. Sealed 3x3 printed room at (18..20, 12..14) + damaged window + broken frame + fixtures + beacon + air unit.
	pers_build_room(19, 13)
	var/obj/structure/window/printed/WP = storey_locate_at(/obj/structure/window/printed, locate(17, 13, 1), 0)
	if (WP)
		WP.health = 22
	// Separate broken window frame outside the sealed room.
	var/turf/bf_t = printed_turf_set(locate(24, 14, 1), /turf/floor/printed, TRUE)
	new /obj/structure/window_frame/printed(bf_t)
	var/obj/structure/life_support/air_unit/AU = pers_put(/obj/item/stack/printed/air_unit, 19, 14)
	var/obj/structure/colony_beacon/CB = new(locate(20, 13, 1))
	CB.restore_state(TRUE, "alpha")
	var/obj/structure/hydroponics_tray/HT = new(locate(18, 13, 1))
	HT.crop = "potato"
	HT.stage = 4
	HT.water_units = 25
	HT.nutrient_units = 12
	HT.cycle_progress = 180
	var/obj/structure/bed/lander_bunk/BK = new(locate(18, 12, 1))
	BK.anchored = TRUE
	var/obj/structure/closet/crate/CR = new(locate(20, 12, 1))
	CR.name = "Alpha rations"
	CR.anchored = TRUE
	new /obj/structure/table(locate(18, 14, 1))
	new /obj/structure/air_alarm(locate(20, 14, 1))
	new /obj/structure/airlock_panel(locate(19, 12, 1))

	// 4. Pressurize the sealed env_sim zone and set map Sol/milestones/squads.
	var/turf/mid = locate(19, 13, 1)
	var/datum/subsystem/env_atmos/SSa = env_atmos_ss()
	var/guard = 0
	while (length(SSa.dirty_cells) && guard < 16)
		SSa.step_once(1)
		guard++
	var/datum/env_zone/Z = env_zone_at(mid, 0, TRUE)
	pers_check(istype(Z) && Z.sealed, "printed room builds a sealed env_zone before save")
	if (Z)
		Z.mol_o2 = 0
		Z.mol_n2 = 0
		Z.mol_co2 = 0
		Z.mol_toxic = 0
		Z.add_gas(195, 735, 2, 0, 294.15)
	pers_check(mid.outside_air_breathable() && mid.outside_ambient_c() > 18, "printed room is warm and breathable in env_sim before save")
	AU.bottle = 234
	AU.battery = 987

	LP.sol = 5
	LP.last_tod = "Afternoon"
	LP.landed_once = TRUE
	LP.landing_turf = locate(8, 8, 1)
	LP.milestones = list("touchdown" = 1, "first_breath" = 2, "outpost" = 3, "beacon" = 4)
	LP.squad_milestones["alpha"] = list("touchdown" = 1, "beacon" = 4)
	LP.squad_landed_once["alpha"] = TRUE
	LP.squad_landing_turfs["alpha"] = locate(8, 8, 1)
	LP.crew_squads["pilot1"] = "alpha"
	LP.lives["pilot1"] = 2
	LP.spawned_once["pilot1"] = TRUE

	// 5. Deterministic capture check.
	var/json_a = json_encode(sol_zero_capture_outpost(1))
	var/json_b = json_encode(sol_zero_capture_outpost(1))
	pers_check(istext(json_a) && length(json_a) > 200 && json_a == json_b, "outpost JSON capture is strictly deterministic")

	// 6. Save -> Wipe -> Verify Empty -> Load -> Verify Restored!
	var/save_path = "test_outpost_roundtrip.json"
	pers_check(sol_zero_save_outpost(save_path, 1) && fexists(save_path), "sol_zero_save_outpost writes JSON file")
	pers_check(sol_zero_wipe_outpost(1), "sol_zero_wipe_outpost clears the map cleanly")
	pers_check(!length(landed_landers) && !istype(mid, /turf/floor/printed) && LP.sol == 1 && !length(LP.milestones), "wipe removes Kettle, printed room and resets Sol/milestones")
	pers_check(sol_zero_load_outpost(save_path, 1), "sol_zero_load_outpost restores saved JSON file")

	// Verify Kettle.
	var/obj/structure/landed_lander/kettle/RK = locate() in landed_landers
	pers_check(istype(RK) && RK.x == 8 && RK.y == 8 && RK.crew_id == "alpha" && RK.crew_name == "Alpha" && RK.lander_id == "sol0-alpha-1", "restored Kettle keeps coordinates, lander_id and crew ownership")
	pers_check(RK && RK.leg_condition == 72 && RK.bell_condition == 84 && round(RK.power_seconds) == 6400 && RK.cell_emergency && ("cell" in RK.systems_on), "restored Kettle keeps upkeep, battery, emergency cell and active systems")
	pers_check(RK && round(RK.tank_level("oxygen")) == 275 && round(RK.tank_level("water")) == 135 && round(RK.tank_level("methalox")) == 180, "restored Kettle keeps exact corner tank fluid levels")
	var/obj/structure/lander_hull/rp = RK ? RK.panel_on(locate(8, 10, 1)) : null
	pers_check(istype(rp) && rp.condition == 45 && length(RK.leaves()) == 1, "restored Kettle keeps hull panel damage and unfolded solar leaf")

	// Verify Loom.
	var/obj/structure/print_loom/RL = storey_locate_at(/obj/structure/print_loom, locate(12, 6, 1), 0)
	pers_check(istype(RL) && RL.unfolded && RL.dir == EAST && RL.grit == 37 && RL.metal == 14 && round(RL.charge) == 155 && !RL.lander_draw, "restored Loom keeps unfolded state, facing, feed, charge and lander_draw")
	pers_check(istype(RL) && RL.printing == "floor" && RL.layers == 7 && length(RL.queue) == 2 && RL.ui_tab == "util", "restored Loom keeps active print progress, queue and UI tab")

	// Verify printed room, window, frame, hatch, air unit, beacon, fixtures.
	pers_check(istype(mid, /turf/floor/printed) && istype(locate(19, 15, 1), /turf/wall/printed) && (locate(/obj/roof/printed) in mid), "restored printed room keeps floors, walls and roofs")
	var/obj/structure/window/printed/RWP = storey_locate_at(/obj/structure/window/printed, locate(17, 13, 1), 0)
	var/obj/structure/window_frame/printed/RWF = storey_locate_at(/obj/structure/window_frame/printed, locate(24, 14, 1), 0)
	var/obj/structure/simple_door/habitat_hatch/printed/RHD = storey_locate_at(/obj/structure/simple_door/habitat_hatch/printed, locate(19, 11, 1), 0)
	pers_check(istype(RWP) && RWP.health == 22 && istype(RWF) && istype(RHD) && RHD.density, "restored printed window health, broken frame and closed hatch")
	var/obj/structure/life_support/air_unit/RAU = storey_locate_at(/obj/structure/life_support/air_unit, locate(19, 14, 1), 0)
	pers_check(istype(RAU) && RAU.bottle == 234 && RAU.battery == 987, "restored air unit keeps bottle and battery")
	var/obj/structure/colony_beacon/RCB = storey_locate_at(/obj/structure/colony_beacon, locate(20, 13, 1), 0)
	pers_check(istype(RCB) && RCB.active && RCB.crew_id == "alpha", "restored Colony Beacon keeps active state and crew_id")
	var/obj/structure/hydroponics_tray/RHT = storey_locate_at(/obj/structure/hydroponics_tray, locate(18, 13, 1), 0)
	var/obj/structure/closet/crate/RCR = storey_locate_at(/obj/structure/closet/crate, locate(20, 12, 1), 0)
	pers_check(istype(RHT) && RHT.crop == "potato" && RHT.stage == 4 && RHT.water_units == 25 && RHT.nutrient_units == 12 && RHT.cycle_progress == 180, "restored hydroponics tray keeps crop, stage, water, nutrient and cycle progress")
	pers_check(istype(RCR) && RCR.name == "Alpha rations" && storey_locate_at(/obj/structure/bed/lander_bunk, locate(18, 12, 1), 0) && storey_locate_at(/obj/structure/table, locate(18, 14, 1), 0) && storey_locate_at(/obj/structure/air_alarm, locate(20, 14, 1), 0) && storey_locate_at(/obj/structure/airlock_panel, locate(19, 12, 1), 0), "restored printed fixtures (bunk, crate, table, air alarm, airlock panel)")

	// Verify restored env_sim room atmosphere!
	var/datum/env_zone/RZ = env_zone_at(mid, 0, TRUE)
	pers_check(istype(RZ) && RZ.sealed && RZ.o2_kpa() >= 18 && RZ.pressure_kpa() >= 90 && abs(RZ.temp_k - 294.15) < 2 && mid.outside_air_breathable(), "restored env_sim zone preserves exact sealed room atmosphere and temperature")

	// Verify map state.
	pers_check(LP.sol == 5 && LP.last_tod == "Afternoon" && LP.milestones["beacon"] == 4 && LP.squad_milestones["alpha"]["beacon"] == 4 && LP.lives["pilot1"] == 2 && LP.crew_squads["pilot1"] == "alpha", "restored map state preserves Sol counter, milestones, squad milestones and lives")

	// Bad schema / missing file guards.
	pers_check(!sol_zero_restore_outpost(list("schema" = 999)) && !sol_zero_load_outpost("does_not_exist_xyz.json"), "invalid schema and missing file fail closed")
	fdel(save_path)
	sol_zero_wipe_outpost(1)

/proc/pers_compartment_fallback_checks()
	// Also verify dual-mode room air persistence when env_sim is OFF (compartments mode).
	var/obj/map_metadata/prev_map = map
	map = new /obj/map_metadata/pers_comp_probe
	pers_check(!core_hooks().env_sim_enabled(1) && compartments_enabled(), "compartment fallback map runs with env_sim OFF and compartments ON")
	pers_build_room(19, 13)
	compartment_flush()
	var/turf/mid = locate(19, 13, 1)
	var/datum/compartment/R = compartment_at(mid, 0)
	pers_check(istype(R) && !R.breaches, "compartment fallback builds sealed room")
	if (R)
		R.air.oxygen = 21 * R.volume()
		R.air.inert = 79 * R.volume()
		R.air.co2 = 0.5 * R.volume()
		R.air.temperature = 21
		R.held_air = TRUE
		R.settled_at = world.time
	var/list/snap = sol_zero_capture_outpost(1)
	pers_check(islist(snap["rooms"]) && length(snap["rooms"]) == 1, "compartment fallback captures room atmosphere")
	sol_zero_wipe_outpost(1)
	pers_check(sol_zero_restore_outpost(snap, 1), "compartment fallback restores outpost snapshot")
	var/datum/compartment/RR = compartment_at(mid, 0)
	pers_check(istype(RR) && !RR.breaches && RR.air().breathable() && RR.air().oxygen_kpa() >= 19 && abs(RR.air().temperature - 21) < 2, "restored compartment room preserves oxygen, pressure and temperature")
	sol_zero_wipe_outpost(1)
	qdel(map)
	map = prev_map

/proc/pers_run_checks()
	try
		pers_env_sim_roundtrip_checks()
		pers_compartment_fallback_checks()
	catch(var/exception/e)
		pers_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = pers_failures, "runtime_error" = pers_runtimes > 0, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		populate_material_list()
		build_research_tree()
		map = new /obj/map_metadata/nomads/barren/landing_party
		start_timers()
	catch(var/exception/e)
		pers_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		pers_run_checks()
