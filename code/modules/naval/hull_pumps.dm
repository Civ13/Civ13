// ============================================================
// Bilge pumps (docs/hull-ledger.md)
// ------------------------------------------------------------
// The pumps that keep a cellar dry (code/modules/1713/flood_pumps.dm) pump a
// hull's bilge when they stand on her deck: nothing new to build or learn.
//
// - Lever pump: worked by hand. Each stroke of three seconds lifts two
//   bucketfuls over the side, twice what a bucket does, and one hand at the
//   pump keeps ahead of one hole.
// - Steam mine pump: 80 bucketfuls a minute while its fire burns.
// - Sump pump: 40 bucketfuls a minute on cable power or its battery. Its
//   float switch runs it only while there is water in the bilge.
//
// The powered pumps are stepped with the ledger, every half minute while the
// hull is awake, and burn fuel and battery only then. Ashore and in a cellar
// the pumps behave as they always did.
// ============================================================

#define BILGE_LEVER_STROKE 2
#define BILGE_LEVER_TIME 30
#define BILGE_STEAM_PER_MINUTE 80
#define BILGE_SUMP_PER_MINUTE 40
#define BILGE_SUMP_CHARGE 5

// The ledger of the hull whose deck holds T, on either of her decks.
/// Returns the hull ledger whose deck contains turf T, or null.
/proc/hull_ledger_at(turf/T)
	if (!T)
		return null
	for (var/datum/hull_ledger/L in hull_ledgers)
		if (L.deck_holds(T))
			return L
	return null

// The pumps standing on her decks.
/// Returns the list of bilge pumps standing on this hull's deck.
/datum/hull_ledger/proc/pumps()
	. = list()
	for (var/obj/structure/cellar_pump/P in cellar_pumps)
		if (!QDELETED(P) && deck_holds(get_turf(P)))
			. += P

// One step of her powered pumps. Returns the bucketfuls they lifted.
/// Runs every pump on the hull for the given seconds and returns the total water removed.
/datum/hull_ledger/proc/pump_bilge(seconds)
	. = 0
	if (!cellar_pumps.len)
		return
	// Each lifts the water of the compartment it stands in (hull_compartments.dm).
	for (var/obj/structure/cellar_pump/P in pumps())
		// A pump down in her bilge lifts more (hull_bilge.dm).
		var/lift = hull_bilge_pump_lift(P, P.bilge_step(src, seconds))
		if (lift > 0)
			. += remove_water(lift, get_turf(P))

// What this pump can lift in a step of seconds aboard a hull, having burned
// what that costs it.
/// Hook for one bilge pumping step on ledger L over the given seconds. Returns 0 by default.
/obj/structure/cellar_pump/proc/bilge_step(datum/hull_ledger/L, seconds)
	return 0

/obj/structure/cellar_pump/steam/bilge_step(datum/hull_ledger/L, seconds)
	if (!on || fuel <= 0)
		set_running(FALSE)
		return 0
	fuel = max(0, fuel - seconds / 60)
	if (fuel <= 0)
		on = FALSE
		visible_message(SPAN_WARNING("\The [src]'s fire burns out and the beam stops."))
	set_running(on && fuel > 0)
	return BILGE_STEAM_PER_MINUTE * seconds / 60

/// Cuts automatic links from a newly laid pump lead to off-hull cables.
/datum/hull_ledger/proc/isolate_bilge_lead(obj/structure/cable/lead)
	var/datum/craft_body/B = craft?.body
	if (!B)
		return
	var/list/off_hull = list()
	for (var/obj/structure/cable/other in lead.connections)
		if (!B.carries(get_turf(other)))
			off_hull += other
	var/list/off_hull_risers = list()
	for (var/obj/structure/cable/other in lead.riser_links)
		if (!B.carries(get_turf(other)))
			off_hull_risers += other
	for (var/obj/structure/cable/other in off_hull)
		lead.cut_link(other)
	for (var/obj/structure/cable/other in off_hull_risers)
		LAZYREMOVE(lead.riser_links, other)
		LAZYREMOVE(other.riser_links, lead)
	if (!off_hull.len && !off_hull_risers.len)
		return
	for (var/obj/structure/cable/other in (off_hull | off_hull_risers))
		other.rebuild_supply()
	lead.rebuild_supply()

/// Returns TRUE if the lead and its connected fittings all stand on this hull.
/datum/hull_ledger/proc/bilge_circuit_aboard(obj/structure/cable/lead)
	var/datum/craft_body/B = craft?.body
	if (!B || QDELETED(lead) || !B.carries(get_turf(lead)))
		return FALSE
	// Built hulls use ordinary cables. At a berth their grid can still have
	// a link ashore, even though a rigid move would cut that link.
	for (var/obj/structure/cable/C in lead.battery_network())
		if (C.wiring_frame || !B.carries(get_turf(C)))
			return FALSE
		for (var/obj/fitting in C.connections)
			if (!QDELETED(fitting) && !B.carries(get_turf(fitting)))
				return FALSE
	return TRUE

/// Draws from the hull's own grid, dropping any reservation on a foreign grid.
/obj/structure/cellar_pump/sump/proc/draw_bilge_power(datum/hull_ledger/L)
	if (L.bilge_circuit_aboard(powersource))
		return draw_cable_power()
	release_power()
	return FALSE

/obj/structure/cellar_pump/sump/bilge_step(datum/hull_ledger/L, seconds)
	if (!on || !isturf(loc))
		release_power()
		set_running(FALSE)
		return 0
	if (L.water_at(get_turf(src)) < 1)
		// Idle on the float switch: draws only to keep the battery up.
		if (battery < initial(battery) && draw_bilge_power(L))
			battery = min(initial(battery), battery + BILGE_SUMP_CHARGE * seconds / 60)
		else
			release_power()
		set_running(FALSE)
		return 0
	if (draw_bilge_power(L))
		battery = min(initial(battery), battery + BILGE_SUMP_CHARGE * seconds / 60)
		set_running(TRUE)
		return BILGE_SUMP_PER_MINUTE * seconds / 60
	if (battery > 0)
		battery = max(0, battery - seconds / 60)
		set_running(TRUE)
		return BILGE_SUMP_PER_MINUTE * seconds / 60
	set_running(FALSE)
	return 0

// ---- The lever pump aboard ----

// Why H cannot work this pump on the hull of L, or null.
/// Returns why H cannot pump out ledger L here, or null when they can.
/obj/structure/cellar_pump/lever/proc/bilge_refusal(mob/living/H, datum/hull_ledger/L)
	if (!istype(H) || H.stat || H.lying || H.restrained())
		return "you are in no state to pump"
	if (!within_reach(H, src))
		return "you are too far from it"
	if (QDELETED(L) || !L.deck_holds(get_turf(src)))
		return "it is not aboard a hull"
	if (L.water_at(get_turf(src)) < 0.01)
		return L.water < 0.01 ? "her bilge is dry" : "its compartment is dry"
	return null

// H works the handle until the bilge is dry or they stop. Returns the
// bucketfuls that went over the side.
/// Has H pump the bilge of ledger L by hand. Returns the amount pumped out.
/obj/structure/cellar_pump/lever/proc/bilge_pump(mob/living/H, datum/hull_ledger/L)
	. = 0
	var/why = bilge_refusal(H, L)
	if (why)
		to_chat(H, SPAN_WARNING("You cannot pump her out: [why]."))
		return
	if (busy)
		to_chat(H, SPAN_WARNING("Someone is already working \the [src]."))
		return
	busy = TRUE
	update_icon()
	H.visible_message(SPAN_NOTICE("[H] starts working the handle of \the [src]."), SPAN_NOTICE("You start pumping out the bilge of the [L.craft.name]."))
	while (TRUE)
		// A shanty aboard keeps the stroke (crew_life.dm). On a moving deck
		// the hull carries pump and hand together; step or slip away and the
		// stroke breaks off. Started at rest, her getting under way carries
		// both and the stroke goes on.
		var/stroke = max(1, round(BILGE_LEVER_TIME * sea_shanty_factor(H)))
		var/aboard = vehicle_offset_deck_place(H) ? TRUE : FALSE
		var/list/hand_at = sea_pixel_place(H)
		var/list/pump_at = sea_pixel_place(src)
		var/holding = H.get_active_hand()
		var/began = world.time
		if (!sea_wait_aboard(H, stroke, null, src))
			if (QDELETED(src) || QDELETED(L) || QDELETED(H) || world.time <= began || H.get_active_hand() != holding)
				break
			if (!aboard && vehicle_offset_deck_place(H) && L.under_way() && !bilge_refusal(H, L))
				var/list/now_hand = sea_pixel_place(H)
				var/list/now_pump = sea_pixel_place(src)
				if (now_hand[1] - now_pump[1] == hand_at[1] - pump_at[1] && now_hand[2] - now_pump[2] == hand_at[2] - pump_at[2])
					continue
			break
		if (QDELETED(src) || bilge_refusal(H, L))
			break
		. += L.remove_water(BILGE_LEVER_STROKE, get_turf(src))
		sea_tally_add(H, 0.2) // the duty tally (crew_life.dm)
		playsound(get_turf(src), 'sound/effects/slosh.ogg', 25, TRUE)
	if (QDELETED(src))
		return
	busy = FALSE
	update_icon()
	if (. && !QDELETED(L))
		to_chat(H, SPAN_NOTICE("You pump [round(., 0.1)] bucketful\s over the side. [L.water_at(get_turf(src)) < 0.01 ? "The pump sucks air: [L.water < 0.01 ? "her bilge" : "its compartment"] is dry." : "Her bilge is [hull_depth_name(L.depth())]."]"))

/obj/structure/cellar_pump/lever/attack_hand(mob/living/user)
	var/datum/hull_ledger/L = istype(user) ? hull_ledger_at(get_turf(src)) : null
	if (L)
		bilge_pump(user, L)
		return
	return ..()

// The tiller counts her pumps.
/// Returns a sentence describing how many pumps stand on the deck and how many are working, or empty text.
/datum/hull_ledger/proc/pumps_text()
	var/list/aboard = pumps()
	if (!aboard.len)
		return ""
	var/working = 0
	for (var/obj/structure/cellar_pump/P in aboard)
		if (P.cellar_pumping())
			working++
	return " [aboard.len] pump\s stand[aboard.len == 1 ? "s" : ""] on her deck[working ? ", [working] of them working" : ""]."

#undef BILGE_LEVER_STROKE
#undef BILGE_LEVER_TIME
#undef BILGE_STEAM_PER_MINUTE
#undef BILGE_SUMP_PER_MINUTE
#undef BILGE_SUMP_CHARGE
