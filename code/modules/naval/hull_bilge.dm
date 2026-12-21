// ============================================================
// The bilge: the lowest storey of a ship (below_deck.dm)
// ------------------------------------------------------------
// Whatever storey lies lowest on a tile of her, under her deck, is her bilge
// there: a cabin's planking or her hold floor when nothing lies under it, or
// bilge boards laid under those. hull_bilge_storey(T) finds it.
//
// Building: on a commissioned hull's deck, lay bilge boards on a tile that
// already has a storey under her deck: they go one storey under the lowest
// one there, so a ship can be built as deep as her builders want (each piece
// counts toward the size she can sail with). Then, standing on the storey
// over them, build a bilge hatch: its ladder goes straight down one storey.
// Click it to climb down, and click it again from below to climb back up.
//
// What her bilge does:
//   - Water gathers there first: her water fills her from the bilge up, each
//     storey taking HULL_BILGE_LAYER of what she can hold before the next
//     one up wets (below_deck_flood_share with a storey). The people in the
//     bilge are told of the first water; once it is full they are driven up
//     the nearest way out, half drowned, and nobody goes down until she is
//     pumped out.
//   - Pumps: a bilge pump built on her bilge, where her water gathers, lifts
//     a quarter more each step of its engine (HULL_BILGE_PUMP_BONUS).
//   - Leaks: a hole in her bottom can be patched from the bilge over it, by
//     someone beside it with wood and a hammer in their other hand.
// Bilge boards are cramped: crawled, not walked, and dark like any space
// below. A sea crossing carries them like the rest of her storeys.
// ============================================================

#define HULL_BILGE_PUMP_BONUS 1.25
#define HULL_BILGE_PATCH_TIME 60

/// Returns the lowest storey under her deck on T (her bilge there), or 0 when T has none.
/proc/hull_bilge_storey(turf/T)
	. = 0
	if (!T)
		return
	for (var/obj/structure/loft/below_deck/F in T)
		if (!QDELETED(F) && !F.blocks && F.storey < .)
			. = F.storey

/// Returns the floor of her bilge on T (the lowest storey under her deck there), or null.
/proc/hull_bilge_at(turf/T)
	var/lowest = hull_bilge_storey(T)
	return lowest ? below_deck_at(T, lowest) : null

/obj/structure/loft/below_deck/bilge
	name = "bilge boards"
	desc = "Loose boards over a ship's frames at the very bottom of her hull. Her water gathers here first."
	icon = 'icons/obj/ship_storeys.dmi'
	icon_state = "bilge_boards"
	storey = -2
	hide_level = 36
	invisibility = 36
	step_slowdown = 2
	step_volume = 10
	wet_text = HULL_BILGE_WET_TEXT
	label_text = "In the bilge - take the hatch up"
	climb_text = "You climb down into the bilge and crouch on her frames."
	leave_text = "You climb up out of the bilge."
	edge_text = "Her frames close in here. Take the hatch up."
	reach_out_text = "You can't reach up from the bilge."
	reach_in_text = "You can't reach into the bilge from here."

// Laid in play: one storey under the lowest one on its tile.
/obj/structure/loft/below_deck/bilge/on_runtime_spawn()
	var/lowest = 0
	for (var/obj/structure/loft/below_deck/F in loc)
		if (F != src && !QDELETED(F) && !F.blocks && F.storey < lowest)
			lowest = F.storey
	if (lowest && storey_hide_level(lowest - 1))
		storey = lowest - 1
		hide_level = storey_hide_level(storey)
		invisibility = hide_level
	..()

/obj/structure/loft/below_deck/examine(mob/user)
	. = ..()
	var/turf/T = get_turf(src)
	if (blocks || hull_bilge_storey(T) != storey)
		return
	// An airship has no bilge (air_hull.dm).
	var/datum/craft/C = craft_holding(T)
	if (!C || !C.ledger)
		return
	var/share = below_deck_flood_share(T, storey)
	if (share >= 1)
		to_chat(user, SPAN_DANGER("Her bilge is full of water here."))
	else if (share >= 0.02)
		to_chat(user, SPAN_WARNING("Water stands in her bilge, [round(100 * share)]% of the way up."))
	else
		to_chat(user, SPAN_NOTICE("Her bilge is dry here."))

// The hatch in a floor below her deck, its ladder straight down on its own
// tile one storey: built standing on the storey it starts from.
/obj/structure/loft_stairs/below_deck/hatch/bilge
	name = "bilge hatch"
	desc = "A hatch in the floor with a ladder down to the storey under it. Stand on it and click it to climb down or up."
	icon = 'icons/obj/ship_storeys.dmi'
	icon_state = "bilge_hatch"
	view_icon = 'icons/obj/ship_storeys.dmi'
	view_state = "bilge_hatch_below"
	storey = -2
	from_storey = -1
	no_floor_text = "It leads down to nothing: no bilge boards are laid under it."

/obj/structure/loft_stairs/below_deck/hatch/bilge/storey_fitting_put(n)
	if (n < 0 && storey_hide_level(n - 1))
		from_storey = n
		storey = n - 1
	..()
	hatch_view_show()

/obj/structure/loft_stairs/below_deck/hatch/bilge/attackby(obj/item/W, mob/living/human/user)
	if (ishuman(user) && (is_tool(W, TOOL_HAMMER) || is_tool(W, TOOL_CROWBAR)))
		below_deck_dismantle(user, src, 3)
		return TRUE
	return ..()

// For below_deck_build_refusal: why a bilge piece of new_type cannot be built
// on deck tile T of a commissioned hull, HULL_BILGE_BUILD_OK when it can, or
// null when new_type is no bilge piece.
/// Returns why new_type (bilge boards or a bilge hatch) cannot be built on T, HULL_BILGE_BUILD_OK, or null for other types.
/proc/hull_bilge_build_refusal(turf/T, new_type)
	if (ispath(new_type, /obj/structure/loft/below_deck/bilge))
		var/lowest = hull_bilge_storey(T)
		if (!lowest)
			return "Lay bilge boards under a hold floor or below-deck planking."
		if (!storey_hide_level(lowest - 1))
			return "She goes no deeper here."
		return HULL_BILGE_BUILD_OK
	if (ispath(new_type, /obj/structure/loft_stairs/below_deck/hatch/bilge))
		if (!hull_bilge_storey(T))
			return "Build it in a floor under her deck, standing on it."
		if (locate(/obj/structure/loft_stairs) in T) // any storey: one stair or ladder to a tile
			return "Something already climbs from here."
		return HULL_BILGE_BUILD_OK
	return null

// Pumps standing on her bilge, where her water gathers, lift more.
/// Returns what pump P lifts in a step, given what it would lift elsewhere.
/proc/hull_bilge_pump_lift(obj/structure/P, lift)
	if (lift > 0 && P.storey_fitting < 0 && P.storey_fitting == hull_bilge_storey(get_turf(P)))
		return lift * HULL_BILGE_PUMP_BONUS
	return lift

/// Patches the leak under floor B when user, beside it in her bilge, uses wood W on it. Returns TRUE when it handled the action.
/proc/hull_bilge_patch_attack(obj/item/W, mob/living/human/user, obj/structure/loft/below_deck/B)
	if (!istype(W, /obj/item/stack/material/wood) || !ishuman(user) || !is_tool(user.get_inactive_hand(), TOOL_HAMMER))
		return FALSE
	var/turf/T = get_turf(B)
	var/datum/craft/C = craft_at(T)
	if (!C || !C.ledger || !C.ledger.hole_at(T) || hull_bilge_storey(T) != B.storey)
		return FALSE
	hull_bilge_patch(user, W, B)
	return TRUE

/// Returns why H cannot patch the hole under bilge floor B with wood W, or null.
/proc/hull_bilge_patch_refusal(mob/living/human/H, obj/item/stack/material/wood/W, obj/structure/loft/below_deck/B)
	if (!istype(H) || !istype(W) || QDELETED(B))
		return "nothing to patch with"
	var/turf/T = get_turf(B)
	var/datum/craft/C = craft_at(T)
	if (!C || !C.ledger || !C.ledger.hole_at(T))
		return "there is no hole in her bottom here"
	if (hull_bilge_storey(T) != B.storey)
		return "patch it from her bilge, the lowest storey there"
	if (storey_of_own(H) != B.storey || !within_reach(H, B) || H.z != B.z)
		return "crawl beside it in the bilge"
	if (H.stat || H.restrained())
		return "you are in no state to patch her"
	if (!is_tool(H.get_inactive_hand(), TOOL_HAMMER))
		return "you need a hammer in your other hand"
	if (W.amount < HULL_PATCH_PLANKS)
		return "a patch takes [HULL_PATCH_PLANKS] pieces of wood"
	return null

/// Has H nail a patch over the hole under bilge floor B from inside the bilge. Returns the patch, or null.
/proc/hull_bilge_patch(mob/living/human/H, obj/item/stack/material/wood/W, obj/structure/loft/below_deck/B)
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

#undef HULL_BILGE_PUMP_BONUS
#undef HULL_BILGE_PATCH_TIME
