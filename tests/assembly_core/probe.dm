// Native DreamDaemon probe for Civ13 Assembly Core Runtime (docs/assembly-core-civ13.md).
// Exercises all 9 integration contracts on the pinned BYOND engine:
//   1. piece_projects.dm + core /datum/piece_plan reconciliation (slipway_design, piece_pay, spent)
//   2. C13ASM/2 codec & all 11 presets: preset -> instantiate -> survey == preset lossless parity
//   3. /obj/structure/assembly_line_bay bulk staged build == hand-built 1:1 parity
//   4. /obj/item/prefab_subassembly_kit (powerpack, body_kit, precast_wall_panel, turret_ring)
//      one-action install == hand-built identical modular parts + individual salvage
//   5. Arbitrary-polygon civ13_mobile_grid + dirty-cached 3D CoM balance physics + rigid move/turn
//   6. Physical bus Edmonds-Karp flow, battle-damage cell severing, fuel/coolant coupling & repair
//   7. C13HOUSE (/datum/house_plan) <-> C13ASM/2 <-> civ13_static staged piece_plan, load & diff
//   8. civ13_single_atom slot host adapter (modular furniture, modular computer, C13GUN/1 roundtrip)
//   9. Live MFD v2 providers (STATUS, BUSES, BUS_NET, BLUEPRINT_DIFF) & virtual blueprint preview

var/global/assembly_probe_checks = 0
var/global/assembly_probe_failures = 0
var/global/assembly_probe_runtime_errors = 0

/proc/assembly_probe_check(condition, label)
	assembly_probe_checks++
	if (!condition)
		assembly_probe_failures++
		world.log << "FAIL: [label]"
	else
		world.log << "PASS: [label]"

/world/Error(exception/E)
	assembly_probe_runtime_errors++
	world.log << "RUNTIME_ERROR: [E.name] ([E.file]:[E.line])"

/world/New()
	..()
	assembly_probe_run_all()
	var/list/summary = list(
		"checks" = assembly_probe_checks,
		"failures" = assembly_probe_failures,
		"runtime_error" = assembly_probe_runtime_errors,
		"byond_version" = world.byond_version,
		"byond_build" = world.byond_build,
	)
	world.log << "RESULT: [json_encode(summary)]"
	del(src)

/proc/assembly_probe_run_all()
	if (!islist(GLOB.all_observable_events))
		GLOB.all_observable_events = list()
	if (!GLOB.dir_set_event)
		GLOB.dir_set_event = new /decl/observ/dir_set
	if (!GLOB.moved_event)
		GLOB.moved_event = new /decl/observ/moved
	if (!GLOB.dir_set_event)
		GLOB.dir_set_event = new /decl/observ/dir_set
	// ---- 1. piece_projects.dm + core /datum/piece_plan compatibility ----
	var/datum/slipway_design/schooner/SCH = new
	assembly_probe_check(istype(SCH, /datum/piece_plan), "slipway_design inherits core /datum/piece_plan")
	assembly_probe_check(SCH.stages.len == 6, "slipway_design/schooner preserves 6 type-level stages")
	assembly_probe_check(SCH.total_pieces() == 16, "schooner total_pieces == 16")
	var/list/sch_cost = SCH.total_cost()
	assembly_probe_check(sch_cost["wood"] == 180 && sch_cost["cloth"] == 20 && sch_cost["rope"] == 4, "schooner total_cost intact")
	var/list/sch_paid = list("wood" = 4)
	var/list/sch_need = SCH.still_needed(0, sch_paid)
	assembly_probe_check(sch_need["wood"] == 6, "piece_plan still_needed deducts partial paid")
	var/list/sch_spent = SCH.spent(2, sch_paid)
	assembly_probe_check(sch_spent["wood"] == 24, "piece_plan spent accounts done + partial paid")
	var/sch_txt = SCH.progress_text(0, sch_paid)
	assembly_probe_check(findtext(sch_txt, "Building a sailing schooner:") == 1, "piece_plan progress_text keeps Civ13 phrasing")
	qdel(SCH)

	// ---- 2. All 11 C13ASM/2 presets: preset -> instantiate -> survey == preset ----
	var/list/presets = assembly_presets()
	var/list/expected_presets = list(
		"car_sedan", "truck_cargo", "bus_transit", "tank_medium",
		"plane_prop", "ship_patrol", "sub_coastal", "house_cottage",
		"furniture_armchair", "computer_minicomputer", "gun_service_rifle",
	)
	assembly_probe_check(presets.len == expected_presets.len, "preset registry has all 11 presets")
	var/all_roundtrip_ok = TRUE
	for (var/pid in expected_presets)
		var/raw = presets[pid]
		var/datum/assembly_blueprint/BP = assembly_codec_decode(raw)
		if (!BP || assembly_codec_encode(BP) != raw)
			all_roundtrip_ok = FALSE
			world.log << "PRESET_DECODE_MISMATCH: [pid]"
			if (BP)
				qdel(BP)
			continue
		var/datum/assembly/civ13/A = civ13_assembly_instantiate(BP)
		var/datum/assembly_blueprint/S = assembly_survey(A)
		if (!A || !S || S.encode() != raw || S.digest() != BP.digest())
			all_roundtrip_ok = FALSE
			world.log << "PRESET_ROUNDTRIP_MISMATCH: [pid]"
		if (S)
			qdel(S)
		if (A)
			qdel(A)
		qdel(BP)
	assembly_probe_check(all_roundtrip_ok, "all 11 C13ASM/2 presets roundtrip losslessly (preset -> instantiate -> survey == preset)")

	// Tampered C13ASM/2 checksum must be rejected cleanly.
	var/list/bad_errs = list()
	var/datum/assembly_blueprint/BAD = assembly_codec_decode("C13ASM/2:deadbeef:{\"v\":2,\"name\":\"Bad\",\"domain\":\"vehicle\",\"body\":\"mobile_grid\",\"cells\":[]}", bad_errs)
	assembly_probe_check(isnull(BAD) && bad_errs.len > 0, "C13ASM/2 rejects tampered MD5 checksum")

	// ---- 3. Assembly Line Bay bulk == hand 1:1 parity ----
	var/datum/assembly_blueprint/CAR_BP = assembly_preset("car_sedan")
	var/datum/assembly/civ13/HAND_CAR = civ13_assembly_instantiate(CAR_BP, null, NORTH, list("origin_tag" = "hand"))
	var/obj/structure/assembly_line_bay/BAY = new
	assembly_probe_check(BAY.load_preset("car_sedan"), "assembly_line_bay loads car_sedan preset")
	var/list/bay_need = BAY.required_remaining()
	assembly_probe_check(bay_need.len > 0, "assembly_line_bay computes non-empty material BOM")
	// Attempt without stock must refuse cleanly.
	assembly_probe_check(!BAY.advance_piece(), "assembly_line_bay refuses piece when stock is empty")
	for (var/mat in bay_need)
		BAY.load_material(mat, bay_need[mat])
	var/datum/assembly/civ13/LINE_CAR = BAY.run_cycle()
	assembly_probe_check(istype(LINE_CAR) && LINE_CAR.origin_tag == "assembly_line", "assembly_line_bay outputs genuine /datum/assembly/civ13")
	assembly_probe_check(BAY.built_count == 1 && !BAY.stock.len, "assembly_line_bay consumes exact BOM stock and increments built_count")
	var/datum/assembly_blueprint/HAND_SURV = assembly_survey(HAND_CAR)
	var/datum/assembly_blueprint/LINE_SURV = assembly_survey(LINE_CAR)
	assembly_probe_check(HAND_SURV.encode() == LINE_SURV.encode(), "assembly_line_bay output == hand-built survey (100% 1:1 parity)")
	assembly_probe_check(HAND_CAR.total_mass() == LINE_CAR.total_mass(), "assembly_line_bay output == hand-built mass")
	var/list/hcom = HAND_CAR.center_of_mass()
	var/list/lcom = LINE_CAR.center_of_mass()
	assembly_probe_check(hcom["lx"] == lcom["lx"] && hcom["ly"] == lcom["ly"] && hcom["storey"] == lcom["storey"], "assembly_line_bay output == hand-built 3D CoM")
	assembly_probe_check(json_encode(HAND_CAR.capabilities()) == json_encode(LINE_CAR.capabilities()), "assembly_line_bay output == hand-built capabilities")
	// A prefab kit set in the bay is bolted into the next product and consumed.
	var/datum/assembly_blueprint/KB_BP = assembly_blueprint_new("Bay Kit Chassis", "vehicle", ASSEMBLY_BODY_MOBILE_GRID)
	KB_BP.set_cell(0, 0, 0, "steel_frame", "steel", null, 40)
	var/obj/structure/assembly_line_bay/BAY3 = new
	var/obj/item/prefab_subassembly_kit/KP = new /obj/item/prefab_subassembly_kit/powerpack
	assembly_probe_check(KP.kit_kind == "powerpack" && islist(KP.cell_patches) && KP.cell_patches.len > 0, "craftable powerpack kit configures itself")
	assembly_probe_check(!BAY3.queue_kit(KP), "assembly_line_bay refuses a kit before a blueprint is loaded")
	assembly_probe_check(BAY3.load_blueprint(KB_BP), "assembly_line_bay loads a custom blueprint")
	assembly_probe_check(BAY3.queue_kit(KP) && KP.loc == BAY3 && BAY3.queued_kits.len == 1, "assembly_line_bay takes a prefab kit")
	var/list/kb_need = BAY3.required_remaining()
	for (var/kmat in kb_need)
		BAY3.load_material(kmat, kb_need[kmat])
	var/datum/assembly/civ13/KB_OUT = BAY3.run_cycle()
	assembly_probe_check(istype(KB_OUT) && BAY3.kits_installed == 1 && !BAY3.queued_kits.len && QDELETED(KP), "assembly_line_bay bolts the queued kit into the product and uses it up")
	assembly_probe_check(istype(KB_OUT) && KB_OUT.capability_total("horsepower") == 160, "kit parts from the bay count as real capabilities")
	if (KB_OUT)
		qdel(KB_OUT)
	qdel(BAY3)
	qdel(KB_BP)
	qdel(HAND_SURV)
	qdel(LINE_SURV)
	qdel(HAND_CAR)
	qdel(LINE_CAR)
	qdel(BAY)
	qdel(CAR_BP)

	// ---- 4. Prefab Sub-Assembly Kits install == hand-built + individual salvage ----
	var/datum/assembly_blueprint/BARE_BP = assembly_blueprint_new("Kit Chassis", "vehicle", ASSEMBLY_BODY_MOBILE_GRID)
	BARE_BP.set_cell(0, 0, 0, "steel_frame", "steel", null, 40)
	BARE_BP.set_cell(1, 0, 0, "steel_frame", "steel", null, 40)
	var/datum/assembly/civ13/KIT_ASM = civ13_assembly_instantiate(BARE_BP)
	var/obj/item/prefab_subassembly_kit/PP = prefab_subassembly_kit_create("powerpack")
	var/obj/item/prefab_subassembly_kit/BK = prefab_subassembly_kit_create("body_kit", null, "racing_red")
	var/obj/item/prefab_subassembly_kit/WP = prefab_subassembly_kit_create("precast_wall_panel")
	var/obj/item/prefab_subassembly_kit/TR = prefab_subassembly_kit_create("turret_ring")
	assembly_probe_check(PP.install_into(KIT_ASM, 0, 0, 0), "prefab powerpack kit installs cleanly")
	assembly_probe_check(BK.install_into(KIT_ASM, 0, 0, 0), "prefab body_kit installs cleanly")
	assembly_probe_check(WP.install_into(KIT_ASM, 1, 0, 0), "prefab precast_wall_panel installs cleanly")
	assembly_probe_check(TR.install_into(KIT_ASM, 1, 0, 0), "prefab turret_ring installs cleanly")
	assembly_probe_check(KIT_ASM.capability_total("horsepower") == 160 && KIT_ASM.capability_total("firepower") == 75, "prefab kits grant real modular slot capabilities")
	// Salvage just the radiator from the powerpack cell (zero monolithic lock-in).
	var/datum/salvaged = assembly_salvage_slot_part(KIT_ASM, 0, 0, 0, "cooling", "radiator")
	assembly_probe_check(istype(salvaged) && KIT_ASM.capability_total("cooling") == 0 && KIT_ASM.capability_total("horsepower") == 160, "individual part salvage works after prefab kit install")
	if (salvaged)
		qdel(salvaged)
	qdel(PP)
	qdel(BK)
	qdel(WP)
	qdel(TR)
	qdel(KIT_ASM)
	qdel(BARE_BP)

	// ---- 5. Arbitrary-polygon civ13_mobile_grid + dirty-cached 3D CoM balance physics ----
	var/datum/assembly_blueprint/PLANE_BP = assembly_preset("plane_prop")
	var/datum/assembly/civ13/PLANE = civ13_assembly_instantiate(PLANE_BP)
	var/datum/assembly_body/civ13_mobile_grid/PMB = PLANE.body
	assembly_probe_check(istype(PMB), "plane_prop uses /datum/assembly_body/civ13_mobile_grid")
	var/list/pgeo = PMB.polygon_bounds()
	assembly_probe_check(!pgeo["is_rectangular"] && pgeo["cell_count"] == 7, "plane_prop is a non-rectangular 7-cell T polygon")
	var/list/bal0 = PMB.balance_metrics()
	var/recomp_before = PLANE.stats_recomputes
	PMB.balance_metrics()
	assembly_probe_check(PLANE.stats_recomputes == recomp_before, "balance_metrics uses dirty-cached mass & CoM (0 redundant recomputes)")
	// Load heavy off-center ballast on starboard wing tip (2, 1, 0) & elevated storey 1.
	PLANE.set_extra_mass("cargo_ballast", 250, 2, 1, 1)
	var/list/bal1 = PMB.balance_metrics()
	assembly_probe_check(PLANE.stats_recomputes == recomp_before + 1, "extra mass mutation triggers single dirty recompute")
	assembly_probe_check(bal1["turning_tip_factor"] > bal0["turning_tip_factor"], "off-center/high mass increases turning_tip_factor")
	assembly_probe_check(bal1["aircraft_stall_margin"] < bal0["aircraft_stall_margin"], "off-center mass reduces aircraft_stall_margin")
	assembly_probe_check(bal1["ship_list_deg"] > bal0["ship_list_deg"] && bal1["ship_drag_factor"] > bal0["ship_drag_factor"], "lateral mass increases ship_list_deg and ship_drag_factor")
	// Test world binding, rigid move_to, turn_to, and rider rotation on map turfs.
	if (world.maxx < 20)
		world.maxx = 20
	if (world.maxy < 20)
		world.maxy = 20
	if (world.maxz < 1)
		world.maxz = 1
	var/turf/T0 = locate(10, 10, 1)
	var/turf/T1 = locate(11, 10, 1)
	var/turf/TWing = locate(13, 11, 1)
	assembly_probe_check(isturf(T0) && isturf(T1) && isturf(TWing), "probe world turfs available for mobile_grid movement test")
	PLANE.bind_world_origin(T0, NORTH, TRUE)
	assembly_probe_check(PMB.move_to(T1, NORTH) && PLANE.origin == T1 && PMB.moves_completed == 1, "mobile_grid rigid move_to translates arbitrary polygon")
	// Place rider on starboard wing tip (local 2, 1 -> world 13, 11 when origin is 11, 10 facing NORTH) and rotate EAST -> local (2, 1) rotates to (1, -2) -> world (12, 8).
	var/mob/living/RIDER = new(TWing)
	PMB.add_rider(RIDER)
	assembly_probe_check(PMB.turn_to(EAST) && PLANE.dir == EAST && PMB.last_swing_time > 0, "mobile_grid turn_to rotates arbitrary polygon and computes turn_swing_time")
	assembly_probe_check(RIDER.x == 12 && RIDER.y == 8, "mobile_grid turn_to rotates carried rider around pivot")
	// Also test combined move + turn: move to (12, 11) facing SOUTH -> local (2, 1) rotates to (-2, -1) -> world (10, 10).
	assembly_probe_check(PMB.move_to(locate(12, 11, 1), SOUTH) && RIDER.x == 10 && RIDER.y == 10, "mobile_grid combined move_to + turn rotates and translates carried rider")
	// Test world-bound civ13 assembly mfd_usable() guards.
	var/mob/living/NEAR_U = new(locate(12, 11, 1))
	var/mob/living/FAR_U = new(locate(1, 1, 1))
	assembly_probe_check(PLANE.mfd_usable(RIDER), "world-bound assembly mfd_usable allows conscious rider")
	assembly_probe_check(PLANE.mfd_usable(NEAR_U), "world-bound assembly mfd_usable allows conscious nearby user")
	assembly_probe_check(!PLANE.mfd_usable(FAR_U), "world-bound assembly mfd_usable blocks out-of-range user")
	// Test bay mfd_order() controls and hopper refund on qdel/Destroy().
	var/turf/TBAY = locate(15, 15, 1)
	var/obj/structure/assembly_line_bay/BAY2 = new(TBAY)
	var/mob/living/BAY_USER = new(TBAY)
	BAY2.load_material("steel", 7)
	assembly_probe_check(BAY2.stock_amount("steel") == 7, "assembly_line_bay hopper holds loaded steel")
	assembly_probe_check(BAY2.mfd_order("ASSEMBLY_LINE", "load_preset", "car_sedan", BAY_USER) == "Blueprint loaded.", "bay mfd_order load_preset succeeds")
	assembly_probe_check(BAY2.mfd_order("ASSEMBLY_LINE", "load_preset", "car_sedan", FAR_U) == "Nothing answers.", "bay mfd_order rejects out-of-range user")
	assembly_probe_check(BAY2.mfd_order("ASSEMBLY_LINE", "bad_order", null, BAY_USER) == "Nothing answers.", "bay mfd_order rejects unknown order")
	// Partial build progress refunds into stock on clear_job() and drops onto the floor on Destroy().
	var/datum/assembly_blueprint/PB_BP = assembly_blueprint_new("Partial Chassis", "vehicle", ASSEMBLY_BODY_MOBILE_GRID)
	PB_BP.set_cell(0, 0, 0, "steel_frame", "steel", null, 40)
	PB_BP.set_cell(1, 0, 0, "steel_frame", "steel", null, 40)
	BAY2.load_blueprint(PB_BP)
	var/list/pb_total = BAY2.required_remaining()
	var/pb_steel_need = pb_total["steel"] || 0
	if (pb_steel_need > 0)
		BAY2.load_material("steel", pb_steel_need)
	var/steel_before_adv = BAY2.stock_amount("steel")
	assembly_probe_check(BAY2.advance_piece(BAY_USER) && BAY2.pieces_done == 1, "bay advances one piece from hopper stock")
	BAY2.clear_job()
	assembly_probe_check(BAY2.stock_amount("steel") == steel_before_adv, "bay clear_job refunds partial build materials into stock")
	// Verify mfd_order("run_cycle") spawns real /obj/structure/assembly_cell_proxy atoms on the output turf.
	var/turf/TOUT = get_step(BAY2, BAY2.output_dir)
	BAY2.load_blueprint(PB_BP)
	var/list/rc_need = BAY2.required_remaining()
	for (var/rmat in rc_need)
		BAY2.load_material(rmat, rc_need[rmat])
	var/rc_msg = BAY2.mfd_order("ASSEMBLY_LINE", "run_cycle", null, BAY_USER)
	var/spawned_proxies = 0
	for (var/obj/structure/assembly_cell_proxy/ACP in TOUT)
		spawned_proxies++
	assembly_probe_check(findtext(rc_msg, "Built ") == 1 && spawned_proxies > 0, "bay mfd_order run_cycle spawns world cell proxies on output turf")
	// Verify Destroy() drops both hopper stock and any newly spent partial progress onto TBAY.
	BAY2.load_blueprint(PB_BP)
	var/list/dest_need = BAY2.required_remaining()
	for (var/dmat in dest_need)
		BAY2.load_material(dmat, dest_need[dmat])
	var/expected_steel = BAY2.stock_amount("steel")
	BAY2.advance_piece(BAY_USER)
	qdel(BAY2)
	var/refunded_steel = 0
	for (var/obj/item/stack/material/steel/SS in TBAY)
		refunded_steel += SS.amount
	assembly_probe_check(refunded_steel == expected_steel, "assembly_line_bay drops hopper and partial-piece stock when destroyed")
	qdel(PB_BP)
	qdel(BAY_USER)
	NEAR_U.stat = UNCONSCIOUS
	assembly_probe_check(!PLANE.mfd_usable(NEAR_U), "world-bound assembly mfd_usable blocks unconscious user")
	// Test assembly_line_bay mfd_usable() guards on world turf.
	var/obj/structure/assembly_line_bay/WBAY = new(locate(12, 11, 1))
	NEAR_U.stat = CONSCIOUS
	assembly_probe_check(WBAY.mfd_usable(NEAR_U), "assembly_line_bay mfd_usable allows conscious adjacent user")
	assembly_probe_check(!WBAY.mfd_usable(FAR_U), "assembly_line_bay mfd_usable blocks out-of-range user")
	NEAR_U.stat = UNCONSCIOUS
	assembly_probe_check(!WBAY.mfd_usable(NEAR_U), "assembly_line_bay mfd_usable blocks unconscious user")
	qdel(WBAY)
	qdel(NEAR_U)
	qdel(FAR_U)
	qdel(RIDER)
	qdel(PLANE)
	qdel(PLANE_BP)

	// ---- 6. Physical Bus Runtime: Edmonds-Karp flow, cell severing, fuel/coolant coupling & repair ----
	var/datum/assembly_blueprint/TANK_BP = assembly_preset("tank_medium")
	var/datum/assembly/civ13/TANK = civ13_assembly_instantiate(TANK_BP)
	var/list/dt0 = TANK.bus_runtime.drivetrain_summary()
	assembly_probe_check(dt0["delivered"] == 300 && dt0["effective_torque"] == 300 && !dt0["overheating"], "healthy tank delivers full 300 torque with 1.0 fuel ratio and no overheat")
	var/list/sig0 = TANK.bus_runtime.dispatch_signal("driver", "fire_main_gun")
	assembly_probe_check(("turret" in sig0) && ("diesel" in sig0), "signal bus dispatches driver command to turret and diesel")
	// Battle damage to cell 0,0,0 (fuel tank cell) -> fuel starved -> effective torque drops to 0!
	var/hits = TANK.bus_runtime.apply_cell_damage("0,0,0", 100, list(ASSEMBLY_BUS_FUEL))
	var/list/dt1 = TANK.bus_runtime.drivetrain_summary()
	assembly_probe_check(hits > 0 && dt1["fuel_ratio"] == 0 && dt1["effective_torque"] == 0, "severing fuel cell drops effective_torque to 0 via fuel coupling")
	assembly_probe_check("fuel_starved" in TANK.faults(), "fuel starvation surfaces in assembly faults()")
	// Battle damage to cell 1,1,0 severs torque conduit to left track & signal to turret.
	TANK.bus_runtime.apply_cell_damage("1,1,0", 100)
	var/list/dt2 = TANK.bus_runtime.drivetrain_summary()
	assembly_probe_check(dt2["delivered"] == 150, "severing cell 1,1,0 cuts left track torque conduit (300 -> 150)")
	// Repair both damaged cells -> restores full 300 effective torque!
	TANK.bus_runtime.repair_cell_buses("0,0,0")
	TANK.bus_runtime.repair_cell_buses("1,1,0")
	var/list/dt3 = TANK.bus_runtime.drivetrain_summary()
	assembly_probe_check(dt3["delivered"] == 300 && dt3["effective_torque"] == 300 && !TANK.faults().len, "repair_cell_buses restores 100% torque and clears all bus faults")
	qdel(TANK)
	qdel(TANK_BP)

	// ---- 7. C13HOUSE <-> C13ASM/2 <-> civ13_static staged piece_plan, load check & diff ----
	var/datum/house_plan/HP = new
	HP.name = "Stone Watchhouse"
	HP.set_cell(1, 2, 2, "w", "W", "t", null)
	HP.set_cell(1, 3, 2, "w", "d", "t", null)
	HP.set_cell(2, 2, 2, "w", "w", "t", null)
	var/orig_hcode = HP.to_code()
	var/datum/assembly_blueprint/HBP = assembly_blueprint_from_house_plan(HP)
	var/datum/house_plan/HP2 = house_plan_from_assembly_blueprint(HBP)
	assembly_probe_check(istype(HBP) && istype(HP2) && HP2.to_code() == orig_hcode, "C13HOUSE -> C13ASM/2 -> C13HOUSE roundtrip preserves exact house code")
	var/datum/assembly/civ13/HOUSE = civ13_assembly_instantiate(HBP)
	var/datum/assembly_body/civ13_static/STB = HOUSE.body
	var/datum/piece_plan/HPLAN = STB.compile_contractor_piece_plan()
	assembly_probe_check(istype(HPLAN) && HPLAN.total_pieces() > 0, "civ13_static compiles staged contractor /datum/piece_plan")
	var/list/lrep0 = STB.structural_load_report()
	assembly_probe_check(lrep0["supported"], "supported 2-storey house passes structural_load_report()")
	// Add unsupported upper-storey overhang at (4, 2, 1) and remove an edge to test load + diff!
	HOUSE.add_cell(4, 2, 1, "wood_floor", "planks", null, 30)
	var/list/lrep1 = STB.structural_load_report()
	assembly_probe_check(!lrep1["supported"] && ("4,2,1" in lrep1["unsupported_cells"]), "structural_load_report catches unsupported upper-storey overhang")
	var/list/outlines = STB.repair_outlines()
	assembly_probe_check(outlines.len > 0, "civ13_static repair_outlines detects live drift against blueprint")
	qdel(HPLAN)
	qdel(HOUSE)
	qdel(HBP)
	qdel(HP2)
	qdel(HP)

	// ---- 7b. Cross-domain: staged house costs, one survey code, repair outlines ----
	var/datum/house_plan/XA = new
	XA.name = "Stone Watchhouse"
	XA.set_cell(1, 2, 2, "w", "S", "w", null)
	XA.set_cell(1, 3, 2, "w", "D", "w", null)
	var/datum/house_plan/XB = new
	XB.name = "Stone Watchhouse"
	XB.set_cell(1, 3, 2, "w", "D", "w", null)
	XB.set_cell(1, 2, 2, "w", "S", "w", null)
	var/xcode = XA.survey_code()
	assembly_probe_check(istext(xcode) && XA.to_code() == XB.to_code() && xcode == XB.survey_code(), "house plans built up in any order give one C13HOUSE code and one survey code")
	var/datum/piece_plan/XPLAN = XA.staged_piece_plan()
	var/list/xcost = XPLAN ? XPLAN.total_cost() : list()
	var/list/xmat = XA.materials()
	var/xcost_ok = xcost.len && xcost.len == xmat.len
	for (var/xm in xmat)
		if (xcost[xm] != xmat[xm])
			xcost_ok = FALSE
	assembly_probe_check(xcost_ok, "staged house piece_plan costs match house_plan materials() exactly")
	var/datum/house_plan/XC = new
	XC.name = "Stone Watchhouse"
	XC.set_cell(1, 2, 2, "w", "S", "w", null)
	assembly_probe_check(!house_plan_repair_outlines(XA, XB).len && house_plan_repair_outlines(XC, XA).len > 0, "house_plan_repair_outlines is empty for identical plans and lists the missing door cell")
	var/datum/house_plan/XS = house_plan_storey_slice(XA, 1)
	assembly_probe_check(istype(XS) && XS.to_code() == XA.to_code(), "house_plan_storey_slice keeps a single-storey plan unchanged")
	qdel(XS)
	qdel(XC)
	qdel(XPLAN)
	qdel(XB)
	qdel(XA)

	// ---- 8. civ13_single_atom adapter (furniture, modular computer, C13GUN/1) ----
	var/obj/structure/bed/CHAIR = new
	CHAIR.name = "Oak Armchair"
	CHAIR.modular_furniture_shape = "Chair"
	CHAIR.furniture_finish = "Walnut"
	CHAIR.furniture_upholstery_a = furniture_upholstery_record("cloth", "red")
	CHAIR.furniture_upholstery_b = furniture_upholstery_record("leather")
	var/datum/assembly/civ13/FURN_ASM = assembly_from_modular_furniture(CHAIR)
	assembly_probe_check(istype(FURN_ASM) && FURN_ASM.domain == "furniture" && FURN_ASM.capability_total("comfort") == 2, "assembly_from_modular_furniture adapts chair upholstery into slot_host")
	var/datum/assembly_blueprint/FBP = assembly_survey(FURN_ASM)
	var/datum/assembly_blueprint/FBP2 = assembly_codec_decode(assembly_codec_encode(FBP))
	var/datum/assembly/civ13/FURN2 = civ13_assembly_instantiate(FBP2)
	var/obj/structure/bed/CHAIR2 = new
	modular_furniture_apply_state(CHAIR2, assembly_furniture_state(FURN2))
	assembly_probe_check(CHAIR2.modular_furniture_shape == CHAIR.modular_furniture_shape && CHAIR2.furniture_finish == CHAIR.furniture_finish && CHAIR2.furniture_upholstery_a == CHAIR.furniture_upholstery_a && CHAIR2.furniture_upholstery_b == CHAIR.furniture_upholstery_b, "furniture state survives survey, C13ASM/2 codec and apply byte-for-byte")
	qdel(CHAIR2)
	qdel(FURN2)
	qdel(FBP2)
	qdel(FBP)
	qdel(FURN_ASM)
	qdel(CHAIR)

	var/obj/structure/modular_computer/MC = new
	var/datum/assembly/civ13/COMP_ASM = assembly_from_modular_computer(MC)
	assembly_probe_check(istype(COMP_ASM) && COMP_ASM.domain == "computer" && COMP_ASM.get_cell(0, 0, 0).slot_host.slot_capacity(COMPUTER_SLOT_CPU) == 1, "assembly_from_modular_computer adapts chassis slots and power bus")
	qdel(COMP_ASM)
	qdel(MC)

	var/obj/structure/modular_computer/MC2 = new
	new /obj/item/computer_module/processor/microprocessor(MC2)
	var/datum/assembly/civ13/COMP2 = assembly_from_modular_computer(MC2)
	var/list/man_live = modular_computer_manifest(MC2)
	var/datum/assembly_blueprint/CBP = assembly_survey(COMP2)
	var/datum/assembly_blueprint/CBP2 = assembly_codec_decode(assembly_codec_encode(CBP))
	var/datum/assembly/civ13/COMP3 = civ13_assembly_instantiate(CBP2)
	assembly_probe_check(man_live.len == 1 && jointext(man_live, "\n") == jointext(assembly_computer_manifest(COMP3), "\n"), "computer module manifest survives survey and C13ASM/2 codec unchanged")
	qdel(COMP3)
	qdel(CBP2)
	qdel(CBP)
	qdel(COMP2)
	qdel(MC2)

	var/gun_code = "C13GUN/1/Field_Carbine/wood_stock/bolt_receiver/internal_mag/rifled_barrel/7.62mm/rifle_wood"
	var/datum/assembly/civ13/GUN_ASM = assembly_from_gun_code(gun_code)
	var/gun_code2 = gun_code_from_assembly(GUN_ASM)
	assembly_probe_check(istype(GUN_ASM) && gun_code2 == gun_code, "C13GUN/1 -> assembly -> C13GUN/1 roundtrips losslessly")
	var/datum/assembly_blueprint/GBP = assembly_survey(GUN_ASM)
	var/datum/assembly_blueprint/GBP2 = assembly_codec_decode(assembly_codec_encode(GBP))
	var/datum/assembly/civ13/GUN2 = civ13_assembly_instantiate(GBP2)
	assembly_probe_check(gun_code_from_assembly(GUN2) == gun_code, "C13GUN/1 survives survey and C13ASM/2 codec byte-for-byte")
	qdel(GUN2)
	qdel(GBP2)
	qdel(GBP)
	qdel(GUN_ASM)

	// ---- 9. Live MFD v2 providers & Virtual Blueprint Preview adapter ----
	var/datum/assembly_blueprint/MFD_BP = assembly_preset("tank_medium")
	var/datum/assembly/civ13/LIVE_TANK = civ13_assembly_instantiate(MFD_BP)
	var/list/live_pages = LIVE_TANK.mfd_pages(null)
	assembly_probe_check(("STATUS" in live_pages) && ("BUSES" in live_pages) && ("BUS_NET" in live_pages) && ("BLUEPRINT_DIFF" in live_pages), "live assembly composes STATUS, BUSES, BUS_NET, and BLUEPRINT_DIFF MFD pages")
	var/list/bus_read = LIVE_TANK.mfd_reading("BUS_NET", null, null)
	assembly_probe_check(bus_read["healthy"] && bus_read["drivetrain"]["effective_torque"] == 300, "assembly_buses MFD provider reports healthy live drivetrain telemetry")
	var/list/diff_read0 = LIVE_TANK.mfd_reading("BLUEPRINT_DIFF", null, null)
	assembly_probe_check(diff_read0["matches"] && diff_read0["repair_count"] == 0, "assembly_diff MFD provider reports 0 diffs on pristine assembly")
	LIVE_TANK.get_cell(1, 2, 0).clear_edge("N")
	var/list/diff_read1 = LIVE_TANK.mfd_reading("BLUEPRINT_DIFF", null, null)
	assembly_probe_check(!diff_read1["matches"] && diff_read1["repair_count"] > 0, "assembly_diff MFD provider detects removed glacis armour edge live")
	assembly_probe_check(LIVE_TANK.buses_provider.provider_order(LIVE_TANK, "BUS_NET", "unknown_cmd", "x", null, null) == "Nothing answers.", "assembly_buses provider_order rejects unknown order with refusal text")
	assembly_probe_check(LIVE_TANK.buses_provider.provider_order(LIVE_TANK, "STATUS", "dispatch_signal", "driver", null, null) == "Nothing answers.", "assembly_buses provider_order rejects wrong page with refusal text")

	// Virtual blueprint preview adapter runs the exact same providers without spawning world atoms.
	var/datum/assembly_blueprint_preview/PREV = new(MFD_BP, null, /datum/assembly/civ13)
	var/list/prev_pages = PREV.mfd_pages(null)
	assembly_probe_check(("STATUS" in prev_pages) && ("BUS_NET" in prev_pages) && ("BLUEPRINT_DIFF" in prev_pages), "virtual blueprint preview exposes identical MFD pages")
	var/list/prev_bus = PREV.mfd_reading("BUS_NET", null, null)
	assembly_probe_check(prev_bus["preview"] && prev_bus["drivetrain"]["effective_torque"] == 300, "virtual blueprint preview matches live BUS_NET schema with preview=TRUE")
	assembly_probe_check(PREV.mfd_order("BUS_NET", "dispatch_signal", "driver", null, null) == "Blueprint preview is read-only.", "virtual blueprint preview enforces read-only mfd_order")
	qdel(PREV)
	qdel(LIVE_TANK)
	qdel(MFD_BP)
