// ============================================================
// Locking out of a dived built hull on any deck (crew submarine plan, wave 3)
// ------------------------------------------------------------
// A watertight door in the edge of any of her decks is a lock-out door while
// she is dived down the water storeys (hull_sea_storeys.dm):
//
// - Opened, it lets the sea into the room behind it: a room above her main
//   deck fills in a few seconds, a compartment on her main deck or below
//   floods as through a hole. So divers suit up in a small room, shut the
//   door to the rest of her, and open the outer one.
// - A sealed diver steps out through the open door into the water outside
//   her on that deck's storey, and swims back in the same way.
// - Shut again, the room is blown dry by her air bank (sub_storey_water.dm)
//   or pumped out like any bilge.
//
// Docking collars with a seabed base (storey_sea_habitats.dm) still need her
// main deck; this is for divers.
// ============================================================

// Share of a room above her main deck an open lock-out door fills per second.
#define HULL_LOCKOUT_FILL 0.25
// Holes' worth of water an open lock-out door on her main deck or below lets in.
#define HULL_LOCKOUT_HOLES 4

/// Returns the open watertight door on the edge of her deck at T on storey, or null.
/datum/hull_ledger/proc/lockout_door_at(turf/T, storey)
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !T || !B.contains(T))
		return null
	var/edge = FALSE
	for (var/d in cardinal)
		if (!B.contains(get_step(T, d)))
			edge = TRUE
			break
	if (!edge)
		return null
	for (var/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight/D in T) // any storey: the storey is checked below
		if (!QDELETED(D) && D.loc == T && D.storey_fitting == storey && !D.density)
			return D
	return null

/// Returns TRUE when her deck at T has a floor on storey (relative to her main deck).
/datum/hull_ledger/proc/deck_floor_at(turf/T, storey)
	if (!storey)
		return TRUE
	return storey < 0 ? below_deck_at(T, storey) : loft_at(T, storey)

/// Lets the sea in through her open lock-out doors by seconds, while she is dived.
/datum/hull_ledger/proc/step_lockouts(seconds)
	if (!dived || dive_storey >= 0)
		return
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return
	for (var/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight/D in B.aboard())
		if (QDELETED(D) || D.density)
			continue
		var/turf/T = get_turf(D)
		if (lockout_door_at(T, D.storey_fitting) != D)
			continue
		if (D.storey_fitting <= 0)
			add_water(hole_inflow_per_minute() * HULL_LOCKOUT_HOLES * seconds / 60, capacity(), T)
			continue
		var/key = pressure_key(T, D.storey_fitting)
		if (!key)
			continue
		LAZYINITLIST(storey_water)
		storey_water[key] = min(1, (isnum(storey_water[key]) ? storey_water[key] : 0) + HULL_LOCKOUT_FILL * seconds)

/// Returns TRUE when something dense other than mover stands on storey of T.
/proc/sea_lockout_blocked(turf/T, storey, atom/movable/mover)
	for (var/atom/movable/A in T) // any storey: the storey is checked below
		if (A != mover && A.density && !istype(A, /obj/structure/loft) && storey_of_own(A) == storey)
			return TRUE
	return FALSE

/// Steps this human out through an open lock-out door of a dived hull into the water, or back in from the water. Returns TRUE once across.
/mob/living/human/proc/sea_lockout_cross(turf/here, turf/dest)
	if (!here || !dest || !sea_storey_diving_on())
		return FALSE
	// From the water in through the door.
	if (istype(loft_floor, /obj/structure/loft/sea_water) && !aloft_in)
		var/datum/hull_ledger/L = sea_dived_ledger_at(dest)
		if (!L || !L.dived || L.craft.body.contains(here))
			return FALSE
		var/rel = loft_floor.storey - L.dive_storey
		if (!L.lockout_door_at(dest, rel) || !L.deck_floor_at(dest, rel))
			return FALSE
		var/obj/structure/loft/F = rel ? (rel < 0 ? below_deck_at(dest, rel) : loft_at(dest, rel)) : null
		if (sea_lockout_blocked(dest, rel, src))
			to_chat(src, SPAN_WARNING("Something blocks the lock-out door from inside."))
			return TRUE
		loft_leave(null, "moved")
		forceMove(dest)
		if (F)
			loft_board(F)
		aloft_mark(src, L.craft)
		free_diving = FALSE
		to_chat(src, SPAN_NOTICE("You swim in through the lock-out door of the [L.craft.name]."))
		return TRUE
	// Out through the door into the water.
	var/datum/craft/K = aloft_in
	if (!istype(K) || !K.ledger || !K.ledger.dived || !K.sea_dived() || !K.body.contains(here) || K.body.contains(dest))
		return FALSE
	var/rel = storey_of_own(src)
	if (!K.ledger.lockout_door_at(here, rel))
		return FALSE
	if (!can_walk_seabed())
		to_chat(src, SPAN_WARNING("The sea outside would crush and drown you. Only a sealed diving suit goes out through a lock-out door."))
		return TRUE
	var/obj/structure/loft/sea_water/W = sea_storey_piece(dest, K.ledger.dive_storey + rel)
	if (!W)
		return FALSE
	if (sea_lockout_blocked(dest, K.ledger.dive_storey + rel, src))
		to_chat(src, SPAN_WARNING("Something blocks the way out of the lock-out door."))
		return TRUE
	aloft_unmark(src)
	if (loft_floor)
		loft_leave(null, "moved")
	forceMove(dest)
	loft_board(W)
	free_diving = FALSE
	to_chat(src, SPAN_NOTICE("You pull yourself out through the lock-out door into the dark water."))
	return TRUE

#undef HULL_LOCKOUT_FILL
#undef HULL_LOCKOUT_HOLES
