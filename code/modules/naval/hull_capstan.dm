// ============================================================
// Weighing anchor and trimming sail (docs/hull-ledger.md)
// ------------------------------------------------------------
// Life-at-sea phase 1b: two more jobs for a ship's crew.
//
// - Weighing anchor. "Weigh anchor" at the tiller of a boat or ship used to
//   be instant. Now whoever gives the order heaves her anchors up, which
//   takes HULL_WEIGH_PER_TILE deciseconds per tile of holding (a killick 8
//   seconds, an iron anchor 20). A capstan on her deck shares the work: every
//   other person standing beside a capstan when the order is given adds a
//   pair of hands. Lines to a mooring alone are cast off at once, and small
//   craft are not held up at all.
// - Trimming sail. When a hull under sail comes about, her set sails are
//   taken aback: each pushes HULL_ABACK_PUSH of what it did until a hand
//   trims it at its mast. Setting, reefing or furling a sail trims it too.
// ============================================================

#define HULL_WEIGH_PER_TILE 2
#define HULL_ABACK_PUSH 0.5
#define HULL_TRIM_TIME 20

/obj/structure/hull_capstan
	name = "capstan"
	desc = "A wooden drum on an upright spindle, with bars for the crew to heave on. Built on a ship's deck, it shares the work of weighing her anchors: everyone standing beside it when the anchor is weighed adds a pair of hands."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "capstan"
	layer = 3.1
	density = TRUE
	anchored = TRUE
	not_movable = TRUE
	not_disassemblable = FALSE
	flammable = TRUE

/obj/structure/hull_capstan/examine(mob/user, distance = -1)
	. = ..()
	var/datum/hull_ledger/L = hull_ledger_at(get_turf(src))
	if (L && L.craft)
		to_chat(user, SPAN_NOTICE("Aboard the [L.craft.name]. Weighing her anchors by hand takes [round(L.weigh_time() / 10)] seconds; each hand beside a capstan shares it."))
	else
		to_chat(user, SPAN_NOTICE("It turns nothing here. A capstan has to be built on the deck of a commissioned hull."))

// ---- Weighing anchor ----

// Deciseconds one person takes to weigh her anchors, or 0 when it is instant.
/datum/hull_ledger/proc/weigh_time()
	if (!needs_anchor() || grounded)
		return 0
	var/power = holding()
	return power * HULL_WEIGH_PER_TILE

// Everyone but H standing beside a capstan on her deck, awake and on their feet.
/datum/hull_ledger/proc/capstan_hands(mob/living/human/H = null)
	. = list()
	if (!craft || !craft.body)
		return
	for (var/turf/T in craft.body.cells())
		var/obj/structure/hull_capstan/C = locate() in T
		if (!C)
			continue
		for (var/mob/living/human/M in range(1, C))
			if (M == H || (M in .) || M.stat || M.lying || M.restrained() || !deck_holds(get_turf(M)))
				continue
			. += M

// H at the tiller orders her anchor weighed. TRUE once it is up.
/obj/structure/hull_tiller/proc/weigh_anchor(mob/living/human/H)
	var/datum/hull_ledger/L = craft ? craft.ledger : null
	var/time = L ? L.weigh_time() : 0
	if (time <= 0)
		craft.set_anchor(FALSE)
		return TRUE
	var/list/hands = L.capstan_hands(H)
	time = round(time / (1 + hands.len))
	if (hands.len)
		craft.crew_message(SPAN_NOTICE("[H] at the tiller: all hands to the capstan! [english_list(hands)] heave[hands.len == 1 ? "s" : ""] her anchor up."))
	else
		H.visible_message(SPAN_NOTICE("[H] starts hauling in the [craft.name]'s anchor cable."), SPAN_NOTICE("You start weighing her anchor alone. A capstan with hands beside it would make quicker work of it."))
	if (!hull_wait(H, time, src) || !craft || !craft.anchored || get_dist(H, src) > 1)
		to_chat(H, SPAN_WARNING("Her anchor is still down."))
		return FALSE
	craft.set_anchor(FALSE)
	hull_duty_done(H)
	for (var/mob/living/human/M in hands)
		if (!QDELETED(M) && !M.stat)
			hull_duty_done(M)
	return TRUE

// ---- Trimming sail ----

/obj/structure/vehicleparts/movement/sail
	// Taken aback by her coming about, until a hand trims it.
	var/aback = FALSE

// Her set sails are taken aback when she comes about (from /datum/craft/on_turn).
/datum/hull_ledger/proc/sails_taken_aback()
	. = 0
	if (!craft || hull_class() == HULL_CLASS_SMALL)
		return
	for (var/datum/craft_drive/fitted/sail/D in craft.drives)
		var/obj/structure/vehicleparts/movement/sail/M = D.source
		if (!istype(M) || QDELETED(M) || !M.handled_here() || M.aback || !D.ready())
			continue
		M.aback = TRUE
		.++
	if (.)
		craft.sail_trim()
		craft.crew_message(SPAN_WARNING("Coming about, the [craft.name]'s sails are taken aback: [.] sail\s pull[. == 1 ? "s" : ""] half as hard until trimmed at the mast."))

/obj/structure/vehicleparts/movement/sail/proc/aback_push()
	return aback ? HULL_ABACK_PUSH : 1

// H trims this sail. TRUE when it was done.
/obj/structure/vehicleparts/movement/sail/proc/trim_sail(mob/living/human/H)
	if (!aback || !handled_here() || handling || !istype(H))
		return FALSE
	handling = TRUE
	H.visible_message(SPAN_NOTICE("[H] hauls on the sheets of \the [src]."), SPAN_NOTICE("You trim the sail to the wind."))
	var/done = hull_wait(H, HULL_TRIM_TIME, src)
	handling = FALSE
	if (!done || QDELETED(src) || !aback)
		return FALSE
	aback = FALSE
	var/datum/craft/C = isturf(loc) ? craft_at(loc) : null
	if (C && C.ledger)
		C.sail_trim()
	to_chat(H, SPAN_NOTICE("The sail draws again."))
	hull_duty_done(H)
	return TRUE

// Sails aback, for the ship's work.
/datum/hull_ledger/proc/sails_aback()
	. = 0
	if (!craft)
		return
	for (var/datum/craft_drive/fitted/sail/D in craft.drives)
		var/obj/structure/vehicleparts/movement/sail/M = D.source
		if (istype(M) && !QDELETED(M) && M.aback)
			.++

#undef HULL_WEIGH_PER_TILE
#undef HULL_ABACK_PUSH
#undef HULL_TRIM_TIME
