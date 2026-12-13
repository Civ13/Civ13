// ============================================================
// Life rings and the sea still (docs/hull-ledger.md)
// ------------------------------------------------------------
// Life-at-sea phase 3b.
//
// - A life ring floats whoever holds it in deep water, as a lifejacket does:
//   they stop tiring and get their breath back. Throw it to someone in the
//   water; it floats where it lands, and a swimmer who reaches it picks it up.
// - A sea still boils salt water over a lit brazier or stove beside it and
//   condenses fresh water: SEA_STILL_RATE units a step into its fresh tank.
//   When the brine boils dry, the salt left in the pan can be scraped out.
//   An empty open container used on the still draws fresh water; anything
//   else poured in goes into the pan.
// ============================================================

#define SEA_STILL_PAN 100
#define SEA_STILL_TANK 100
#define SEA_STILL_RATE 1

// ---- Life ring ----

/obj/item/life_ring
	name = "life ring"
	desc = "A ring of cork sewn into painted canvas, with a grab line round it. Whoever holds it in deep water floats without tiring. Throw it to someone overboard."
	icon = 'icons/obj/life_ring.dmi'
	icon_state = "life_ring"
	item_state = "life_ring"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_life_ring.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_life_ring.dmi',
		)
	w_class = ITEM_SIZE_LARGE
	force = WEAPON_FORCE_HARMLESS
	throwforce = WEAPON_FORCE_HARMLESS
	throw_range = 6
	flammable = TRUE
	// It floats: deep water never takes it (check_sinking).
	sinkable = FALSE

// Afloat on open water it lies flat on the surface.
/obj/item/life_ring/update_icon()
	var/turf/T = loc
	icon_state = (istype(T, /turf/floor/beach/water) && !T.iscovered()) ? "life_ring_water" : "life_ring"

/obj/item/life_ring/dropped(mob/user)
	..()
	update_icon()

// Thrown, it lands flat on the water where it comes down.
/obj/item/life_ring/throw_impact(atom/hit_atom, speed)
	. = ..()
	update_icon()

/obj/item/life_ring/forceMove(atom/destination, special_event, list/throw_hop_token = null)
	. = ..()
	update_icon()

/obj/item/life_ring/pickup(mob/user)
	..()
	icon_state = "life_ring"

// TRUE when H holds a life ring.
/// Returns TRUE when the mob holds a life ring in either hand.
/mob/living/human/proc/holds_life_ring()
	return istype(l_hand, /obj/item/life_ring) || istype(r_hand, /obj/item/life_ring)

// ---- Sea still ----

/obj/structure/sea_still
	name = "sea still"
	desc = "A covered copper pan with a coiled worm and a tank under it. Set it beside a lit brazier or stove and pour in salt water: it boils off and runs into the tank fresh. Use an empty container on it to draw the fresh water."
	icon = 'icons/obj/distillery.dmi'
	icon_state = "distillery"
	density = TRUE
	anchored = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	flammable = FALSE
	var/fresh = 0
	var/tmp/working = FALSE

/obj/structure/sea_still/New()
	..()
	create_reagents(SEA_STILL_PAN)
	processing_objects += src

/obj/structure/sea_still/Destroy()
	processing_objects -= src
	return ..()

/obj/structure/sea_still/persistence_runtime_var(key)
	return key == "working" || ..()

/obj/structure/sea_still/examine(mob/user, distance = -1)
	..()
	var/brine = reagents ? round(reagents.get_reagent_amount("water")) : 0
	var/salt = reagents ? round(reagents.get_reagent_amount("sodiumchloride"), 0.1) : 0
	to_chat(user, SPAN_NOTICE("The pan holds [brine] unit\s of water[salt ? " and [salt] of salt" : ""]; the tank holds [round(fresh)] unit\s of fresh water."))
	if (!sea_still_heated(src))
		to_chat(user, SPAN_NOTICE("It needs a lit brazier or stove beside it."))

// TRUE when a lit brazier, stove or oven stands within a tile of A.
/// Returns TRUE when a lit heat source is within one tile of A.
/proc/sea_still_heated(atom/A)
	for (var/obj/structure/S in range(1, A))
		if (pour_heat_source_lit(S) && !storey_out_of_reach(A, S))
			return TRUE
	return FALSE

/obj/structure/sea_still/process()
	var/has_brine = reagents && reagents.get_reagent_amount("water") > 0 && fresh < SEA_STILL_TANK
	var/boiling = has_brine && sea_still_heated(src)
	if (boiling != working)
		working = boiling
		icon_state = working ? "distillery1" : "distillery"
	if (!has_brine)
		return PROCESS_KILL // idle until brine is poured in or fresh water drawn off
	if (!boiling)
		return
	var/amount = min(SEA_STILL_RATE, reagents.get_reagent_amount("water"), SEA_STILL_TANK - fresh)
	reagents.remove_reagent("water", amount)
	fresh += amount
	if (reagents.get_reagent_amount("water") <= 0 && reagents.get_reagent_amount("sodiumchloride") > 0)
		visible_message(SPAN_NOTICE("\The [src]'s pan boils dry, leaving a crust of salt."))

/obj/structure/sea_still/attackby(obj/item/W, mob/user)
	if (!istype(W, /obj/item/weapon/reagent_containers) || !W.is_open_container())
		return ..()
	var/obj/item/weapon/reagent_containers/C = W
	if (!C.reagents)
		return ..()
	if (!C.reagents.total_volume)
		sea_still_draw(src, C, user)
		return TRUE
	var/moved = C.reagents.trans_to_obj(src, min(C.reagents.total_volume, reagents.get_free_space()))
	if (moved > 0)
		to_chat(user, SPAN_NOTICE("You pour [round(moved)] unit\s into the pan of \the [src]."))
		processing_objects |= src
	else
		to_chat(user, SPAN_WARNING("The pan of \the [src] is full."))
	return TRUE

// An empty container draws fresh water from the tank, or the salt from a dry pan.
/// Fills container C from the sea still's fresh water for user. Returns TRUE when water was drawn.
/proc/sea_still_draw(obj/structure/sea_still/S, obj/item/weapon/reagent_containers/C, mob/user)
	if (S.fresh >= 1)
		var/amount = min(S.fresh, C.reagents.get_free_space())
		C.reagents.add_reagent("water", amount)
		S.fresh -= amount
		processing_objects |= S // room in the tank again
		to_chat(user, SPAN_NOTICE("You draw [round(amount)] unit\s of fresh water from \the [S]."))
		return TRUE
	if (S.reagents.get_reagent_amount("water") <= 0 && S.reagents.get_reagent_amount("sodiumchloride") > 0)
		var/amount = min(S.reagents.get_reagent_amount("sodiumchloride"), C.reagents.get_free_space())
		S.reagents.trans_id_to(C, "sodiumchloride", amount)
		to_chat(user, SPAN_NOTICE("You scrape [round(amount, 0.1)] unit\s of salt out of the dry pan."))
		return TRUE
	to_chat(user, SPAN_WARNING("The tank of \the [S] is empty."))
	return FALSE

#undef SEA_STILL_PAN
#undef SEA_STILL_TANK
#undef SEA_STILL_RATE
