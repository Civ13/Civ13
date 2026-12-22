// Crewed airships in the sky storey (z-level retirement, step 4d;
// docs/storey-migration.md).
//
// Built on the ground, an airship no longer rises to the open-air level above
// to fly. Like the planes (aircraft_surface_flight.dm) she stays on the level
// she lifted off from, a storey up in its sky:
//   - what stood on her deck when she lifted off, and what her crew put down
//     or set up on it since, is aboard her and flies with her; the ground
//     under her, and whoever walks there, stays where it is;
//   - nobody on the ground reaches anyone or anything aboard, nor the other
//     way round (storey_out_of_reach); her crew walk her deck but cannot step
//     off it in the air;
//   - she passes over trees, people and low walls, but a roof, an upper
//     storey, a ladder, a cliff, a wall turf or another airship or plane up
//     there stops her (sky_tile_refusal);
//   - fire from the ground under her deck may strike her, and her crew shoot,
//     throw and bomb straight down at the ground (air_hull_overhead_fire,
//     airborne_ground_under);
//   - landing, sinking or breaking up lets everything aboard down onto the
//     ground under her.
// One already flying on an open-air level (built from a ladder top, or
// restored from a save made before) keeps flying there until she comes down.

// Airships up in the sky storey (made when the first lifts off).
var/global/list/sky_air_hulls

/datum/craft_body/built/air
	// Up in the sky storey of the level she stands on.
	var/sky = FALSE


/// Returns TRUE when an airship on the ground of level z rises into the sky storey of z rather than to the open-air level above.
/proc/sky_storey_level(z)
	return flight_on_surface(z)

/datum/craft_body/built/air/sky_storey()
	return sky

/datum/craft_body/built/air/cargo_rides(atom/movable/M)
	return !sky || (M && M.aloft_in == craft)

/datum/craft_body/built/air/body_state()
	. = ..()
	if (sky)
		.["sky"] = TRUE

/datum/craft_body/built/air/restore_state(list/state, turf/pivot)
	. = ..()
	if (.)
		sky = !!state["sky"]

/// Returns TRUE when this airship flies in the sky storey of her level.
/datum/craft/air/proc/in_sky_storey()
	var/datum/craft_body/built/air/B = body
	return istype(B) && B.sky && B.placed()

// ---- Lifting off and coming down ----

// Why she cannot rise into the sky storey from where she stands, or null: a
// roof over her deck holds her down, unless it is her own upper deck's floor
// (hull_storeys.dm), which rises with her.
/// Returns the reason the landed airship cannot rise into the sky storey, or null when it can.
/datum/craft/air/proc/sky_lift_refusal()
	var/datum/craft_body/built/air/B = body
	for (var/turf/D in B.cells())
		if ((locate(/obj/roof) in D) && !loft_at(D, 1))
			return "a roof or something overhead at [D.x],[D.y]: walk her out into the open first"
		// Everything else on her deck is hers and rises with her; another
		// airship or plane up there is in the way.
		for (var/atom/movable/M in D) // any storey: only what another aircraft holds up there counts
			if (M.loc == D && M.aloft_in && (M.density || istype(M, /obj/covers) || istype(M, /obj/structure/vehicleparts/frame)) && aloft_aboard(M))
				return "\the [M] overhead at [D.x],[D.y]: walk her out into the open first"
	return null

/// Lifts the airship into the sky storey: everything standing on her deck goes aboard.
/datum/craft/air/proc/sky_board()
	var/datum/craft_body/built/air/B = body
	if (!istype(B) || !B.placed())
		return
	B.sky = TRUE
	LAZYDISTINCTADD(sky_air_hulls, src)
	for (var/turf/T in B.cells())
		for (var/atom/movable/M in T) // any storey: everything on her deck rises with her
			if (M.loc == T && !QDELETED(M) && M.craft_cargo())
				aloft_mark(M, src)

/// Lifts the airship into the sky storey with only the things listed aboard (an airship arriving from another land).
/datum/craft/air/proc/sky_board_only(list/things)
	var/datum/craft_body/built/air/B = body
	if (!istype(B) || !B.placed())
		return
	B.sky = TRUE
	LAZYDISTINCTADD(sky_air_hulls, src)
	for (var/atom/movable/M in things)
		if (!QDELETED(M) && isturf(M.loc) && B.contains(M.loc))
			aloft_mark(M, src)

/// Back up in the sky storey after a load: boards again only what was aboard when the save was made (aloft_saved_aboard), not a house or anything else standing under her deck. A save made before that mark existed boards everything on her deck, as before.
/datum/craft/air/proc/sky_board_restored()
	var/datum/craft_body/built/air/B = body
	if (!istype(B) || !B.placed())
		return
	var/list/aboard = aloft_restore_aboard(B.cells())
	if (aboard)
		sky_board_only(aboard)
	else
		sky_board()

/// Lets everything aboard down onto the ground storey. Returns what was aboard, as a set.
/datum/craft/air/proc/sky_disembark()
	. = list()
	var/datum/craft_body/built/air/B = body
	if (istype(B))
		B.sky = FALSE
	LAZYREMOVE(sky_air_hulls, src)
	if (!aloft_aboard)
		return
	for (var/atom/movable/M in aloft_aboard.Copy())
		if (!QDELETED(M) && M.aloft_in == src)
			.[M] = TRUE
			aloft_unmark(M)
	aloft_aboard = null

/// Sets her down from the sky storey onto the ground under her deck.
/datum/craft/air/proc/sky_settle()
	sky_disembark()
	update_views()

// Why she cannot come down from the sky storey where she is, or null. Every
// tile under her must be clear, dry, level ground.
/// Returns the reason the airship cannot land from the sky storey, or null when it can.
/datum/craft/air/proc/sky_land_refusal()
	var/datum/craft_body/built/air/B = body
	for (var/turf/D in B.cells())
		if (air_hull_tree(D))
			return "a tree under her at [D.x],[D.y]"
		if (!air_ground_open(D, src))
			return "[D.density ? "\the [D]" : "rough ground or something in the way"] under her at [D.x],[D.y]"
	return null

// After each step (on_hop): keeps what is aboard drawn over the roofs, and
// lets down what was left off her deck.
/// Redraws what is aboard the airship in the sky storey and lets down what is no longer on her deck.
/datum/craft/air/proc/sky_redraw()
	if (aloft_aboard && in_sky_storey())
		for (var/atom/movable/M in aloft_aboard.Copy())
			if (QDELETED(M) || M.aloft_in != src)
				aloft_aboard -= M
			else if (aloft_carrier_holds(src, M))
				aloft_draw(M)
			else
				aloft_unmark(M)

// ---- Flying ----

// What stands up in the sky storey at D, besides her: a roof, an upper
// storey, a ladder, a cliff or wall, a balloon's cable, or another airship or
// plane up there. Null when the sky is clear.
/// Returns a name for what blocks the sky storey at turf D for airship own, or null.
/proc/air_sky_obstacle(turf/D, own)
	if (!D)
		return "the edge of the world"
	if (D.density)
		return "\the [D]"
	if (balloon_cable_height(D))
		return "a balloon's cable"
	for (var/atom/movable/M in D) // any storey: the storey is checked in the loop
		if (M.loc != D || QDELETED(M))
			continue
		if (M.aloft_in)
			if (M.aloft_in != own && (M.density || istype(M, /obj/covers) || istype(M, /obj/structure/vehicleparts/frame)) && aloft_aboard(M))
				return "\the [M]"
			continue
		if (istype(M, /obj/roof))
			return "a roof"
		if (istype(M, /obj/structure/multiz))
			return "a ladder"
		if (istype(M, /obj/structure/loft))
			var/obj/structure/loft/P = M
			if (P.storey >= 1)
				return "an upper storey"
	return null

// Why her deck cannot pass over tile D in the sky storey, or null.
/// Returns the reason the airship in the sky storey cannot move over turf D, or null when it can.
/datum/craft_body/built/air/proc/sky_tile_refusal(turf/D)
	var/what = air_sky_obstacle(D, craft)
	return what ? "[what] in the way at [D.x],[D.y]" : null

// The crew walk about her deck; the step that would take them off it is
// refused (mob_movement.dm, aloft_step).
/// Steps this human aboard an airship in the sky storey one tile in direct across her deck. Returns TRUE when they moved.
/mob/living/human/proc/air_sky_step(direct)
	var/datum/craft/air/C = aloft_in
	var/turf/here = get_turf(src)
	var/turf/dest = get_step(here, direct)
	dir = direct
	if (!istype(C) || !C.body || !dest)
		return FALSE
	if (!C.body.contains(dest))
		to_chat(src, SPAN_WARNING("It's a long way down. Bring her down to get off."))
		return FALSE
	for (var/atom/movable/O in here) // any storey: aloft_in picks who rides
		if (O != src && O.aloft_in == C && (O.flags & ON_BORDER) && !aloft_overhang(O, here) && !O.CheckExit(src, dest))
			return FALSE
	for (var/atom/movable/O in dest) // any storey: aloft_in picks who rides
		if (O != src && O.density && O.aloft_in == C && !aloft_overhang(O, dest) && !O.CanPass(src, here, 1.5))
			return FALSE
	forceMove(dest)
	step_x = 0
	step_y = 0
	aloft_draw(src)
	return TRUE

// ---- Building aboard ----

// Why user cannot build on deck tile T of an airship up in the sky storey:
// nobody on the ground reaches her, and her deck grows only on the ground.
/// Returns the reason user cannot build at T where an airship flies in the sky storey, or null.
/proc/air_sky_build_refusal(mob/user, turf/T)
	if (!user || !T || !length(sky_air_hulls))
		return null
	var/datum/craft/air/up = null
	for (var/datum/craft/air/C in sky_air_hulls)
		if (C.in_sky_storey() && C.body.contains(T))
			up = C
			break
	var/datum/craft/air/mine = (istype(user.aloft_in, /datum/craft/air) && aloft_aboard(user)) ? user.aloft_in : null
	if (mine && !up)
		return "It's a long way down from here."
	if (up && mine != up)
		return "\The [up.name] is up in the sky, out of reach."
	return null
