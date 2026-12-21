// ============================================================
// Digging out a hold in a refit at a berth (docs/berths.md)
// ------------------------------------------------------------
// A hull refitted to a draught (berth_refit.dm) that has a hold on its draught
// gets that hold fitted under her deck, as the slipway fits one in a new ship
// (slipway_draught.dm). The work is done from the tiller: "Dig out the hold"
// lays one hold floor at a time under a tile of her deck (naval/below_deck.dm),
// then fits the draught's ladders down to it, paid
// from the stack in hand at the slipway's prices (ship_draught_decks and the
// ladder piece). Her hold is only ever added to: hold floors the draught does
// not have stay where they are.
// ============================================================

#define REFIT_HOLD_FLOOR_TIME 30 // ticks to dig and floor one tile of hold
#define REFIT_HOLD_LADDER_TIME 50 // ticks to fit one ladder down to it

/obj/structure/hull_tiller
	var/tmp/refit_digging = FALSE

// What her refit to draught D still wants in her hold, in the order it is
// done: list(kind, deck turf, hold turf) with kind "floor" or "ladder".
// Text when the draught cannot be laid over her.
/// Returns the hold work needed to match sheet D, or a refusal text.
/obj/structure/hull_tiller/proc/refit_hold_work(datum/ship_draught/D)
	var/list/hold = D.decks["-1"]
	if (!hold || !hold.len)
		return list()
	var/list/at = refit_turfs(D)
	if (istext(at))
		return at
	var/list/floors = list()
	var/list/ladders = list()
	for (var/key in hold)
		var/turf/T = at[key]
		if (!below_deck_at(T))
			floors += list(list("floor", T, T))
		var/list/C = hold[key]
		if (C && C[1] == "X" && !below_deck_companionway_at(T))
			ladders += list(list("ladder", T, T))
	return floors + ladders

// What one piece of hold work costs: material key -> amount.
/// Returns the material cost of building the hold piece W, a ladder or a hold deck.
/proc/refit_hold_cost(list/W)
	if (W[1] == "ladder")
		var/list/X = ship_draught_pieces()["X"]
		return X["cost"]
	var/list/deck = ship_draught_decks["-1"]
	return deck["cost"]

// Why piece W of her hold cannot be done now, or null.
/// Returns the reason hold work item W cannot be done, or null if it can.
/obj/structure/hull_tiller/proc/refit_hold_refusal(list/W)
	var/datum/craft_body/built/B = body()
	if (!istype(B))
		return "She is not commissioned."
	var/turf/T = W[2]
	if (!(T in B.cells()))
		return "Her deck must be laid at [T.x],[T.y] before her hold is fitted under it."
	if (W[1] == "ladder")
		if (!below_deck_at(T))
			return "Floor her hold at [T.x],[T.y] before the ladder down to it is fitted."
		if ((locate(/obj/structure/multiz) in T) || (locate(/obj/structure/loft_stairs) in T)) // any storey: one climb per tile, deck or hold
			return "Something already climbs from her deck at [T.x],[T.y]."
		return null
	if (!tile_floor_cover(T))
		return "There is no deck plank at [T.x],[T.y] to fit her hold under."
	return null

// Does the work: floors first, then ladders.
/// Places the hold floor or ladder described by W. Returns the object placed.
/obj/structure/hull_tiller/proc/refit_hold_place(list/W)
	var/turf/T = W[2]
	if (W[1] == "floor")
		return below_deck_hold_lay(T)
	return below_deck_hatch_fit(T)

// "1 steel", "4 wood".
/// Returns a cost list as readable text.
/proc/refit_hold_cost_text(list/cost)
	var/list/parts = list()
	for (var/key in cost)
		parts += "[cost[key]] [key]"
	return english_list(parts)

// The shipwright at her tiller digs out her hold with the stack in hand, piece
// after piece while it pays.
/// Has H dig out the hull's hold according to the refit sheet.
/obj/structure/hull_tiller/proc/dig_out_hold(mob/living/human/H)
	if (refit_digging)
		to_chat(H, SPAN_WARNING("Her hold is already being dug out."))
		return
	var/why = refit_refusal()
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	var/code = refit_code
	var/datum/ship_draught/D = ship_draught_from_code(code)
	if (!D)
		to_chat(H, SPAN_WARNING("The sheet cannot be read."))
		return
	var/obj/item/stack/S = H.get_active_hand()
	var/dug = 0
	refit_digging = TRUE
	while (TRUE)
		var/list/work = refit_hold_work(D)
		if (istext(work))
			to_chat(H, SPAN_WARNING(work))
			break
		if (!work.len)
			to_chat(H, SPAN_NOTICE("Her hold is dug out to her sheet."))
			break
		var/key = (istype(S) && !QDELETED(S)) ? piece_material(S) : null
		var/list/W = null
		for (var/list/E in work)
			var/list/cost = refit_hold_cost(E)
			if (key && cost[key] && S.amount >= cost[key])
				W = E
				break
		if (!W)
			if (!dug)
				to_chat(H, SPAN_WARNING("Hold the materials in your hand: the next piece of her hold needs [refit_hold_cost_text(refit_hold_cost(work[1]))]."))
			break
		var/refusal = refit_hold_refusal(W)
		if (refusal)
			to_chat(H, SPAN_WARNING(refusal))
			break
		if (!dug)
			to_chat(H, SPAN_NOTICE("You set the crew to work on her hold..."))
		var/time = W[1] == "ladder" ? REFIT_HOLD_LADDER_TIME : REFIT_HOLD_FLOOR_TIME
		if (!do_after(H, yard_time(src, time), src) || QDELETED(src) || QDELETED(S) || S.loc != H || refit_code != code || refit_refusal() || refit_hold_refusal(W))
			break
		var/list/cost = refit_hold_cost(W)
		if (S.amount < cost[key] || !refit_hold_place(W))
			break
		S.use(cost[key])
		dug++
	refit_digging = FALSE
	qdel(D)
	if (!dug)
		return
	if (craft && craft.ledger)
		craft.ledger.bays_dirty = TRUE
	log_game("[key_name(H)] dug out [dug] piece\s of the hold of the [craft ? craft.name : "hull"] at [x],[y],[z].")
	var/result = mark_refit()
	H.visible_message(SPAN_NOTICE("[H]'s crew works on the hold of the [craft ? craft.name : "hull"]."), SPAN_NOTICE("[dug] piece\s of her hold [dug == 1 ? "is" : "are"] done.[refit_hold_left ? " [refit_hold_left] still to dig out." : ""]"))
	if (islist(result) && !refit_hold_left)
		report_refit(H, result, FALSE)

#undef REFIT_HOLD_FLOOR_TIME
#undef REFIT_HOLD_LADDER_TIME
