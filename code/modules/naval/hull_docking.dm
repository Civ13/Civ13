// ============================================================
// Docking a dived submarine to a seabed base (step 6 of the underwater
// bases plan)
// ------------------------------------------------------------
// A dived hull (hull_diving.dm) docks where a watertight door on her edge
// stands right against a hatch in the hull of a dry base module on the
// seabed (space/habitat_modules.dm). The collar between them is sealed:
//
// - her compartment stays sealed with that door open while the module's
//   hatch is shut, or open onto the module's dry air;
// - the module's hatch, open onto her door, is no breach while her door is
//   shut, or open onto her sealed compartment;
// - her crew step between the two without diving suits.
//
// Undock by shutting the door and the hatch. If she moves off, or the
// module floods, the collar is open sea again and both flood as usual.
// ============================================================

// The dry seabed module whose hatch on N meets the watertight door on T, or
// null. Either may be open or shut.
/// Returns the habitat core docked to the hull through the hatch between T and N, or null.
/proc/hull_dock_module(turf/T, turf/N, storey = 0)
	if (!T || !N || T.z != N.z || get_dist(T, N) != 1)
		return null
	if ((T.x != N.x) && (T.y != N.y))
		return null
	// A module down the water storeys (multiz/storey_sea_habitats.dm).
	if (!istype(N, /turf/floor/habitat))
		return sea_storey_diving_on() ? hull_dock_module_storey(T, N, storey) : null
	// The door and the hatch meet on one storey (sub_storeys.dm): her door
	// built on that deck of hers, the hatch on that storey of the module.
	var/obj/structure/simple_door/habitat_hatch/H = null
	for (var/obj/structure/simple_door/habitat_hatch/each in N)
		if (!QDELETED(each) && each.storey_fitting == storey)
			H = each
			break
	if (!H)
		return null
	var/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight/D = null
	for (var/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight/each in T)
		if (!QDELETED(each) && each.loc == T && each.storey_fitting == storey)
			D = each
			break
	if (!D)
		return null
	var/turf/floor/habitat/F = N
	var/obj/structure/habitat_core/C = F.habitat_core()
	if (!C || QDELETED(C) || !C.submerged() || C.flooded())
		return null
	return C

// TRUE when the edge of her deck tile T onto N, outside her hull, is a
// docking collar (hull_pressure.dm).
/// Returns TRUE when the edge between T and N on storey (0: her deck) is a docked habitat hatch on a dived hull.
/datum/hull_ledger/proc/pressure_docked_edge(turf/T, turf/N, storey = 0)
	return dived && hull_dock_module(T, N, storey) ? TRUE : FALSE

// TRUE when the hatch on ring tile T of module C opens onto a docked
// submarine (habitat_modules.dm): her shut door, or her sealed compartment.
/// Returns TRUE when the habitat hatch at T is docked to a dived hull belonging to core C.
/proc/habitat_hatch_docked_hull(turf/T, obj/structure/habitat_core/C)
	if (!T || !C)
		return FALSE
	var/dx = T.x - C.x
	var/dy = T.y - C.y
	if (dx && dy)
		return FALSE
	var/turf/beyond = locate(T.x + ((dx > 0) - (dx < 0)), T.y + ((dy > 0) - (dy < 0)), T.z)
	if (!beyond)
		return FALSE
	// A module down the water storeys meets her main deck on its storey.
	var/own = 0
	if (C.storey_fitting)
		var/datum/hull_ledger/D = sea_dived_ledger_at(beyond)
		if (!D)
			return FALSE
		own = C.storey_fitting - D.dive_storey
	if (hull_dock_module(beyond, T, own) != C)
		return FALSE
	var/datum/hull_ledger/L = hull_ledger_at(beyond)
	if (!L || !L.dived)
		return FALSE
	if (hull_pressure_barrier(beyond))
		return TRUE
	return L.pressure_room_intact(beyond)

// TRUE when a step from a base's hatch onto her deck tile dest goes through a
// docking collar into her sealed compartment (sea_layer.dm).
/// Returns TRUE when a step from a habitat turf into a dived hull's docked room is allowed.
/proc/hull_docked_step(turf/from, turf/dest)
	if (!from || !dest || !istype(from, /turf/floor/habitat))
		return FALSE
	var/datum/hull_ledger/L = hull_ledger_at(dest)
	if (!L || !L.dived || !L.pressure_docked_edge(dest, from))
		return FALSE
	return L.pressure_room_intact(dest)
