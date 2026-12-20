// ============================================================
// Water and electrics aboard a built hull (crew submarine plan, wave 2)
// ------------------------------------------------------------
// Sea water and live electrics do not mix. The powered boards of a built
// hull (the diving station, the sonar station, the reactor desk) each sit
// behind a breaker:
//
// - When water in the room where a board stands rises a quarter of the way
//   up, the board shorts: sparks fly, its breaker trips and it takes no power.
// - A tripped breaker stays tripped until someone resets it by hand at the
//   board, and it trips again at once while the room is still wet.
//
// Pump the room dry, then reset the breaker. Nothing runs on a timer: a board
// checks its breaker each time it asks for power.
// ============================================================

// Share of a room's water at which a board in it shorts.
#define HULL_SHORT_SHARE 0.25

// TRUE when this board's breaker has tripped. Saved: a tripped breaker stays tripped.
/obj/structure/var/breaker_tripped = FALSE

/// Returns TRUE when the room of the built hull where O stands has water a quarter of the way up or more.
/proc/hull_fitting_wet(obj/O)
	var/turf/T = get_turf(O)
	var/datum/hull_ledger/L = hull_ledger_at(T)
	if (!L)
		return FALSE
	var/storey = storey_of_own(O)
	if (storey > 0)
		return L.storey_water_at(T, storey) >= HULL_SHORT_SHARE
	var/bay = L.bay_at(T)
	var/cap = bay ? L.bay_capacity(bay) : L.capacity()
	return cap > 0 && L.water_at(T) >= cap * HULL_SHORT_SHARE

/// Returns TRUE when this board's breaker is closed and it is dry; shorts and trips it when water has reached it.
/obj/structure/proc/hull_breaker_closed()
	if (breaker_tripped)
		return FALSE
	if (!hull_fitting_wet(src))
		return TRUE
	breaker_tripped = TRUE
	// An open breaker gives back the power it held on its cable; the lead stays, so a reset draws again.
	if (istype(powersource, /obj/structure/cable))
		var/obj/structure/cable/CB = powersource
		if (CB.power_consumers[src])
			CB.power_consumers -= src
			powered = FALSE
	visible_message(SPAN_DANGER("Water reaches \the [src]: it shorts out in a shower of sparks and its breaker trips!"))
	var/datum/effect/effect/system/spark_spread/S = new
	S.set_up(3, 1, get_turf(src))
	S.start()
	return FALSE

/// Resets this board's breaker for user. Returns why it would not stay closed, or null.
/obj/structure/proc/hull_breaker_reset(mob/user)
	if (!breaker_tripped)
		return "Its breaker is not tripped."
	if (hull_fitting_wet(src))
		return "The water around \the [src] would short it again at once. Pump the room dry first."
	breaker_tripped = FALSE
	if (user)
		user.visible_message(SPAN_NOTICE("[user] resets the breaker of \the [src]."), SPAN_NOTICE("You reset the breaker of \the [src] and it hums back to life."))
	return null

/// Returns a line for examine about this board's breaker, or null when it is closed.
/obj/structure/proc/hull_breaker_text()
	return breaker_tripped ? "Its breaker has tripped: reset it by hand once the room is dry." : null

#undef HULL_SHORT_SHARE
