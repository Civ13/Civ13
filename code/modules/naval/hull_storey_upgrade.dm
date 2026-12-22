// ============================================================
// Adding a storey to a hull at her berth (phase 6 of the multi-storey
// submarine plan)
// ------------------------------------------------------------
// A commissioned hull lying at a berth (berth.dm: a boathouse slip, a
// slipway or a drydock) can be built up or down a whole storey at a time from
// her tiller: "Add a storey above" lays a deck over every tile of her top
// storey, "Add a storey below" lays one under every tile of her lowest. A
// ladder (above) or hatch (below) is fitted between the new storey and the
// one it joins. The shipwright pays from the stack in hand, tile by tile,
// as the hold is dug out in a refit (berth_refit_hold.dm).
//
// Each storey she has besides her main deck makes the next dearer: a tile of
// the next one costs the deck's price (ship_draught_decks) times one more
// than the storeys she has. The storey system itself has no cap; the limit
// here is her own: she may have no more storeys above (or below) her main
// deck than she is tiles wide at her narrowest, or she would roll over.
// ============================================================

#define HULL_STOREY_UPGRADE_TIME 30 // ticks to lay one tile of a new storey
#define HULL_STOREY_LADDER_TIME 50 // ticks to fit the ladder or hatch to it

/obj/structure/hull_tiller
	var/tmp/storey_upgrading = FALSE

/// Returns her highest storey (above: TRUE) or lowest storey (FALSE) on her main deck tiles, 0 for none.
/datum/craft_body/built/proc/storey_extent(above)
	. = 0
	for (var/turf/T in cells())
		for (var/obj/structure/loft/F in T)
			if (QDELETED(F) || F.blocks)
				continue
			if (above ? F.storey > . : F.storey < .)
				. = F.storey

/// Returns how many tiles wide she is at her narrowest, along or across her.
/datum/craft_body/built/proc/storey_beam()
	var/list/xs = list()
	var/list/ys = list()
	for (var/list/O in offsets)
		xs["[O[1]]"] = TRUE
		ys["[O[2]]"] = TRUE
	return max(1, min(xs.len, ys.len))

/// Returns how many storeys she has besides her main deck, on any of her tiles.
/datum/craft_body/built/proc/storey_count()
	var/list/seen = list()
	for (var/turf/T in cells())
		for (var/obj/structure/loft/F in T)
			if (!QDELETED(F) && !F.blocks && F.storey)
				seen["[F.storey]"] = TRUE
	return seen.len

/// Returns the cost of one tile of a new storey above (TRUE) or below (FALSE): material key -> amount.
/obj/structure/hull_tiller/proc/storey_upgrade_cost(above)
	var/datum/craft_body/built/B = body()
	var/times = 1 + (istype(B) ? B.storey_count() : 0)
	var/list/deck = ship_draught_decks[above ? "1" : "-1"]
	var/list/base = deck["cost"]
	. = list()
	for (var/key in base)
		.[key] = base[key] * times

/// Returns the storey the next upgrade above (TRUE) or below (FALSE) would add, or text why it cannot.
/obj/structure/hull_tiller/proc/storey_upgrade_level(above)
	var/why = refit_refusal()
	if (why)
		return why
	var/datum/craft_body/built/B = body()
	if (!istype(B) || !B.placed())
		return "She is not commissioned."
	var/n = B.storey_extent(above) + (above ? 1 : -1)
	if (abs(n) > B.storey_beam())
		return "She is [B.storey_beam()] tile\s wide at her narrowest: she can have no more storeys [above ? "above" : "below"] her main deck than that, or she would roll over."
	if (!storey_hide_level(n))
		return "She can be built no [above ? "higher" : "deeper"]."
	return n

/// Returns the tiles of her that would take a piece of storey n: those with the storey next to it toward her main deck.
/obj/structure/hull_tiller/proc/storey_upgrade_tiles(n)
	. = list()
	var/datum/craft_body/built/B = body()
	if (!istype(B))
		return
	var/toward = n > 0 ? n - 1 : n + 1
	for (var/turf/T in B.cells())
		if (loft_at(T, n))
			continue
		if (toward ? storey_deck_piece_floor(T, toward) : tile_floor_cover(T))
			. += T

/// Returns the floor piece (not a wall) of storey on T, or null.
/proc/storey_deck_piece_floor(turf/T, storey)
	for (var/obj/structure/loft/F in T)
		if (!QDELETED(F) && !F.blocks && F.storey == storey)
			return F
	return null

/// Lays one tile of storey n on T. Returns the piece, or null.
/obj/structure/hull_tiller/proc/storey_upgrade_lay(turf/T, n)
	if (n == 1)
		hull_storey_roof_build(T, 1, /obj/roof/wood)
		return loft_at(T, 1)
	if (n == -1)
		return below_deck_hold_lay(T)
	return hull_storey_lay_piece(T, n)

/// Lays a piece of storey n (2 or more above her deck, -2 or less below) of a hull's own tile T. Returns the piece, or null when one is there.
/proc/hull_storey_lay_piece(turf/T, n)
	if (!T || !n || loft_at(T, n))
		return null
	var/obj/structure/loft/F = n > 0 ? new /obj/structure/loft/upper_deck(T) : new /obj/structure/loft/below_deck/bilge(T)
	F.storey = n
	F.hide_level = storey_hide_level(n)
	F.invisibility = F.hide_level
	F.loft_ghost_show()
	return F

/// Fits a hatch on T in the deck over storey n (-2 or less) leading down to it. Returns it, or null.
/proc/hull_storey_hatch_fit(turf/T, n)
	if (!T || n > -2 || !storey_deck_piece_floor(T, n) || !storey_deck_piece_floor(T, n + 1))
		return null
	for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked below
		if (storey_of(S) == n + 1)
			return null
	var/obj/structure/loft_stairs/below_deck/hatch/bilge/H = new(T)
	H.storey_fitting_put(n + 1)
	return H

/// Fits the ladder (above) or hatch (below) between storey n and the one next to it toward her main deck. Returns it, or null.
/obj/structure/hull_tiller/proc/storey_upgrade_join(n)
	var/datum/craft_body/built/B = body()
	if (!istype(B))
		return null
	for (var/turf/T in B.cells())
		if (locate(/obj/structure/loft_stairs) in T) // any storey: stairs between any two decks take the tile
			continue
		if (n == -1)
			if (below_deck_at(T, -1))
				return below_deck_hatch_fit(T)
			continue
		if (n < -1)
			var/obj/structure/loft_stairs/H = hull_storey_hatch_fit(T, n)
			if (H)
				return H
			continue
		if (n == 1 ? !tile_floor_cover(T) : !storey_deck_piece_floor(T, n - 1))
			continue
		for (var/d in cardinal)
			if (!storey_deck_piece_floor(get_step(T, d), n))
				continue
			var/obj/structure/loft_stairs/deck_ladder/L = n >= 2 ? new /obj/structure/loft_stairs/deck_ladder/upper(T) : new /obj/structure/loft_stairs/deck_ladder(T)
			L.set_dir(d)
			if (n >= 2)
				L.storey_fitting_put(n - 1)
				L.from_storey = n - 1
				L.storey = n
			return L
	return null

/// The tiller's menu entries for adding a storey at a berth.
/obj/structure/hull_tiller/proc/storey_upgrade_options()
	. = list()
	if (!craft || !craft_berth(craft) || !craft.ledger)
		return
	. += list("Add a storey above", "Add a storey below")

/// Carries out an add-a-storey menu choice for H. Returns TRUE when choice was one.
/obj/structure/hull_tiller/proc/storey_upgrade_action(mob/living/human/H, choice)
	if (choice == "Add a storey above")
		add_storey(H, TRUE)
		return TRUE
	if (choice == "Add a storey below")
		add_storey(H, FALSE)
		return TRUE
	return FALSE

// The shipwright at her tiller lays the new storey with the stack in hand,
// tile after tile while it pays, then fits the way up or down to it.
/// Has H build a new storey above (TRUE) or below (FALSE) her, paid from the stack in hand.
/obj/structure/hull_tiller/proc/add_storey(mob/living/human/H, above)
	if (storey_upgrading)
		to_chat(H, SPAN_WARNING("She is already being built up."))
		return
	var/n = storey_upgrade_level(above)
	if (istext(n))
		to_chat(H, SPAN_WARNING(n))
		return
	var/list/cost = storey_upgrade_cost(above)
	var/list/tiles = storey_upgrade_tiles(n)
	if (!tiles.len)
		to_chat(H, SPAN_WARNING("There is no storey of hers to build that on."))
		return
	var/obj/item/stack/S = H.get_active_hand()
	var/key = istype(S) ? piece_material(S) : null
	if (!key || !cost[key])
		to_chat(H, SPAN_WARNING("Hold the materials in your hand: each tile of her [sub_storey_name(n)] costs [refit_hold_cost_text(cost)], [tiles.len] tile\s in all."))
		return
	to_chat(H, SPAN_NOTICE("You set the crew to work on her [sub_storey_name(n)]: [refit_hold_cost_text(cost)] a tile, [tiles.len] tile\s."))
	storey_upgrading = TRUE
	var/laid = 0
	for (var/turf/T in tiles)
		if (QDELETED(S) || S.loc != H || S.amount < cost[key])
			to_chat(H, SPAN_WARNING("You run out of materials: the next tile needs [refit_hold_cost_text(cost)]."))
			break
		if (!do_after(H, yard_time(src, HULL_STOREY_UPGRADE_TIME), src) || QDELETED(src) || QDELETED(S) || S.loc != H || refit_refusal())
			break
		if (loft_at(T, n) || S.amount < cost[key])
			continue
		if (!storey_upgrade_lay(T, n))
			continue
		S.use(cost[key])
		laid++
	if (laid && do_after(H, yard_time(src, HULL_STOREY_LADDER_TIME), src) && !QDELETED(src))
		if (storey_upgrade_join(n))
			to_chat(H, SPAN_NOTICE("A way [n > 0 ? "up" : "down"] to it is fitted."))
	storey_upgrading = FALSE
	if (laid)
		to_chat(H, SPAN_NOTICE("[laid] tile\s of her [sub_storey_name(n)] laid."))
		if (craft?.ledger)
			hull_pressure_changed(get_turf(src))

#undef HULL_STOREY_UPGRADE_TIME
#undef HULL_STOREY_LADDER_TIME
