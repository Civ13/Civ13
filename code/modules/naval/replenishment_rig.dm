// ============================================================
// Replenishment rig (Space Engineers-style vehicle plan, rigid couplings: ships alongside)
// ------------------------------------------------------------
// A rig of a davit post, blocks and a jackstay line, set on a ship's deck.
// With another ship lying stopped within REPLENISH_REACH tiles of open water
// on one side, the crew sends a crate, locker, cask or barrel standing next
// to the rig across on the line to the nearest open tile of her deck. Fuel
// travels the same way, in barrels and drums. People cross by gangplank
// (hull_gangway.dm) or boarding lines (craft_grapple.dm).
//
// Both ships must have stopped. A locked store goes across shut, as it is.
// Nothing here is saved: the line is rigged for each load.
// ============================================================

#define REPLENISH_REACH 4
#define REPLENISH_TIME (5 SECONDS)

/obj/structure/replenishment_rig
	name = "replenishment rig"
	desc = "A davit post with blocks and a jackstay line. Set it on a ship's deck: with another ship stopped alongside, within four tiles of open water, it sends a crate, locker or barrel standing next to it across to her deck."
	icon = 'icons/obj/vessel_openings.dmi'
	icon_state = "davit"
	anchored = TRUE
	density = TRUE

/// Returns where this rig's line would land on another ship: list(other craft, landing turf), or a refusal text.
/obj/structure/replenishment_rig/proc/rig_target()
	var/turf/here = get_turf(src)
	var/datum/craft/mine = craft_at(here)
	if (!mine)
		return "The rig must stand on a ship's deck."
	if (mine.speed)
		return "Stop the ship before rigging the line."
	var/list/best = null
	var/best_n = INFINITY
	for (var/d in cardinal)
		var/turf/T = here
		for (var/n = 1, n <= REPLENISH_REACH + 1, n++)
			T = get_step(T, d)
			if (!T || T.density)
				break
			var/datum/craft/other = craft_at(T)
			if (other == mine)
				continue
			if (other)
				if (n < best_n && mine.boardable(T))
					best = list(other, T)
					best_n = n
				break
			if (!istype(T, /turf/floor/beach/water) || (locate(/obj/covers) in T))
				break
	if (!best)
		return "No ship lies alongside within [REPLENISH_REACH] tiles of open water."
	var/datum/craft/other = best[1]
	if (other.speed)
		return "\The [other.name] is under way. She must stop to take the line."
	return best

/// Returns the stores standing next to this rig on its own ship that can go across.
/obj/structure/replenishment_rig/proc/rig_loads()
	. = list()
	var/datum/craft/mine = craft_at(get_turf(src))
	for (var/turf/T in range(1, src))
		if (craft_at(T) != mine)
			continue
		for (var/obj/O in T) // any storey: the storey is checked below
			if (O != src && !O.anchored && O.vehicle_store_kind() && same_storey(O, src))
				. += O

/// Sends load across on the line to the landing turf of the other ship. Returns TRUE when it arrived.
/obj/structure/replenishment_rig/proc/send_across(obj/load, mob/living/human/H)
	var/list/target = rig_target()
	if (!islist(target))
		to_chat(H, SPAN_WARNING(target))
		return FALSE
	if (!(load in rig_loads()))
		return FALSE
	var/datum/craft/other = target[1]
	var/turf/landing = target[2]
	if (H)
		H.visible_message(SPAN_NOTICE("[H] hooks \the [load] onto the jackstay and starts hauling it across to \the [other.name]..."))
		if (!do_after(H, REPLENISH_TIME, src) || QDELETED(load) || !(load in rig_loads()))
			return FALSE
		var/list/again = rig_target()
		if (!islist(again) || again[1] != other || again[2] != landing)
			to_chat(H, SPAN_WARNING("The ships have moved apart. Rig the line again."))
			return FALSE
	load.forceMove(landing)
	playsound(landing, 'sound/effects/rustle1.ogg', 40, TRUE)
	landing.visible_message(SPAN_NOTICE("\The [load] comes across on the line from the other ship."))
	if (H)
		log_game("[key_name(H)] sent [load] across to [other.name] at [landing.x],[landing.y],[landing.z].")
	return TRUE

/obj/structure/replenishment_rig/attack_hand(mob/living/human/H)
	if (!istype(H) || !Adjacent(H) || H.incapacitated())
		return ..()
	var/list/target = rig_target()
	if (!islist(target))
		to_chat(H, SPAN_WARNING(target))
		return
	var/list/loads = rig_loads()
	if (!loads.len)
		to_chat(H, SPAN_WARNING("Stand a crate, locker or barrel next to the rig to send it across."))
		return
	var/list/options = list()
	for (var/obj/O in loads)
		options["[O.name] ([O.vehicle_store_kind()])"] = O
	var/datum/craft/other = target[1]
	var/choice = pick_option(H, "Send what across to \the [other.name]?", name, options)
	var/obj/load = options[choice]
	if (!load || QDELETED(src) || !Adjacent(H))
		return
	send_across(load, H)

#undef REPLENISH_REACH
#undef REPLENISH_TIME
