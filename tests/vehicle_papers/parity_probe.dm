// Modular vehicle Phase 0 GC/bug fixes and Phase 2 1:1 bulk-vs-modular parity
// probe: verifies hand-built, sheet-built, workshop, works, premade, hangar,
// submarine and codec-roundtripped vehicles share canonical invariants.
/world
	hub = ""
	hub_password = ""
	maxx = 80
	maxy = 80
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/parity_probe/New()
	return
/obj/map_metadata/parity_probe/is_node_done(faction, node_id)
	return TRUE
/mob/living/human/parity_probe/New()
	return

var/parity_failures = 0
var/parity_runtime_error = FALSE
/proc/parity_check(condition, label)
	if (!condition)
		parity_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	parity_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/parity_floor(x1, y1, x2, y2, turf_type = /turf/floor/dirt)
	for (var/x = x1, x <= x2, x++)
		for (var/y = y1, y <= y2, y++)
			locate(x, y, 1).ChangeTurf(turf_type)

/proc/parity_clear(x1, y1, x2, y2)
	for (var/x = x1, x <= x2, x++)
		for (var/y = y1, y <= y2, y++)
			var/turf/T = locate(x, y, 1)
			for (var/atom/movable/M in T)
				if (!istype(M, /obj/map_metadata))
					qdel(M)

/proc/parity_key_at(obj/structure/vehicleparts/axis/A, turf/T)
	for (var/obj/item/vehicle_key/K in T)
		if (K.vehicle_id == A.keyed_vehicle_id)
			return K
	return null

/proc/parity_checks()
	initialize_chemical_reagents()
	initialize_chemical_reactions()
	populate_material_list()
	if (!research_nodes.len)
		build_research_tree()
	map.ordinal_age = 8
	parity_floor(1, 1, 79, 79)

	// ---- 1. Phase 0 GC, inverted wall table, roof icon, carried dir ----
	parity_check(vehicle_walls["c_wall"][1] == "c_wall" && vehicle_walls["c_wall"][2] == TRUE && vehicle_walls["c_window"][1] == "c_window" && vehicle_walls["c_window"][2] == FALSE, "c_wall and c_window table entries are not inverted")

	var/obj/structure/vehicleparts/frame/unbroken = new(locate(5, 5, 1))
	var/frames_before = length(vehicle_frames)
	qdel(unbroken)
	parity_check(QDELETED(unbroken) && length(vehicle_frames) == frames_before - 1, "frame/Destroy destroys unbroken frames and always calls ..()")

	// Heavy-axis roof hatch icon is preserved after roof image creation.
	var/obj/structure/vehicleparts/axis/heavy/HA = new(locate(8, 8, 1))
	var/obj/structure/vehicleparts/frame/HF = new(locate(8, 8, 1))
	SET_LAZY_ON(HF, axis, HA)
	HA.components += HF
	var/obj/structure/bed/chair/drivers/HD = new(locate(8, 8, 1))
	HF.update_icon()
	parity_check(HF.roof && HF.roof.icon_state == "roof_steel_hatch_driver", "heavy-axis roof hatch driver icon is not overwritten ([HF.roof ? HF.roof.icon_state : "null"])")
	var/obj/structure/vehicleparts/movement/HM = new(locate(8, 8, 1))
	SET_LAZY_ON(HM, axis, HA)
	HA.wheels += HM
	var/obj/effect/pseudovehicle/HPV = new(locate(9, 8, 1))
	SET_LAZY_ON(HPV, link, HA)
	HA.components += HPV
	var/obj/structure/engine/internal/gasoline/HE = new(locate(8, 8, 1))
	SET_LAZY_ON(HA, engine, HE)
	SET_LAZY_ON(HE, key_axis, HA)
	qdel(HA)
	parity_check(QDELETED(HA) && isnull(HF.axis) && isnull(HM.axis) && isnull(HE.key_axis) && QDELETED(HPV), "axis/Destroy cleans up frame, wheel, engine and pseudovehicle back-references")
	qdel(HF)
	qdel(HD)
	qdel(HM)
	qdel(HE)

	// ---- 2. Workshop one-go car parity, realistic wall HP, skin-aware body parts ----
	var/obj/structure/car_workshop/W = new(locate(10, 10, 1))
	W.stock = list("steel" = 200, "glass" = 40, "cloth" = 40, "cable" = 40, "wheels" = 8)
	var/obj/structure/vehicleparts/axis/car = W.complete_assembly("ASNO Piccolino")
	parity_check(istype(car) && isturf(car.loc) && get_turf(car) == get_turf(car.corners[2]), "workshop Piccolino keeps canonical turf axis.loc")
	// ---- Phase 2b/3b: Unified C13ASM/2 Assembly Core, 6-Bus Graph, CoM & MFD v2 Providers ----
	parity_check(istype(car.core_assembly, /datum/assembly/civ13) && car.core_origin_tag == "workshop" && car.core_assembly.origin_tag == "workshop", "workshop Piccolino binds live /datum/assembly/civ13 with origin_tag=workshop")
	var/pic_asm_code = car.core_blueprint_code()
	var/list/pic_asm_errs = list()
	var/datum/assembly_blueprint/pic_asm_bp = assembly_codec_decode(pic_asm_code, pic_asm_errs)
	parity_check(istext(pic_asm_code) && copytext(pic_asm_code, 1, 9) == "C13ASM/2" && istype(pic_asm_bp) && !pic_asm_errs.len, "workshop Piccolino exports valid roundtrippable C13ASM/2 blueprint ([jointext(pic_asm_errs, ",")])")
	if (istype(pic_asm_bp))
		var/datum/assembly/civ13/pic_hand = civ13_assembly_instantiate(pic_asm_bp, locate(35, 35, 1), NORTH, list("origin_tag" = "hand"))
		parity_check(pic_hand && pic_hand.cells.len == car.core_assembly.cells.len && pic_hand.blueprint_digest == car.core_assembly.blueprint_digest, "1:1 parity: workshop Piccolino core_assembly matches C13ASM/2-decoded hand assembly (cells [pic_hand?.cells.len] vs [car.core_assembly.cells.len], digest [pic_hand?.blueprint_digest] vs [car.core_assembly.blueprint_digest])")
		qdel(pic_hand)
		qdel(pic_asm_bp)
	var/list/pic_bal = car.core_balance_metrics()
	parity_check(islist(pic_bal) && pic_bal["mass"] > 0 && isnum(pic_bal["turning_tip_factor"]) && isnum(pic_bal["aircraft_stall_margin"]) && isnum(pic_bal["ship_list_deg"]) && isnum(pic_bal["ship_drag_factor"]), "workshop Piccolino exposes dirty-cached mass & 3D CoM balance metrics (mass [pic_bal?["mass"]], tip [pic_bal?["turning_tip_factor"]])")
	var/list/pic_bus = car.core_bus_telemetry()
	parity_check(islist(pic_bus) && pic_bus["healthy"] && islist(pic_bus["buses"]) && islist(pic_bus["buses"][ASSEMBLY_BUS_FUEL]), "workshop Piccolino has healthy live physical bus telemetry")
	var/list/pic_mpages = car.core_mfd_pages(null)
	var/list/pic_diff = car.core_mfd_reading("BLUEPRINT_DIFF", null)
	parity_check(islist(pic_mpages) && ("BUS_NET" in pic_mpages) && ("BLUEPRINT_DIFF" in pic_mpages) && islist(pic_diff) && pic_diff["matches"], "workshop Piccolino exposes live BUS_NET and BLUEPRINT_DIFF MFD v2 providers (matches [pic_diff?["matches"]])")
	var/datum/assembly/civ13/pic_ca = car.core_assembly
	var/turf/pic_eng_turf = get_turf(car.engine)
	var/dmg_hits = car.core_apply_cell_damage(pic_eng_turf, 100, list(ASSEMBLY_BUS_FUEL))
	var/list/pic_bus_dmg = car.core_bus_telemetry()
	var/rep_hits = car.core_repair_cell_buses(pic_eng_turf)
	var/list/pic_bus_rep = car.core_bus_telemetry()
	parity_check(dmg_hits > 0 && !pic_bus_dmg["healthy"] && rep_hits > 0 && pic_bus_rep["healthy"], "localized cell bus damage degrades and repair restores Piccolino bus health (dmg [dmg_hits], rep [rep_hits])")
	parity_check(car.engine && car.engine.density && car.keyed_vehicle_id, "workshop Piccolino sets engine density and issues a key")
	var/rear_wheels_ok = car.wheels.len == 4
	for (var/obj/structure/vehicleparts/movement/MV in car.wheels)
		if (MV.ntype == "wheel" && MV.reversed)
			rear_wheels_ok = FALSE
	parity_check(rear_wheels_ok, "workshop car rear wheels have canonical reversed = FALSE")
	var/hp_ok = TRUE
	var/name_ok = TRUE
	var/plate_desc_ok = FALSE
	var/obj/structure/vehicleparts/frame/pic_cabin = null
	var/obj/structure/vehicleparts/frame/pic_rc = null
	for (var/obj/structure/vehicleparts/frame/F in car.components)
		if (F.name != car.name)
			name_ok = FALSE
		for (var/side in list("front", "back", "left", "right"))
			var/list/wl = F.wall_list(side)
			if (wl && wl[1] && wl[5] > 0 && wl[5] < 10)
				hp_ok = FALSE
		if (istype(F, /obj/structure/vehicleparts/frame/car/piccolino/lc))
			pic_cabin = F
		if (istype(F, /obj/structure/vehicleparts/frame/car/piccolino/rc))
			pic_rc = F
		for (var/obj/structure/vehicleparts/license_plate/LP in get_turf(F))
			if (findtext(LP.desc, LP.reg_number))
				plate_desc_ok = TRUE
	parity_check(hp_ok && name_ok && plate_desc_ok, "workshop Piccolino has realistic wall HP, synced frame names and license plate desc")

	// Carried non-vehicle cargo keeps its dir on straight moves.
	var/obj/structure/closet/crate/cargo_box = new(get_turf(pic_cabin))
	cargo_box.dir = EAST
	car.add_transporting(FALSE)
	car.do_move()
	parity_check(cargo_box.dir == EAST, "do_move preserves carried crate facing on straight move (got [cargo_box.dir])")
	qdel(cargo_box)

	// Bulk-built car supports 1:1 conversions & take_apart subject to real key checks.
	var/obj/item/vehicle_key/car_key = parity_key_at(car, get_turf(W))
	var/mob/living/human/parity_probe/owner = new(locate(9, 10, 1))
	var/mob/living/human/parity_probe/stranger = new(locate(9, 11, 1))
	car_key.forceMove(owner)
	parity_check(!car.hand_built && isnull(car.take_apart_refusal(owner)) && findtext(car.take_apart_refusal(stranger), "key"), "bulk-built keyed car allows owner take_apart and refuses keyless stranger")
	var/list/crows = car.conversion_rows()
	parity_check(crows.len == 2 && length(crows[1]["buttons"]) && length(crows[2]["buttons"]), "bulk-built car offers axis swap and gun mount fit in Inspect")
	car.non_dismantlable = TRUE
	parity_check(findtext(car.take_apart_refusal(owner), "cannot be taken apart") && findtext(car.turret_refusal(owner), "cannot be refitted"), "non_dismantlable guard blocks take_apart and refits")
	car.non_dismantlable = FALSE

	// Skin-aware body parts unbolt from premade car, bolt onto bare steel frame, and bolt back.
	parity_check(pic_cabin && ("left" in pic_cabin.removable_body_sides()) && ("front" in pic_cabin.removable_body_sides()), "premade Piccolino door and windshield are removable body parts")
	var/obj/item/vehicle_body_part/taken_door = pic_cabin.remove_body_part("left", locate(9, 10, 1))
	parity_check(istype(taken_door, /obj/item/vehicle_body_part/door/glazed) && taken_door.skin == "piccolino" && taken_door.wall[1] == "c_windoweddoor" && taken_door.wall[5] >= 35, "unbolted Piccolino door is a skinned glazed door with real HP ([taken_door?.name], hp [taken_door?.wall?[5]])")
	var/obj/structure/vehicleparts/frame/bare = new(locate(3, 3, 1))
	parity_check(bare.fit_body_part(taken_door, "left") && bare.w_left[1] == "c_windoweddoor", "skinned door bolts cleanly onto any open bare frame side")
	var/obj/item/vehicle_body_part/taken_back = bare.remove_body_part("left", locate(3, 3, 1))
	qdel(bare)
	qdel(taken_back)
	// Unbolt left and right windshields: cross-frame bolt falls back to c_windshield,
	// while bolting back onto the matching frame subtype restores the factory sprite.
	var/obj/item/vehicle_body_part/taken_ws = pic_cabin.remove_body_part("front", locate(9, 10, 1))
	var/obj/item/vehicle_body_part/right_ws = pic_rc.remove_body_part("front", locate(9, 10, 1))
	parity_check(istype(taken_ws, /obj/item/vehicle_body_part/glass/windshield) && taken_ws.source_frame_type == /obj/structure/vehicleparts/frame/car/piccolino/lc && pic_rc.fit_body_part(taken_ws, "front") && pic_rc.w_front[1] == "c_windshield" && pic_rc.hasoverlay != "vanwindshield2door_left", "left skinned windshield bolted onto right Piccolino frame falls back to c_windshield (got [pic_rc.w_front[1]])")
	var/obj/item/vehicle_body_part/cross_rm = pic_rc.remove_body_part("front", locate(9, 10, 1))
	qdel(cross_rm)
	parity_check(pic_rc.fit_body_part(right_ws, "front") && pic_rc.w_front[1] == "vanwindshield2door_rightU", "right skinned windshield restores factory wall state on its matching right frame")
	parity_check(taken_ws.skin == "piccolino" && pic_cabin.fit_body_part(taken_ws, "front") && pic_cabin.w_front[1] == "vanwindshield2door_leftU", "left skinned windshield restores factory wall state when bolted back to its matching left frame")
	qdel(taken_ws)
	qdel(right_ws)
	// Refit fresh glazed door so Piccolino is whole again for survey/C13CAR checks.
	var/obj/item/vehicle_body_part/door/glazed/rebuilt_door = new(locate(9, 10, 1))
	pic_cabin.fit_body_part(rebuilt_door, "left")
	qdel(rebuilt_door)

	// ---- 3. Engine subtype survey, zero false-positive repair outlines & C13CAR body/skin ----
	var/datum/vehicle_draught/pic_sheet = vehicle_draught_survey(car)
	parity_check(istype(pic_sheet) && pic_sheet.engine == "ethanol" && pic_sheet.cc == 2800 && pic_sheet.body_skin == "piccolino" && length(pic_sheet.edges) > 0, "Piccolino surveys with ethanol 2800cc engine, skin and body edges ([pic_sheet?.engine], [pic_sheet?.cc], [pic_sheet?.body_skin])")
	var/pic_code = pic_sheet.to_code()
	var/datum/vehicle_draught/pic_back = vehicle_draught_from_code(pic_code)
	parity_check(pic_back && pic_back.to_code() == pic_code && pic_back.body_skin == "piccolino" && length(pic_back.edges) == length(pic_sheet.edges), "8-field C13CAR code with skin and edges roundtrips losslessly")
	// Legacy 7-field C13CAR/1 still parses identically.
	var/datum/vehicle_draught/plain_car = vehicle_draught_examples()[1]
	var/plain_code = plain_car.to_code()
	parity_check(splittext(plain_code, "/").len == 9 && vehicle_draught_from_code(plain_code), "legacy 7-field C13CAR/1 code remains 100% compatible")
	qdel(pic_sheet)
	qdel(pic_back)
	qdel(plain_car)

	// Codec roundtrip of non-hand-built workshop car preserves turf axis.loc!
	var/datum/extraction_vehicle_codec/codec = new
	codec.ignore_ground = TRUE
	var/list/car_rec = codec.encode(car)
	parity_check(islist(car_rec) && !("walls" in car_rec["nodes"][2]), "new codec records omit retired wall_data blocks")
	var/obj/structure/vehicleparts/axis/car_clone = codec.decode(car_rec, locate(25, 12, 1))
	parity_check(istype(car_clone) && isturf(car_clone.loc) && !car_clone.hand_built, "decoded non-hand-built car keeps canonical turf axis.loc for free steering")
	// Legacy payload with old "walls" block still validates cleanly.
	var/list/legacy_rec = json_decode(json_encode(car_rec))
	var/list/legacy_wall = list("wall_type" = "", "icon_state" = "", "opacity" = 0, "density" = 0, "armor" = 0, "max_health" = 40, "current_health" = 40, "can_open" = 0, "is_open" = 0)
	for (var/list/N in legacy_rec["nodes"])
		if (ispath(text2path(N["type"]), /obj/structure/vehicleparts/frame))
			N["walls"] = list("front" = legacy_wall.Copy(), "back" = legacy_wall.Copy(), "left" = legacy_wall.Copy(), "right" = legacy_wall.Copy())
	parity_check(codec.validate(legacy_rec), "legacy saved payload with wall_data keys still validates cleanly")
	car_clone.destroy_assembled_vehicle()
	car.destroy_assembled_vehicle()
	parity_check(QDELETED(pic_ca), "destroy_assembled_vehicle frees core_assembly without leaking")
	qdel(car_key)
	qdel(owner)
	qdel(stranger)

	// Diesel workshop vehicle (SMC Wyoming): zero red engine fault in repair outlines!
	parity_clear(11, 11, 16, 16)
	W.stock = list("steel" = 200, "glass" = 40, "cloth" = 40, "cable" = 40, "wheels" = 8)
	var/obj/structure/vehicleparts/axis/wyoming = W.complete_assembly("SMC Wyoming")
	parity_check(istype(wyoming), "workshop builds diesel SMC Wyoming")
	if (istype(wyoming))
		wyoming.remember_sheet()
		var/datum/vehicle_draught/wd = wyoming.clipped_sheet()
		var/list/wlacks = wyoming.sheet_lacks_by_turf()
		var/list/wtiles = wyoming.repair_outline_tiles()
		parity_check(wd && wd.engine == "diesel" && wd.cc == 8000 && islist(wlacks) && !wlacks.len && !wtiles.len, "brand-new diesel Wyoming surveys as diesel 8000cc with zero repair-outline faults ([wd?.engine], [wd?.cc], lacks [wlacks?.len], tiles [wtiles?.len])")
		qdel(wd)
		wyoming.destroy_assembled_vehicle()

	// ---- 4. Works breakdown case-insensitive lookup & expanded part whitelist ----
	parity_clear(11, 11, 16, 16)
	W.stock = list("steel" = 400, "glass" = 40, "cloth" = 40, "cable" = 40, "wheels" = 8)
	var/obj/structure/vehicleparts/axis/bus = W.complete_assembly("Covered double-decker bus")
	parity_check(istype(bus) && bus.name == "covered double-decker bus" && bus.covered_deck, "workshop builds covered double-decker bus")
	parity_check(istype(bus) && bus.core_origin_tag == "works" && istype(bus.core_assembly, /datum/assembly/civ13) && bus.core_assembly.cells.len >= 10, "works covered bus binds live Assembly Core with origin_tag=works (cells [bus?.core_assembly?.cells.len])")
	if (istype(bus))
		var/list/bcost = W.breakdown_cost(bus)
		parity_check(islist(bcost) && bcost["steel"] == 130 && bcost["glass"] == 22, "case-insensitive breakdown matches works model cost (steel [bcost?["steel"]], glass [bcost?["glass"]])")
		// 5-long bus + modern fittings + all 13 scalar/structured fields roundtrip through vehicle_codec!
		var/obj/structure/vehicleparts/frame/first_frame = locate(/obj/structure/vehicleparts/frame) in bus.components
		first_frame.sunroof = TRUE
		first_frame.plated = list("left")
		first_frame.wall_full = list("c_wall" = 50)
		var/datum/lock/pad = new
		pad.kind = LOCK_PADLOCK
		pad.family = "tumbler"
		pad.code = 12345
		pad.locked = TRUE
		pad.item_type = /obj/item/fitted_lock
		first_frame.wheel_lock = pad
		first_frame.vehicle_groups = list("doors|door")
		var/obj/structure/bed/chair/bus_seat = locate(/obj/structure/bed/chair) in range(5, bus)
		if (bus_seat)
			bus_seat.vehicle_buttons = list("doors")
		var/obj/structure/emergency_lights/el = new(get_turf(first_frame))
		SET_LAZY_ON(el, control, first_frame)
		SET_LAZY_ON(first_frame, lights, el)
		var/obj/structure/vehicle_lever_board/cam_drum/drum = new(get_turf(first_frame))
		drum.peg_step("doors", "on", 2)
		var/obj/structure/vehicle_lever_board/relay_panel/rpanel = new(get_turf(first_frame))
		rpanel.wire_relay("stopped", "doors", "on")
		new /obj/structure/vehicle_joint/hinge(get_turf(first_frame))
		bus.body_make = "bus"
		bus.speed_class = "car"
		bus.vehicle_sheet_code = "C13CAR/1/bus/car/gasoline/2000/2/3/1,1,s,W,E;2,1,s,W,T;1,2,s,-,D;2,2,s,-,-;1,3,s,W,-;2,3,s,W,-"
		var/list/bus_rec = codec.encode(bus)
		parity_check(islist(bus_rec), "5-long covered bus with stairs, lights, panels, joint and all fields encodes ([codec.last_error])")
		if (islist(bus_rec))
			var/obj/structure/vehicleparts/axis/bus_back = codec.decode(bus_rec, locate(40, 15, 1))
			parity_check(istype(bus_back) && isturf(bus_back.loc) && bus_back.covered_deck && bus_back.body_make == "bus" && bus_back.speed_class == "car" && bus_back.vehicle_sheet_code == bus.vehicle_sheet_code, "5-long bus decodes with turf loc and preserved axis fields")
			if (istype(bus_back))
				var/has_stairs = FALSE
				var/has_lights = FALSE
				var/has_drum = FALSE
				var/has_relay = FALSE
				var/has_joint = FALSE
				var/has_meta = FALSE
				var/has_upper = FALSE
				var/has_buttons = FALSE
				for (var/obj/structure/vehicleparts/frame/BF in bus_back.components)
					var/turf/BT = get_turf(BF)
					if (locate(/obj/structure/vehicle_stairs) in BT) has_stairs = TRUE
					if (locate(/obj/structure/emergency_lights) in BT) has_lights = TRUE
					var/obj/structure/vehicle_lever_board/cam_drum/BD = locate() in BT
					if (BD && length(BD.drum_steps) == 1) has_drum = TRUE
					var/obj/structure/vehicle_lever_board/relay_panel/BR = locate() in BT
					if (BR && length(BR.relay_rules) == 1) has_relay = TRUE
					if (locate(/obj/structure/vehicle_joint/hinge) in BT) has_joint = TRUE
					if (BF.upper_deck)
						has_upper = TRUE
					if (BF.sunroof && ("left" in BF.plated) && BF.wall_full?["c_wall"] == 50 && BF.wheel_lock && BF.wheel_lock.code == 12345 && ("doors|door" in BF.vehicle_groups))
						has_meta = TRUE
					for (var/obj/structure/bed/chair/BC in BT)
						if ("doors" in BC.vehicle_buttons) has_buttons = TRUE
				parity_check(has_stairs && has_lights && has_drum && has_relay && has_joint && has_meta && has_upper && has_buttons, "decoded 5-long bus preserves stairs, lights, cam_drum, relay_panel, hinge, plated, sunroof, upper_deck, wall_full, wheel_lock, vehicle_groups and vehicle_buttons")
				bus_back.destroy_assembled_vehicle()
		bus.destroy_assembled_vehicle()

	// Breakdown part whitelist includes all modern anchored parts.
	var/list/wl_types = list(/obj/structure/vehicle_stairs, /obj/structure/emergency_lights, /obj/structure/vehicle_lever_board, /obj/structure/vehicle_lever_board/cam_drum, /obj/structure/vehicle_lever_board/relay_panel, /obj/structure/vehicle_joint/hinge, /obj/structure/shellrack, /obj/structure/radio, /obj/structure/cannon/modern/tank)
	var/wl_all_ok = TRUE
	for (var/tp in wl_types)
		var/obj/O = new tp(locate(3, 5, 1))
		O.anchored = TRUE
		if (!vehicle_breakdown_axis_part(O))
			wl_all_ok = FALSE
		qdel(O)
	parity_check(wl_all_ok, "vehicle_breakdown_axis_part recognizes stairs, lights, lever boards, panels, joints, shellracks, radios and cannons")

	// Piece-by-piece walled/armoured sheet project costs equal sheet_costs(D),
	// and edges are applied only when paid edge pieces are fitted (no free bodywork exploit).
	var/datum/vehicle_draught/walled_sheet = vehicle_draught_from_rows("armoured van", "heavy", "diesel", 4000, list("sWE sWT", "s.D s.C", "sW. sW."))
	parity_check(walled_sheet.set_edges(1, 1, "f-a-") && walled_sheet.set_edges(1, 2, "s-x-") && walled_sheet.set_edges(2, 2, "g--d"), "heavy steel sheet accepts valid armoured, glazed, window and door edges")
	parity_check(walled_sheet.has_armour_edges() && ("mechanized_war" in vehicle_sheet_nodes(walled_sheet)), "armoured sheet edges require mechanized_war research even without turret or tracks")
	var/list/one_go_cost = W.sheet_costs(walled_sheet)
	var/datum/piece_plan/sheet/walled_plan = vehicle_sheet_project_plan(walled_sheet, walled_sheet.to_code())
	var/list/proj_cost = walled_plan.total_cost()
	var/cost_match = proj_cost.len == one_go_cost.len
	for (var/ck in one_go_cost)
		if (proj_cost[ck] != one_go_cost[ck])
			cost_match = FALSE
	parity_check(cost_match && proj_cost["steel"] == one_go_cost["steel"] && proj_cost["glass"] == one_go_cost["glass"], "piece-by-piece walled/armoured sheet total_cost matches sheet_costs ([json_encode(proj_cost)] vs [json_encode(one_go_cost)])")
	parity_clear(11, 11, 16, 16)
	W.sheet_project = walled_plan.code
	W.sheet_plan_cache = walled_plan
	// Place only the first frame piece: it must start bare (no wall until edge piece is paid).
	var/f1_idx = walled_plan.frame_index["1,1"]
	W.place_sheet_piece(f1_idx)
	var/turf/f1_turf = W.sheet_cell_turf(walled_plan, 1, 1)
	var/obj/structure/vehicleparts/frame/f1 = locate() in f1_turf
	parity_check(istype(f1) && !f1.w_front[1] && !f1.w_left[1], "piece-by-piece frame stands bare before bodywork/armour edge pieces are paid")
	for (var/ei in 1 to walled_plan.order.len)
		if (walled_plan.order[ei][1] == "edge" && walled_plan.order[ei][2] == 1 && walled_plan.order[ei][3] == 1)
			W.place_sheet_piece(ei)
	parity_check(f1.w_front[1] == "c_armoredfront" && f1.w_left[1] == "c_armoredwall", "paid edge pieces bolt armoured walls onto standing piece-project frame")
	W.end_sheet_project()
	parity_clear(11, 11, 16, 16)

	// Armour & plane bypass guards in C13CAR 8th segment and mutators.
	var/datum/vehicle_draught/car_chk = vehicle_draught_from_rows("car guard", "car", "gasoline", 2000, list("sWE sWT", "s.D s.C", "sW. sW."))
	parity_check(!car_chk.set_edges(1, 1, "a---") && !car_chk.set_edges(1, 1, "f---") && car_chk.set_edges(1, 1, "w-d-") && !("mechanized_war" in vehicle_sheet_nodes(car_chk)), "car axis rejects a/f armour edges while accepting plain walls/doors")
	var/datum/vehicle_draught/wood_hvy = vehicle_draught_from_rows("wood heavy", "heavy", "diesel", 4000, list("wWE wWT", "s.D s.C", "sW. sW."))
	parity_check(!wood_hvy.set_edges(1, 1, "a---") && !wood_hvy.set_edges(1, 1, "f---") && wood_hvy.set_edges(1, 2, "a-w-") && wood_hvy.set_frame(1, 2, "w"), "wood frame rejects armour edges on heavy axis")
	parity_check(wood_hvy.edges && wood_hvy.edges["1,2"] == "--w-", "switching a steel frame to wood strips armour edges while keeping plain walls ([wood_hvy.edges?["1,2"]])")
	var/datum/vehicle_draught/heavy_sw = vehicle_draught_from_rows("heavy switch", "heavy", "diesel", 4000, list("sWE sWT", "s.D s.C", "sW. sW."))
	heavy_sw.set_skin("bus")
	heavy_sw.set_edges(1, 1, "f-w-")
	heavy_sw.set_axis("car")
	parity_check(!heavy_sw.has_armour_edges() && heavy_sw.edges?["1,1"] == "--w-", "set_axis(car) strips armour edges from heavy sheet ([heavy_sw.edges?["1,1"]])")
	heavy_sw.set_axis("plane")
	parity_check(!heavy_sw.body_skin && !length(heavy_sw.edges) && !heavy_sw.set_skin("bus") && !heavy_sw.set_edges(1, 1, "w---"), "plane axis clears and rejects body_skin and edges")
	var/car_armour_code = "C13CAR/1/hacked/car/gasoline/2000/2/3/1,1,s,W,E;2,1,s,W,T;1,2,s,-,D;2,2,s,-,C;1,3,s,W,-;2,3,s,W,-/-;1,1,f-a-"
	var/wood_armour_code = "C13CAR/1/hacked/heavy/diesel/4000/2/3/1,1,w,W,E;2,1,w,W,T;1,2,w,-,D;2,2,w,-,C;1,3,w,W,-;2,3,w,W,-/-;1,1,a---"
	var/plane_edge_code = "C13CAR/1/hacked/plane/gasoline/3000/3/4/1,1,a,W,E;2,1,a,-,-;3,1,a,W,T;1,2,a,-,-;2,2,a,-,D;3,2,a,-,-;1,3,a,-,-;2,3,a,-,-;3,3,a,-,-;1,4,a,W,-;2,4,a,-,-;3,4,a,W,-/-;1,1,w---"
	var/plane_skin_code = "C13CAR/1/hacked/plane/gasoline/3000/3/4/1,1,a,W,E;2,1,a,-,-;3,1,a,W,T;1,2,a,-,-;2,2,a,-,D;3,2,a,-,-;1,3,a,-,-;2,3,a,-,-;3,3,a,-,-;1,4,a,W,-;2,4,a,-,-;3,4,a,W,-/piccolino"
	parity_check(!vehicle_draught_from_code(car_armour_code) && !vehicle_draught_from_code(wood_armour_code) && !vehicle_draught_from_code(plane_edge_code) && !vehicle_draught_from_code(plane_skin_code), "vehicle_draught_from_code rejects armour on car/wood and edges/skin on plane")
	qdel(car_chk)
	qdel(wood_hvy)
	qdel(heavy_sw)

	// ---- 5. Wood frame codec support & sheet-works parity ----
	parity_clear(11, 11, 16, 16)
	var/datum/vehicle_draught/wood_sheet = vehicle_draught_from_rows("wood wagon", "car", "gasoline", 2000, list("sWE sWT", "w.D w.C", "wW. wW."))
	wood_sheet.set_skin("plain")
	wood_sheet.set_edges(1, 2, "s-x-")
	W.stock = list("steel" = 300, "wood" = 50, "glass" = 40, "cloth" = 40, "cable" = 40, "wheels" = 8)
	var/obj/structure/vehicleparts/axis/wood_car = W.build_sheet_vehicle(wood_sheet)
	parity_check(istype(wood_car) && wood_car.vehicle_sheet_code == wood_sheet.to_code() && wood_car.body_make == "plain" && wood_car.keyed_vehicle_id, "build_sheet_vehicle sets vehicle_sheet_code, body_make, walls and key")
	parity_check(istype(wood_car) && wood_car.core_origin_tag == "sheet" && istype(wood_car.core_assembly, /datum/assembly/civ13), "sheet-built vehicle binds live Assembly Core with origin_tag=sheet")
	if (istype(wood_car))
		var/has_wood_wall = FALSE
		for (var/obj/structure/vehicleparts/frame/wood/WF in wood_car.components)
			if (WF.w_left[1] == "c_windoweddoor" && WF.w_front[1] == "c_windshield")
				has_wood_wall = TRUE
		parity_check(has_wood_wall, "sheet-built car applies drawn edges onto built wood frames")
		var/list/wrec = codec.encode(wood_car)
		parity_check(islist(wrec), "wooden-frame vehicle encodes through extraction vehicle codec ([codec.last_error])")
		if (islist(wrec))
			var/obj/structure/vehicleparts/axis/wback = codec.decode(wrec, locate(50, 15, 1))
			parity_check(istype(wback) && isturf(wback.loc) && (locate(/obj/structure/vehicleparts/frame/wood) in wback.components), "wooden-frame vehicle decodes cleanly with turf axis.loc")
			if (istype(wback))
				wback.destroy_assembled_vehicle()
		wood_car.destroy_assembled_vehicle()
	qdel(wood_sheet)

	// ---- 6. Autoassembler non-NORTH quadrant & canonical turf axis.loc ----
	// Place a 2x3 car facing SOUTH with axis at SE (front-left when facing SOUTH),
	// verifying pseudovehicle turning square uses actual bounds rather than NW assumption.
	var/obj/structure/vehicleparts/axis/car/aa_axis = new(locate(62, 60, 1))
	aa_axis.dir = SOUTH
	for (var/ax in list(61, 62))
		for (var/ay in list(60, 61, 62))
			var/obj/structure/vehicleparts/frame/af = new(locate(ax, ay, 1))
			af.dir = SOUTH
	var/obj/structure/engine/internal/gasoline/aa_eng = new(locate(62, 60, 1))
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank/aa_tank = new(locate(61, 60, 1))
	var/obj/structure/bed/chair/drivers/car/aa_drv = new(locate(62, 61, 1))
	aa_drv.dir = SOUTH
	for (var/list/wpos in list(list(61, 60), list(62, 60), list(61, 62), list(62, 62)))
		var/obj/structure/vehicleparts/movement/aw = new(locate(wpos[1], wpos[2], 1))
		aw.dir = SOUTH
	var/obj/effect/autoassembler/aa = new(locate(61, 61, 1))
	aa.rangef = 2
	sleep(16)
	parity_check(isturf(aa_axis.loc) && aa_axis.components.len == 9 && aa_axis.engine == aa_eng && aa_eng.density && aa_eng.fueltank == aa_tank && aa_axis.wheel == aa_drv.wheel, "autoassembler facing SOUTH keeps turf axis.loc, builds full 3x3 turning square (9 components, got [aa_axis.components.len]) and finalizes parts")
	parity_check(aa_axis.core_origin_tag == "premade" && istype(aa_axis.core_assembly, /datum/assembly/civ13) && aa_axis.core_bus_telemetry()["healthy"], "autoassembler premade binds healthy Assembly Core with origin_tag=premade")
	var/pv_in_bounds = TRUE
	var/pv_count = 0
	for (var/obj/effect/pseudovehicle/PV in aa_axis.components)
		pv_count++
		if (PV.x < 60 || PV.x > 62 || PV.y < 60 || PV.y > 62)
			pv_in_bounds = FALSE
	parity_check(pv_count == 3 && pv_in_bounds, "autoassembler SOUTH pseudovehicles cover the actual 3x3 turning square (count [pv_count], in_bounds [pv_in_bounds])")
	aa_axis.destroy_assembled_vehicle()

	// ---- 7. Hangar plane & pen submarine canonical turf axis.loc ----
	var/obj/structure/vehicleparts/axis/aircraft/plane = build_light_plane(locate(20, 40, 1))
	parity_check(istype(plane) && isturf(plane.loc), "hangar build_aircraft places axis on canonical turf")
	parity_check(istype(plane) && plane.core_origin_tag == "hangar" && plane.core_assembly?.domain == "aircraft", "hangar plane binds live Assembly Core with domain=aircraft and origin_tag=hangar")
	if (istype(plane))
		plane.destroy_assembled_vehicle()
	parity_floor(40, 40, 50, 50, /turf/floor/beach/water/deep)
	var/obj/structure/vehicleparts/axis/ship/submarine/sub = build_submarine(locate(41, 41, 1), /obj/structure/vehicleparts/axis/ship/submarine)
	parity_check(istype(sub) && isturf(sub.loc), "pen build_submarine places axis on canonical turf")
	parity_check(istype(sub) && sub.core_origin_tag == "submarine" && sub.core_assembly?.domain == "submarine", "pen submarine binds live Assembly Core with domain=submarine and origin_tag=submarine")
	if (istype(sub))
		sub.destroy_assembled_vehicle()
	qdel(W)

/proc/parity_run()
	try
		parity_checks()
	catch(var/exception/e)
		parity_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = parity_failures, "runtime_error" = parity_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/parity_probe
		parity_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		parity_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		parity_run()
