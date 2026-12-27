// Civ13 Physical Bus Layer and Live MFD Telemetry Providers (docs/assembly-core-civ13.md).
//
// Wraps core's /datum/assembly_bus_graph with physical cross-bus coupling across all six
// standard Assembly Core buses:
//   - torque  : engine -> gearbox -> driveshaft -> wheels/tracks/propellers/screws
//   - fuel    : tank -> fuel line -> engine/generator (starvation throttles torque)
//   - power   : generator/battery -> cable conduit -> avionics/lights/turrets/computers
//   - fluid   : radiator/pump/ballast -> pipe -> engine/reactor/trim tanks
//   - signal  : helm/cockpit/lever/sensor -> wire/linkage -> part groups/actuators/turrets
//   - load    : foundation/keel/chassis -> column/bulkhead -> upper deck/roof/turret
//
// Battle damage to any 3D local cell severs conduits traversing that cell and damages
// anchored bus nodes, propagating real runtime degradation and surfacing live MFD pages.

/datum/assembly_bus_runtime
	var/tmp/datum/assembly/assembly = null
	// cell_key -> list("severity" = num, "buses" = list or null)
	var/list/damaged_cells = null
	// Coupled physical faults computed from live Edmonds-Karp bus balances.
	var/list/coupled_faults = null
	// Bounded recent control-signal dispatch log for diagnostics and tests.
	var/list/signal_log = null

/datum/assembly_bus_runtime/New(datum/assembly/A = null)
	..()
	if (istype(A))
		SET_WEAK(assembly, A)

/datum/assembly_bus_runtime/Destroy(force = FALSE)
	SET_WEAK(assembly, null)
	damaged_cells = null
	coupled_faults = null
	signal_log = null
	return ..()

/// Returns the owning assembly's /datum/assembly_bus_graph, or null.
/datum/assembly_bus_runtime/proc/graph()
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly_bus_graph
#endif
	if (!assembly || QDELETED(assembly))
		return null
	return assembly.bus_graph

/// Evaluates cross-bus physical coupling (fuel -> torque, fluid -> overheat, drivetrain, load).
/// Returns a fresh list of coupled fault codes.
/datum/assembly_bus_runtime/proc/evaluate_coupling()
	var/list/faults = list()
	var/datum/assembly_bus_graph/G = graph()
	if (!G || QDELETED(G))
		coupled_faults = faults
		return faults

	var/list/fuel = G.bus_balance(ASSEMBLY_BUS_FUEL)
	var/list/torque = G.bus_balance(ASSEMBLY_BUS_TORQUE)
	var/list/power = G.bus_balance(ASSEMBLY_BUS_POWER)
	var/list/fluid = G.bus_balance(ASSEMBLY_BUS_FLUID)
	var/list/load = G.bus_balance(ASSEMBLY_BUS_LOAD)

	if (fuel["total_demand"] > 0 && fuel["served_demand"] < fuel["total_demand"])
		faults += "fuel_starved"
	if (fluid["total_demand"] > 0 && fluid["served_demand"] < fluid["total_demand"])
		faults += "coolant_loss"
	if (torque["total_demand"] > 0 && torque["served_demand"] < torque["total_demand"])
		faults += "drivetrain_fault"
	if (power["total_demand"] > 0 && power["served_demand"] < power["total_demand"])
		faults += "power_deficit"
	if (load["total_demand"] > 0 && load["served_demand"] < load["total_demand"])
		faults += "structural_overload"

	coupled_faults = faults
	return faults.Copy()

/// Effective fuel satisfaction ratio in 0..1 (1 when no fuel demand exists).
/datum/assembly_bus_runtime/proc/fuel_ratio()
	var/datum/assembly_bus_graph/G = graph()
	if (!G)
		return 1
	var/list/fuel = G.bus_balance(ASSEMBLY_BUS_FUEL)
	if (fuel["total_demand"] <= 0)
		return 1
	return clamp(fuel["served_demand"] / fuel["total_demand"], 0, 1)

/// Effective drivetrain summary: combines torque Edmonds-Karp flow with fuel-starvation coupling.
/datum/assembly_bus_runtime/proc/drivetrain_summary()
	var/datum/assembly_bus_graph/G = graph()
	if (!G)
		return list("supply" = 0, "demand" = 0, "delivered" = 0, "effective_torque" = 0, "ratio" = 0, "fuel_ratio" = 1, "overheating" = FALSE)
	var/list/torque = G.bus_balance(ASSEMBLY_BUS_TORQUE)
	var/list/fluid = G.bus_balance(ASSEMBLY_BUS_FLUID)
	var/fr = fuel_ratio()
	var/eff = round(torque["served_demand"] * fr, 0.01)
	var/tr = torque["total_demand"] > 0 ? clamp(eff / torque["total_demand"], 0, 1) : (torque["total_supply"] > 0 ? fr : 0)
	return list(
		"supply" = torque["total_supply"],
		"demand" = torque["total_demand"],
		"delivered" = torque["served_demand"],
		"effective_torque" = eff,
		"ratio" = round(tr, 0.001),
		"fuel_ratio" = round(fr, 0.001),
		"overheating" = (fluid["total_demand"] > 0 && fluid["served_demand"] < fluid["total_demand"]) ? TRUE : FALSE,
	)

/// Applies localized battle damage to cell_key, severing conduits traversing cell_key and
/// damaging anchored nodes when severity >= 50. Returns count of affected graph elements.
/datum/assembly_bus_runtime/proc/apply_cell_damage(cell_key, severity = 100, list/affected_buses = null)
	var/datum/assembly_bus_graph/G = graph()
	if (!G || !istext(cell_key) || !length(cell_key))
		return 0
	var/sev = clamp(isnum(severity) ? round(severity) : 100, 0, 100)
	if (sev <= 0)
		return 0
	var/hits = 0
	var/list/bucket = G.by_cell ? G.by_cell[cell_key] : null
	if (islist(bucket))
		for (var/datum/entry in bucket.Copy())
			if (istype(entry, /datum/assembly_bus_edge))
				var/datum/assembly_bus_edge/E = entry
				if (islist(affected_buses) && affected_buses.len && !(E.bus_type in affected_buses))
					continue
				if (sev >= 25 && !E.severed)
					G.sever_edge(E.id)
					hits++
			else if (istype(entry, /datum/assembly_bus_node))
				var/datum/assembly_bus_node/N = entry
				if (islist(affected_buses) && affected_buses.len && !(N.bus_type in affected_buses))
					continue
				if (sev >= 50 && !N.damaged)
					G.sever_node(N.bus_type, N.id)
					hits++
	LAZYSET(damaged_cells, cell_key, list(
		"severity" = sev,
		"buses" = (islist(affected_buses) && affected_buses.len) ? affected_buses.Copy() : null,
	))
	evaluate_coupling()
	if (assembly && !QDELETED(assembly))
		assembly.mark_dirty("bus_cell_damaged", cell_key)
	return hits

/// Repairs every severed conduit and damaged node touching cell_key. Returns repaired count.
/datum/assembly_bus_runtime/proc/repair_cell_buses(cell_key)
	var/datum/assembly_bus_graph/G = graph()
	if (!G || !istext(cell_key) || !length(cell_key))
		return 0
	var/fixed = G.repair_cell(cell_key)
	if (damaged_cells)
		LAZYREMOVE(damaged_cells, cell_key)
	evaluate_coupling()
	if (assembly && !QDELETED(assembly))
		assembly.mark_dirty("bus_cell_repaired", cell_key)
	return fixed

/// Dispatches a named control signal from source_id over ASSEMBLY_BUS_SIGNAL.
/// Returns the ordered list of active reachable target node IDs (excluding source_id).
/datum/assembly_bus_runtime/proc/dispatch_signal(source_id, signal_name = "trigger", payload = null)
	var/list/targets = list()
	var/datum/assembly_bus_graph/G = graph()
	if (!G || !istext(source_id) || !length(source_id))
		return targets
	var/list/reached = G.reachable_from(ASSEMBLY_BUS_SIGNAL, source_id)
	for (var/nid in reached)
		if (nid != source_id)
			targets += nid
	LAZYINITLIST(signal_log)
	signal_log += list(list(
		"source" = source_id,
		"signal" = istext(signal_name) ? signal_name : "trigger",
		"targets" = targets.Copy(),
		"payload" = payload,
	))
	if (signal_log.len > 16)
		signal_log.Cut(1, signal_log.len - 15)
	return targets

/// Pure-scalar telemetry snapshot across all six physical buses and coupled faults.
/datum/assembly_bus_runtime/proc/full_bus_telemetry()
	var/datum/assembly_bus_graph/G = graph()
	var/list/buses = list()
	var/list/bus_faults = list()
	if (G)
		for (var/bt in G.bus_types())
			buses[bt] = G.bus_balance(bt)
		bus_faults = G.faults()
	var/list/coupled = evaluate_coupling()
	var/list/dmg = list()
	if (islist(damaged_cells))
		for (var/ck in assembly_sort_cell_keys(damaged_cells))
			dmg[ck] = damaged_cells[ck]["severity"]
	return list(
		"buses" = buses,
		"drivetrain" = drivetrain_summary(),
		"bus_faults" = bus_faults,
		"coupled_faults" = coupled,
		"damaged_cells" = dmg,
		"healthy" = (!bus_faults.len && !coupled.len) ? TRUE : FALSE,
	)

// ---------------------------------------------------------------------------
// Live MFD v2 Page Providers for Physical Buses and Blueprint Diffs

#ifdef CORE_HAS_MFD_V2

/// Live MFD page provider exposing BUS_NET telemetry and interactive node/signal commands.
/datum/mfd_page_provider/assembly_buses
	provider_id = "assembly_buses"
	priority = 20
	pages = list("BUS_NET")

/datum/mfd_page_provider/assembly_buses/provider_pages(datum/source, mob/user)
	var/datum/assembly/A = source
	if (!istype(A) || !A.bus_graph || !length(A.bus_graph.bus_types()))
		return list()
	return list("BUS_NET")

/datum/mfd_page_provider/assembly_buses/provider_static_revision(datum/source, page, mob/user, datum/mfd/view)
	var/datum/assembly/A = source
	if (!istype(A) || !A.bus_graph || page != "BUS_NET")
		return null
	return "[A.blueprint_digest || "live"]:[length(A.bus_graph.nodes)]:[length(A.bus_graph.edges)]"

/datum/mfd_page_provider/assembly_buses/provider_static(datum/source, page, mob/user, datum/mfd/view)
	var/datum/assembly/A = source
	if (!istype(A) || !A.bus_graph || page != "BUS_NET")
		return null
	return list(
		"bus_types" = A.bus_graph.bus_types(),
		"node_count" = length(A.bus_graph.nodes),
		"edge_count" = length(A.bus_graph.edges),
	)

/datum/mfd_page_provider/assembly_buses/provider_reading(datum/source, page, mob/user, datum/mfd/view)
	if (page != "BUS_NET")
		return list()
	var/datum/assembly/civ13/C = source
	if (istype(C) && C.bus_runtime && !QDELETED(C.bus_runtime))
		return C.bus_runtime.full_bus_telemetry()
	var/datum/assembly/A = source
	if (!istype(A) || !A.bus_graph)
		return list()
	var/list/buses = list()
	for (var/bt in A.bus_graph.bus_types())
		buses[bt] = A.bus_graph.bus_balance(bt)
	var/list/bf = A.bus_graph.faults()
	return list(
		"buses" = buses,
		"bus_faults" = bf,
		"coupled_faults" = list(),
		"damaged_cells" = list(),
		"healthy" = !bf.len,
	)

/datum/mfd_page_provider/assembly_buses/provider_order(datum/source, page, order, value, mob/user, datum/mfd/view)
	if (page != "BUS_NET")
		return "Nothing answers."
	var/datum/assembly/A = source
	if (!istype(A) || !A.bus_graph)
		return "No bus network attached."
	if (order == "toggle_node" && istext(value))
		var/list/parts = splittext(value, ":")
		if (parts.len != 2)
			return "Node key must be bus:id."
		var/datum/assembly_bus_node/N = A.bus_graph.get_node(parts[1], parts[2])
		if (!N)
			return "Unknown bus node."
		N.enabled = !N.enabled
		A.bus_graph._mutated("bus_node_toggled", value)
		return "Node [value] [N.enabled ? "enabled" : "disabled"]."
	if (order == "dispatch_signal" && istext(value))
		var/datum/assembly/civ13/C = source
		if (!istype(C) || !C.bus_runtime)
			return "Signal runtime unavailable."
		var/list/reached = C.bus_runtime.dispatch_signal(value, "mfd_order")
		return "Signal sent to [reached.len] target(s)."
	return "Nothing answers."

/// Live MFD page provider exposing BLUEPRINT_DIFF against the assembly's attached C13ASM/2 blueprint.
/datum/mfd_page_provider/assembly_diff
	provider_id = "assembly_diff"
	priority = 30
	pages = list("BLUEPRINT_DIFF")

/datum/mfd_page_provider/assembly_diff/provider_pages(datum/source, mob/user)
	var/datum/assembly/A = source
	if (!istype(A) || !istext(A.blueprint_code) || !length(A.blueprint_code))
		return list()
	return list("BLUEPRINT_DIFF")

/datum/mfd_page_provider/assembly_diff/provider_static_revision(datum/source, page, mob/user, datum/mfd/view)
	var/datum/assembly/A = source
	if (!istype(A) || page != "BLUEPRINT_DIFF")
		return null
	return A.blueprint_digest || "none"

/datum/mfd_page_provider/assembly_diff/provider_static(datum/source, page, mob/user, datum/mfd/view)
	var/datum/assembly/A = source
	if (!istype(A) || page != "BLUEPRINT_DIFF")
		return null
	return list(
		"blueprint_digest" = A.blueprint_digest,
		"preset_id" = A.preset_id,
		"name" = A.name,
	)

/datum/mfd_page_provider/assembly_diff/provider_reading(datum/source, page, mob/user, datum/mfd/view)
	if (page != "BLUEPRINT_DIFF")
		return list()
	var/datum/assembly/A = source
	if (!istype(A))
		return list()
	var/list/diff = A.diff_against_blueprint()
	if (!islist(diff))
		return list("matches" = FALSE, "repair_count" = 0, "error" = "No blueprint attached.")
	var/list/summary = islist(diff["summary"]) ? diff["summary"] : list()
	var/count = isnum(summary["total"]) ? summary["total"] : 0
	return list(
		"matches" = (count == 0) ? TRUE : FALSE,
		"repair_count" = count,
		"missing_cells" = diff["missing_cells"],
		"extra_cells" = diff["extra_cells"],
		"missing_edges" = diff["missing_edges"],
		"changed_edges" = diff["changed_edges"],
		"missing_slots" = diff["missing_slots"],
		"extra_slots" = diff["extra_slots"],
		"damaged_buses" = diff["damaged_buses"],
		"summary" = summary,
		"revision" = A.revision,
	)

#endif
