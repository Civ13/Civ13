// An aircraft's frames and controls move only in her whole-plane moves: the
// tile step (do_move), a turn (do_matrix) and a change of level
// (shift_vehicle_level), which all set transforming_vehicle. Hand-built planes
// on Gaia came apart in flight (2026-12-06) without a trace: the controls and
// the nose row ended up tiles away from the rest. A move of one of her parts
// outside those moves, while she flies or taxis, is logged with the procs that
// made it, at most once a minute for each plane.

#define AIRCRAFT_LONE_MOVE_LOG_GAP 600

/obj/structure/vehicleparts/frame/car/aircraft/forceMove(atom/destination, special_event, list/throw_hop_token = null)
	var/atom/was = loc
	. = ..()
	var/obj/structure/vehicleparts/axis/aircraft/A = axis
	if (istype(A))
		A.lone_move_check(src, was)

// The controls of a hangar-built plane sit inside a frame: compare turfs.
// Hand-built controls stay unanchored on their tile, so Move() counts too.
/obj/structure/vehicleparts/axis/aircraft/forceMove(atom/destination, special_event, list/throw_hop_token = null)
	var/turf/was = get_turf(src)
	. = ..()
	lone_move_check(src, was)

/obj/structure/vehicleparts/axis/aircraft/Move()
	var/turf/was = get_turf(src)
	. = ..()
	lone_move_check(src, was)

/// Logs a move of part M of this aircraft (or of the aircraft itself) from was made outside her whole-plane moves.
/obj/structure/vehicleparts/axis/aircraft/proc/lone_move_check(atom/movable/M, atom/was)
	if (QDELETED(src) || transforming_vehicle || !components.len || !(moving || airborne()))
		return
	var/turf/now = get_turf(M)
	if (!isturf(was) || !now || now == was)
		return
	if (world.time < lone_move_logged + AIRCRAFT_LONE_MOVE_LOG_GAP)
		return
	lone_move_logged = world.time
	var/turf/from = was
	var/turf/here = get_turf(src)
	log_game("Aircraft: [name] (controls at [here ? "[here.x],[here.y],[here.z]" : "nowhere"], [flight_state]) - [M] moved on its own from [from.x],[from.y],[from.z] to [now.x],[now.y],[now.z]: [aircraft_proc_chain()]")

/// Returns the chain of procs from the immediate caller of this proc outwards, nearest first.
/proc/aircraft_proc_chain()
	var/list/names = list()
	var/callee/C = caller
	while (C && names.len < 12)
		names += "[C.proc]"
		C = C.caller
	return jointext(names, " < ")

#undef AIRCRAFT_LONE_MOVE_LOG_GAP
