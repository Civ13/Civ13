// ============================================================
// The bilge: a storey under a ship's hold (below_deck.dm)
// ------------------------------------------------------------
// The lowest space in her: a crawl space down on her frames, under the floor
// of her hold or cabin, where her water gathers first. It is storey -2
// (HULL_BILGE_STOREY), laid on her own deck tiles like the storey over it.
//
// Building: on a commissioned hull's deck, lay bilge boards on a tile that
// already has a hold floor or below-deck planking under it. Then, standing in
// the hold, build a bilge hatch on a tile over the bilge: its ladder goes
// straight down. Click it to climb down, and click it again from the bilge to
// climb back up into the hold.
//
// What it does:
//   - Water shows here first: the people in it are told of any water at all
//     (HULL_BILGE_WET of her bilge), and once a quarter of what she can hold
//     is in her (HULL_BILGE_FULL) the bilge is full and they are driven up
//     the nearest bilge hatch into the hold, half drowned. Nobody goes down
//     until she is pumped out.
//   - Pumps: a bilge pump built down here, where her water gathers, lifts a
//     quarter more each stroke of its engine (HULL_BILGE_PUMP_BONUS).
//   - Leaks: a hole in her bottom can be patched from the bilge, by someone
//     beside it with wood and a hammer in their other hand.
//   - It is cramped: crawled, not walked, dark like any space below, and a
//     sea crossing carries it like the rest of her storeys.
// ============================================================

#define HULL_BILGE_WET 0.02
#define HULL_BILGE_FULL 0.25
#define HULL_BILGE_PUMP_BONUS 1.25
#define HULL_BILGE_PATCH_TIME 60

/obj/structure/loft/below_deck/bilge
	name = "bilge boards"
	desc = "Loose boards over a ship's frames at the very bottom of her hull, under her hold. Her water gathers here first."
	color = "#8a7a66"
	storey = HULL_BILGE_STOREY
	hide_level = 36
	invisibility = 36
	step_slowdown = 2
	step_volume = 10
	flood_wet = HULL_BILGE_WET
	flood_full = HULL_BILGE_FULL
	wet_text = "Bilge water laps at you as you crawl. She is taking water: pump her out before it rises into the hold."
	label_text = "In the bilge - take the hatch up"
	climb_text = "You climb down into the bilge and crouch on her frames."
	leave_text = "You climb up out of the bilge into the hold."
	edge_text = "Her frames close in here. Take the hatch up."
	reach_out_text = "You can't reach the hold from the bilge."
	reach_in_text = "You can't reach into the bilge from here."

/obj/structure/loft/below_deck/bilge/examine(mob/user)
	. = ..()
	var/share = below_deck_flood_share(get_turf(src))
	if (share >= flood_full)
		to_chat(user, SPAN_DANGER("The bilge is full of water."))
	else if (share >= flood_wet)
		to_chat(user, SPAN_WARNING("Water stands in the bilge, [round(100 * share / flood_full)]% of the way to the hold floor."))
	else
		to_chat(user, SPAN_NOTICE("The bilge is dry."))

/obj/structure/loft/below_deck/bilge/attackby(obj/item/W, mob/living/human/user)
	if (istype(W, /obj/item/stack/material/wood) && ishuman(user) && is_tool(user.get_inactive_hand(), TOOL_HAMMER))
		var/datum/craft/C = craft_at(get_turf(src))
		if (C && C.ledger && C.ledger.hole_at(get_turf(src)))
			hull_bilge_patch(user, W, src)
			return TRUE
	return ..()

// Driven up out of the water: into the hold, by the nearest bilge hatch.
/obj/structure/loft/below_deck/bilge/flood_drive_up(mob/living/human/H)
	var/obj/structure/loft_stairs/below_deck/S = below_deck_nearest_companionway(get_turf(H), storey + 1)
	if (!S || !H.loft_descend(S))
		return ..()
	H.adjustOxyLoss(5)
	H.visible_message(SPAN_WARNING("[H] scrambles up out of the bilge, soaked."), SPAN_DANGER("The bilge fills! You struggle up into the hold, coughing up water."))

// The hatch in the floor of her hold, its ladder straight down on its own tile.
/obj/structure/loft_stairs/below_deck/hatch/bilge
	name = "bilge hatch"
	desc = "A hatch in the floor of the hold with a ladder down into the bilge. Stand on it and click it to climb down or up."
	storey = HULL_BILGE_STOREY
	from_storey = -1
	no_floor_text = "It leads down to nothing: no bilge boards are laid under it."

/obj/structure/loft_stairs/below_deck/hatch/bilge/attackby(obj/item/W, mob/living/human/user)
	if (ishuman(user) && (is_tool(W, TOOL_HAMMER) || is_tool(W, TOOL_CROWBAR)))
		below_deck_dismantle(user, src, 3)
		return TRUE
	return ..()

/// Returns the bilge boards on T, or null.
/proc/hull_bilge_at(turf/T)
	return below_deck_at(T, HULL_BILGE_STOREY)

// For below_deck_build_refusal: why a bilge piece of new_type cannot be built
// on deck tile T of a commissioned hull, HULL_BILGE_BUILD_OK when it can, or
// null when new_type is no bilge piece.
/// Returns why new_type (bilge boards or a bilge hatch) cannot be built on T, HULL_BILGE_BUILD_OK, or null for other types.
/proc/hull_bilge_build_refusal(turf/T, new_type)
	if (ispath(new_type, /obj/structure/loft/below_deck/bilge))
		if (!below_deck_at(T))
			return "Lay bilge boards under a hold floor or below-deck planking."
		if (loft_at(T, HULL_BILGE_STOREY))
			return "The bilge is already boarded here."
		return HULL_BILGE_BUILD_OK
	if (ispath(new_type, /obj/structure/loft_stairs/below_deck/hatch/bilge))
		if (!below_deck_at(T))
			return "Build it in the floor of her hold, standing in the hold."
		if (locate(/obj/structure/loft_stairs) in T)
			return "Something already climbs from here."
		return HULL_BILGE_BUILD_OK
	return null

// Pumps standing in the bilge, where her water gathers, lift more.
/// Returns what pump P lifts in a step, given what it would lift elsewhere.
/proc/hull_bilge_pump_lift(obj/structure/P, lift)
	if (lift > 0 && P.storey_fitting == HULL_BILGE_STOREY && hull_bilge_at(get_turf(P)))
		return lift * HULL_BILGE_PUMP_BONUS
	return lift

/// Returns why H cannot patch the hole under bilge boards B with wood W, or null.
/proc/hull_bilge_patch_refusal(mob/living/human/H, obj/item/stack/material/wood/W, obj/structure/loft/below_deck/bilge/B)
	if (!istype(H) || !istype(W) || QDELETED(B))
		return "nothing to patch with"
	var/turf/T = get_turf(B)
	var/datum/craft/C = craft_at(T)
	if (!C || !C.ledger || !C.ledger.hole_at(T))
		return "there is no hole in her bottom here"
	if (storey_of(H) != HULL_BILGE_STOREY || get_dist(H, B) > 1 || H.z != B.z)
		return "crawl beside it in the bilge"
	if (H.stat || H.restrained())
		return "you are in no state to patch her"
	if (!is_tool(H.get_inactive_hand(), TOOL_HAMMER))
		return "you need a hammer in your other hand"
	if (W.amount < HULL_PATCH_PLANKS)
		return "a patch takes [HULL_PATCH_PLANKS] pieces of wood"
	return null

/// Has H nail a patch over the hole under bilge boards B from inside the bilge. Returns the patch, or null.
/proc/hull_bilge_patch(mob/living/human/H, obj/item/stack/material/wood/W, obj/structure/loft/below_deck/bilge/B)
	var/why = hull_bilge_patch_refusal(H, W, B)
	if (why)
		to_chat(H, SPAN_WARNING("You cannot patch her here: [why]."))
		return null
	var/turf/T = get_turf(B)
	H.visible_message(SPAN_NOTICE("[H] starts nailing a patch over the leak."), SPAN_NOTICE("You start nailing a patch over the leak from inside her."))
	playsound(T, 'sound/items/Screwdriver.ogg', 50, TRUE)
	if (!do_after(H, HULL_BILGE_PATCH_TIME, B) || QDELETED(W) || hull_bilge_patch_refusal(H, W, B))
		return null
	return hull_patch_lay(craft_at(T), W, T)

#undef HULL_BILGE_WET
#undef HULL_BILGE_FULL
#undef HULL_BILGE_PUMP_BONUS
#undef HULL_BILGE_PATCH_TIME
