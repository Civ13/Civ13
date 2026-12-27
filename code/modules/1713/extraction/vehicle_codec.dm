// Account vehicles use an explicit bounded graph, never arbitrary world vars.
// Passengers, movement callbacks and external machinery references are omitted
// by policy or rejected before serialization, rather than restored as state.
/obj
	var/tmp/extraction_vehicle_part_id

/obj/effect/get_saved_vars()
	. = ..()
	if (extraction_vehicle_part_id) . |= "extraction_vehicle_part_id"
	// A marking or dirt on a storey's floor: only its level says which storey (floor_decal.dm).
	if (storey_from_hide_level(invisibility)) . |= list("invisibility", "layer")

// Car, tank and aircraft axes share the same bounded graph.
/// Returns TRUE when path is a car, tank (heavy), aircraft or frame ship vehicle axis.
/proc/extraction_vehicle_axis_path(path)
	return ispath(path, /obj/structure/vehicleparts/axis/car) || ispath(path, /obj/structure/vehicleparts/axis/heavy) || ispath(path, /obj/structure/vehicleparts/axis/aircraft) || ispath(path, /obj/structure/vehicleparts/axis/ship)

// Frame ships (rudder axes on ship frames, submarines too) are bigger and
// steer from a ship's wheel rather than a driver's seat.
/// Returns TRUE when path is a frame ship's axis, a submarine's included.
/proc/extraction_vehicle_ship_path(path)
	return ispath(path, /obj/structure/vehicleparts/axis/ship)

/// Returns TRUE when path is a ship frame (a hull section of a frame ship).
/proc/extraction_vehicle_hull_path(path)
	return ispath(path, /obj/structure/vehicleparts/frame/ship)

/// Returns TRUE when path is a fitting bolted to a frame ship: her wheel or a submarine station or fitting.
/proc/extraction_vehicle_ship_fitting_path(path)
	return ispath(path, /obj/structure/vehicleparts/shipwheel) || ispath(path, /obj/structure/vehicleparts/sub_station) || ispath(path, /obj/structure/vehicleparts/sub_fitting)

/// Returns TRUE when path is a car, tank or aircraft driver seat.
/proc/extraction_vehicle_driver_path(path)
	return ispath(path, /obj/structure/bed/chair/drivers/car) || ispath(path, /obj/structure/bed/chair/drivers/tank) || ispath(path, /obj/structure/bed/chair/drivers/aircraft) || path == /obj/structure/bed/chair/drivers

/// Returns TRUE when path is a land vehicle frame: a car's, wood frame, a tank's or an aircraft's, not a ship's.
/proc/extraction_vehicle_frame_path(path)
	return ispath(path, /obj/structure/vehicleparts/frame) && !ispath(path, /obj/structure/vehicleparts/frame/ship)

/datum/extraction_vehicle_codec
	var/last_error
	// Vehicle storage parks on roads and runways: non-dense covers and stains
	// under the footprint are ground, not cargo. Extraction keeps the strict bay.
	var/ignore_ground = FALSE
	// A plane flying in from another land (aircraft_crossing.dm) is built in open sky.
	var/allow_sky = FALSE
	// Built up in the sky storey over the ground (aircraft_surface_flight.dm): any open tile, whatever stands on it.
	var/aloft = FALSE
	// Written down where it stands and built there again (streamed_ground/ground_vehicles.dm).
	var/in_place = FALSE
	var/list/objects
	var/list/index
	// Everything the last decode() built, so a caller can mark it for saving.
	var/list/built
	var/list/saved_should_save
	proc/fail(message)
		if (saved_should_save)
			for (var/obj/O in saved_should_save)
				if (!QDELETED(O))
					O.should_save = saved_should_save[O]
			saved_should_save = null
		last_error = message
		objects = null
		index = null
		return null
	proc/supported(path)
		if (vehicle_crossing_wire_kind(path)) return TRUE
		if (ispath(path, /obj/structure/bed/chair)) return extraction_vehicle_driver_path(path) || ispath(path, /obj/structure/bed/chair/carseat) || ispath(path, /obj/structure/bed/chair/office) || ispath(path, /obj/structure/bed/chair/mgunner) || ispath(path, /obj/structure/bed/chair/gunner) || ispath(path, /obj/structure/bed/chair/loader) || ispath(path, /obj/structure/bed/chair/commander) || path == /obj/structure/bed/chair
		return extraction_vehicle_axis_path(path) || extraction_vehicle_frame_path(path) || extraction_vehicle_hull_path(path) || extraction_vehicle_ship_fitting_path(path) || ispath(path, /obj/item/sail) || ispath(path, /obj/structure/vehicleparts/movement) || ispath(path, /obj/structure/vehicleparts/license_plate) || ispath(path, /obj/structure/engine/internal) || ispath(path, /obj/structure/engine/external/steam) || ispath(path, /obj/structure/heatsource) || ispath(path, /obj/structure/bed/chair) || ispath(path, /obj/structure/table/carboot) || ispath(path, /obj/item/vehicleparts/wheel/modular) || ispath(path, /obj/item/weapon/reagent_containers/glass/barrel/fueltank) || path == /obj/effect/pseudovehicle || ispath(path, /obj/structure/emergency_lights) || ispath(path, /obj/structure/vehicle_stairs) || ispath(path, /obj/structure/vehicle_lever_board) || ispath(path, /obj/structure/vehicle_joint)
	proc/scalars(path)
		var/list/fields = list("name", "desc", "dir", "color", "icon_state", "anchored", "density", "opacity")
		if (ispath(path, /obj/structure/vehicleparts/axis)) fields |= list("vehicle_type", "speeds", "maxpower", "maxdist", "turntimer", "doorcode", "reg_number", "reverse", "keyed_vehicle_id", "key_generation", "experimental_node", "experimental_use_left", "battery_charge", "hand_built", "vehicle_sheet_code", "ignition", "alarmed", "engine_state", "exhaust_state", "covered_deck", "wreck", "body_make", "speed_class")
		if (ispath(path, /obj/structure/vehicleparts/axis/aircraft)) fields |= list("takeoff_roll", "rough_takeoff_roll")
		if (ispath(path, /obj/structure/vehicleparts/frame)) fields |= list("resistance", "doorcode", "noroof", "removesroof", "override_roof_icon", "override_frame_icon", "broken", "override_color", "hasoverlay", "headlight", "door_unlocked", "sunroof", "upper_deck", "headlight_switched_off")
		if (ispath(path, /obj/structure/vehicleparts/movement)) fields |= list("broken", "reversed", "ntype", "base_icon", "movement_icon", "type_name", "condition", "upgrade")
		if (ispath(path, /obj/structure/vehicleparts/license_plate)) fields |= "reg_number"
		if (ispath(path, /obj/structure/emergency_lights)) fields |= list("atype", "centered", "pol_color")
		if (ispath(path, /obj/structure/vehicle_joint)) fields |= list("position", "side_dir")
		if (ispath(path, /obj/structure/vehicle_joint/wing_fold)) fields |= "fold_rel"
		if (ispath(path, /obj/structure/engine/internal)) fields |= list("engineclass", "broken", "weight", "maxpower", "fuelefficiency", "enginesize")
		switch (vehicle_crossing_wire_kind(path))
			if ("cable") fields += list("d1", "d2", "tiledir", "cable_color", "tilepos")
			if ("lamp") fields += list("lamp_inside", "lamp_broken")
			if ("battery") fields += list("stored_energy", "assembled", "commissioned", "electrodes_ready")
		// A traction engine's steam engine and its furnace (traction_engine.dm).
		if (ispath(path, /obj/structure/engine/external/steam)) fields |= list("engineclass", "broken", "weight", "defaultmaxpower")
		if (ispath(path, /obj/structure/heatsource)) fields |= list("fuel", "on")
		// Frame ships: the anchor, the wheel, the masts and their canvas, and a submarine's systems.
		if (extraction_vehicle_ship_path(path)) fields |= "anchor"
		if (ispath(path, /obj/structure/vehicleparts/axis/ship/submarine)) fields |= list("submerged", "hull_class", "stripe_color", "battery", "floodlights", "hull_rating", "hull_leaks", "air_bank")
		if (ispath(path, /obj/structure/vehicleparts/shipwheel)) fields |= list("sails_on", "reversed")
		if (ispath(path, /obj/structure/vehicleparts/movement/sail)) fields |= list("sails_on", "canvas", "torn", "chafe", "aback", "crows_nest")
		// Aircraft maintenance (aircraft_maintenance.dm).
		if (ispath(path, /obj/structure/vehicleparts/frame/car/aircraft)) fields |= list("blade_condition", "canopy_cracked")
		return fields
	// Scalars added after records were first stored: a record without them
	// still loads, and the part keeps what a new one has.
	proc/optional_scalars(path)
		var/list/fields = list()
		if (ispath(path, /obj/structure/vehicleparts/axis)) fields += list("battery_charge", "hand_built", "vehicle_sheet_code", "ignition", "alarmed", "engine_state", "exhaust_state", "covered_deck", "wreck", "body_make", "speed_class")
		if (ispath(path, /obj/structure/vehicleparts/axis/aircraft)) fields += list("takeoff_roll", "rough_takeoff_roll")
		if (ispath(path, /obj/structure/vehicleparts/frame)) fields += list("headlight", "door_unlocked", "sunroof", "upper_deck", "headlight_switched_off")
		if (ispath(path, /obj/structure/vehicleparts/movement)) fields += list("condition", "upgrade")
		if (ispath(path, /obj/structure/vehicleparts/movement/sail)) fields += "crows_nest"
		if (ispath(path, /obj/structure/vehicleparts/frame/car/aircraft)) fields += list("blade_condition", "canopy_cracked")
		if (ispath(path, /obj/structure/emergency_lights)) fields += list("atype", "centered", "pol_color")
		if (ispath(path, /obj/structure/vehicle_joint)) fields += list("position", "side_dir")
		if (ispath(path, /obj/structure/vehicle_joint/wing_fold)) fields += "fold_rel"
		return fields
	proc/references(path)
		var/list/fields = list()
		if (ispath(path, /obj/structure/vehicleparts/axis)) fields |= list("engine", "wheel")
		if (ispath(path, /obj/structure/vehicleparts/frame)) fields |= list("axis", "mwheel", "lights")
		if (ispath(path, /obj/structure/vehicleparts/movement)) fields |= list("axis", "connected")
		if (ispath(path, /obj/structure/vehicleparts/license_plate)) fields |= "axis"
		if (ispath(path, /obj/structure/emergency_lights)) fields |= "control"
		if (ispath(path, /obj/structure/engine/internal)) fields |= "fueltank"
		if (ispath(path, /obj/structure/bed/chair/drivers)) fields |= list("axis", "wheel")
		if (ispath(path, /obj/item/vehicleparts/wheel/modular)) fields |= "control"
		if (path == /obj/effect/pseudovehicle) fields |= "link"
		if (ispath(path, /obj/structure/vehicleparts/shipwheel)) fields |= "ship"
		if (ispath(path, /obj/structure/vehicleparts/movement/sail)) fields |= "sails"
		switch (vehicle_crossing_wire_kind(path))
			if ("cable") fields += "wiring_frame"
			if ("lamp", "battery") fields += "powersource"
			if ("inlet") fields += list("wiring_frame", "powersource")
		return fields
	proc/optional_references(path)
		var/list/fields = list()
		if (ispath(path, /obj/structure/vehicleparts/frame)) fields += "lights"
		return fields
	proc/ref_lists(path)
		if (extraction_vehicle_ship_path(path)) return list("components", "wheels", "masts")
		return ispath(path, /obj/structure/vehicleparts/axis) ? list("components", "wheels") : list()
	proc/value_lists(path)
		return ispath(path, /obj/structure/vehicleparts/frame) ? list("w_front", "w_back", "w_left", "w_right") : list()
	proc/config_fields(kind)
		if (kind == "wheel") return list("name", "type_name", "icon_state", "base_icon_state", "movement_icon_state", "base_speed", "armor", "max_health", "current_health", "position", "side", "is_reversed")
		return list("wall_type", "icon_state", "opacity", "density", "armor", "max_health", "current_health", "can_open", "is_open")
	proc/scalar_valid(key, value)
		if (key == "keyed_vehicle_id") return isnull(value) || (istext(value) && length(value) == 32 && ckey(value) == value)
		if (key == "key_generation") return isnum(value) && round(value) == value && value >= 0 && value <= 1000000
		var/list/text_fields = list("name", "desc", "color", "icon_state", "vehicle_type", "reg_number", "override_roof_icon", "override_frame_icon", "override_color", "hasoverlay", "ntype", "base_icon", "movement_icon", "type_name", "engineclass", "wall_type", "tiledir", "cable_color", "tilepos", "base_icon_state", "movement_icon_state", "position", "side", "experimental_node", "upgrade", "hull_class", "stripe_color", "vehicle_sheet_code", "body_make", "speed_class", "atype", "pol_color", "fold_rel")
		if (isnull(value)) return TRUE
		if (key in text_fields) return istext(value) && length(value) <= 2048
		return isnum(value) && abs(value) <= 1000000
	proc/plain(value, depth = 0)
		if (isnull(value) || isnum(value)) return isnull(value) || abs(value) <= 1000000
		if (istext(value)) return length(value) <= 2048
		if (!islist(value) || depth >= 4) return FALSE
		var/list/L = value
		if (L.len > 32) return FALSE
		for (var/key in L)
			if (!plain(key, depth + 1) || (!isnum(key) && !isnull(key) && !plain(L[key], depth + 1))) return FALSE
		return TRUE
	proc/config(datum/D, kind)
		var/list/result = list()
		for (var/key in config_fields(kind))
			if (!(key in D.vars) || !plain(D.vars[key]) || islist(D.vars[key])) return null
			result[key] = D.vars[key]
		return result
	proc/encode(obj/structure/vehicleparts/axis/A, datum/extraction_vehicle_transfer/T = null, mutate_persistence = TRUE)
		last_error = null
		saved_should_save = null
		// A folded wing stands loose over the plane and isn't packed (vehicle_joints.dm).
		if (istype(A, /obj/structure/vehicleparts/axis/aircraft))
			var/obj/structure/vehicleparts/axis/aircraft/folded = A
			if (folded.wing_fold_refusal()) return fail("Spread the wings first")
		var/obj/item/vehicleparts/wheel/modular/held_wheel
		var/crossing = T && (T.ground_crew || T.flight_crew || T.deck_cargo)
		if (T)
			if (!crossing || T.axis != A) return fail("Invalid vehicle crossing capture")
			if (A.wheel && A.wheel.loc == A.driver)
				held_wheel = A.wheel
				if (!(held_wheel.drivingchair in T.parts))
					return fail(T.flight_crew ? "Control column has no seat aboard" : "The steering wheel has no seat aboard")
		else
			T = new
			T.ignore_ground = ignore_ground
			T.in_place = in_place ? src : null
			// Explicit legacy initial issuance for parked vehicles.
			if (!T.capture(A, TRUE, TRUE, TRUE)) return fail("Vehicle cannot be packed: [T.last_error]")
			// Whoever drives it holds its steering wheel.
			if (in_place && ismob(A.wheel?.loc) && (A.wheel.drivingchair in T.parts))
				held_wheel = A.wheel
		objects = list(A)
		objects |= T.parts - T.cargo - T.structures - T.turrets - T.turret_seats
		if (held_wheel)
			objects |= held_wheel
		for (var/obj/O in T.parts)
			if ((O in T.cargo) || (O in T.structures) || (O in T.turrets) || (O in T.turret_seats)) continue
			for (var/obj/child in O.contents)
				if (!extraction_light_drawing(child) && !(child in T.fitted))
					if (istype(O, /obj/structure/bed/chair/commander) && child == O:periscope) continue
					if (istype(O, /obj/structure/bed/chair/mgunner) && child == O:mg) continue
					objects |= child
		// A mast's sail lies rolled inside it.
		for (var/obj/structure/vehicleparts/movement/sail/S in objects.Copy())
			if (S.sails && S.sails.loc == S) objects |= S.sails
		var/air = istype(A, /obj/structure/vehicleparts/axis/aircraft)
		var/big = air || istype(A, /obj/structure/vehicleparts/axis/ship)
		if (objects.len > (big ? 256 : 128)) return fail("Vehicle exceeds part budget")
		index = list()
		for (var/i in 1 to objects.len) index[objects[i]] = i
		var/has_wiring = (locate(/obj/structure/cable) in objects) || (locate(/obj/structure/civ_generator/shore_port/inlet) in objects)
		var/list/wiring
		if (crossing && T.include_wiring && has_wiring)
			var/packed_wiring = pack_wiring(A)
			if (!islist(packed_wiring)) return fail(packed_wiring)
			wiring = packed_wiring
		var/list/nodes = list()
		for (var/obj/O in objects)
			if (!supported(O.type)) return fail("Unsupported vehicle part [O.type]")
			if (!crossing && !in_place && mutate_persistence)
				if (!saved_should_save) saved_should_save = list()
				saved_should_save[O] = O.should_save
				O.should_save = FALSE
			if (istype(O, /obj/structure/engine/internal) || istype(O, /obj/structure/engine/external/steam))
				var/obj/structure/engine/engine = O
				if (engine.connections.len && (isnull(wiring) || !istype(O, /obj/structure/engine/internal))) return fail("Engine has external power connections")
			var/id = O.extraction_vehicle_part_id || new_extraction_item_id()
			if (!crossing && mutate_persistence)
				O.extraction_vehicle_part_id = id
			var/atom/parent = O == held_wheel ? held_wheel.drivingchair : O.loc
			// The axis of a vehicle put together by hand or from a sheet stands on the
			// ground under its front left frame; it is written as fitted into that frame.
			if (O == A && isturf(parent) && !istype(A, /obj/structure/vehicleparts/axis/ship))
				for (var/obj/structure/vehicleparts/frame/F in parent)
					if (F.axis == A && index[F])
						parent = F
						break
			var/list/node = list("type" = "[O.type]", "id" = id, "parent" = index[parent] ? index[parent] : 0)
			if (!node["parent"])
				if (O.loc != get_turf(O)) return fail("Vehicle parent is outside the graph")
				node["dx"] = O.x - T.origin.x
				node["dy"] = O.y - T.origin.y
			var/list/values = list()
			for (var/key in scalars(O.type))
				if (!(key in O.vars)) continue
				// Left out unless set, so a land running older code still takes a ready-made vehicle.
				if ((key in list("hand_built", "vehicle_sheet_code", "ignition", "alarmed", "door_unlocked", "covered_deck", "wreck", "body_make", "speed_class", "sunroof", "upper_deck", "headlight_switched_off")) && (!O.vars[key] || !plain(O.vars[key]))) continue
				if ((key in list("engine_state", "exhaust_state", "takeoff_roll", "rough_takeoff_roll")) && isnull(O.vars[key])) continue
				if (!plain(O.vars[key]) || islist(O.vars[key])) return fail("Unsupported vehicle scalar [key]")
				values[key] = O.vars[key]
			node["scalars"] = values
			var/list/refs = list()
			var/list/opt_refs = optional_references(O.type)
			for (var/key in references(O.type))
				var/obj/target = O.vars[key]
				if (!target && (key in opt_refs)) continue
				if (target && !index[target]) return fail("Vehicle reference [key] leaves the graph")
				refs[key] = target ? index[target] : 0
			node["refs"] = refs
			var/list/lists = list()
			for (var/key in ref_lists(O.type))
				var/list/result = list()
				for (var/obj/target in O.vars[key])
					if (!index[target]) return fail("Vehicle list [key] leaves the graph")
					result += index[target]
				lists[key] = result
			for (var/key in value_lists(O.type))
				if (!plain(O.vars[key])) return fail("Invalid wall state")
				lists[key] = O.vars[key].Copy()
			node["lists"] = lists
			if (istype(O, /obj/structure/vehicleparts/movement))
				var/obj/structure/vehicleparts/movement/W = O
				if (W.wconfig) node["wheel_config"] = config(W.wconfig, "wheel")
			if (istype(O, /obj/structure))
				var/obj/structure/ST = O
				if (length(ST.vehicle_groups))
					if (!plain(ST.vehicle_groups)) return fail("Invalid vehicle_groups state")
					node["vehicle_groups"] = ST.vehicle_groups.Copy()
			if (istype(O, /obj/structure/bed/chair))
				var/obj/structure/bed/chair/CH = O
				if (length(CH.vehicle_buttons))
					if (!plain(CH.vehicle_buttons)) return fail("Invalid vehicle_buttons state")
					node["vehicle_buttons"] = CH.vehicle_buttons.Copy()
			if (istype(O, /obj/structure/vehicle_lever_board/cam_drum))
				var/obj/structure/vehicle_lever_board/cam_drum/CD = O
				if (length(CD.drum_steps))
					if (!plain(CD.drum_steps)) return fail("Invalid drum_steps state")
					var/list/steps = list()
					for (var/list/step in CD.drum_steps) steps += list(step.Copy())
					node["drum_steps"] = steps
			if (istype(O, /obj/structure/vehicle_lever_board/relay_panel))
				var/obj/structure/vehicle_lever_board/relay_panel/RP = O
				if (length(RP.relay_rules))
					if (!plain(RP.relay_rules)) return fail("Invalid relay_rules state")
					var/list/rules = list()
					for (var/list/rule in RP.relay_rules) rules += list(rule.Copy())
					node["relay_rules"] = rules
			if (istype(O, /obj/structure/vehicleparts/frame))
				var/obj/structure/vehicleparts/frame/F = O
				// Keep the strict schema-1 scalar map unchanged. Older readers
				// ignore these optional frame-node fields and can still load the vehicle.
				if (!isnull(F.hull_material)) node["hull_material"] = F.hull_material
				// Optional: walls shot down to a hole remember what they were until welded.
				if (length(F.breached_walls))
					var/list/breached = list()
					for (var/side in F.breached_walls)
						if (!(side in list("front", "back", "left", "right")) || !plain(F.breached_walls[side])) return fail("Invalid breach state")
						breached[side] = F.breached_walls[side]:Copy()
					node["breached"] = breached
				if (length(F.plated))
					if (!plain(F.plated)) return fail("Invalid plated state")
					node["plated"] = F.plated.Copy()
				if (length(F.wall_full))
					if (!plain(F.wall_full)) return fail("Invalid wall_full state")
					node["wall_full"] = F.wall_full.Copy()
				if (F.wheel_lock)
					var/datum/lock/WL = F.wheel_lock
					node["wheel_lock"] = list("kind" = WL.kind, "family" = WL.family, "code" = WL.code, "combo" = WL.combo, "locked" = WL.locked ? 1 : 0, "owner_name" = WL.owner_name, "item_type" = WL.item_type ? "[WL.item_type]" : null, "spring_wear" = WL.spring_wear)
			if (istype(O, /obj/item/weapon/reagent_containers/glass/barrel/fueltank))
				var/list/fuel = list()
				for (var/datum/reagent/R in O.reagents.reagent_list)
					if (!plain(R.data)) return fail("Unsupported fuel data")
					fuel += list(list("id" = R.id, "volume" = R.volume, "data" = R.data))
				node["fuel"] = fuel
				node["tank_capacity"] = O.reagents.maximum_volume
			nodes += list(node)
		var/list/record = list("schema" = 1, "id" = nodes[1]["id"], "nodes" = nodes, "cargo" = T.cargo_record)
		// Optional: crates and closets aboard; records without them still load.
		if (length(T.structure_record))
			record["structures"] = T.structure_record
		// Optional: turrets with their guns and crew seats.
		if (length(T.turret_record))
			record["turrets"] = T.turret_record
		// Optional: what an aircraft carries inside her sections.
		if (length(T.fitted_record))
			record["fitted"] = T.fitted_record
		if (!isnull(wiring))
			record["schema"] = 2
			record["wiring"] = wiring
		// Optional aircraft fields: older readers and records without them still load.
		if (air)
			var/obj/structure/vehicleparts/axis/aircraft/plane = A
			var/list/extra = list()
			for (var/obj/structure/engine/internal/E in plane.wing_engines())
				if (!index[E] || (E.fueltank && !index[E.fueltank])) return fail("Wing engine [E] is not aboard")
				if (E.connections.len) return fail("Engine has external power connections")
				extra += index[E]
			if (extra.len) record["extra_engines"] = extra
			record["aircraft"] = list("airframe_damage" = plane.airframe_damage, "altitude" = plane.altitude, "target_altitude" = plane.target_altitude)
			// Optional: how the airframe damage is shared out (aircraft_maintenance.dm).
			if (length(plane.section_damage))
				if (!plain(plane.section_damage)) return fail("Invalid airframe damage")
				record["sections"] = plane.section_damage.Copy()
		objects = null
		index = null
		if (!validate(record, !isnull(wiring)))
			return fail(last_error ? last_error : "Encoded vehicle failed schema validation")
		saved_should_save = null
		return record
	proc/config_valid(list/C, kind)
		if (!islist(C) || C.len != config_fields(kind).len) return FALSE
		for (var/key in C)
			if (!(key in config_fields(kind)) || !scalar_valid(key, C[key])) return !!fail("Invalid [kind] configuration field [key]")
		return TRUE
	proc/valid_index(value, count)
		return isnum(value) && round(value) == value && value >= 0 && value <= count
	proc/ref_type(key, path)
		switch (key)
			if ("axis", "link", "ship") return extraction_vehicle_axis_path(path)
			if ("masts") return ispath(path, /obj/structure/vehicleparts/movement/sail)
			if ("sails") return ispath(path, /obj/item/sail)
			if ("engine") return ispath(path, /obj/structure/engine/internal) || ispath(path, /obj/structure/engine/external/steam)
			if ("wheel") return ispath(path, /obj/item/vehicleparts/wheel/modular)
			if ("mwheel", "wheels") return ispath(path, /obj/structure/vehicleparts/movement)
			if ("lights") return ispath(path, /obj/structure/emergency_lights)
			if ("fueltank") return ispath(path, /obj/item/weapon/reagent_containers/glass/barrel/fueltank)
			if ("powersource") return wire_crossing_cable_path(path)
			if ("wiring_frame") return extraction_vehicle_frame_path(path) || extraction_vehicle_hull_path(path)
			if ("connected", "control") return extraction_vehicle_frame_path(path) || extraction_vehicle_hull_path(path)
			if ("components") return extraction_vehicle_frame_path(path) || extraction_vehicle_hull_path(path) || path == /obj/effect/pseudovehicle
		return FALSE
	proc/validate(list/record, include_wiring = FALSE)
		if (!islist(record) || (record["schema"] != 1 && (!include_wiring || record["schema"] != 2)) || !islist(record["nodes"]) || length(json_encode(record)) > 524288) return FALSE
		var/list/nodes = record["nodes"]
		var/air_root = islist(nodes) && nodes.len && islist(nodes[1]) && istext(nodes[1]["type"]) && ispath(text2path(nodes[1]["type"]), /obj/structure/vehicleparts/axis/aircraft)
		var/ship_root = islist(nodes) && nodes.len && islist(nodes[1]) && istext(nodes[1]["type"]) && extraction_vehicle_ship_path(text2path(nodes[1]["type"]))
		// The largest aircraft is nine sections each way (aircraft_large.dm); land vehicles reach 5x5.
		var/big = air_root || ship_root
		var/reach = big ? 8 : 5
		if (!nodes.len || nodes.len > (big ? 256 : 128) || !islist(nodes[1]) || !istext(nodes[1]["type"]) || nodes[1]["id"] != record["id"] || !extraction_vehicle_axis_path(text2path(nodes[1]["type"]))) return FALSE
		var/wired = record["schema"] == 2
		if (!wired && ("wiring" in record)) return FALSE
		var/list/ids = list()
		var/axes = 0
		// Check all nodes and parent indexes before following any graph edge.
		for (var/i in 1 to nodes.len)
			var/list/N = nodes[i]
			if (!islist(N) || !valid_index(N["parent"], nodes.len) || !istext(N["type"])) return FALSE
		for (var/i in 1 to nodes.len)
			var/list/N = nodes[i]
			if (!islist(N) || !istext(N["type"]) || !istext(N["id"]) || !length(N["id"]) || length(N["id"]) > 80 || ids[N["id"]]) return FALSE
			ids[N["id"]] = TRUE
			var/path = text2path(N["type"])
			if (!supported(path) || (!wired && vehicle_crossing_wire_kind(path)) || !valid_index(N["parent"], nodes.len)) return FALSE
			if (ispath(path, /obj/structure/vehicleparts/axis)) axes++
			var/parent = i
			for (var/depth in 1 to 9)
				parent = nodes[parent]["parent"]
				if (!parent) break
				if (!valid_index(parent, nodes.len) || parent == i || depth == 9) return FALSE
			if (!N["parent"] && (!isnum(N["dx"]) || !isnum(N["dy"]) || abs(N["dx"]) > reach || abs(N["dy"]) > reach || round(N["dx"]) != N["dx"] || round(N["dy"]) != N["dy"])) return FALSE
			var/list/S = N["scalars"]
			var/list/R = N["refs"]
			var/list/L = N["lists"]
			if (!islist(S) || !islist(R) || !islist(L)) return FALSE
			var/legacy_keys = ispath(path, /obj/structure/vehicleparts/axis) && !("keyed_vehicle_id" in S) && !("key_generation" in S)
			var/list/required = scalars(path) - optional_scalars(path)
			if (legacy_keys) required -= list("keyed_vehicle_id", "key_generation")
			for (var/key in required)
				if (!(key in S)) return !!fail("Missing scalar state on [path]")
			if (ispath(path, /obj/structure/vehicleparts/axis) && !legacy_keys)
				if (S["keyed_vehicle_id"])
					if (wired) return FALSE
					if (S["keyed_vehicle_id"] != N["id"] || !vehicle_key_binding_valid(S["keyed_vehicle_id"], S["key_generation"])) return FALSE
				else if (S["key_generation"] != 0) return FALSE
			for (var/key in S)
				if (!(key in scalars(path)) || !scalar_valid(key, S[key])) return !!fail("Invalid scalar [key] on [path]")
			var/list/req_refs = references(path) - optional_references(path)
			for (var/key in req_refs)
				if (!(key in R)) return !!fail("Missing reference [key] on [path]")
			for (var/key in R)
				if (!(key in references(path)) || !valid_index(R[key], nodes.len) || (R[key] && !ref_type(key, text2path(nodes[R[key]]["type"])))) return !!fail("Invalid reference [key] on [path]")
			if (L.len != ref_lists(path).len + value_lists(path).len) return !!fail("Incorrect field count on [path]")
			for (var/key in ref_lists(path))
				var/list/seen = list()
				// A ship has no wheels, and may have no masts.
				if (!islist(L[key]) || (!L[key].len && !(ship_root && key != "components")) || L[key].len > (big ? 96 : 25)) return FALSE
				for (var/ref in L[key])
					if (!valid_index(ref, nodes.len) || !ref || seen["[ref]"] || !ref_type(key, text2path(nodes[ref]["type"]))) return FALSE
					seen["[ref]"] = TRUE
			for (var/key in value_lists(path))
				if (!islist(L[key]) || L[key].len < 7 || L[key].len > 8 || !plain(L[key])) return !!fail("Invalid wall list [key] on [path]")
				var/list/wall = L[key]
				if (!istext(wall[1])) return FALSE
				for (var/j in 2 to wall.len)
					if (!isnum(wall[j])) return FALSE
			if ("hull_material" in N)
				var/material = N["hull_material"]
				if (!ispath(path, /obj/structure/vehicleparts/frame) || (!isnull(material) && (!istext(material) || !vehicle_hull_stats(material)))) return FALSE
			if (!isnull(N["walls"]))
				// Legacy saved payloads carried wall_data blocks; accept and validate them cleanly.
				if (!ispath(path, /obj/structure/vehicleparts/frame) || !islist(N["walls"]) || N["walls"].len != 4) return FALSE
				for (var/side in list("front", "back", "left", "right"))
					if (!config_valid(N["walls"][side], "wall")) return FALSE
			if (!isnull(N["breached"]))
				if (!ispath(path, /obj/structure/vehicleparts/frame) || !islist(N["breached"]) || !N["breached"].len || N["breached"].len > 4) return FALSE
				for (var/side in N["breached"])
					var/list/wall = N["breached"][side]
					if (!(side in list("front", "back", "left", "right")) || !islist(wall) || wall.len < 7 || wall.len > 8 || !plain(wall) || !istext(wall[1])) return FALSE
					for (var/j in 2 to wall.len)
						if (!isnum(wall[j])) return FALSE
			if (!isnull(N["plated"]))
				if (!ispath(path, /obj/structure/vehicleparts/frame) || !islist(N["plated"]) || !N["plated"].len || N["plated"].len > 4) return FALSE
				for (var/side in N["plated"])
					if (!(side in list("front", "back", "left", "right"))) return FALSE
			if (!isnull(N["wall_full"]))
				if (!ispath(path, /obj/structure/vehicleparts/frame) || !islist(N["wall_full"]) || N["wall_full"].len > 16) return FALSE
				for (var/wkey in N["wall_full"])
					if (!istext(wkey) || length(wkey) > 64 || !isnum(N["wall_full"][wkey]) || N["wall_full"][wkey] <= 0 || N["wall_full"][wkey] > 10000) return FALSE
			if (!isnull(N["wheel_lock"]))
				if (!ispath(path, /obj/structure/vehicleparts/frame) || !islist(N["wheel_lock"])) return FALSE
				var/list/WL = N["wheel_lock"]
				if (!istext(WL["kind"]) || length(WL["kind"]) > 32) return FALSE
				if (!isnull(WL["family"]) && (!istext(WL["family"]) || length(WL["family"]) > 32)) return FALSE
				if (!isnum(WL["code"]) || abs(WL["code"]) > 1000000) return FALSE
				if (!isnull(WL["combo"]) && (!istext(WL["combo"]) || length(WL["combo"]) > 32)) return FALSE
				if (WL["locked"] != 0 && WL["locked"] != 1) return FALSE
				if (!isnull(WL["owner_name"]) && (!istext(WL["owner_name"]) || length(WL["owner_name"]) > 64)) return FALSE
				if (!isnull(WL["item_type"]) && (!istext(WL["item_type"]) || !ispath(text2path(WL["item_type"]), /obj/item/fitted_lock))) return FALSE
				if (!isnull(WL["spring_wear"]) && (!isnum(WL["spring_wear"]) || abs(WL["spring_wear"]) > 10000)) return FALSE
			if (!isnull(N["vehicle_groups"]))
				if (!ispath(path, /obj/structure) || !islist(N["vehicle_groups"]) || N["vehicle_groups"].len > 32) return FALSE
				for (var/entry in N["vehicle_groups"])
					if (!istext(entry) || length(entry) > 64) return FALSE
			if (!isnull(N["vehicle_buttons"]))
				if (!ispath(path, /obj/structure/bed/chair) || !islist(N["vehicle_buttons"]) || N["vehicle_buttons"].len > 6) return FALSE
				for (var/entry in N["vehicle_buttons"])
					if (!istext(entry) || length(entry) > 32) return FALSE
			if (!isnull(N["drum_steps"]))
				if (!ispath(path, /obj/structure/vehicle_lever_board/cam_drum) || !islist(N["drum_steps"]) || N["drum_steps"].len > 8) return FALSE
				for (var/list/step in N["drum_steps"])
					if (!islist(step) || step.len != 3 || !istext(step[1]) || length(step[1]) > 32 || !(step[2] in list("on", "off", "work")) || !isnum(step[3]) || step[3] < 0 || step[3] > 60) return FALSE
			if (!isnull(N["relay_rules"]))
				if (!ispath(path, /obj/structure/vehicle_lever_board/relay_panel) || !islist(N["relay_rules"]) || N["relay_rules"].len > 6) return FALSE
				for (var/list/rule in N["relay_rules"])
					if (!islist(rule) || rule.len != 3 || !istext(rule[1]) || length(rule[1]) > 32 || !istext(rule[2]) || length(rule[2]) > 32 || !(rule[3] in list("on", "off", "work"))) return FALSE
			if (!isnull(N["wheel_config"]) && (!ispath(path, /obj/structure/vehicleparts/movement) || !config_valid(N["wheel_config"], "wheel"))) return FALSE
			if ((!isnull(N["fuel"]) || !isnull(N["tank_capacity"])) && !ispath(path, /obj/item/weapon/reagent_containers/glass/barrel/fueltank)) return FALSE
			if (ispath(path, /obj/item/weapon/reagent_containers/glass/barrel/fueltank))
				if (!islist(chemical_reagents_list)) return FALSE
				if (!islist(N["fuel"]) || N["fuel"].len > 32 || !isnum(N["tank_capacity"]) || N["tank_capacity"] <= 0 || N["tank_capacity"] > 1000) return FALSE
				var/volume = 0
				var/list/fuels = list()
				for (var/fuel_index in 1 to N["fuel"].len)
					var/list/fuel = N["fuel"][fuel_index]
					if (!islist(fuel) || !istext(fuel["id"]) || !chemical_reagents_list[fuel["id"]] || fuels[fuel["id"]] || !isnum(fuel["volume"]) || fuel["volume"] <= 0 || !plain(fuel["data"])) return FALSE
					fuels[fuel["id"]] = TRUE
					volume += fuel["volume"]
				if (volume > N["tank_capacity"]) return FALSE
		// Gliders fly and sailing ships sail without an engine; a ship steers from her wheel.
		if (axes != 1 || (!nodes[1]["refs"]["engine"] && !big) || (!nodes[1]["refs"]["wheel"] && !ship_root)) return FALSE
		var/list/root_refs = nodes[1]["refs"]
		var/list/engines = list()
		if (root_refs["engine"]) engines += root_refs["engine"]
		if (!isnull(record["extra_engines"]))
			if (!air_root || !islist(record["extra_engines"]) || record["extra_engines"].len > 8) return FALSE
			for (var/e in record["extra_engines"])
				if (!valid_index(e, nodes.len) || !e || (e in engines) || !ispath(text2path(nodes[e]["type"]), /obj/structure/engine/internal)) return FALSE
				engines += e
		var/list/tanks = list()
		for (var/e in engines) tanks += nodes[e]["refs"]["fueltank"]
		if (!isnull(record["aircraft"]))
			if (!air_root || !islist(record["aircraft"]) || record["aircraft"].len > 3) return FALSE
			for (var/key in record["aircraft"])
				if (!(key in list("airframe_damage", "altitude", "target_altitude")) || !isnum(record["aircraft"][key]) || abs(record["aircraft"][key]) > 1000) return FALSE
		if (!isnull(record["sections"]))
			if (!air_root || !islist(record["sections"]) || !record["sections"].len || record["sections"].len > 3) return FALSE
			for (var/key in record["sections"])
				if (!(key in list("fuselage", "wings", "tail")) || !isnum(record["sections"][key]) || abs(record["sections"][key]) > 1000) return FALSE
		var/list/components = nodes[1]["lists"]["components"]
		var/list/wheels = nodes[1]["lists"]["wheels"]
		var/list/masts = ship_root ? nodes[1]["lists"]["masts"] : list()
		var/helms = 0
		for (var/i in 1 to nodes.len)
			var/list/N = nodes[i]
			var/path = text2path(N["type"])
			var/list/R = N["refs"]
			var/parent = N["parent"]
			// Land vehicles keep only land frames, frame ships only hull frames.
			if ((extraction_vehicle_hull_path(path) && !ship_root) || (extraction_vehicle_frame_path(path) && ship_root)) return FALSE
			if ((ispath(path, /obj/structure/vehicleparts/movement/sail) || ispath(path, /obj/item/sail) || extraction_vehicle_ship_fitting_path(path)) && !ship_root) return FALSE
			if (i == 1)
				// A ship's rudder axis may stand on her deck rather than inside a frame.
				if (parent ? !(ship_root ? extraction_vehicle_hull_path(text2path(nodes[parent]["type"])) : extraction_vehicle_frame_path(text2path(nodes[parent]["type"]))) : !ship_root) return FALSE
			else if (ispath(path, /obj/structure/vehicleparts/movement/sail))
				// A mast is stepped into a frame, or stands on her deck.
				if (R["axis"] != 1 || parent != R["connected"] || !(i in masts) || (R["sails"] && nodes[R["sails"]]["parent"] != i)) return FALSE
			else if (ispath(path, /obj/item/sail))
				if (!parent || !ispath(text2path(nodes[parent]["type"]), /obj/structure/vehicleparts/movement/sail) || nodes[parent]["refs"]["sails"] != i) return FALSE
			else if (ispath(path, /obj/structure/vehicleparts/movement))
				if (ship_root || R["axis"] != 1 || !parent || parent != R["connected"] || !(i in wheels)) return FALSE
			else if (ispath(path, /obj/item/vehicleparts/wheel/modular))
				if (i != root_refs["wheel"] || !parent || !extraction_vehicle_driver_path(text2path(nodes[parent]["type"])) || !R["control"] || nodes[R["control"]]["refs"]["axis"] != 1) return FALSE
			else
				if (parent) return FALSE
				if (extraction_vehicle_frame_path(path) || extraction_vehicle_hull_path(path))
					if (R["axis"] != 1 || !(i in components)) return FALSE
				if (ispath(path, /obj/structure/vehicleparts/shipwheel) && (R["ship"] != 1 || ++helms > 1)) return FALSE
				if (path == /obj/effect/pseudovehicle && (R["link"] != 1 || !(i in components))) return FALSE
				if (ispath(path, /obj/structure/vehicleparts/license_plate) && R["axis"] != 1) return FALSE
				if (ispath(path, /obj/structure/emergency_lights) && R["control"] && nodes[R["control"]]["refs"]["axis"] != 1) return FALSE
				if (ispath(path, /obj/structure/bed/chair/drivers) && (R["axis"] != 1 || R["wheel"] != root_refs["wheel"])) return FALSE
				if (ispath(path, /obj/structure/engine/internal) && (!(i in engines) || !R["fueltank"])) return FALSE
				if (ispath(path, /obj/item/weapon/reagent_containers/glass/barrel/fueltank) && !(i in tanks)) return FALSE
		if (wired && !valid_wiring(record, nodes, components, root_refs["engine"])) return FALSE
		if (!isnull(record["cargo"]))
			var/datum/extraction_vehicle_cargo/C = new
			if (!C.valid(record["cargo"], nodes)) return FALSE
		if (!isnull(record["fitted"]) && (!air_root || !valid_fitted(record["fitted"], nodes))) return FALSE
		if (!isnull(record["structures"]) && !valid_structures(record["structures"], nodes, reach)) return FALSE
		if (!isnull(record["turrets"]) && !extraction_turrets_valid(record["turrets"], nodes, reach)) return FALSE
		return TRUE
	// Each store or kit is an item record inside one of the aircraft's sections.
	proc/valid_fitted(list/S, list/nodes)
		if (!islist(S) || !S.len || S.len > 48) return FALSE
		for (var/list/E in S)
			if (!islist(E) || E.len != 3 || !isnum(E["dx"]) || !isnum(E["dy"]) || !sea_crossing_cargo_valid(E["entry"])) return FALSE
			var/list/G = region_travel_generic_record(E["entry"][2], TRUE)
			if (!islist(G) || !ispath(text2path(G["t"]), /obj/item)) return FALSE
			var/on_frame = FALSE
			for (var/list/N in nodes)
				if (!N["parent"] && N["dx"] == E["dx"] && N["dy"] == E["dy"] && extraction_vehicle_frame_path(text2path(N["type"])))
					on_frame = TRUE
					break
			if (!on_frame) return FALSE
		return TRUE
	// Each crate, closet, fitting or loose thing stands on a root part tile of the vehicle
	// and is a well formed generic travel record of a type that may ride one.
	proc/valid_structures(list/S, list/nodes, reach)
		if (!islist(S) || !S.len || S.len > 16) return FALSE
		var/closets = 0
		for (var/list/E in S)
			if (!islist(E) || E.len != 3 || !isnum(E["dx"]) || !isnum(E["dy"]) || abs(E["dx"]) > reach || abs(E["dy"]) > reach || round(E["dx"]) != E["dx"] || round(E["dy"]) != E["dy"]) return FALSE
			if (!sea_crossing_cargo_valid(E["entry"])) return FALSE
			var/list/G = region_travel_generic_record(E["entry"][2], TRUE)
			var/path = islist(G) ? text2path(G["t"]) : null
			if (ispath(path, /obj/structure/closet))
				var/obj/structure/closet/proto = path
				if (initial(proto.wall_mounted) || ++closets > 4) return FALSE
			else if (!extraction_vehicle_fitting_path(path) && !ispath(path, /obj/item))
				return FALSE
			var/on_board = FALSE
			for (var/list/N in nodes)
				if (!N["parent"] && N["dx"] == E["dx"] && N["dy"] == E["dy"]) on_board = TRUE
			if (!on_board) return FALSE
		return TRUE
	proc/decode(list/record, turf/destination, include_wiring = FALSE)
		built = null
		if (!destination || !validate(record, include_wiring)) return null
		var/list/nodes = record["nodes"]
		var/list/targets = list()
		for (var/list/N in nodes)
			if (N["parent"]) continue
			var/turf/T = locate(destination.x + N["dx"], destination.y + N["dy"], destination.z)
			if (aloft || in_place)
				if (!T || T.density) return null
				targets |= T
				continue
			if (!(istype(T, /turf/floor) || (allow_sky && istype(T, /turf/sky/building))) || T.density) return null
			if (!(T in targets))
				for (var/atom/movable/O in T) // any storey: it arrives with every deck, so the whole tile must be clear
					if (!extraction_light_drawing(O) && !(ignore_ground && vehicle_storage_ground(O))) return null
				targets += T
		var/list/created = list()
		for (var/list/N in nodes)
			var/path = text2path(N["type"])
			var/obj/O = new path(null)
			created += O
			O.should_save = FALSE
			for (var/atom/movable/child in O.contents.Copy())
				if (istype(O, /obj/structure/bed/chair/commander) && child == O:periscope) continue
				if (istype(O, /obj/structure/bed/chair/mgunner) && child == O:mg)
					var/obj/item/weapon/gun/projectile/MG = child
					if (!in_place && istype(MG))
						if (MG.ammo_magazine)
							qdel(MG.ammo_magazine)
							MG.ammo_magazine = null
						if (MG.chambered)
							qdel(MG.chambered)
							MG.chambered = null
						for (var/obj/item/ammo_casing/AC in MG.loaded)
							qdel(AC)
						MG.loaded.Cut()
						MG.update_icon()
					continue
				if (!extraction_light_drawing(child)) qdel(child)
		for (var/i in 1 to nodes.len)
			var/list/N = nodes[i]
			var/obj/O = created[i]
			O.extraction_vehicle_part_id = N["id"]
			for (var/key in N["scalars"]) O.vars[key] = N["scalars"][key]
			for (var/key in N["refs"]) O.set_link_field(key, N["refs"][key] ? created[N["refs"][key]] : null)
			for (var/key in ref_lists(O.type))
				var/list/values = list()
				for (var/ref in N["lists"][key]) values += created[ref]
				O.vars[key] = values
			for (var/key in value_lists(O.type)) O.vars[key] = N["lists"][key].Copy()
			if (N["wheel_config"])
				var/obj/structure/vehicleparts/movement/W = O
				for (var/key in N["wheel_config"]) W.wconfig.vars[key] = N["wheel_config"][key]
			if (istype(O, /obj/structure))
				var/obj/structure/ST = O
				if (N["vehicle_groups"]) ST.vehicle_groups = N["vehicle_groups"]:Copy()
			if (istype(O, /obj/structure/bed/chair))
				var/obj/structure/bed/chair/CH = O
				if (N["vehicle_buttons"]) CH.vehicle_buttons = N["vehicle_buttons"]:Copy()
			if (istype(O, /obj/structure/vehicle_lever_board/cam_drum))
				var/obj/structure/vehicle_lever_board/cam_drum/CD = O
				if (N["drum_steps"])
					CD.drum_steps = list()
					for (var/list/step in N["drum_steps"]) CD.drum_steps += list(step.Copy())
			if (istype(O, /obj/structure/vehicle_lever_board/relay_panel))
				var/obj/structure/vehicle_lever_board/relay_panel/RP = O
				if (N["relay_rules"])
					RP.relay_rules = list()
					for (var/list/rule in N["relay_rules"]) RP.relay_rules += list(rule.Copy())
			if (istype(O, /obj/structure/vehicleparts/frame))
				var/obj/structure/vehicleparts/frame/F = O
				// Wall values are already stored at their built strength and damage.
				if ("hull_material" in N) F.hull_material = N["hull_material"]
				if (N["breached"])
					F.breached_walls = list()
					for (var/side in N["breached"]) F.breached_walls[side] = N["breached"][side]:Copy()
				if (N["plated"]) F.plated = N["plated"]:Copy()
				if (N["wall_full"]) F.wall_full = N["wall_full"]:Copy()
				if (N["wheel_lock"])
					var/list/WL = N["wheel_lock"]
					var/datum/lock/L = new
					L.kind = WL["kind"]
					L.family = WL["family"]
					L.code = WL["code"]
					L.combo = WL["combo"]
					L.locked = !!WL["locked"]
					L.owner_name = WL["owner_name"]
					L.item_type = WL["item_type"] ? text2path(WL["item_type"]) : null
					if (!isnull(WL["spring_wear"])) L.spring_wear = WL["spring_wear"]
					F.wheel_lock = L
			if (N["fuel"])
				O.reagents.clear_reagents()
				O.reagents.maximum_volume = N["tank_capacity"]
				for (var/list/fuel in N["fuel"]) O.reagents.add_reagent(fuel["id"], fuel["volume"], fuel["data"], safety = TRUE)
			O.loc = N["parent"] ? created[N["parent"]] : locate(destination.x + N["dx"], destination.y + N["dy"], destination.z)
		var/obj/structure/vehicleparts/axis/A = created[1]
		// Always restore canonical turf-level axis.loc so bulk-built and hand-built vehicles alike keep free steering.
		if (istype(A.loc, /obj/structure/vehicleparts/frame)) A.loc = get_turf(A.loc)
		if (A.speed_class) A.apply_speed_class()
		for (var/obj/structure/vehicle_lever_board/relay_panel/RP in created)
			RP.relay_wake()
		for (var/obj/structure/emergency_lights/EL in created)
			EL.on = FALSE
			if (EL.control && !EL.control.lights)
				SET_LAZY_ON(EL.control, lights, EL)
		// The seat's constructor wheel was replaced by the saved one: point the
		// steering wheel back at its seat so a dropped wheel returns there.
		for (var/obj/item/vehicleparts/wheel/modular/W in created)
			if (istype(W.loc, /obj/structure/bed/chair/drivers)) W.drivingchair = W.loc
		var/list/engines_aboard = list()
		if (A.engine) engines_aboard += A.engine
		for (var/e in record["extra_engines"]) engines_aboard += created[e]
		for (var/obj/structure/engine/E in engines_aboard)
			SET_LAZY_ON(E, key_axis, A)
			E.on = FALSE
			// A steam engine keeps its own look (car_workshop.dm).
			if (!istype(E, /obj/structure/engine/external))
				E.icon = 'icons/obj/vehicles/vehicleparts.dmi'
		for (var/obj/structure/heatsource/furnace in created)
			furnace.icon_state = furnace.on ? "furnace_open_on" : "furnace_open_off"
			furnace.set_light(furnace.on ? 5 : 0)
		if (islist(record["aircraft"]))
			for (var/key in record["aircraft"]) A.vars[key] = record["aircraft"][key]
		if (islist(record["sections"]))
			var/obj/structure/vehicleparts/axis/aircraft/plane = A
			plane.section_damage = record["sections"]:Copy()
		A.transporting.Cut()
		A.matrix_current_locs.Cut()
		A.check_corners()
		A.check_matrix()
		if (record["schema"] == 2) restore_wiring(created, record["wiring"])
		for (var/obj/O in created) O.update_icon()
		for (var/list/E in record["fitted"])
			var/turf/at = locate(destination.x + E["dx"], destination.y + E["dy"], destination.z)
			var/atom/movable/store = sea_crossing_cargo_build(E["entry"], at)
			if (!store)
				for (var/obj/O in created) qdel(O)
				return null
			for (var/obj/structure/vehicleparts/frame/car/aircraft/F in created)
				if (F.loc == at)
					store.forceMove(F)
					break
		var/datum/extraction_equipment_codec/cargo_codec = new
		var/list/cargo_created = list()
		for (var/list/E in record["cargo"])
			var/obj/item/I = cargo_codec.decode(E["equipment"], locate(destination.x + E["dx"], destination.y + E["dy"], destination.z))
			if (!I)
				for (var/obj/item/root in cargo_created) qdel(root)
				for (var/obj/O in created) qdel(O)
				return null
			cargo_created += I
		for (var/list/E in record["structures"])
			var/atom/movable/box = sea_crossing_cargo_build(E["entry"], locate(destination.x + E["dx"], destination.y + E["dy"], destination.z))
			if (!box)
				for (var/atom/movable/made in cargo_created) qdel(made)
				for (var/obj/O in created) qdel(O)
				return null
			cargo_created += box
		for (var/list/E in record["turrets"])
			var/obj/structure/turret/U = extraction_turret_build(E, locate(destination.x + E["dx"], destination.y + E["dy"], destination.z))
			if (!U)
				for (var/atom/movable/made in cargo_created) qdel(made)
				for (var/obj/O in created) qdel(O)
				return null
			cargo_created += U
			cargo_created += extraction_turret_seats(U)
		built = created + cargo_created
		return A
