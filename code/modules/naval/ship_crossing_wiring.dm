// The generic cargo record carries each fitting's own state. Only ordinary
// deck cables, installed risers, internal engines, and supported appliances
// participate in this bounded graph between fittings.
#define SEA_WIRING_MAX 80

/// Returns a shared electrical node kind supported by ship and airship codecs.
/proc/sea_wiring_kind(path)
	if (wire_crossing_cable_path(path))
		return "cable"
	if (path == /obj/item/connector/riser)
		return "riser"
	if (path == /obj/structure/lamp/lamp_small)
		return "lamp"
	if (ispath(path, /obj/structure/engine/internal))
		return "engine"
	return null

/// Built sea hulls can also carry a powered bilge sump, diving station, sonar station or reactor desk.
/proc/sea_hull_wiring_kind(path)
	if (path == /obj/structure/cellar_pump/sump)
		return "sump"
	if (path == /obj/structure/hull_dive_station)
		return "dive_station"
	if (path == /obj/structure/hull_sonar_station)
		return "sonar"
	if (path == /obj/structure/reactor_desk)
		return "reactor_desk"
	return sea_wiring_kind(path)

/// Cable consumers have one reciprocal lead; engines, risers and cables own connection lists.
/proc/sea_wiring_appliance(kind)
	return kind == "lamp" || kind == "sump" || kind == "dive_station" || kind == "sonar" || kind == "reactor_desk"

/// Associates a packed entry with the original electrical fitting.
/proc/sea_wiring_note(list/S, obj/O, list/entry)
	var/list/parts = S["electrical"]
	if (parts && sea_hull_wiring_kind(O.type))
		parts[entry] = O

/// Packs explicit electrical links using the ordinal of each fitting's cargo entry.
/proc/sea_wiring_pack(list/R, list/parts)
	var/list/nodes = list()
	var/list/index = list()
	for (var/deck in list("hold", "tiles", "upper", "top"))
		var/list/tiles = R[deck]
		for (var/i = 1, i <= length(tiles), i++)
			var/list/tile = tiles[i]
			var/list/entries = tile[3]
			for (var/j = 1, j <= entries.len, j++)
				var/list/entry = entries[j]
				var/obj/O = parts[entry]
				if (!O)
					continue
				var/kind = sea_hull_wiring_kind(O.type)
				if (kind == "riser" && !O.anchored)
					continue
				if (sea_wiring_appliance(kind) && !O.powersource)
					continue
				if (kind == "engine")
					var/obj/structure/engine/internal/E = O
					var/has_lead = FALSE
					for (var/obj/structure/cable/C in E.connections)
						has_lead = TRUE
						break
					if (!has_lead)
						continue
				if (nodes.len >= SEA_WIRING_MAX)
					return "the ship's wiring exceeds the crossing limit"
				nodes += list(list(deck, i, j))
				index[O] = nodes.len
	if (!nodes.len)
		return list()
	var/list/edges = list()
	for (var/obj/O in index)
		var/kind = sea_hull_wiring_kind(O.type)
		if (kind == "cable")
			var/obj/structure/cable/C = O
			if (C.wiring_frame || !C.anchored)
				return "[C.name] is not installed on this hull"
			for (var/obj/D in C.connections)
				if (!index[D])
					return "[C.name] is connected to an unsupported or off-ship fitting ([D.name])"
				var/destination_kind = sea_hull_wiring_kind(D.type)
				if (sea_wiring_appliance(destination_kind) ? D.powersource != C : !(C in D:connections))
					return "[C.name] has an incomplete connection"
				if (destination_kind != "cable" || index[O] < index[D])
					edges += list(list(index[O], index[D], 0))
			for (var/obj/structure/cable/D in C.riser_links)
				if (!index[D] || !(C in D.riser_links))
					return "[C.name] has a riser connection outside the hull"
				if (index[O] < index[D])
					edges += list(list(index[O], index[D], 1))
		else if (kind == "riser")
			var/obj/item/connector/riser/I = O
			if (I.wiring_frame || I.turflist.len != 1)
				return "an installed riser must have one cable of the hull on its tile"
			var/obj/structure/cable/C = I.turflist[1]
			if (!index[C] || !(I in C.connections))
				return "[I.name] has a connection outside the hull"
		else if (sea_wiring_appliance(kind))
			if (!index[O.powersource] || !(O in O.powersource.connections))
				return "[O.name] is wired to a cable outside the hull"
		else
			var/obj/structure/engine/internal/E = O
			for (var/obj/structure/cable/C in E.connections)
				if (!index[C] || !(E in C.connections))
					return "[E.name] is wired to a cable outside the hull"
	return list("nodes" = nodes, "edges" = edges)

/// Validates the electrical rows against their already-validated cargo entries.
/proc/sea_wiring_nodes(list/R)
	var/list/W = R["wiring"]
	if (!islist(W) || W.len != 2 || !islist(W["nodes"]) || !islist(W["edges"]))
		return null
	var/list/nodes = W["nodes"]
	if (!nodes.len || nodes.len > SEA_WIRING_MAX || length(W["edges"]) > 4 * SEA_WIRING_MAX)
		return null
	var/list/decks = list("hold", "tiles", "upper", "top")
	var/list/result = list()
	var/list/entries_used = list()
	var/list/cable_sites = list()
	for (var/list/N in nodes)
		if (N.len != 3 || !(N[1] in decks))
			return null
		var/list/tiles = R[N[1]]
		if (!sea_wiring_index(N[2], length(tiles)))
			return null
		var/list/tile = tiles[N[2]]
		var/list/entries = tile[3]
		if (!sea_wiring_index(N[3], entries.len))
			return null
		var/list/entry = entries[N[3]]
		var/tag = entry[1]
		if (entries_used[entry] || !(tag in list("e", "g", "i")))
			return null
		entries_used[entry] = TRUE
		var/list/cargo = region_travel_generic_record(entry[2], tag != "i")
		var/kind = sea_hull_wiring_kind(cargo ? text2path(cargo["t"]) : null)
		if (!kind || (tag == "i") != (kind == "riser") || (tag == "e") != (kind == "engine"))
			return null
		var/level = decks.Find(N[1])
		// One cable a tile on each deck, and on each storey of it: a storey
		// mark ("y") follows a fitting of a storey (ship_crossing.dm).
		var/storey = 0
		if (N[3] < entries.len)
			var/list/next = entries[N[3] + 1]
			if (islist(next) && next.len == 2 && next[1] == "y")
				storey = next[2]
		var/site = "[level],[tile[1]],[tile[2]],[storey]"
		if (kind == "cable")
			if (cable_sites[site])
				return null
			cable_sites[site] = TRUE
		result += list(list(kind, level, tile[1], tile[2], entry, storey))
	if (result.len != nodes.len)
		return null
	return result

/// Returns TRUE for nonzero integer indexes within the bound.
/proc/sea_wiring_index(value, bound)
	return isnum(value) && value >= 1 && value <= bound && value == round(value)

/// Returns TRUE when all recorded links have supported types and geometry.
/proc/sea_wiring_valid(list/R)
	var/list/nodes = sea_wiring_nodes(R)
	if (!nodes)
		return FALSE
	var/list/W = R["wiring"]
	var/list/edges = W["edges"]
	var/list/risers = list()
	var/list/connected = list()
	var/list/seen = list()
	var/checked = 0
	for (var/list/E in edges)
		checked++
		if (E.len != 3 || !sea_wiring_index(E[1], nodes.len) || !sea_wiring_index(E[2], nodes.len) || E[1] == E[2] || !(E[3] in list(0, 1)))
			return FALSE
		var/list/A = nodes[E[1]]
		var/list/B = nodes[E[2]]
		var/key = "[min(E[1], E[2])],[max(E[1], E[2])]"
		if (seen[key] || A[1] != "cable")
			return FALSE
		seen[key] = TRUE
		// A riser link joins one tile's cables one level, or one storey, apart;
		// any other link stays on one level and one storey.
		if (E[3])
			if (B[1] != "cable" || A[3] != B[3] || A[4] != B[4] || abs(A[2] - B[2]) + abs(A[6] - B[6]) != 1)
				return FALSE
		else if (A[2] != B[2] || abs(A[3] - B[3]) > 1 || abs(A[4] - B[4]) > 1 || A[6] != B[6])
			return FALSE
		if (B[1] == "riser")
			if (connected[B] || risers[A] || A[3] != B[3] || A[4] != B[4])
				return FALSE
			risers[A] = TRUE
		if (sea_wiring_appliance(B[1]) && connected[B])
			return FALSE
		connected[B] = TRUE
	if (checked != edges.len)
		return FALSE
	for (var/list/N in nodes)
		if (N[1] != "cable" && !connected[N])
			return FALSE
	for (var/list/E in edges)
		if (E[3] && (!risers[nodes[E[1]]] || !risers[nodes[E[2]]]))
			return FALSE
	return TRUE

/// Restores a recorded riser without searching for shore-side equipment.
/proc/sea_wiring_build_riser(list/entry, turf/T, salvaged = FALSE)
	var/list/record = region_travel_generic_record(entry[2])
	var/obj/item/connector/riser/I = region_travel_generic_build(record, T)
	if (!I)
		return null
	I.anchored = !salvaged
	I.persistence_restore_finished()
	return I

/// Rebuilds reciprocal links solely between objects built for these entries.
/proc/sea_wiring_restore(list/R, list/parts)
	var/list/nodes = sea_wiring_nodes(R)
	var/list/W = R["wiring"]
	var/list/resolved = list()
	for (var/list/N in nodes)
		var/list/entry = N[5]
		var/obj/O = parts[entry]
		if (!O || sea_hull_wiring_kind(O.type) != N[1])
			return FALSE
		resolved += O
	for (var/list/E in W["edges"])
		var/obj/structure/cable/C = resolved[E[1]]
		var/obj/D = resolved[E[2]]
		if (E[3] && (C.x != D.x || C.y != D.y || !((D.z in list(multiz_level_above(C.z), multiz_level_below(C.z))) || (D.z == C.z && abs(storey_of(D) - storey_of(C)) == 1))))
			return FALSE
		if (!E[3] && C.z != D.z)
			return FALSE
	for (var/list/E in W["edges"])
		var/obj/structure/cable/C = resolved[E[1]]
		var/obj/D = resolved[E[2]]
		if (E[3])
			var/obj/structure/cable/other = D
			LAZYADD(C.riser_links, other)
			LAZYADD(other.riser_links, C)
			continue
		C.connections |= D
		switch (sea_hull_wiring_kind(D.type))
			if ("cable", "engine")
				D:connections |= C
			if ("riser")
				var/obj/item/connector/riser/I = D
				I.connections |= C
				I.turflist |= C
			if ("lamp", "sump", "dive_station", "sonar", "reactor_desk")
				SET_LAZY_ON(D, powersource, C)
	for (var/obj/structure/cable/C in resolved)
		C.power_consumers.Cut()
		C.rebuild_supply()
	return TRUE

#undef SEA_WIRING_MAX
