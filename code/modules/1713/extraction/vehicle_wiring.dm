// Electrical state in the planar vehicle record is bounded to fittings mounted
// on its own frames. Cable links never name an object outside the record.
/// Returns which additional electrical fitting a planar crossing can carry.
/proc/vehicle_crossing_wire_kind(path)
	if (wire_crossing_cable_path(path))
		return "cable"
	if (path == /obj/structure/lamp/lamp_small)
		return "lamp"
	if (path == /obj/structure/civ_generator/shore_port/inlet)
		return "inlet"
	if (path in list(/obj/structure/battery, /obj/structure/battery/pile, /obj/structure/battery/lead_acid, /obj/structure/battery/lithium_ion))
		return "battery"
	return null

/// Verifies a fitting's physical and electrical ownership before capture.
/proc/vehicle_crossing_wire_owned(obj/O, obj/structure/vehicleparts/axis/A)
	if (!O.anchored)
		return FALSE
	if (wire_crossing_cable_path(O.type))
		var/obj/structure/cable/C = O
		return C.mounted_axis() == A && !length(C.riser_links)
	if (istype(O, /obj/structure/civ_generator/shore_port/inlet))
		var/obj/structure/civ_generator/shore_port/inlet/I = O
		var/obj/structure/vehicleparts/frame/F = modular_wiring_frame(get_turf(I))
		return F && F.axis == A && I.wiring_frame == F && !I.peer && !I.docked_axis && (!I.powersource || I.connected())
	var/obj/structure/cable/C = O.powersource
	return C?.mounted_axis() == A && O.cable_reach(C) && (O in C.connections) && !O.power_point

/// Verifies the source network without changing objects or measuring power.
/datum/extraction_vehicle_codec/proc/pack_wiring(obj/structure/vehicleparts/axis/A)
	var/list/edges = list()
	if (A.engine)
		for (var/connection in A.engine.connections)
			var/obj/structure/cable/C = connection
			if (!istype(C) || !index[C] || !wire_crossing_cable_path(C.type) || !(A.engine in C.connections))
				return "The engine has an external or unsupported power connection."
	for (var/obj/structure/cable/C in objects)
		for (var/connection in C.connections)
			if (!index[connection])
				return "[C.name] has a connection outside the vehicle."
			var/obj/fitting = connection
			var/kind = vehicle_crossing_wire_kind(fitting.type)
			if (fitting == A.engine)
				if (!(C in A.engine.connections) || !C.wiring_reaches(A.engine))
					return "[C.name] has no reciprocal engine connection."
				edges += list(list(index[C], index[fitting]))
				continue
			switch (kind)
				if ("cable")
					var/obj/structure/cable/other = fitting
					if (!(C in other.connections))
						return "[C.name] has no reciprocal cable connection."
					if (index[C] < index[other])
						edges += list(list(index[C], index[other]))
				if ("lamp", "battery", "inlet")
					if (fitting.powersource != C)
						return "[fitting.name] has an incomplete power connection."
				else
					return "[fitting.name] is an unsupported electrical fitting."
	return edges

/// Validates the planar wiring against frame and fitting nodes already checked by the codec.
/datum/extraction_vehicle_codec/proc/valid_wiring(list/record, list/nodes, list/components, engine)
	var/list/edges = record["wiring"]
	if (!islist(edges) || edges.len > 128)
		return FALSE
	var/list/deck = list()
	for (var/i in components)
		var/list/F = nodes[i]
		var/frame_path = text2path(F["type"])
		if (extraction_vehicle_frame_path(frame_path) || extraction_vehicle_hull_path(frame_path))
			deck["[F["dx"]],[F["dy"]]"] = TRUE
	var/count = 0
	for (var/list/N in nodes)
		var/kind = vehicle_crossing_wire_kind(text2path(N["type"]))
		if (!kind)
			continue
		var/list/S = N["scalars"]
		if (!S["anchored"] || !deck["[N["dx"]],[N["dy"]]"])
			return FALSE
		var/list/R = N["refs"]
		if (kind == "cable" || kind == "inlet")
			count++
			var/mount = R["wiring_frame"]
			if (N["parent"] || !(mount in components) || N["dx"] != nodes[mount]["dx"] || N["dy"] != nodes[mount]["dy"])
				return FALSE
			if (kind == "inlet")
				var/lead = R["powersource"]
				if (lead && nodes[lead]["refs"]["wiring_frame"] != mount)
					return FALSE
				continue
			if (!(S["tiledir"] in list("horizontal", "vertical", "corner")) || !(S["cable_color"] in cable_colors) || !(S["tilepos"] in list("over", "under")) || !(S["d1"] in cardinal + list(0)) || !(S["d2"] in cardinal))
				return FALSE
		else
			var/lead = R["powersource"]
			if (!lead || !wiring_nodes_near(N, nodes[lead], kind == "battery" ? 0 : 1))
				return FALSE
			if (kind == "lamp" && (!(S["lamp_inside"] in list(0, 1)) || !(S["lamp_broken"] in list(0, 1))))
				return FALSE
			if (kind == "battery")
				var/obj/structure/battery/model = text2path(N["type"])
				if (!isnum(S["stored_energy"]) || S["stored_energy"] < 0 || S["stored_energy"] > initial(model.energy_capacity))
					return FALSE
				for (var/key in list("assembled", "commissioned", "electrodes_ready"))
					if (!(S[key] in list(0, 1)))
						return FALSE
	if (!count)
		return FALSE
	var/list/seen = list()
	for (var/row in edges)
		var/list/E = row
		if (!islist(E) || length(E) != 2 || !valid_index(E[1], nodes.len) || !valid_index(E[2], nodes.len) || !E[1] || !E[2] || E[1] == E[2])
			return FALSE
		var/list/C = nodes[E[1]]
		var/list/D = nodes[E[2]]
		if (!wire_crossing_cable_path(text2path(C["type"])) || (E[2] != engine && !wire_crossing_cable_path(text2path(D["type"]))) || !wiring_nodes_near(C, D, 1))
			return FALSE
		var/key = "[min(E[1], E[2])],[max(E[1], E[2])]"
		if (seen[key])
			return FALSE
		if (E[2] == engine && !deck["[D["dx"]],[D["dy"]]"])
			return FALSE
		seen[key] = TRUE
	return TRUE

/// Checks the saved offsets of two top-level fittings in the same vehicle.
/// Both must stand on the deck rather than inside a container or seat.
/datum/extraction_vehicle_codec/proc/wiring_nodes_near(list/A, list/B, distance)
	return !A["parent"] && !B["parent"] && abs(A["dx"] - B["dx"]) <= distance && abs(A["dy"] - B["dy"]) <= distance

/// Restores reciprocal electrical links once the new frame graph is in place.
/datum/extraction_vehicle_codec/proc/restore_wiring(list/created, list/edges)
	for (var/list/E in edges)
		var/obj/structure/cable/C = created[E[1]]
		var/obj/D = created[E[2]]
		C.connections |= D
		D:connections |= C
	for (var/obj/O in created)
		if (vehicle_crossing_wire_kind(O.type) && O.powersource)
			O.powersource.connections |= O
	for (var/obj/structure/cable/C in created)
		C.rebuild_supply()
