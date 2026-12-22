// ============================================================
// Breaches on any deck of a built hull (crew submarine plan, wave 3)
// ------------------------------------------------------------
// A torpedo, a mine, a depth charge or a large animal that strikes a built
// hull tears a hole in her skin in the room it hits, on that room's deck: her
// main deck (storey 0), a deck below it (storey -1, -2, ...) or one above
// (storey 1, 2, ...). A hull dived deeper than she is rated for springs a
// breach on her lowest deck now and then.
//
// - A breach on her main deck or below lets the sea into the compartment it
//   opens into, like a hole in her floor (hold_breaches and flood_holes count
//   it), afloat or dived.
// - A breach above her main deck lets the sea into that room only while she
//   is dived (step_storey_breaches).
// - A shoring kit (damage_control.dm) wedged into a breach cuts what it lets
//   in to a quarter until it is welded; the next strike on it knocks the
//   shores out again.
// - Welding it shut takes HULL_STOREY_BREACH_STEEL steel with a welding tool
//   in the other hand, from beside it on its deck, or by a diver in the water
//   outside her on the same storey while she is dived.
//
// A breach is a fitting of its deck (storey_fittings.dm), so it sails, turns
// and saves with her like anything else aboard.
// ============================================================

#define HULL_STOREY_BREACH_STEEL 2
#define HULL_STOREY_BREACH_TIME 50
#define HULL_SHORING_TIME 30
#define HULL_SHORED_SHARE 0.25
// Share of a room above her main deck one breach fills per second while she is dived.
#define HULL_STOREY_BREACH_FILL 0.05
// Deciseconds between breaches sprung by water deeper than her rating.
#define HULL_CRUSH_GAP 600

/obj/structure/hull_breach
	name = "hull breach"
	desc = "A hole torn in the hull's plating, with the sea forcing its way in. A shoring kit slows it; steel welded over it, with a welding tool in your other hand, shuts it."
	icon = 'icons/turf/floors.dmi'
	icon_state = "platingdmg2"
	anchored = TRUE
	density = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	flammable = FALSE
	layer = 2.1
	var/shored = FALSE

/obj/structure/hull_breach/New()
	..()
	show_over_bulkhead()

/obj/structure/hull_breach/after_load()
	..()
	show_over_bulkhead()

// Her edge tiles hold bulkheads, and a hole hidden under one could not be found.
/// Draws a breach on her main deck over the bulkhead on its tile, if there is one.
/obj/structure/hull_breach/proc/show_over_bulkhead()
	if (storey_fitting)
		return
	for (var/obj/structure/hull_bulkhead/W in loc) // any storey: the storey is checked below
		if (!W.storey_fitting)
			layer = W.layer + 0.01

/obj/structure/hull_breach/storey_fitting_show()
	..()
	if (storey_fitting)
		layer += 0.01 // over a bulkhead of its storey, too

/obj/structure/hull_breach/ex_act(severity)
	return

/// Returns the hull ledger of the built hull this breach is in, or null.
/obj/structure/hull_breach/proc/ledger()
	var/datum/hull_ledger/L = hull_ledger_at(get_turf(src))
	return (L && L.craft && !L.sinking) ? L : null

/// Returns TRUE when this breach lets the sea in through her holes count (her main deck or below, not shored).
/obj/structure/hull_breach/proc/counts_as_hole()
	return !shored && storey_fitting <= 0

/obj/structure/hull_breach/update_icon()
	icon_state = shored ? "platingdmg1" : "platingdmg2"

/obj/structure/hull_breach/examine(mob/user)
	. = ..()
	if (shored)
		to_chat(user, SPAN_NOTICE("A shoring kit is wedged into it: it lets in a trickle until it is welded."))
	to_chat(user, SPAN_WARNING("Use [HULL_STOREY_BREACH_STEEL] steel on it, with a welding tool in your other hand, to shut it."))

/obj/structure/hull_breach/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/material/steel) && ishuman(user))
		hull_storey_breach_weld(user, W, src)
		return TRUE
	if (istype(W, /obj/item/weapon/shoring_kit) && ishuman(user))
		hull_storey_breach_shore(user, W, src)
		return TRUE
	return ..()

// ---- Opening a breach ----

/// Returns the deck of T, as near storey as she has a floor there: 0 for her main deck.
/datum/hull_ledger/proc/breach_storey_at(turf/T, storey)
	storey = round(storey)
	while (storey != 0)
		if (storey < 0 ? below_deck_at(T, storey) : loft_at(T, storey))
			return storey
		storey += storey < 0 ? 1 : -1
	return 0

/// Returns the cell of her nearest at, preferring her edge tiles. Null when she has none here.
/datum/hull_ledger/proc/breach_cell_near(turf/at)
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed() || !at)
		return null
	var/turf/best = null
	var/best_d = INFINITY
	for (var/turf/T in B.cells())
		if (T.z != at.z)
			continue
		var/edge = FALSE
		for (var/d in cardinal)
			if (!B.contains(get_step(T, d)))
				edge = TRUE
				break
		var/dist = get_dist(T, at) + (edge ? 0 : 0.5)
		if (dist < best_d)
			best_d = dist
			best = T
	return best

/// Returns her breaches aboard, as a list.
/datum/hull_ledger/proc/storey_breaches()
	. = list()
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return
	for (var/obj/structure/hull_breach/H in B.aboard())
		if (!QDELETED(H))
			. += H

/// Tears a breach in her skin near at, on deck storey (relative to her main deck). Returns the breach, or null.
/datum/hull_ledger/proc/open_storey_breach(turf/at, storey = 0, cause = "Something")
	if (!craft || sinking)
		return null
	var/turf/T = breach_cell_near(at)
	if (!T)
		return null
	storey = breach_storey_at(T, storey)
	for (var/obj/structure/hull_breach/old in T) // any storey: the storey is checked below
		if (old.storey_fitting == storey && !QDELETED(old))
			if (old.shored)
				// The strike knocks the shores out.
				old.shored = FALSE
				old.update_icon()
				if (old.counts_as_hole())
					holes++
				craft.crew_message(SPAN_DANGER("<b>The shoring gives way!</b> The breach in her [hull_deck_word(storey)] at [T.x], [T.y] is open again."))
			return old
	var/obj/structure/hull_breach/H = new(T)
	if (storey)
		H.storey_fitting_put(storey)
	// Dived, it goes down with her like everything else aboard (hull_sea_storeys.dm).
	if (craft.sea_dived())
		aloft_mark(H, craft)
	if (H.counts_as_hole())
		holes++
	playsound(T, 'sound/machines/submarine/hull_breach.ogg', 70, TRUE)
	craft.crew_message(SPAN_DANGER("<b>The [craft.name] is breached!</b> [cause] tears a hole in her [hull_deck_word(storey)] at [T.x], [T.y]. Weld steel over it to shut it."))
	return H

/// Returns the name of her deck at storey: main deck, a deck below or a deck above.
/proc/hull_deck_word(storey)
	if (!storey)
		return "main deck"
	if (storey < 0)
		return storey == -1 ? "deck below" : "deck [-storey] below"
	return storey == 1 ? "upper deck" : "deck [storey] above"

/// Returns the deck of her a strike at absolute water storey lands on, relative to her main deck. Null storey: her lowest deck.
/datum/hull_ledger/proc/strike_deck(storey)
	if (isnull(storey) || !dived)
		var/datum/craft_body/built/B = craft ? craft.body : null
		var/lowest = 0
		if (istype(B))
			for (var/turf/T in B.cells())
				for (var/obj/structure/loft/below_deck/F in T)
					lowest = min(lowest, F.storey)
		return lowest
	return storey - dive_storey

// A built hull hit by a mine, torpedo or depth charge: a breach in the room struck.
/datum/craft_body/built/mine_damage(turf/hit, storey = null)
	var/datum/hull_ledger/L = craft ? craft.ledger : null
	if (!L)
		return
	for (var/mob/M in aboard())
		shake_camera(M, 6, 4)
	L.open_storey_breach(hit, L.strike_deck(storey), "The blast")

// ---- Water through breaches ----

/// Lets the sea in through her breaches by seconds: shored ones on her lower decks, and those above her main deck while she is dived.
/datum/hull_ledger/proc/step_storey_breaches(seconds)
	if (seconds <= 0 || !craft)
		return
	step_crush(seconds)
	// Open lock-out doors let the sea in too (hull_lockout.dm).
	step_lockouts(seconds)
	// Hull guns set to fire on their own (hull_gun.dm).
	step_hull_guns()
	var/list/breaches = storey_breaches()
	if (!breaches.len)
		return
	for (var/obj/structure/hull_breach/H in breaches)
		var/turf/T = get_turf(H)
		var/share = H.shored ? HULL_SHORED_SHARE : 1
		if (H.storey_fitting <= 0)
			if (H.shored)
				add_water(hole_inflow_per_minute() * HULL_SHORED_SHARE * seconds / 60, capacity(), T)
			continue
		if (!dived)
			continue
		var/key = pressure_key(T, H.storey_fitting)
		if (!key)
			continue
		LAZYINITLIST(storey_water)
		storey_water[key] = min(1, (isnum(storey_water[key]) ? storey_water[key] : 0) + HULL_STOREY_BREACH_FILL * share * seconds)

/// Returns the pressure keys of rooms on her upper decks with an unshored breach, or null.
/datum/hull_ledger/proc/storey_breached_keys()
	for (var/obj/structure/hull_breach/H in storey_breaches())
		if (H.shored || H.storey_fitting <= 0)
			continue
		var/key = pressure_key(get_turf(H), H.storey_fitting)
		if (key)
			LAZYADD(., key)

/// Dived deeper than her rating, she springs a breach on her lowest deck now and then.
/datum/hull_ledger/var/tmp/next_crush = 0

/datum/hull_ledger/proc/step_crush(seconds)
	if (!dived || dive_storey >= 0 || sea_zone_for_storey(dive_storey) <= dive_rating)
		return
	if (world.time < next_crush)
		return
	next_crush = world.time + HULL_CRUSH_GAP
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return
	var/list/cells = B.cells()
	if (!cells.len)
		return
	open_storey_breach(pick(cells), strike_deck(null), "The crushing weight of the sea")

// ---- Shoring and welding ----

/// Returns why H cannot work on breach B from where they are, or null.
/proc/hull_storey_breach_reach(mob/living/human/H, obj/structure/hull_breach/B)
	var/datum/hull_ledger/L = B.ledger()
	if (!L)
		return "it is not in a hull afloat"
	if (get_dist(H, B) > 1 || H.z != B.z)
		return "stand beside it"
	if (H.stat || H.lying || H.restrained())
		return "you are in no state to work"
	var/turf/here = get_turf(H)
	if (L.craft.body.contains(here))
		if (storey_of_own(H) != B.storey_fitting)
			return "it is on another deck"
		return null
	// From the water outside her: a diver on the same storey while she is dived.
	if (!L.dived || storey_of_own(H) != L.dive_storey + B.storey_fitting)
		return "reach it from inside her, or from the water at its depth while she is dived"
	return null

/// Returns why H cannot weld steel W over breach B, or null.
/proc/hull_storey_breach_refusal(mob/living/human/H, obj/item/stack/material/steel/W, obj/structure/hull_breach/B)
	if (!istype(H) || !istype(W) || QDELETED(B))
		return "nothing to weld with"
	var/why = hull_storey_breach_reach(H, B)
	if (why)
		return why
	if (!is_tool(H.get_inactive_hand(), TOOL_WELDER))
		return "you need a welding tool in your other hand"
	if (W.amount < HULL_STOREY_BREACH_STEEL)
		return "it takes [HULL_STOREY_BREACH_STEEL] steel"
	return null

/// Has H weld steel W over breach B. Returns TRUE when it is shut.
/proc/hull_storey_breach_weld(mob/living/human/H, obj/item/stack/material/steel/W, obj/structure/hull_breach/B)
	var/why = hull_storey_breach_refusal(H, W, B)
	if (why)
		to_chat(H, SPAN_WARNING("You cannot shut the breach: [why]."))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] starts welding steel over the breach."), SPAN_NOTICE("You start welding steel over the breach."))
	if (!do_after(H, HULL_STOREY_BREACH_TIME, B) || hull_storey_breach_refusal(H, W, B))
		return FALSE
	W.use(HULL_STOREY_BREACH_STEEL)
	return hull_storey_breach_shut(B)

/// Shuts breach B. Returns TRUE.
/proc/hull_storey_breach_shut(obj/structure/hull_breach/B)
	var/datum/hull_ledger/L = B.ledger()
	var/turf/T = get_turf(B)
	if (L)
		if (B.counts_as_hole())
			L.holes = max(0, L.holes - 1)
		L.craft.crew_message(SPAN_NOTICE("The breach in her [hull_deck_word(B.storey_fitting)] at [T.x], [T.y] is welded shut."))
	qdel(B)
	return TRUE

/// Has H wedge shoring kit K into breach B. Returns TRUE when it is shored.
/proc/hull_storey_breach_shore(mob/living/human/H, obj/item/weapon/shoring_kit/K, obj/structure/hull_breach/B)
	if (B.shored)
		to_chat(H, SPAN_WARNING("It is already shored."))
		return FALSE
	var/why = hull_storey_breach_reach(H, B)
	if (why)
		to_chat(H, SPAN_WARNING("You cannot shore the breach: [why]."))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] starts wedging timber into the breach."), SPAN_NOTICE("You start wedging the shores into the breach."))
	if (!do_after(H, HULL_SHORING_TIME, B) || B.shored || hull_storey_breach_reach(H, B) || QDELETED(K))
		return FALSE
	return hull_storey_breach_shore_now(B, K)

/// Shores breach B with kit K (used up). Returns TRUE.
/proc/hull_storey_breach_shore_now(obj/structure/hull_breach/B, obj/item/weapon/shoring_kit/K = null)
	var/datum/hull_ledger/L = B.ledger()
	if (L && B.counts_as_hole())
		L.holes = max(0, L.holes - 1)
	B.shored = TRUE
	B.update_icon()
	if (K)
		qdel(K)
	if (L)
		L.craft.crew_message(SPAN_NOTICE("The breach in her [hull_deck_word(B.storey_fitting)] is shored. It still lets in a trickle until it is welded."))
	return TRUE

#undef HULL_STOREY_BREACH_STEEL
#undef HULL_STOREY_BREACH_TIME
#undef HULL_SHORING_TIME
#undef HULL_SHORED_SHARE
#undef HULL_STOREY_BREACH_FILL
#undef HULL_CRUSH_GAP
