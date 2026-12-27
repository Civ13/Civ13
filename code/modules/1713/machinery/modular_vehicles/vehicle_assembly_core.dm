// Vehicle Assembly Core Cutover (docs/assembly-core-civ13.md).
//
// Binds every assembled modular vehicle (/obj/structure/vehicleparts/axis) — whether
// premade (autoassembler), workshop one-go, works vehicle, piece-by-piece project,
// sheet-built, hangar aircraft, pen submarine, or hand-built — onto the single unified
// C13ASM/2 runtime pipeline:
//   - Canonical local-frame /datum/assembly_blueprint synthesis (to_assembly_blueprint())
//   - Live /datum/assembly/civ13 runtime (core_assembly) with ASSEMBLY_BODY_MOBILE_GRID
//   - Dirty-cached total mass & 3D CoM balance metrics (core_balance_metrics())
//   - Live 6-bus Edmonds-Karp graph + battle-damage severing/repair (core_bus_telemetry())
//   - Live MFD v2 BUS_NET & BLUEPRINT_DIFF page providers (core_mfd_pages/reading/order)
//   - Canonical C13ASM/2 codec export (core_blueprint_code())
//
// Uses lazy/on-demand evaluation only; no eager global lists or background timers.

/obj/structure/vehicleparts/axis
	var/tmp/datum/assembly/civ13/core_assembly = null
	var/tmp/core_origin_tag = "hand"

/// Returns the Assembly Core domain string for this vehicle axis.
/obj/structure/vehicleparts/axis/proc/core_domain()
	if (istype(src, /obj/structure/vehicleparts/axis/aircraft))
		return "aircraft"
	if (istype(src, /obj/structure/vehicleparts/axis/ship/submarine))
		return "submarine"
	if (istype(src, /obj/structure/vehicleparts/axis/ship))
		return "naval"
	return "vehicle"

/// Returns the Assembly Core base layer id for frame F on this vehicle.
/obj/structure/vehicleparts/axis/proc/core_base_kind(obj/structure/vehicleparts/frame/F)
	if (istype(src, /obj/structure/vehicleparts/axis/aircraft))
		return "aero_frame"
	if (istype(src, /obj/structure/vehicleparts/axis/ship/submarine))
		return "pressure_hull"
	if (istype(src, /obj/structure/vehicleparts/axis/ship))
		return "ship_hull"
	if (istype(src, /obj/structure/vehicleparts/axis/heavy))
		return "armour_hull"
	if (istype(F, /obj/structure/vehicleparts/frame/wood))
		return "wood_frame"
	return "steel_frame"

/// Returns the Assembly Core material key for frame F.
/obj/structure/vehicleparts/axis/proc/core_frame_material(obj/structure/vehicleparts/frame/F)
	if (istype(F, /obj/structure/vehicleparts/frame/wood))
		return "wood"
	if (F && F.hull_material)
		return F.hull_material
	return "steel"

/// Synthesizes a canonical local-frame C13ASM/2 /datum/assembly_blueprint representing this
/// vehicle's live frames, walls, roofs, running gear, slots, and physical buses.
/obj/structure/vehicleparts/axis/proc/to_assembly_blueprint()
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly_blueprint
#endif
	var/turf/orig = get_turf(src)
	if (!isturf(orig))
		return null
	var/list/frame_cells = list()
	var/list/cell_keys = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (QDELETED(F))
			continue
		var/turf/FT = get_turf(F)
		if (!FT)
			continue
		var/list/lp = assembly_unrotate_local(FT.x - orig.x, FT.y - orig.y, dir)
		var/ck = assembly_cell_key(lp[1], lp[2], 0)
		frame_cells[ck] = F
		cell_keys += ck
	if (!cell_keys.len)
		return null

	var/domain = core_domain()
	var/datum/assembly_blueprint/BP = assembly_blueprint_new(length(name) ? name : "vehicle", domain, ASSEMBLY_BODY_MOBILE_GRID)
	if (length(body_make))
		BP.skin = body_make
	if (length(color))
		BP.paint = color
	BP.meta = list(
		"vehicle_type" = "[type]",
		"speed_class" = speed_class ? speed_class : "default",
	)

	var/list/side_map = list("front" = "N", "back" = "S", "right" = "E", "left" = "W")
	var/eng_ck = null
	var/eng_power = 0
	var/fuel_ck = null
	var/fuel_cap = 0
	var/helm_ck = null
	var/turret_ck = null
	var/list/wheel_cks = list()
	var/first_ck = null

	for (var/ck in assembly_sort_cell_keys(frame_cells))
		var/obj/structure/vehicleparts/frame/F = frame_cells[ck]
		var/turf/FT = get_turf(F)
		if (!first_ck)
			first_ck = ck
		var/list/lp = assembly_unrotate_local(FT.x - orig.x, FT.y - orig.y, dir)
		var/base_kind = core_base_kind(F)
		var/mat = core_frame_material(F)
		var/cmass = max(10, round(F.total_weight(), 0.1))
		var/datum/assembly_cell_spec/C = BP.set_cell(lp[1], lp[2], 0, base_kind, mat, BP.skin, cmass)

		for (var/vside in side_map)
			var/list/wl = F.wall_list(vside)
			if (islist(wl) && wl.len >= 5 && wl[1] && wl[1] != "none")
				var/eside = side_map[vside]
				var/armour = isnum(wl[4]) ? max(0, round(wl[4])) : 0
				var/hp = isnum(wl[5]) ? max(1, round(wl[5])) : 40
				var/epart = (armour >= 25 || istype(src, /obj/structure/vehicleparts/axis/heavy)) ? "armour_plate" : (domain == "aircraft" ? "aero_skin" : (domain == "submarine" ? "pressure_plate" : (domain == "naval" ? "hull_plate" : "body_panel")))
				C.set_edge(eside, epart, mat, "[wl[1]]", armour, hp, 10)

		if (F.upper_deck || (F.roof && F.roof.icon_state && !F.noroof))
			var/rpart = istype(src, /obj/structure/vehicleparts/axis/heavy) ? "armour_deck" : (domain == "aircraft" ? "canopy_glass" : (domain == "naval" ? "weather_deck" : "sheet_roof"))
			C.set_roof(rpart, mat, BP.skin, istype(src, /obj/structure/vehicleparts/axis/heavy) ? 2 : 1, 12)

		var/obj/structure/vehicleparts/movement/MV = F.mwheel
		if (MV && !QDELETED(MV))
			var/upart = istype(MV, /obj/structure/vehicleparts/movement/tracks) ? "steel_track" : (domain == "aircraft" ? "landing_gear" : (domain == "submarine" ? "ballast_keel" : (domain == "naval" ? "keel_bilge" : "wheel_axle")))
			C.set_undercarriage(upart, "steel", "[MV.ntype]", !MV.reversed, 18)
			wheel_cks += ck

		// Scan real fitted structures on the frame tile for typed slots and bus endpoints.
		for (var/atom/movable/AM in storey_contents(FT, src))
			if (QDELETED(AM))
				continue
			if (istype(AM, /obj/structure/engine))
				var/obj/structure/engine/E = AM
				var/rated = max(20, round(E.engine_rated_power()))
				var/ecaps = list("horsepower" = rated)
				if (domain == "aircraft")
					ecaps["thrust"] = rated
				C.add_slot_part("engine", "[E.type]", "steel", null, max(20, E.weight), ecaps)
				if (!eng_ck)
					eng_ck = ck
					eng_power = rated
			else if (istype(AM, /obj/item/weapon/reagent_containers/glass/barrel/fueltank))
				var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/FTK = AM
				var/fcap = (FTK.reagents && FTK.reagents.maximum_volume > 0) ? round(FTK.reagents.maximum_volume) : 60
				C.add_slot_part("fuel", "[FTK.type]", "steel", null, 20, list("fuel_cap" = fcap))
				if (!fuel_ck)
					fuel_ck = ck
					fuel_cap = fcap
			else if (istype(AM, /obj/structure/bed/chair/drivers))
				C.add_slot_part("seat", "driver_seat", "cloth", null, 15, list("helm" = 1, "seats" = 1))
				if (!helm_ck)
					helm_ck = ck
			else if (istype(AM, /obj/structure/vehicleparts/shipwheel))
				C.add_slot_part("seat", "helm_console", "steel", null, 20, list("helm" = 1))
				if (!helm_ck)
					helm_ck = ck
			else if (istype(AM, /obj/structure/bed/chair/carseat) || istype(AM, /obj/structure/bed/chair/gunner) || istype(AM, /obj/structure/bed/chair/loader) || istype(AM, /obj/structure/bed/chair/commander) || istype(AM, /obj/structure/bed/chair/mgunner))
				C.add_slot_part("seat", "[AM.type]", "cloth", null, 12, list("seats" = 1))
			else if (istype(AM, /obj/structure/turret))
				C.add_slot_part("turret", "[AM.type]", "steel", null, 180, list("turret" = 1))
				if (!turret_ck)
					turret_ck = ck
			else if (istype(AM, /obj/structure/cannon))
				C.add_slot_part("weapon", "[AM.type]", "steel", null, 60, list("firepower" = 75))
			else if (istype(AM, /obj/structure/table/carboot) || istype(AM, /obj/structure/shellrack))
				C.add_slot_part("cargo", "[AM.type]", "steel", null, 18, list("cargo_slots" = 2))
		// Normalize slot_caps to match installed slot counts so C13ASM/2 digests are strictly roundtrip-stable.
		if (islist(C.slots) && C.slots.len)
			var/list/scounts = list()
			for (var/list/se in C.slots)
				if (islist(se) && istext(se["slot"]))
					scounts[se["slot"]] = (scounts[se["slot"]] || 0) + 1
			for (var/st in scounts)
				C.set_slot_capacity(st, scounts[st])

	// Wire canonical physical buses across the vehicle's actual local cell keys.
	var/drive_ck = eng_ck ? eng_ck : first_ck
	var/helm_node_ck = helm_ck ? helm_ck : first_ck
	var/supply_tq = max(60, eng_power ? eng_power : 60)

	if (wheel_cks.len)
		BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "engine", supply_tq, 0, drive_ck)
		var/per_wheel = max(10, round(supply_tq / wheel_cks.len))
		for (var/i in 1 to wheel_cks.len)
			var/wck = wheel_cks[i]
			var/wid = "wheel_[i]"
			BP.add_bus_node(ASSEMBLY_BUS_TORQUE, wid, 0, per_wheel, wck)
			BP.add_bus_edge(ASSEMBLY_BUS_TORQUE, "engine", wid, TRUE, supply_tq, 0, list(drive_ck, wck))
	else if (eng_ck)
		BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "engine", supply_tq, 0, drive_ck)
		BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "propulsor", 0, max(20, round(supply_tq * 0.8)), first_ck)
		BP.add_bus_edge(ASSEMBLY_BUS_TORQUE, "engine", "propulsor", TRUE, supply_tq, 0, list(drive_ck, first_ck))

	if (fuel_ck && eng_ck)
		var/fsup = max(20, round(fuel_cap * 0.5))
		var/fdem = max(10, round(fsup * 0.6))
		BP.add_bus_node(ASSEMBLY_BUS_FUEL, "tank", fsup, 0, fuel_ck)
		BP.add_bus_node(ASSEMBLY_BUS_FUEL, "engine", 0, fdem, eng_ck)
		BP.add_bus_edge(ASSEMBLY_BUS_FUEL, "tank", "engine", TRUE, fsup, 0, list(fuel_ck, eng_ck))

	if (eng_ck)
		BP.add_bus_node(ASSEMBLY_BUS_FLUID, "radiator", 40, 0, eng_ck)
		BP.add_bus_node(ASSEMBLY_BUS_FLUID, "engine", 0, 30, eng_ck)
		BP.add_bus_edge(ASSEMBLY_BUS_FLUID, "radiator", "engine", FALSE, 40, 0, list(eng_ck))

	BP.add_bus_node(ASSEMBLY_BUS_POWER, "battery", 20, 0, drive_ck)
	BP.add_bus_node(ASSEMBLY_BUS_POWER, "dash", 0, 10, helm_node_ck)
	BP.add_bus_edge(ASSEMBLY_BUS_POWER, "battery", "dash", FALSE, 20, 0, list(drive_ck, helm_node_ck))

	BP.add_bus_node(ASSEMBLY_BUS_SIGNAL, "helm", 0, 0, helm_node_ck)
	BP.add_bus_node(ASSEMBLY_BUS_SIGNAL, "engine", 0, 0, drive_ck)
	BP.add_bus_edge(ASSEMBLY_BUS_SIGNAL, "helm", "engine", TRUE, 0, 0, list(helm_node_ck, drive_ck))
	if (turret_ck)
		BP.add_bus_node(ASSEMBLY_BUS_SIGNAL, "turret", 0, 0, turret_ck)
		BP.add_bus_edge(ASSEMBLY_BUS_SIGNAL, "helm", "turret", TRUE, 0, 0, list(helm_node_ck, turret_ck))
		BP.add_bus_node(ASSEMBLY_BUS_LOAD, "hull_base", 400, 0, turret_ck)
		BP.add_bus_node(ASSEMBLY_BUS_LOAD, "turret_ring", 0, 180, turret_ck)
		BP.add_bus_edge(ASSEMBLY_BUS_LOAD, "hull_base", "turret_ring", TRUE, 400, 0, list(turret_ck))

	return BP

/// Instantiates or refreshes this vehicle's unified /datum/assembly/civ13 runtime (core_assembly)
/// without spawning duplicate proxy atoms; binds real frames into body.footprint_cells.
/obj/structure/vehicleparts/axis/proc/sync_core_assembly(origin_tag = null)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly/civ13
#endif
	if (istext(origin_tag) && length(origin_tag))
		core_origin_tag = origin_tag
	var/turf/orig = get_turf(src)
	if (!isturf(orig))
		return null
	var/datum/assembly_blueprint/BP = to_assembly_blueprint()
	if (!BP)
		return null
	core_destroy_assembly()
	var/datum/assembly/civ13/A = civ13_assembly_instantiate(BP, orig, dir, list("origin_tag" = core_origin_tag, "spawn_world" = FALSE))
	qdel(BP)
	if (!A)
		return null
	// Canonicalize attached blueprint code/digest from the live instantiated assembly so
	// C13ASM/2 survey -> decode -> instantiate roundtrips keep the exact same digest.
	var/datum/assembly_blueprint/canon = A.survey_blueprint()
	if (canon)
		A.blueprint_code = canon.encode()
		A.blueprint_digest = canon.digest()
		qdel(canon)
	core_assembly = A
	if (A.body)
		A.body.dir = dir
		for (var/obj/structure/vehicleparts/frame/F in components)
			if (QDELETED(F))
				continue
			var/turf/FT = get_turf(F)
			if (!FT)
				continue
			var/list/lp = assembly_unrotate_local(FT.x - orig.x, FT.y - orig.y, dir)
			A.body.bind_cell(assembly_cell_key(lp[1], lp[2], 0), F)
	return core_assembly

/// Safely destroys core_assembly and clears the reference.
/obj/structure/vehicleparts/axis/proc/core_destroy_assembly()
	if (core_assembly && !QDELETED(core_assembly))
		qdel(core_assembly)
	core_assembly = null

/// Ensures core_assembly exists and returns it.
/obj/structure/vehicleparts/axis/proc/ensure_core_assembly()
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly/civ13
#endif
	if (core_assembly && !QDELETED(core_assembly))
		return core_assembly
	return sync_core_assembly()

/// Returns the canonical C13ASM/2 code surveyed from this vehicle's live Assembly Core runtime.
/obj/structure/vehicleparts/axis/proc/core_blueprint_code()
	var/datum/assembly/civ13/A = ensure_core_assembly()
	if (!A)
		return null
	var/datum/assembly_blueprint/BP = A.survey_blueprint()
	if (!BP)
		return null
	. = assembly_codec_encode(BP)
	qdel(BP)

/// Returns dirty-cached mass and 3D center-of-mass balance metrics from civ13_mobile_grid.
/obj/structure/vehicleparts/axis/proc/core_balance_metrics()
	var/datum/assembly/civ13/A = ensure_core_assembly()
	var/datum/assembly_body/civ13_mobile_grid/MG = A?.body
	if (!istype(MG))
		return list()
	return MG.balance_metrics()

/// Returns live 6-bus Edmonds-Karp telemetry from this vehicle's physical bus runtime.
/obj/structure/vehicleparts/axis/proc/core_bus_telemetry()
	var/datum/assembly/civ13/A = ensure_core_assembly()
	if (!A || !A.bus_runtime || QDELETED(A.bus_runtime))
		return list()
	return A.bus_runtime.full_bus_telemetry()

/// Converts a world turf T to this vehicle's local cell key relative to origin and facing dir.
/obj/structure/vehicleparts/axis/proc/core_cell_key_for_turf(turf/T)
	var/turf/orig = get_turf(src)
	if (!isturf(T) || !isturf(orig))
		return null
	var/list/lp = assembly_unrotate_local(T.x - orig.x, T.y - orig.y, dir)
	return assembly_cell_key(lp[1], lp[2], 0)

/// Applies localized battle damage to physical buses traversing turf T. Returns affected count.
/obj/structure/vehicleparts/axis/proc/core_apply_cell_damage(turf/T, severity = 100, list/affected_buses = null)
	var/datum/assembly/civ13/A = ensure_core_assembly()
	var/ck = core_cell_key_for_turf(T)
	if (!A || !A.bus_runtime || !ck)
		return 0
	return A.bus_runtime.apply_cell_damage(ck, severity, affected_buses)

/// Repairs every severed bus conduit and damaged node traversing turf T. Returns repaired count.
/obj/structure/vehicleparts/axis/proc/core_repair_cell_buses(turf/T)
	var/datum/assembly/civ13/A = ensure_core_assembly()
	var/ck = core_cell_key_for_turf(T)
	if (!A || !A.bus_runtime || !ck)
		return 0
	return A.bus_runtime.repair_cell_buses(ck)

#ifdef CORE_HAS_MFD_V2
/// Returns the MFD v2 provider pages offered by core_assembly (BUS_NET, BLUEPRINT_DIFF).
/obj/structure/vehicleparts/axis/proc/core_mfd_pages(mob/user)
	var/datum/assembly/civ13/A = ensure_core_assembly()
	return A ? A.mfd_pages(user) : list()

/// Returns the MFD v2 provider reading for BUS_NET or BLUEPRINT_DIFF.
/obj/structure/vehicleparts/axis/proc/core_mfd_reading(page, mob/user, datum/mfd/view = null)
	var/datum/assembly/civ13/A = ensure_core_assembly()
	return A ? A.mfd_reading(page, user, view) : list()

/// Dispatches an MFD v2 provider order on BUS_NET (toggle_node, dispatch_signal).
/obj/structure/vehicleparts/axis/proc/core_mfd_order(page, order, value, mob/user, datum/mfd/view = null)
	var/datum/assembly/civ13/A = ensure_core_assembly()
	return A ? A.mfd_order(page, order, value, user, view) : "Nothing answers."
#endif
