// Civ13 Assembly Compiler, C13ASM/2 Codec Helpers, and Declarative Preset Registry
// (docs/assembly-core-civ13.md).
//
// Provides:
//   - Canonical codec & survey helpers: assembly_codec_encode(), assembly_codec_decode(),
//     assembly_survey()
//   - Civ13 runtime assembly datum (/datum/assembly/civ13) and single world compiler
//     civ13_assembly_instantiate(BP, origin, dir, ctx)
//   - Lazy declarative C13ASM/2 Preset Registry (assembly_presets(), assembly_preset())
//     spanning vehicles (car/truck/bus/tank), aircraft, ships, submarines, buildings
//     (C13HOUSE cottages), modular furniture, modular computers, and gun blueprints
//   - Civ13 material cost catalog (assembly_cost_catalog()) aligned with piece_projects.dm

var/global/list/_civ13_assembly_presets = null
var/global/list/_civ13_assembly_cost_catalog = null

/// Encodes blueprint BP into canonical C13ASM/2 text with MD5 integrity check.
/proc/assembly_codec_encode(datum/assembly_blueprint/BP)
	if (!istype(BP) || QDELETED(BP))
		return null
	return BP.encode()

/// Decodes canonical C13ASM/2 text into a fresh /datum/assembly_blueprint, or null on error.
/proc/assembly_codec_decode(raw_code, list/errors = null)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly_blueprint
#endif
	return assembly_blueprint_decode(raw_code, errors)

/// Losslessly surveys live assembly A back into a canonical /datum/assembly_blueprint.
/proc/assembly_survey(datum/assembly/A)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly_blueprint
#endif
	if (!istype(A) || QDELETED(A))
		return null
	return A.survey_blueprint()

/// Rotates local cell coordinates (lx, ly) by cardinal facing dir (NORTH = identity).
/// Returns list(wx, wy).
/proc/assembly_rotate_local(lx, ly, facing = NORTH)
	var/x = round(isnum(lx) ? lx : 0)
	var/y = round(isnum(ly) ? ly : 0)
	switch (facing)
		if (EAST)
			return list(y, -x)
		if (SOUTH)
			return list(-x, -y)
		if (WEST)
			return list(-y, x)
	return list(x, y)

/// Inverse of assembly_rotate_local(): converts world offset (wx, wy) under facing back to local (lx, ly).
/proc/assembly_unrotate_local(wx, wy, facing = NORTH)
	var/x = round(isnum(wx) ? wx : 0)
	var/y = round(isnum(wy) ? wy : 0)
	switch (facing)
		if (EAST)
			return list(-y, x)
		if (SOUTH)
			return list(-x, -y)
		if (WEST)
			return list(y, -x)
	return list(x, y)

/// Returns the lazy Civ13 material cost catalog mapping assembly layers/parts/buses to
/// piece_projects.dm material keys (steel, wood, planks, iron, aluminium, glass, cable,
/// electronics, cloth, rope).
/proc/assembly_cost_catalog()
	if (islist(_civ13_assembly_cost_catalog))
		return _civ13_assembly_cost_catalog
	var/list/C = list(
		// Bases
		"base:steel_frame" = list("steel" = 3),
		"base:armour_hull" = list("steel" = 6),
		"base:aero_frame" = list("aluminium" = 3),
		"base:ship_hull" = list("steel" = 4),
		"base:pressure_hull" = list("steel" = 6),
		"base:stone_floor" = list("iron" = 2, "wood" = 2),
		"base:wood_floor" = list("planks" = 2),
		"base:furniture_frame" = list("wood" = 3),
		"base:computer_chassis" = list("steel" = 2, "electronics" = 1),
		"base:gun_receiver_bed" = list("steel" = 2),
		// Undercarriages
		"undercarriage:wheel_axle" = list("steel" = 2, "iron" = 1),
		"undercarriage:heavy_axle" = list("steel" = 3, "iron" = 2),
		"undercarriage:steel_track" = list("steel" = 5, "iron" = 2),
		"undercarriage:landing_gear" = list("aluminium" = 2, "steel" = 1),
		"undercarriage:keel_bilge" = list("steel" = 4),
		"undercarriage:ballast_keel" = list("steel" = 5),
		"undercarriage:foundation_footing" = list("iron" = 2, "wood" = 2),
		// Perimeter edges
		"edge:body_panel" = list("steel" = 1),
		"edge:armour_plate" = list("steel" = 4),
		"edge:aero_skin" = list("aluminium" = 1),
		"edge:hull_plate" = list("steel" = 2),
		"edge:pressure_plate" = list("steel" = 4),
		"edge:door_panel" = list("steel" = 1, "glass" = 1),
		"edge:windshield" = list("glass" = 2),
		"edge:timber_wall" = list("wood" = 2),
		"edge:timber_door" = list("planks" = 2),
		"edge:window_wall" = list("wood" = 1, "glass" = 1),
		"edge:precast_panel" = list("steel" = 2, "cable" = 1),
		// Roofs
		"roof:sheet_roof" = list("steel" = 1),
		"roof:armour_deck" = list("steel" = 3),
		"roof:canopy_glass" = list("aluminium" = 1, "glass" = 2),
		"roof:weather_deck" = list("steel" = 2),
		"roof:timber_roof" = list("planks" = 2),
		// Typed slots
		"slot:engine_i4" = list("steel" = 4, "iron" = 2),
		"slot:engine_diesel" = list("steel" = 6, "iron" = 3),
		"slot:engine_aero" = list("aluminium" = 4, "steel" = 2),
		"slot:engine_electric" = list("steel" = 3, "cable" = 3, "electronics" = 1),
		"slot:gearbox_4spd" = list("steel" = 2, "iron" = 2),
		"slot:gearbox_heavy" = list("steel" = 4, "iron" = 3),
		"slot:fuel_tank" = list("steel" = 2),
		"slot:radiator" = list("iron" = 2, "steel" = 1),
		"slot:battery_bank" = list("steel" = 2, "cable" = 2, "electronics" = 1),
		"slot:ballast_pump" = list("steel" = 2, "iron" = 2),
		"slot:driver_seat" = list("steel" = 1, "cloth" = 1),
		"slot:passenger_seat" = list("steel" = 1, "cloth" = 1),
		"slot:helm_console" = list("steel" = 2, "electronics" = 1),
		"slot:turret_ring_75mm" = list("steel" = 6, "iron" = 3),
		"slot:cargo_bed" = list("planks" = 2, "steel" = 1),
		"slot:column_post" = list("wood" = 2),
		"slot:upholstery_seat" = list("cloth" = 1),
		"slot:upholstery_back" = list("cloth" = 1),
		"slot:cpu_tier1" = list("electronics" = 2),
		"slot:drive_tape" = list("electronics" = 1, "steel" = 1),
		"slot:media_diskette" = list("electronics" = 1),
		"slot:net_transceiver" = list("electronics" = 1, "cable" = 1),
		"slot:gun_stock_wood" = list("wood" = 1),
		"slot:gun_receiver_bolt" = list("steel" = 2),
		"slot:gun_feed_internal" = list("steel" = 1),
		"slot:gun_barrel_rifled" = list("steel" = 2),
		// Buses
		"bus:power" = list("cable" = 1),
		"bus:fuel" = list("iron" = 1),
		"bus:torque" = list("steel" = 1),
		"bus:fluid" = list("iron" = 1),
		"bus:signal" = list("cable" = 1),
		"bus:load" = list("steel" = 1),
	)
	_civ13_assembly_cost_catalog = C
	return _civ13_assembly_cost_catalog

// ---------------------------------------------------------------------------
// Lightweight world proxy atom for optional spawned cell bindings

/obj/structure/assembly_cell_proxy
	name = "assembly section"
	desc = "A structural section of a modular assembly."
	icon = 'icons/turf/floors.dmi'
	icon_state = "steel_grid"
	anchored = TRUE
	density = FALSE
	var/cell_key = null
	var/tmp/datum/assembly/civ13/owner_assembly = null

/obj/structure/assembly_cell_proxy/Destroy(force = FALSE)
	SET_WEAK(owner_assembly, null)
	return ..()

// ---------------------------------------------------------------------------
// Civ13 Runtime Assembly (/datum/assembly/civ13)

/datum/assembly/civ13
	var/tmp/turf/origin = null
	var/dir = NORTH
	var/origin_tag = "hand" // "hand", "assembly_line", "prefab_kit", "preset"
	var/tmp/datum/assembly_bus_runtime/bus_runtime = null
	var/tmp/list/spawned_proxies = null
#ifdef CORE_HAS_MFD_V2
	var/tmp/datum/mfd_page_provider/assembly_buses/buses_provider = null
	var/tmp/datum/mfd_page_provider/assembly_diff/diff_provider = null
#endif

/datum/assembly/civ13/New(body_kind = ASSEMBLY_BODY_STATIC)
	..()
	if (body && !QDELETED(body))
		qdel(body)
	body = civ13_assembly_body_for_kind(body_kind)
	body.bind_assembly(src)
	bus_runtime = new /datum/assembly_bus_runtime(src)
#ifdef CORE_HAS_MFD_V2
	buses_provider = new /datum/mfd_page_provider/assembly_buses
	diff_provider = new /datum/mfd_page_provider/assembly_diff
	add_mfd_provider(buses_provider)
	add_mfd_provider(diff_provider)
#endif

/datum/assembly/civ13/Destroy(force = FALSE)
	clear_spawned_proxies()
	if (bus_runtime && !QDELETED(bus_runtime))
		qdel(bus_runtime)
	bus_runtime = null
#ifdef CORE_HAS_MFD_V2
	if (buses_provider && !QDELETED(buses_provider))
		remove_mfd_provider(buses_provider)
		qdel(buses_provider)
	buses_provider = null
	if (diff_provider && !QDELETED(diff_provider))
		remove_mfd_provider(diff_provider)
		qdel(diff_provider)
	diff_provider = null
#endif
	origin = null
	return ..()

/// Destroys any world proxy atoms created by bind_world_origin(spawn_world = TRUE).
/datum/assembly/civ13/proc/clear_spawned_proxies()
	if (!spawned_proxies)
		return
	var/list/old = spawned_proxies
	spawned_proxies = null
	for (var/obj/structure/assembly_cell_proxy/P in old)
		if (!QDELETED(P))
			qdel(P)

/datum/assembly/civ13/load_from_blueprint(datum/assembly_blueprint/BP)
	if (!istype(BP) || QDELETED(BP))
		return FALSE
	clear_spawned_proxies()
	if (!body || body.body_kind != BP.body_kind)
		if (body && !QDELETED(body))
			qdel(body)
		body = civ13_assembly_body_for_kind(BP.body_kind)
		body.bind_assembly(src)
	. = ..()
	if (. && bus_runtime)
		bus_runtime.evaluate_coupling()

/// Resolves local coordinates (lx, ly, storey) to a world turf relative to origin and dir.
/datum/assembly/civ13/proc/world_turf_for(lx, ly, storey = 0)
	if (!isturf(origin))
		return null
	var/list/rot = assembly_rotate_local(lx, ly, dir)
	var/tx = origin.x + rot[1]
	var/ty = origin.y + rot[2]
	var/tz = origin.z
	if (tx < 1 || ty < 1 || tx > world.maxx || ty > world.maxy)
		return null
	return locate(tx, ty, tz)

/// Binds this assembly to world turf T facing new_dir. When spawn_world is TRUE, spawns
/// lightweight cell proxies on each cell's turf and registers them in body.footprint_cells.
/datum/assembly/civ13/proc/bind_world_origin(turf/T, new_dir = NORTH, spawn_world = FALSE)
	origin = isturf(T) ? T : null
	if (isnum(new_dir))
		dir = new_dir
		if (body)
			body.dir = new_dir
	clear_spawned_proxies()
	if (!origin || !body)
		return FALSE
	for (var/ck in sorted_cell_keys())
		var/datum/assembly_cell/C = cells[ck]
		if (!C)
			continue
		var/turf/CT = world_turf_for(C.lx, C.ly, C.storey)
		if (!CT)
			continue
		if (spawn_world)
			var/obj/structure/assembly_cell_proxy/P = new(CT)
			P.name = "[name] ([ck])"
			P.cell_key = ck
			SET_WEAK_ON(P, owner_assembly, src)
			LAZYADD(spawned_proxies, P)
			body.bind_cell(ck, P)
		else
			body.bind_cell(ck, CT)
	return TRUE

/// Returns faults including live coupled physical bus faults (fuel starvation, coolant loss, etc.).
/datum/assembly/civ13/faults()
	var/list/out = ..()
	if (bus_runtime && !QDELETED(bus_runtime))
		for (var/cf in bus_runtime.evaluate_coupling())
			if (!(cf in out))
				out += cf
	return out

#ifdef CORE_HAS_MFD_V2
/// Requires a conscious user; for world-bound assemblies also requires the user to be aboard
/// or within reach of the origin or a bound footprint cell.
/datum/assembly/civ13/mfd_usable(mob/user)
	if (!user || QDELETED(user) || user.stat != CONSCIOUS)
		return FALSE
	if (!isturf(origin))
		return TRUE
	var/turf/UT = get_turf(user)
	if (!UT || UT.z != origin.z)
		return FALSE
	if (body && body.rigid_carry(user))
		return TRUE
	if (get_dist(UT, origin) <= 2)
		return TRUE
	if (body && islist(body.footprint_cells))
		for (var/ck in body.footprint_cells)
			var/atom/T = body.footprint_cells[ck]
			if (T && !QDELETED(T))
				var/turf/CT = get_turf(T)
				if (CT && CT.z == UT.z && get_dist(UT, CT) <= 2)
					return TRUE
	return FALSE
#endif

/// Canonical Civ13 single compiler: instantiates blueprint BP as a /datum/assembly/civ13,
/// optionally binding world origin, facing dir, and context options (origin_tag, spawn_world).
/proc/civ13_assembly_instantiate(datum/assembly_blueprint/BP, turf/origin = null, dir = NORTH, list/ctx = null)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly/civ13
#endif
	if (!istype(BP) || QDELETED(BP))
		return null
	var/datum/assembly/civ13/A = assembly_instantiate(BP, /datum/assembly/civ13)
	if (!A)
		return null
	if (islist(ctx) && istext(ctx["origin_tag"]) && length(ctx["origin_tag"]))
		A.origin_tag = ctx["origin_tag"]
	if (isturf(origin))
		var/spawn_world = (islist(ctx) && ctx["spawn_world"]) ? TRUE : FALSE
		A.bind_world_origin(origin, dir, spawn_world)
	else if (isnum(dir))
		A.dir = dir
		if (A.body)
			A.body.dir = dir
	return A

// ---------------------------------------------------------------------------
// Declarative C13ASM/2 Preset Registry (lazy initialized, zero eager globals)

/// Allocates a /datum/assembly_blueprint with name, domain, and body_kind initialized.
/proc/assembly_blueprint_new(bp_name, bp_domain = "generic", bp_body_kind = ASSEMBLY_BODY_STATIC)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly_blueprint
#endif
	var/datum/assembly_blueprint/BP = new
	if (istext(bp_name) && length(bp_name))
		BP.name = bp_name
	if (istext(bp_domain) && length(bp_domain))
		BP.domain = bp_domain
	if (istext(bp_body_kind) && length(bp_body_kind))
		BP.body_kind = bp_body_kind
	return BP

/proc/_civ13_preset_car_sedan()
	var/datum/assembly_blueprint/BP = assembly_blueprint_new("Sedan", "vehicle", ASSEMBLY_BODY_MOBILE_GRID)
	BP.preset_id = "car_sedan"
	BP.skin = "civilian_sedan"
	BP.paint = "#3b5998"
	for (var/ly in list(0, 1, 2))
		for (var/lx in list(0, 1))
			var/datum/assembly_cell_spec/C = BP.set_cell(lx, ly, 0, "steel_frame", "steel", "sedan_floor", 35)
			if (ly == 2)
				C.set_edge("N", "body_panel", "steel", "sedan_nose", 10, 80, 12)
			if (ly == 0)
				C.set_edge("S", "body_panel", "steel", "sedan_rear", 10, 80, 12)
			if (lx == 0)
				C.set_edge("W", ly == 1 ? "door_panel" : "body_panel", "steel", "sedan_side", 8, 70, 10)
			if (lx == 1)
				C.set_edge("E", ly == 1 ? "door_panel" : "body_panel", "steel", "sedan_side", 8, 70, 10)
			if (ly <= 1)
				C.set_roof("sheet_roof", "steel", "sedan_roof", 1, 10)
			if (ly == 0 || ly == 2)
				C.set_undercarriage("wheel_axle", "steel", "road_wheel", ly == 0, 18)
	var/datum/assembly_cell_spec/eng = BP.get_cell(0, 2, 0)
	eng.add_slot_part("engine", "engine_i4", "steel", null, 95, list("horsepower" = 85))
	eng.add_slot_part("cooling", "radiator", "iron", null, 15, list("cooling" = 40))
	var/datum/assembly_cell_spec/gb = BP.get_cell(1, 2, 0)
	gb.add_slot_part("drivetrain", "gearbox_4spd", "steel", null, 45, list("gears" = 4))
	gb.add_slot_part("power", "battery_bank", "steel", null, 18, list("battery" = 20))
	var/datum/assembly_cell_spec/drv = BP.get_cell(0, 1, 0)
	drv.add_slot_part("seat", "driver_seat", "cloth", null, 15, list("helm" = 1, "seats" = 1))
	var/datum/assembly_cell_spec/pas = BP.get_cell(1, 1, 0)
	pas.add_slot_part("seat", "passenger_seat", "cloth", null, 15, list("seats" = 1))
	var/datum/assembly_cell_spec/rear = BP.get_cell(0, 0, 0)
	rear.add_slot_part("fuel", "fuel_tank", "steel", null, 25, list("fuel_cap" = 60))

	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "engine", 85, 0, "0,2,0")
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "gearbox", 0, 0, "1,2,0")
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "rear_left_wheel", 0, 40, "0,0,0")
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "rear_right_wheel", 0, 40, "1,0,0")
	BP.add_bus_edge(ASSEMBLY_BUS_TORQUE, "engine", "gearbox", TRUE, 100, 0, list("0,2,0", "1,2,0"))
	BP.add_bus_edge(ASSEMBLY_BUS_TORQUE, "gearbox", "rear_left_wheel", TRUE, 50, 0, list("1,1,0", "0,1,0"))
	BP.add_bus_edge(ASSEMBLY_BUS_TORQUE, "gearbox", "rear_right_wheel", TRUE, 50, 0, list("1,1,0"))

	BP.add_bus_node(ASSEMBLY_BUS_FUEL, "tank", 20, 0, "0,0,0")
	BP.add_bus_node(ASSEMBLY_BUS_FUEL, "engine", 0, 10, "0,2,0")
	BP.add_bus_edge(ASSEMBLY_BUS_FUEL, "tank", "engine", TRUE, 20, 0, list("0,1,0"))

	BP.add_bus_node(ASSEMBLY_BUS_FLUID, "radiator", 40, 0, "0,2,0")
	BP.add_bus_node(ASSEMBLY_BUS_FLUID, "engine", 0, 30, "0,2,0")
	BP.add_bus_edge(ASSEMBLY_BUS_FLUID, "radiator", "engine", FALSE, 40, 0, list("0,2,0"))

	BP.add_bus_node(ASSEMBLY_BUS_POWER, "battery", 20, 0, "1,2,0")
	BP.add_bus_node(ASSEMBLY_BUS_POWER, "dash", 0, 5, "0,1,0")
	BP.add_bus_edge(ASSEMBLY_BUS_POWER, "battery", "dash", FALSE, 20, 0, list("1,1,0"))

	BP.add_bus_node(ASSEMBLY_BUS_SIGNAL, "helm", 0, 0, "0,1,0")
	BP.add_bus_node(ASSEMBLY_BUS_SIGNAL, "engine", 0, 0, "0,2,0")
	BP.add_bus_node(ASSEMBLY_BUS_SIGNAL, "gearbox", 0, 0, "1,2,0")
	BP.add_bus_edge(ASSEMBLY_BUS_SIGNAL, "helm", "engine", TRUE, 0, 0, list("0,1,0"))
	BP.add_bus_edge(ASSEMBLY_BUS_SIGNAL, "helm", "gearbox", TRUE, 0, 0, list("1,1,0"))
	return BP

/proc/_civ13_preset_truck_cargo()
	var/datum/assembly_blueprint/BP = assembly_blueprint_new("Cargo Truck", "vehicle", ASSEMBLY_BODY_MOBILE_GRID)
	BP.preset_id = "truck_cargo"
	BP.skin = "utility_truck"
	for (var/ly in list(0, 1, 2, 3))
		for (var/lx in list(0, 1))
			var/datum/assembly_cell_spec/C = BP.set_cell(lx, ly, 0, "steel_frame", "steel", "truck_bed", 45)
			if (ly == 3)
				C.set_edge("N", "body_panel", "steel", "truck_grille", 14, 100, 16)
			if (ly == 0)
				C.set_edge("S", "body_panel", "steel", "tailgate", 10, 80, 14)
			if (lx == 0)
				C.set_edge("W", ly == 2 ? "door_panel" : "body_panel", "steel", "truck_side", 10, 85, 12)
			if (lx == 1)
				C.set_edge("E", ly == 2 ? "door_panel" : "body_panel", "steel", "truck_side", 10, 85, 12)
			if (ly == 2)
				C.set_roof("sheet_roof", "steel", "truck_cab", 1, 14)
			if (ly == 0 || ly == 1 || ly == 3)
				C.set_undercarriage("heavy_axle", "steel", "heavy_wheel", ly <= 1, 28)
			if (ly <= 1)
				C.add_slot_part("cargo", "cargo_bed", "planks", null, 20, list("cargo_slots" = 4))
	BP.get_cell(0, 3, 0).add_slot_part("engine", "engine_diesel", "steel", null, 160, list("horsepower" = 160))
	BP.get_cell(1, 3, 0).add_slot_part("drivetrain", "gearbox_heavy", "steel", null, 70, list("gears" = 6))
	BP.get_cell(0, 2, 0).add_slot_part("seat", "driver_seat", "cloth", null, 18, list("helm" = 1, "seats" = 1))
	BP.get_cell(1, 2, 0).add_slot_part("fuel", "fuel_tank", "steel", null, 35, list("fuel_cap" = 120))
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "diesel", 160, 0, "0,3,0")
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "gearbox", 0, 0, "1,3,0")
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "axle_mid", 0, 70, "0,1,0")
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "axle_rear", 0, 70, "0,0,0")
	BP.add_bus_edge(ASSEMBLY_BUS_TORQUE, "diesel", "gearbox", TRUE, 160, 0, list("0,3,0", "1,3,0"))
	BP.add_bus_edge(ASSEMBLY_BUS_TORQUE, "gearbox", "axle_mid", TRUE, 140, 0, list("1,2,0", "0,2,0"))
	BP.add_bus_edge(ASSEMBLY_BUS_TORQUE, "axle_mid", "axle_rear", TRUE, 80, 0, list("0,1,0"))
	BP.add_bus_node(ASSEMBLY_BUS_FUEL, "tank", 40, 0, "1,2,0")
	BP.add_bus_node(ASSEMBLY_BUS_FUEL, "diesel", 0, 20, "0,3,0")
	BP.add_bus_edge(ASSEMBLY_BUS_FUEL, "tank", "diesel", TRUE, 40, 0, list("1,2,0", "0,2,0"))
	return BP

/proc/_civ13_preset_bus_transit()
	var/datum/assembly_blueprint/BP = assembly_blueprint_new("Transit Bus", "vehicle", ASSEMBLY_BODY_MOBILE_GRID)
	BP.preset_id = "bus_transit"
	BP.skin = "transit_bus"
	for (var/ly in list(0, 1, 2, 3, 4))
		for (var/lx in list(0, 1))
			var/datum/assembly_cell_spec/C = BP.set_cell(lx, ly, 0, "steel_frame", "steel", "bus_floor", 40)
			C.set_roof("sheet_roof", "steel", "bus_roof", 1, 14)
			if (ly == 4)
				C.set_edge("N", "windshield", "glass", "bus_front", 5, 50, 10)
			if (ly == 0)
				C.set_edge("S", "body_panel", "steel", "bus_rear", 10, 80, 12)
			if (lx == 0)
				C.set_edge("W", (ly == 1 || ly == 4) ? "door_panel" : "body_panel", "steel", "bus_side", 8, 70, 10)
			if (lx == 1)
				C.set_edge("E", "body_panel", "steel", "bus_side", 8, 70, 10)
			if (ly == 1 || ly == 4)
				C.set_undercarriage("heavy_axle", "steel", "bus_wheel", ly == 1, 26)
			if (ly >= 1 && ly <= 3)
				C.add_slot_part("seat", "passenger_seat", "cloth", null, 14, list("seats" = 2))
	BP.get_cell(0, 4, 0).add_slot_part("seat", "driver_seat", "cloth", null, 18, list("helm" = 1, "seats" = 1))
	BP.get_cell(0, 0, 0).add_slot_part("engine", "engine_diesel", "steel", null, 170, list("horsepower" = 180))
	BP.get_cell(1, 0, 0).add_slot_part("fuel", "fuel_tank", "steel", null, 35, list("fuel_cap" = 140))
	BP.get_cell(1, 0, 0).add_slot_part("power", "battery_bank", "steel", null, 25, list("battery" = 40))
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "rear_engine", 180, 0, "0,0,0")
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "drive_axle", 0, 140, "0,1,0")
	BP.add_bus_edge(ASSEMBLY_BUS_TORQUE, "rear_engine", "drive_axle", TRUE, 180, 0, list("0,0,0", "0,1,0"))
	BP.add_bus_node(ASSEMBLY_BUS_FUEL, "tank", 40, 0, "1,0,0")
	BP.add_bus_node(ASSEMBLY_BUS_FUEL, "rear_engine", 0, 22, "0,0,0")
	BP.add_bus_edge(ASSEMBLY_BUS_FUEL, "tank", "rear_engine", TRUE, 40, 0, list("1,0,0"))
	BP.add_bus_node(ASSEMBLY_BUS_POWER, "battery", 40, 0, "1,0,0")
	BP.add_bus_node(ASSEMBLY_BUS_POWER, "cabin_lights", 0, 15, "0,4,0")
	BP.add_bus_edge(ASSEMBLY_BUS_POWER, "battery", "cabin_lights", FALSE, 30, 0, list("1,1,0", "1,2,0", "1,3,0"))
	return BP

/proc/_civ13_preset_tank_medium()
	var/datum/assembly_blueprint/BP = assembly_blueprint_new("Medium Tank", "vehicle", ASSEMBLY_BODY_MOBILE_GRID)
	BP.preset_id = "tank_medium"
	BP.skin = "armoured_olive"
	for (var/ly in list(0, 1, 2))
		for (var/lx in list(0, 1, 2))
			var/datum/assembly_cell_spec/C = BP.set_cell(lx, ly, 0, "armour_hull", "steel", "tank_hull", 120)
			C.set_roof("armour_deck", "steel", "tank_deck", 2, 40)
			if (ly == 2)
				C.set_edge("N", "armour_plate", "steel", "glacis", 45, 220, 45)
			if (ly == 0)
				C.set_edge("S", "armour_plate", "steel", "rear_hull", 25, 160, 30)
			if (lx == 0)
				C.set_edge("W", "armour_plate", "steel", "side_skirt", 35, 190, 35)
				C.set_undercarriage("steel_track", "steel", "track_left", TRUE, 60)
			if (lx == 2)
				C.set_edge("E", "armour_plate", "steel", "side_skirt", 35, 190, 35)
				C.set_undercarriage("steel_track", "steel", "track_right", TRUE, 60)
	BP.get_cell(1, 0, 0).add_slot_part("engine", "engine_diesel", "steel", null, 280, list("horsepower" = 350))
	BP.get_cell(1, 0, 0).add_slot_part("cooling", "radiator", "iron", null, 30, list("cooling" = 80))
	BP.get_cell(0, 0, 0).add_slot_part("fuel", "fuel_tank", "steel", null, 55, list("fuel_cap" = 200))
	BP.get_cell(2, 0, 0).add_slot_part("drivetrain", "gearbox_heavy", "steel", null, 110, list("gears" = 5))
	BP.get_cell(1, 1, 0).add_slot_part("turret", "turret_ring_75mm", "steel", null, 240, list("firepower" = 75, "turret" = 1))
	BP.get_cell(1, 2, 0).add_slot_part("seat", "driver_seat", "steel", null, 25, list("helm" = 1, "seats" = 1))
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "diesel", 350, 0, "1,0,0")
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "gearbox", 0, 0, "2,0,0")
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "track_l", 0, 150, "0,1,0")
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "track_r", 0, 150, "2,1,0")
	BP.add_bus_edge(ASSEMBLY_BUS_TORQUE, "diesel", "gearbox", TRUE, 350, 0, list("1,0,0", "2,0,0"))
	BP.add_bus_edge(ASSEMBLY_BUS_TORQUE, "gearbox", "track_l", TRUE, 175, 0, list("1,1,0"))
	BP.add_bus_edge(ASSEMBLY_BUS_TORQUE, "gearbox", "track_r", TRUE, 175, 0, list("2,1,0"))
	BP.add_bus_node(ASSEMBLY_BUS_FUEL, "tank", 60, 0, "0,0,0")
	BP.add_bus_node(ASSEMBLY_BUS_FUEL, "diesel", 0, 40, "1,0,0")
	BP.add_bus_edge(ASSEMBLY_BUS_FUEL, "tank", "diesel", TRUE, 60, 0, list("0,0,0", "1,0,0"))
	BP.add_bus_node(ASSEMBLY_BUS_FLUID, "rad", 80, 0, "1,0,0")
	BP.add_bus_node(ASSEMBLY_BUS_FLUID, "diesel", 0, 60, "1,0,0")
	BP.add_bus_edge(ASSEMBLY_BUS_FLUID, "rad", "diesel", FALSE, 80, 0, list("1,0,0"))
	BP.add_bus_node(ASSEMBLY_BUS_SIGNAL, "driver", 0, 0, "1,2,0")
	BP.add_bus_node(ASSEMBLY_BUS_SIGNAL, "turret", 0, 0, "1,1,0")
	BP.add_bus_node(ASSEMBLY_BUS_SIGNAL, "diesel", 0, 0, "1,0,0")
	BP.add_bus_edge(ASSEMBLY_BUS_SIGNAL, "driver", "turret", TRUE, 0, 0, list("1,1,0"))
	BP.add_bus_edge(ASSEMBLY_BUS_SIGNAL, "driver", "diesel", TRUE, 0, 0, list("1,1,0"))
	BP.add_bus_node(ASSEMBLY_BUS_LOAD, "hull_base", 500, 0, "1,1,0")
	BP.add_bus_node(ASSEMBLY_BUS_LOAD, "turret_ring", 0, 240, "1,1,0")
	BP.add_bus_edge(ASSEMBLY_BUS_LOAD, "hull_base", "turret_ring", TRUE, 500, 0, list("1,1,0"))
	return BP

/proc/_civ13_preset_plane_prop()
	// Non-rectangular T/cross polygon: nose (0,2), fuselage (0,1), tail (0,0),
	// port wing (-1,1) & (-2,1), starboard wing (1,1) & (2,1).
	var/datum/assembly_blueprint/BP = assembly_blueprint_new("Propeller Monoplane", "aircraft", ASSEMBLY_BODY_MOBILE_GRID)
	BP.preset_id = "plane_prop"
	BP.skin = "aero_silver"
	var/list/coords = list(
		list(0, 2), list(0, 1), list(0, 0),
		list(-2, 1), list(-1, 1), list(1, 1), list(2, 1),
	)
	for (var/list/pt in coords)
		var/lx = pt[1]
		var/ly = pt[2]
		var/datum/assembly_cell_spec/C = BP.set_cell(lx, ly, 0, "aero_frame", "aluminium", "aero_skin", 22)
		if (ly == 2)
			C.set_edge("N", "aero_skin", "aluminium", "cowling", 4, 50, 8)
			C.set_undercarriage("landing_gear", "aluminium", "nose_gear", FALSE, 12)
		if (lx == 0 && ly == 1)
			C.set_roof("canopy_glass", "glass", "cockpit_canopy", 1, 10)
		if (lx != 0)
			C.set_edge("N", "aero_skin", "aluminium", "wing_leading", 3, 45, 6)
			C.set_edge("S", "aero_skin", "aluminium", "wing_trailing", 2, 40, 5)
			C.add_slot_part("wing", "wing_surface", "aluminium", null, 12, list("lift" = 110))
	BP.get_cell(0, 2, 0).add_slot_part("engine", "engine_aero", "aluminium", null, 85, list("horsepower" = 220, "thrust" = 200))
	BP.get_cell(0, 1, 0).add_slot_part("seat", "helm_console", "aluminium", null, 20, list("helm" = 1, "avionics" = 1))
	BP.get_cell(-1, 1, 0).add_slot_part("fuel", "fuel_tank", "aluminium", null, 20, list("fuel_cap" = 80))
	BP.get_cell(1, 1, 0).add_slot_part("fuel", "fuel_tank", "aluminium", null, 20, list("fuel_cap" = 80))
	BP.get_cell(0, 0, 0).add_slot_part("tail", "tail_stabilizer", "aluminium", null, 18, list("lift" = 40, "stability" = 1))
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "aero_engine", 220, 0, "0,2,0")
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "propeller", 0, 180, "0,2,0")
	BP.add_bus_edge(ASSEMBLY_BUS_TORQUE, "aero_engine", "propeller", TRUE, 220, 0, list("0,2,0"))
	BP.add_bus_node(ASSEMBLY_BUS_FUEL, "tank_port", 25, 0, "-1,1,0")
	BP.add_bus_node(ASSEMBLY_BUS_FUEL, "tank_stbd", 25, 0, "1,1,0")
	BP.add_bus_node(ASSEMBLY_BUS_FUEL, "aero_engine", 0, 30, "0,2,0")
	BP.add_bus_edge(ASSEMBLY_BUS_FUEL, "tank_port", "aero_engine", TRUE, 25, 0, list("0,1,0"))
	BP.add_bus_edge(ASSEMBLY_BUS_FUEL, "tank_stbd", "aero_engine", TRUE, 25, 0, list("0,1,0"))
	BP.add_bus_node(ASSEMBLY_BUS_SIGNAL, "cockpit", 0, 0, "0,1,0")
	BP.add_bus_node(ASSEMBLY_BUS_SIGNAL, "aero_engine", 0, 0, "0,2,0")
	BP.add_bus_node(ASSEMBLY_BUS_SIGNAL, "tail", 0, 0, "0,0,0")
	BP.add_bus_edge(ASSEMBLY_BUS_SIGNAL, "cockpit", "aero_engine", TRUE, 0, 0, list("0,1,0"))
	BP.add_bus_edge(ASSEMBLY_BUS_SIGNAL, "cockpit", "tail", TRUE, 0, 0, list("0,0,0"))
	return BP

/proc/_civ13_preset_ship_patrol()
	// Tapered patrol boat polygon: bow (0,4), forward (-1..1,3), mid (-1..1,2), aft (-1..1,1), transom (0,0).
	var/datum/assembly_blueprint/BP = assembly_blueprint_new("Patrol Boat", "naval", ASSEMBLY_BODY_MOBILE_GRID)
	BP.preset_id = "ship_patrol"
	BP.skin = "naval_grey"
	var/list/coords = list(
		list(0, 4),
		list(-1, 3), list(0, 3), list(1, 3),
		list(-1, 2), list(0, 2), list(1, 2),
		list(-1, 1), list(0, 1), list(1, 1),
		list(0, 0),
	)
	for (var/list/pt in coords)
		var/lx = pt[1]
		var/ly = pt[2]
		var/datum/assembly_cell_spec/C = BP.set_cell(lx, ly, 0, "ship_hull", "steel", "naval_deck", 70)
		C.set_undercarriage("keel_bilge", "steel", "steel_keel", ly == 0, 35)
		if (lx == -1 || (lx == 0 && (ly == 4 || ly == 0)))
			C.set_edge("W", "hull_plate", "steel", "naval_hull", 18, 130, 22)
		if (lx == 1 || (lx == 0 && (ly == 4 || ly == 0)))
			C.set_edge("E", "hull_plate", "steel", "naval_hull", 18, 130, 22)
		if (ly == 2)
			C.set_roof("weather_deck", "steel", "bridge_roof", 1, 20)
	BP.get_cell(0, 2, 0).add_slot_part("bridge", "helm_console", "steel", null, 35, list("helm" = 1, "radar" = 1))
	BP.get_cell(0, 1, 0).add_slot_part("engine", "engine_diesel", "steel", null, 220, list("horsepower" = 300))
	BP.get_cell(-1, 1, 0).add_slot_part("fuel", "fuel_tank", "steel", null, 50, list("fuel_cap" = 240))
	BP.get_cell(1, 1, 0).add_slot_part("power", "battery_bank", "steel", null, 45, list("battery" = 60))
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "marine_diesel", 300, 0, "0,1,0")
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "screw", 0, 240, "0,0,0")
	BP.add_bus_edge(ASSEMBLY_BUS_TORQUE, "marine_diesel", "screw", TRUE, 300, 0, list("0,1,0", "0,0,0"))
	BP.add_bus_node(ASSEMBLY_BUS_FUEL, "bunker", 80, 0, "-1,1,0")
	BP.add_bus_node(ASSEMBLY_BUS_FUEL, "marine_diesel", 0, 50, "0,1,0")
	BP.add_bus_edge(ASSEMBLY_BUS_FUEL, "bunker", "marine_diesel", TRUE, 80, 0, list("0,1,0"))
	BP.add_bus_node(ASSEMBLY_BUS_POWER, "gen_bus", 60, 0, "1,1,0")
	BP.add_bus_node(ASSEMBLY_BUS_POWER, "bridge", 0, 25, "0,2,0")
	BP.add_bus_edge(ASSEMBLY_BUS_POWER, "gen_bus", "bridge", FALSE, 60, 0, list("0,2,0"))
	return BP

/proc/_civ13_preset_sub_coastal()
	var/datum/assembly_blueprint/BP = assembly_blueprint_new("Coastal Submarine", "submarine", ASSEMBLY_BODY_MOBILE_GRID)
	BP.preset_id = "sub_coastal"
	BP.skin = "sub_slate"
	for (var/ly in list(0, 1, 2, 3))
		for (var/lx in list(0, 1))
			var/datum/assembly_cell_spec/C = BP.set_cell(lx, ly, 0, "pressure_hull", "steel", "sub_deck", 95)
			C.set_roof("armour_deck", "steel", "sub_casing", 2, 30)
			C.set_undercarriage("ballast_keel", "steel", "sub_keel", ly == 0, 45)
			if (lx == 0)
				C.set_edge("W", "pressure_plate", "steel", "sub_hull", 30, 180, 30)
			if (lx == 1)
				C.set_edge("E", "pressure_plate", "steel", "sub_hull", 30, 180, 30)
			if (ly == 3)
				C.set_edge("N", "pressure_plate", "steel", "sub_bow", 32, 190, 32)
			if (ly == 0)
				C.set_edge("S", "pressure_plate", "steel", "sub_stern", 28, 170, 28)
	BP.get_cell(0, 2, 0).add_slot_part("bridge", "helm_console", "steel", null, 35, list("helm" = 1, "sonar" = 1))
	BP.get_cell(1, 2, 0).add_slot_part("ballast", "ballast_pump", "steel", null, 55, list("ballast" = 100))
	BP.get_cell(0, 1, 0).add_slot_part("power", "battery_bank", "steel", null, 120, list("battery" = 160))
	BP.get_cell(0, 0, 0).add_slot_part("engine", "engine_electric", "steel", null, 140, list("horsepower" = 200))
	BP.add_bus_node(ASSEMBLY_BUS_POWER, "battery", 160, 0, "0,1,0")
	BP.add_bus_node(ASSEMBLY_BUS_POWER, "motor", 0, 100, "0,0,0")
	BP.add_bus_node(ASSEMBLY_BUS_POWER, "sonar", 0, 20, "0,2,0")
	BP.add_bus_edge(ASSEMBLY_BUS_POWER, "battery", "motor", TRUE, 120, 0, list("0,1,0", "0,0,0"))
	BP.add_bus_edge(ASSEMBLY_BUS_POWER, "battery", "sonar", TRUE, 40, 0, list("0,2,0"))
	BP.add_bus_node(ASSEMBLY_BUS_FLUID, "ballast_pump", 100, 0, "1,2,0")
	BP.add_bus_node(ASSEMBLY_BUS_FLUID, "trim_tank", 0, 80, "1,0,0")
	BP.add_bus_edge(ASSEMBLY_BUS_FLUID, "ballast_pump", "trim_tank", FALSE, 100, 0, list("1,1,0"))
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "motor", 200, 0, "0,0,0")
	BP.add_bus_node(ASSEMBLY_BUS_TORQUE, "prop_shaft", 0, 180, "1,0,0")
	BP.add_bus_edge(ASSEMBLY_BUS_TORQUE, "motor", "prop_shaft", TRUE, 200, 0, list("0,0,0", "1,0,0"))
	return BP

/proc/_civ13_preset_house_cottage()
	var/datum/assembly_blueprint/BP = assembly_blueprint_new("Timber Cottage", "building", ASSEMBLY_BODY_STATIC)
	BP.preset_id = "house_cottage"
	BP.skin = "timber_frame"
	for (var/ly in list(0, 1, 2))
		for (var/lx in list(0, 1, 2))
			var/datum/assembly_cell_spec/G = BP.set_cell(lx, ly, 0, "stone_floor", "iron", "flagstone", 80)
			G.set_undercarriage("foundation_footing", "iron", "stone_footing", FALSE, 50)
			if (ly == 2)
				G.set_edge("N", lx == 1 ? "window_wall" : "timber_wall", "wood", "cottage_wall", 12, 100, 20)
			if (ly == 0)
				G.set_edge("S", lx == 1 ? "timber_door" : "timber_wall", "wood", "cottage_wall", 12, 100, 20)
			if (lx == 0)
				G.set_edge("W", "timber_wall", "wood", "cottage_wall", 12, 100, 20)
			if (lx == 2)
				G.set_edge("E", "timber_wall", "wood", "cottage_wall", 12, 100, 20)
			if ((lx == 0 || lx == 2) && (ly == 0 || ly == 2))
				G.add_slot_part("support", "column_post", "wood", null, 25, list("load_support" = 100))
			var/datum/assembly_cell_spec/U = BP.set_cell(lx, ly, 1, "wood_floor", "planks", "oak_plank", 45)
			U.set_roof("timber_roof", "planks", "shingle_roof", 1, 30)
			if (ly == 2)
				U.set_edge("N", "timber_wall", "wood", "cottage_wall", 10, 80, 18)
			if (ly == 0)
				U.set_edge("S", "window_wall", "wood", "cottage_wall", 10, 80, 18)
			if (lx == 0)
				U.set_edge("W", "timber_wall", "wood", "cottage_wall", 10, 80, 18)
			if (lx == 2)
				U.set_edge("E", "timber_wall", "wood", "cottage_wall", 10, 80, 18)
	BP.add_bus_node(ASSEMBLY_BUS_LOAD, "foundation", 400, 0, "0,0,0")
	BP.add_bus_node(ASSEMBLY_BUS_LOAD, "upper_deck", 0, 220, "0,0,1")
	BP.add_bus_edge(ASSEMBLY_BUS_LOAD, "foundation", "upper_deck", TRUE, 400, 0, list("0,0,0", "0,0,1"))
	return BP

/proc/_civ13_preset_furniture_armchair()
	var/datum/assembly_blueprint/BP = assembly_blueprint_new("Upholstered Armchair", "furniture", ASSEMBLY_BODY_SINGLE_ATOM)
	BP.preset_id = "furniture_armchair"
	BP.skin = "walnut"
	var/datum/assembly_cell_spec/C = BP.set_cell(0, 0, 0, "furniture_frame", "wood", "walnut", 14)
	C.set_slot_capacity("seat", 1)
	C.set_slot_capacity("back", 1)
	C.add_slot_part("seat", "upholstery_seat", "cloth", "crimson", 3, list("comfort" = 2))
	C.add_slot_part("back", "upholstery_back", "cloth", "crimson", 2, list("comfort" = 1))
	return BP

/proc/_civ13_preset_computer_minicomputer()
	var/datum/assembly_blueprint/BP = assembly_blueprint_new("Minicomputer", "computer", ASSEMBLY_BODY_SINGLE_ATOM)
	BP.preset_id = "computer_minicomputer"
	BP.skin = "1980_computer"
	var/datum/assembly_cell_spec/C = BP.set_cell(0, 0, 0, "computer_chassis", "steel", "1980_computer", 28)
	C.set_slot_capacity("cpu", 1)
	C.set_slot_capacity("drive", 1)
	C.set_slot_capacity("media", 1)
	C.set_slot_capacity("network", 1)
	C.set_slot_capacity("expansion", 2)
	C.add_slot_part("cpu", "cpu_tier1", "electronics", null, 2, list("compute" = 1))
	C.add_slot_part("drive", "drive_tape", "steel", null, 4, list("storage" = 1))
	C.add_slot_part("media", "media_diskette", "electronics", null, 2, list("media" = 1))
	C.add_slot_part("network", "net_transceiver", "electronics", null, 2, list("network" = 1))
	BP.add_bus_node(ASSEMBLY_BUS_POWER, "psu", 10, 0, "0,0,0")
	BP.add_bus_node(ASSEMBLY_BUS_POWER, "board", 0, 6, "0,0,0")
	BP.add_bus_edge(ASSEMBLY_BUS_POWER, "psu", "board", TRUE, 10, 0, list("0,0,0"))
	BP.add_bus_node(ASSEMBLY_BUS_SIGNAL, "cpu", 0, 0, "0,0,0")
	BP.add_bus_node(ASSEMBLY_BUS_SIGNAL, "net", 0, 0, "0,0,0")
	BP.add_bus_edge(ASSEMBLY_BUS_SIGNAL, "cpu", "net", FALSE, 0, 0, list("0,0,0"))
	return BP

/proc/_civ13_preset_gun_service_rifle()
	var/datum/assembly_blueprint/BP = assembly_blueprint_new("Service Rifle", "gun", ASSEMBLY_BODY_SINGLE_ATOM)
	BP.preset_id = "gun_service_rifle"
	BP.skin = "rifle_wood"
	var/datum/assembly_cell_spec/C = BP.set_cell(0, 0, 0, "gun_receiver_bed", "steel", "blued_steel", 3)
	C.set_slot_capacity("stock", 1)
	C.set_slot_capacity("receiver", 1)
	C.set_slot_capacity("feeding", 1)
	C.set_slot_capacity("barrel", 1)
	C.add_slot_part("stock", "gun_stock_wood", "wood", null, 1, list("stability" = 2))
	C.add_slot_part("receiver", "gun_receiver_bolt", "steel", null, 1, list("action" = 1))
	C.add_slot_part("feeding", "gun_feed_internal", "steel", null, 1, list("feed" = 1))
	C.add_slot_part("barrel", "gun_barrel_rifled", "steel", null, 1, list("accuracy" = 3))
	BP.meta = list("caliber" = "7.62mm", "look" = "rifle_wood")
	return BP

/// Returns the lazy map of preset_id -> canonical C13ASM/2 blueprint string.
/proc/assembly_presets()
	if (islist(_civ13_assembly_presets))
		return _civ13_assembly_presets
	var/list/reg = list()
	var/list/builders = list(
		"car_sedan" = GLOBAL_PROC_REF(_civ13_preset_car_sedan),
		"truck_cargo" = GLOBAL_PROC_REF(_civ13_preset_truck_cargo),
		"bus_transit" = GLOBAL_PROC_REF(_civ13_preset_bus_transit),
		"tank_medium" = GLOBAL_PROC_REF(_civ13_preset_tank_medium),
		"plane_prop" = GLOBAL_PROC_REF(_civ13_preset_plane_prop),
		"ship_patrol" = GLOBAL_PROC_REF(_civ13_preset_ship_patrol),
		"sub_coastal" = GLOBAL_PROC_REF(_civ13_preset_sub_coastal),
		"house_cottage" = GLOBAL_PROC_REF(_civ13_preset_house_cottage),
		"furniture_armchair" = GLOBAL_PROC_REF(_civ13_preset_furniture_armchair),
		"computer_minicomputer" = GLOBAL_PROC_REF(_civ13_preset_computer_minicomputer),
		"gun_service_rifle" = GLOBAL_PROC_REF(_civ13_preset_gun_service_rifle),
	)
	for (var/pid in builders)
		var/datum/assembly_blueprint/BP = call(builders[pid])()
		if (istype(BP))
			reg[pid] = BP.encode()
			qdel(BP)
	_civ13_assembly_presets = reg
	return _civ13_assembly_presets

/// Decodes preset_id from the declarative C13ASM/2 registry into a fresh /datum/assembly_blueprint.
/proc/assembly_preset(preset_id)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly_blueprint
#endif
	var/list/reg = assembly_presets()
	var/code = reg[preset_id]
	if (!istext(code))
		return null
	return assembly_codec_decode(code)
