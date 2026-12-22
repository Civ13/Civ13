// ============================================================
// Hard docking a spacecraft to a station's docking port
// ------------------------------------------------------------
// A spacecraft lying with one of her outer hatches on the tile outside a
// docking port's hatch, facing it, can latch on: the two hatches make a
// sealed collar, and her crew and the station's walk across in shirtsleeves
// instead of taking the ferry.
//
// - She latches from her helm (the order "Hard dock", or the button in her
//   docking view) once she is at rest, hatch to hatch, at a port that
//   welcomes her party and a station steady enough to take ships.
// - While latched, neither open hatch is a breach, and with both open the
//   two modules share their air like any docked pair.
// - She cannot fire her thrusters or leave for the lanes until she undocks,
//   and she cannot undock until both hatches of the collar are shut. The
//   station's owners can release her from the port the same way.
// - The latch is the port's (docking_port.latched, saved with it). If her
//   hatch is no longer there the latch is simply open again.
//
// The port's bars work as ever: barred from inside, nobody comes aboard the
// station through it.
// ============================================================

// The hatch of a hull lying hatch to hatch against this port, or null.
/// Returns the outer hatch of another hull standing against the port's hatch, or null.
/obj/structure/docking_port/proc/mated_hatch()
	var/d = docking_view_port_way(src) // docking_view.dm
	var/turf/T = d ? get_step(loc, d) : null
	if (!T || !istype(T, /turf/floor/habitat))
		return null
	var/obj/structure/simple_door/habitat_hatch/H = storey_locate(/obj/structure/simple_door/habitat_hatch, T, src)
	if (!H || QDELETED(H))
		return null
	// Her hatch must face the port: its module's core lies two tiles beyond it.
	var/turf/core = get_step(get_step(T, d), d)
	if (!core || !(storey_locate(/obj/structure/habitat_core, core, src)))
		return null
	return H

// TRUE while a ship is latched here. A latch with no hatch left against it
// is let go.
/// Returns TRUE while a hull is latched to the port.
/obj/structure/docking_port/proc/hard_docked()
	if (!latched)
		return FALSE
	if (!mated_hatch())
		latched = FALSE
		return FALSE
	return TRUE

// Null when the collar may be let go, else why not: both hatches shut first.
/// Returns why the port cannot release the hull latched to it, or null.
/obj/structure/docking_port/proc/release_refusal()
	if (!hard_docked())
		return "nothing is latched to it"
	var/obj/structure/simple_door/habitat_hatch/mine = storey_locate(/obj/structure/simple_door/habitat_hatch, loc, src)
	var/obj/structure/simple_door/habitat_hatch/hers = mated_hatch()
	if ((mine && mine.is_open()) || (hers && hers.is_open()))
		return "shut both hatches of the collar first"
	return null

/// Lets go the hull latched to the port. Returns a refusal text, or null when released.
/obj/structure/docking_port/proc/release(mob/user)
	. = release_refusal()
	if (.)
		return
	var/obj/structure/simple_door/habitat_hatch/hers = mated_hatch()
	var/obj/structure/chart_helm/orbit/O = hers ? spacecraft_carrying(get_turf(hers)) : null
	latched = FALSE
	if (O)
		O.tell_crew(SPAN_NOTICE("The docking collar lets go: the [O.ship ? O.ship.name : "ship"] is free of the port."))
	if (user)
		user.visible_message(SPAN_NOTICE("[user] releases the docking collar."))
		log_game("Docking port: [key_name(user)] released the ship latched at [x],[y],[z].")
	return null

// The module beyond a latched collar on ring tile T of module C, or null.
// habitat_modules.dm asks this for breaches and for mixing air.
/// Returns the module on the far side of a latched docking collar across ring tile T of C, or null.
/proc/spacecraft_collar_core(turf/T, obj/structure/habitat_core/C)
	if (!T || !C)
		return null
	var/dx = T.x - C.x
	var/dy = T.y - C.y
	if ((dx && dy) || (!dx && !dy))
		return null
	var/sx = (dx > 0) - (dx < 0)
	var/sy = (dy > 0) - (dy < 0)
	var/turf/beyond = locate(T.x + sx, T.y + sy, T.z)
	if (!beyond)
		return null
	var/obj/structure/docking_port/P = storey_locate(/obj/structure/docking_port, T, C)
	if (!P)
		P = storey_locate(/obj/structure/docking_port, beyond, C)
	if (!P || QDELETED(P) || !P.hard_docked())
		return null
	if (!(storey_locate(/obj/structure/simple_door/habitat_hatch, beyond, C)))
		return null
	var/turf/far = locate(T.x + sx * 3, T.y + sy * 3, T.z)
	var/obj/structure/habitat_core/N = far ? (storey_locate(/obj/structure/habitat_core, far, C)) : null
	return (N && !QDELETED(N) && N != C) ? N : null

// TRUE when the far hatch of a latched collar on ring tile T of C stands open.
/// Returns TRUE when the hatch beyond ring tile T of C, across a latched collar, is open.
/proc/spacecraft_collar_open(turf/T, obj/structure/habitat_core/C)
	var/sx = (T.x > C.x) - (T.x < C.x)
	var/sy = (T.y > C.y) - (T.y < C.y)
	var/turf/beyond = locate(T.x + sx, T.y + sy, T.z)
	var/obj/structure/simple_door/habitat_hatch/H = beyond ? (storey_locate(/obj/structure/simple_door/habitat_hatch, beyond, C)) : null
	return H && !QDELETED(H) && H.is_open()

// ---------------------------------------------------------------- the ship

// The ports she is latched to.
/// Returns the docking ports the spacecraft is latched to.
/obj/structure/chart_helm/orbit/proc/docked_ports()
	var/list/found = list()
	var/datum/craft/S = helm_craft()
	var/datum/craft_body/B = S ? S.body : null
	if (!B)
		return found
	for (var/obj/structure/docking_port/P in orbit_docking_ports)
		if (QDELETED(P) || !P.latched || P.z != z || !P.hard_docked())
			continue
		var/obj/structure/simple_door/habitat_hatch/H = P.mated_hatch()
		if (H && B.contains(get_turf(H)))
			found += P
	return found

// The port one of her outer hatches lies against, facing it, or null.
/// Returns the docking port one of the spacecraft's hatches stands hatch to hatch with, or null.
/obj/structure/chart_helm/orbit/proc/dock_candidate()
	for (var/list/H in docking_hatches()) // docking_view.dm
		var/turf/out = get_step(H[3], H[4])
		var/obj/structure/docking_port/P = out ? storey_locate_at(/obj/structure/docking_port, out, H[5]) : null
		if (P && !QDELETED(P) && docking_view_port_way(P) == turn(H[4], 180))
			return P
	return null

// Null when she may fire or leave, else that she is latched (thrust_refusal
// and depart in spacecraft.dm).
/// Returns why the spacecraft cannot move for being hard docked, or null.
/obj/structure/chart_helm/orbit/proc/docked_refusal()
	return length(docked_ports()) ? "she is hard docked: undock her first" : null

/// Returns why the spacecraft cannot hard dock at port P now, or null.
/obj/structure/chart_helm/orbit/proc/hard_dock_refusal(obj/structure/docking_port/P)
	if (!helm_craft())
		return fault
	if (thrust_left > 0)
		return "her thrusters are still firing"
	if (!P)
		return "none of her hatches lies against a docking port"
	if (P.hard_docked())
		return "that port already holds a ship"
	if (!P.welcomes(party))
		return "that port does not welcome your party"
	var/turned = orbit_attitude_docking_refusal(P.owner()) // orbit_attitude.dm
	if (turned)
		return turned
	return null

// Latches her to the port she lies against. Returns null or why not.
/// Hard docks the spacecraft to the port at her hatch. Returns a refusal text, or null when latched.
/obj/structure/chart_helm/orbit/proc/hard_dock(mob/user)
	autodock_manual() // space_traffic/spacecraft_autodock.dm
	return hard_dock_latch(user)

// The latch itself, for the pilot and her docking autopilot alike.
/// Latches the spacecraft to the port at her hatch. Returns a refusal text, or null when latched.
/obj/structure/chart_helm/orbit/proc/hard_dock_latch(mob/user)
	var/obj/structure/docking_port/P = dock_candidate()
	. = hard_dock_refusal(P)
	if (.)
		return
	P.latched = TRUE
	orbit_attitude_knock_at(P, ORBIT_KNOCK_POD, "a ship hard docking")
	tell_crew(SPAN_NOTICE("The docking collar latches: the [ship ? ship.name : "ship"] is hard docked. Open both hatches to walk across."))
	if (user)
		log_game("Docking port: [key_name(user)] hard docked a ship at [P.x],[P.y],[P.z].")
	return null

// Lets go every port she is latched to. Returns null or why not.
/// Undocks the spacecraft from the ports she is latched to. Returns a refusal text, or null when free.
/obj/structure/chart_helm/orbit/proc/undock(mob/user)
	autodock_manual() // space_traffic/spacecraft_autodock.dm
	return undock_latch(user)

/// Lets go every port the spacecraft is latched to, for the pilot and the autopilot. Returns a refusal text, or null when free.
/obj/structure/chart_helm/orbit/proc/undock_latch(mob/user)
	var/list/ports = docked_ports()
	if (!length(ports))
		return "she is not hard docked"
	for (var/obj/structure/docking_port/P in ports)
		. = P.release_refusal()
		if (.)
			return
	for (var/obj/structure/docking_port/P in ports)
		P.release(user)
	return null
