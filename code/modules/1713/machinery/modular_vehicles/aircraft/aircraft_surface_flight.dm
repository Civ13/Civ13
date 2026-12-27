// Flight on the surface level (z-level retirement, step 4; docs/storey-migration.md).
//
// On every map an aircraft no longer climbs to the level above to fly: it
// stays on the level it took off from, and its altitude alone says how high
// it is (aircraft_altitude.dm). Airborne there, it is a storey of the sky
// (AIRCRAFT_SKY_STOREY):
//   - only what was aboard when it lifted off, and what its crew put down on
//     its frames, flies with it; the ground under it is never carried along;
//   - people and things on the ground pass under its frames (storey_apart),
//     and nobody on the ground reaches anyone or anything aboard, nor the
//     other way round (storey_out_of_reach);
//   - its crew walk about the airframe but cannot step off it in the air:
//     Bail Out is the way down (aircraft_bailout.dm);
//   - it is drawn over the roofs it flies above, and its shadow falls on the
//     ground under it (aircraft_view.dm);
//   - what it flies into is the ground's height: hills, trees, walls and the
//     storeys built on them, STOREY_HEIGHT_LEVELS a storey.
// Landing, crash-landing or breaking up puts everything aboard back on the
// ground storey. An aircraft already up on a retired upper building level
// (storey_levels_retired.dm) keeps flying there until it lands below.
//
// Crewed airships (naval/air_hull_sky.dm) and pedal airships (pedal_airship.dm)
// fly in the same sky storey. What carries something aboard there is its
// carrier: an aircraft's axis, an airship's craft or a pedal airship. The
// aloft_carrier_* procs below answer for each kind.

// The carrier M is aboard in the sky storey, or null.
/atom/movable/var/tmp/aloft_in = null
// Saved twin of aloft_in: TRUE while M is aboard an aircraft or a crewed
// airship in the sky. The carrier link itself is not saved, so a carrier
// restored in the sky boards again only what carries this mark
// (aloft_restore_aboard), never the ground under it.
/atom/movable/var/aloft_saved_aboard = FALSE

/// Returns TRUE when anything at all flies in the sky storey or over the open air, so storey checks cannot be skipped.
/proc/aloft_any()
	return length(airborne_aircraft) || length(sky_air_hulls) || length(aloft_pedal_airships) || length(sea_dived_hulls)

/// Returns TRUE when carrier C is up in the sky storey on the surface level.
/proc/aloft_carrier_up(C)
	if (istype(C, /obj/structure/vehicleparts/axis/aircraft))
		var/obj/structure/vehicleparts/axis/aircraft/A = C
		return A.aloft_on_surface()
	if (istype(C, /datum/craft/air))
		var/datum/craft/air/AC = C
		return AC.in_sky_storey()
	// A submarine dived on the water storeys (naval/hull_sea_storeys.dm).
	if (istype(C, /datum/craft))
		var/datum/craft/K = C
		return K.sea_dived()
	if (istype(C, /obj/structure/vehicle/bicycle/airship))
		var/obj/structure/vehicle/bicycle/airship/S = C
		return S.aloft_on_surface()
	// A frame-built submarine dived on the water storeys (ships/submarine_storeys.dm).
	if (istype(C, /obj/structure/vehicleparts/axis/ship/submarine))
		var/obj/structure/vehicleparts/axis/ship/submarine/B = C
		return B.storey_dived()
	return FALSE

/// Returns TRUE when M stands where carrier C holds it up: on an aircraft's frames, an airship's deck tiles, or in a pedal airship's gondola.
/proc/aloft_carrier_holds(C, atom/movable/M)
	if (QDELETED(M) || !isturf(M.loc))
		return FALSE
	if (istype(C, /obj/structure/vehicleparts/axis))
		return aloft_on_frame(M, C)
	if (istype(C, /datum/craft))
		var/datum/craft/AC = C
		return AC.body && AC.body.contains(M.loc)
	if (istype(C, /obj/structure/vehicle/bicycle/airship))
		var/obj/structure/vehicle/bicycle/airship/S = C
		return M.loc == S.loc && (M == S || (M in S.ontop))
	return FALSE

/// Returns the list of what carrier C has marked aboard, made when make is set.
/proc/aloft_carrier_list(C, make = FALSE)
	if (istype(C, /obj/structure/vehicleparts/axis/aircraft))
		var/obj/structure/vehicleparts/axis/aircraft/A = C
		if (make && !A.aloft_aboard)
			A.aloft_aboard = list()
		return A.aloft_aboard
	if (istype(C, /obj/structure/vehicleparts/axis/ship/submarine))
		var/obj/structure/vehicleparts/axis/ship/submarine/B = C
		if (make && !B.aloft_aboard)
			B.aloft_aboard = list()
		return B.aloft_aboard
	if (istype(C, /datum/craft))
		var/datum/craft/AC = C
		if (make && !AC.aloft_aboard)
			AC.aloft_aboard = list()
		return AC.aloft_aboard
	if (istype(C, /obj/structure/vehicle/bicycle/airship))
		var/obj/structure/vehicle/bicycle/airship/S = C
		if (make && !S.aloft_aboard)
			S.aloft_aboard = list()
		return S.aloft_aboard
	return null

/obj/structure/vehicleparts/axis/aircraft
	// Everything marked aboard at liftoff or put down aboard since, to clear on landing.
	var/tmp/list/aloft_aboard
	// Set while boarding at liftoff, when everything on the frames still counts as aboard.
	var/tmp/aloft_boarding = FALSE
	// Set by a plane flying in from another land (aircraft_crossing.dm): only these board, not the ground under her.
	var/tmp/list/aloft_board_only = null

/obj/structure/vehicleparts/axis/aircraft/persistence_runtime_var(key)
	return key == "aloft_aboard" || key == "aloft_boarding" || key == "aloft_board_only" || ..(key)

/// Returns TRUE when aircraft on level z fly on it rather than on a level above it:
/// every level but a retired upper building level, where one still aloft there
/// from before flies on until it lands on the level below.
/proc/flight_on_surface(z)
	return z && !storey_retired_level(z)

/// Returns TRUE when this aircraft flies on its own level: a surface level, and not
/// sitting over the open air of an old upper level (restored from before; it comes down).
/obj/structure/vehicleparts/axis/aircraft/proc/flies_on_own_level()
	if (!flight_on_surface(flight_z()))
		return FALSE
	return !istype(get_turf(src), /turf/sky/building)

/// Returns TRUE when this aircraft is airborne on the surface level, a storey of the sky.
/obj/structure/vehicleparts/axis/aircraft/proc/aloft_on_surface()
	return airborne() && flies_on_own_level()

/// Returns the level this aircraft flies on once it lifts off: its own on the surface, else the one above.
/obj/structure/vehicleparts/axis/aircraft/proc/takeoff_level()
	var/z = flight_z()
	return flies_on_own_level() ? z : multiz_level_above(z)

/// Returns the level this aircraft comes down to: its own on the surface, else the one below.
/obj/structure/vehicleparts/axis/aircraft/proc/landing_level()
	var/z = flight_z()
	return flies_on_own_level() ? z : multiz_level_below(z)

/// Moves the aircraft to target_z shifted by dx, dy; on its own level with no shift there is nothing to move.
/obj/structure/vehicleparts/axis/aircraft/proc/aircraft_move_to_level(target_z, dx = 0, dy = 0)
	if (target_z == flight_z() && !dx && !dy)
		return TRUE
	return aircraft_shift(target_z, dx, dy)

/// Returns TRUE when M is aboard an airborne aircraft on the surface level, standing on one of its frames.
/proc/aloft_aboard(atom/movable/M)
	if (!M || !M.aloft_in)
		return FALSE
	var/datum/carrier = M.aloft_in
	if (QDELETED(carrier) || !aloft_carrier_up(carrier))
		aloft_unmark(M)
		return FALSE
	// Not unmarked here: mid-step the frames and what they carry move one by one.
	return aloft_carrier_holds(M.aloft_in, M)

/// Returns TRUE when M stands on a frame of aircraft A (a frame stands on itself).
/proc/aloft_on_frame(atom/movable/M, obj/structure/vehicleparts/axis/A)
	if (!isturf(M.loc))
		return FALSE
	if (istype(M, /obj/structure/vehicleparts/frame))
		var/obj/structure/vehicleparts/frame/MF = M
		if (MF.axis == A)
			return TRUE
	for (var/obj/structure/vehicleparts/frame/F in M.loc)
		if (F.axis == A && F.loc == M.loc)
			return TRUE
	return FALSE

/// Draws M as aboard an aircraft in the sky: on the roof plane, so house roofs and
/// tree tops never hide it (as air_support_jet.dm). Layers stay as they are, so the
/// airframe's own walls and cabin roof still cover the crew inside.
/proc/aloft_draw(atom/movable/M)
	if (sea_dived_carrier(M.aloft_in))
		sea_dived_draw(M)
		return
	M.plane = ROOF_PLANE
	free_view_plane_used(ROOF_PLANE)

/// Marks M as aboard carrier A (an aircraft, airship or pedal airship) in the sky.
/proc/aloft_mark(atom/movable/M, A)
	if (QDELETED(M) || !A)
		return
	if (M.aloft_in && M.aloft_in != A)
		aloft_unmark(M)
	M.aloft_in = A
	// Only aircraft and crewed airships restore their aboard in the sky after a
	// load; a pedal airship comes down and a submarine has its own restore.
	M.aloft_saved_aboard = istype(A, /obj/structure/vehicleparts/axis/aircraft) || istype(A, /datum/craft/air)
	var/list/aboard = aloft_carrier_list(A, TRUE)
	aboard |= M
	aloft_draw(M)

/// Clears M's mark: back on the ground storey, drawn as it normally is.
/proc/aloft_unmark(atom/movable/M)
	if (!M)
		return
	M.aloft_saved_aboard = FALSE
	if (!M.aloft_in)
		return
	var/list/aboard = aloft_carrier_list(M.aloft_in)
	var/was_sea = sea_dived_carrier(M.aloft_in)
	M.aloft_in = null
	if (aboard)
		aboard -= M
	if (was_sea)
		sea_dived_undraw(M)
		return
	M.plane = initial(M.plane)

/// At liftoff on the surface: marks everything aboard as flying with the aircraft.
/obj/structure/vehicleparts/axis/aircraft/proc/aloft_board()
	var/list/boarding = aloft_board_only
	if (!boarding)
		aloft_boarding = TRUE
		add_transporting(FALSE)
		aloft_boarding = FALSE
		boarding = transporting
	for (var/atom/movable/M in (boarding | components))
		if (!QDELETED(M) && isturf(M.loc))
			aloft_mark(M, src)
	// Up off the ground the airframe redraws (a rotor over its mast spins up).
	for (var/obj/structure/vehicleparts/frame/F in frames())
		F.update_icon()

/// What stands on turfs and was saved aboard a carrier in the sky (aloft_saved_aboard): what a carrier restored up there boards again. Null when nothing there carries the mark, as in a save made before it existed.
/proc/aloft_restore_aboard(list/turfs)
	var/list/aboard = null
	for (var/turf/T in turfs)
		for (var/atom/movable/M in T) // any storey: only what was saved aboard the aircraft
			if (M.aloft_saved_aboard && M.loc == T && !QDELETED(M))
				LAZYADD(aboard, M)
	return aboard

/// After a load in flight: boards again what was aboard when the save was made, but not the ground under the airframe. A save without the marks boards only the airframe's own parts.
/obj/structure/vehicleparts/axis/aircraft/proc/aloft_board_restored()
	var/list/turfs = list()
	for (var/obj/structure/vehicleparts/frame/F in frames())
		turfs |= get_turf(F)
	var/list/aboard = aloft_restore_aboard(turfs)
	aloft_board_only = aboard ? aboard : list()
	aloft_board()
	aloft_board_only = null

/// On landing, a crash or breaking up: everything aboard is back on the ground storey.
/obj/structure/vehicleparts/axis/aircraft/proc/aloft_disembark()
	if (!aloft_aboard)
		return
	for (var/atom/movable/M in aloft_aboard.Copy())
		if (!QDELETED(M) && M.aloft_in == src)
			aloft_unmark(M)
	aloft_aboard = null

/// Called with the flight state set: boards everything at liftoff on the surface, and lets it all off on landing.
/obj/structure/vehicleparts/axis/aircraft/proc/aloft_state_changed(was_airborne)
	if (airborne() && !was_airborne && flies_on_own_level())
		aloft_board()
	else if (!airborne() && was_airborne)
		aloft_disembark()

/// After a step: keeps what is aboard drawn over the roofs (picked up and dropped things reset their plane), and lets off what was left behind.
/obj/structure/vehicleparts/axis/aircraft/proc/aloft_redraw()
	if (!aloft_aboard)
		return
	for (var/atom/movable/M in aloft_aboard.Copy())
		if (QDELETED(M) || M.aloft_in != src)
			aloft_aboard -= M
		else if (aloft_on_frame(M, src))
			aloft_draw(M)
		else
			aloft_unmark(M)

// axis.dm add_transporting: in the sky only what is aboard rides along.
/obj/structure/vehicleparts/axis/aircraft/cargo_aboard_ok(atom/movable/M)
	if (aloft_boarding || !aloft_on_surface())
		return TRUE
	return M.aloft_in == src

/// The storey of M aboard an aircraft in the sky, or null when it is not aboard one (loft_storeys.dm storey_of).
/proc/aloft_storey_of(atom/movable/M)
	return aloft_aboard(M) ? aloft_carrier_storey(M.aloft_in) : null

/// Returns the storey of what carrier C holds apart: the sky storey, or under the water for a dived submarine.
/proc/aloft_carrier_storey(C)
	return sea_dived_carrier(C) ? SEA_DIVED_STOREY : AIRCRAFT_SKY_STOREY

/// Returns TRUE when O and mover are one aboard an aircraft in the sky and the other not (storey_apart).
/proc/aloft_apart(atom/movable/O, atom/movable/mover)
	if (!aloft_any())
		return FALSE
	var/up_o = aloft_aboard(O) ? O.aloft_in : null
	var/up_m = aloft_aboard(mover) ? mover.aloft_in : null
	return up_o != up_m

// Items: put down by someone aboard on one of the aircraft's frames, an item
// stays aboard; picked up, it goes with whoever holds it.
/// Keeps this item aboard when user, aboard an aircraft in the sky, puts it down on its frames. Returns TRUE when it did.
/obj/item/proc/aloft_item_settle(mob/user)
	if (!user || !aloft_aboard(user) || !isturf(loc))
		if (aloft_in)
			aloft_unmark(src)
		return FALSE
	var/A = user.aloft_in
	// A pedal airship's gondola holds only its rider: what is put down falls.
	if (!istype(A, /obj/structure/vehicle/bicycle/airship) && aloft_carrier_holds(A, src))
		aloft_mark(src, A)
		return TRUE
	if (aloft_in)
		aloft_unmark(src)
	// Let go over the side: it falls a storey onto whoever stands below (castle_pour.dm).
	var/turf/T = loc
	falling_item_strike(src, T)
	if (!QDELETED(src) && loc == T)
		landed_from_fall(T)
	return FALSE

// The crew aboard an aircraft in the sky walk across its frames; the step that
// would take them off it is refused (mob_movement.dm).
/// Steps this human aboard an aircraft in the sky one tile in direct across its frames. Returns TRUE when they moved.
/mob/living/human/proc/aloft_step(direct)
	// Strapped into a seat the keys walk nobody: a pilot's keys work the controls, and two tiles off the seat those are out of reach.
	if (buckled)
		return FALSE
	if (istype(aloft_in, /datum/craft/air))
		return air_sky_step(direct)
	if (istype(aloft_in, /datum/craft))
		return sea_dived_step(direct)
	// An aircraft's frames, or a frame-built submarine's down the water storeys (ships/submarine_storeys.dm).
	var/obj/structure/vehicleparts/axis/A = aloft_in
	var/turf/here = get_turf(src)
	var/turf/dest = get_step(here, direct)
	dir = direct
	if (!istype(A) || !dest)
		return FALSE
	var/obj/structure/vehicleparts/frame/to_frame = null
	for (var/obj/structure/vehicleparts/frame/F in dest)
		// Flying by pixels her frames overlap the next tiles too: only one that stands there holds anybody.
		if (F.axis == A && F.loc == dest)
			to_frame = F
			break
	if (!to_frame)
		to_chat(src, SPAN_WARNING(istype(A, /obj/structure/vehicleparts/axis/aircraft) ? "It's a long way down. Bail out to leave \the [A] in the air." : "The sea presses on her hull all round. Surface her to go out on deck."))
		return FALSE
	for (var/obj/structure/vehicleparts/frame/F in here)
		if (F.axis == A && F.loc == here && !F.CheckExit(src, dest))
			return FALSE
	if (!to_frame.CanPass(src, here))
		return FALSE
	for (var/atom/movable/O in dest) // any storey: the storey is checked below
		if (O != to_frame && O.density && O.aloft_in == A && !aloft_overhang(O, dest) && !O.CanPass(src, here, 1.5))
			return FALSE
	forceMove(dest)
	step_x = 0
	step_y = 0
	// Part way across a tile she is drawn off the ground's tiles: they stand square on her deck and not on the tile under it.
	vehicle_offset_square_on_deck(src)
	aloft_draw(src)
	return TRUE

// The ground under the aircraft, as tall as what stands on it: storeys built
// there reach STOREY_HEIGHT_LEVELS a storey up, walls up there another storey.
/// Returns how far above its terrain the storeys built on turf G reach.
/proc/aircraft_storey_height(turf/G)
	. = 0
	if (!G)
		return
	for (var/obj/structure/loft/P in G)
		if (QDELETED(P) || P.storey <= 0)
			continue
		. = max(., (P.storey + (P.blocks ? 1 : 0)) * STOREY_HEIGHT_LEVELS)
