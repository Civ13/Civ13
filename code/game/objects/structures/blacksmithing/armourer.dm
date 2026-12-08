// Armourer's bench (Val 2026-12-01). Two jobs for family armour (padded,
// leather, lamellar, mail, plate) that the anvil and hand recipes already make:
// - Fit a piece to one character, who is then slowed less by it. Anyone else
//   wears it as before.
// - Rebuild a worn piece to full condition with the stock it was made from,
//   without the maximum-condition loss of the armor repair workbench.
// The fit is the wearer's character name and the rebuild changes only
// condition, so region travel and world saves carry both (#8256 lost lists).

#define ARMOURER_FIT_RELIEF 0.25 // share of a fitted piece's slowdown its wearer is spared
#define ARMOURER_FIT_LEATHER 2
#define ARMOURER_FIT_TICKS 300
#define ARMOURER_REBUILD_TICKS 600
#define ARMOURER_MIN_STOCK 2

/// The character name this piece was fitted for at an armourer's bench, or null.
/obj/item/clothing/var/fitted_for = null

/// TRUE when this piece can be fitted to a wearer: worn family armour that slows.
/obj/item/clothing/proc/armourer_fittable()
	if (!armor_family || armor_underlayer || istype(src, /obj/item/clothing/head))
		return FALSE
	return slowdown > 0

/// The stack type a rebuild takes, from the piece's family or the metal it was forged from.
/obj/item/clothing/proc/armourer_stock_type()
	if (!armor_family)
		return null
	switch (armor_family)
		if (ARMOR_FAMILY_PADDED)
			return /obj/item/stack/material/cloth
		if (ARMOR_FAMILY_LEATHER)
			return /obj/item/stack/material/leather
	switch (armor_tier)
		if (ARMOR_TIER_STEEL)
			return /obj/item/stack/material/steel
		if (ARMOR_TIER_IRON)
			return /obj/item/stack/material/iron
		if (ARMOR_TIER_BRONZE)
			return /obj/item/stack/material/bronze
	return null

/// Sheets a rebuild takes: a quarter of the piece's anvil cost in its metal, at least two.
/obj/item/clothing/proc/armourer_rebuild_cost()
	var/stock = armourer_stock_type()
	if (!stock)
		return 0
	var/column = 0
	if (ispath(stock, /obj/item/stack/material/steel))
		column = 5
	else if (ispath(stock, /obj/item/stack/material/iron))
		column = 6
	else if (ispath(stock, /obj/item/stack/material/bronze))
		column = 7
	var/full = 0
	if (column)
		for (var/name in anvil_recipes)
			var/list/row = anvil_recipes[name]
			if (!islist(row) || row.len < 9 || row[9] != type)
				continue
			full = row[column] || max(row[5], row[6], row[7])
			break
	return max(ARMOURER_MIN_STOCK, round(full / 4, 1))

/// Examine text for a fitted piece, or null.
/obj/item/clothing/proc/armourer_fit_note()
	if (!fitted_for || !armourer_fittable())
		return null
	return "It was fitted for [fitted_for]."

/// Slowdown this human is spared by worn armour an armourer fitted for them.
/mob/living/human/proc/armour_fit_relief()
	. = 0
	if (!real_name)
		return
	var/list/worn = list(wear_suit, shoes)
	for (var/obj/item/clothing/C in list(wear_suit, w_uniform))
		if (C.accessories)
			worn += C.accessories
	for (var/obj/item/clothing/C in worn)
		if (C.fitted_for == real_name && C.armourer_fittable())
			. += C.slowdown * ARMOURER_FIT_RELIEF

/obj/structure/component_workbench/armourer
	name = "armourer's bench"
	desc = "Place a piece of armour on the bench. Load 2 leather to fit it to someone standing beside the bench, who will move more easily in it, or load the metal, leather or cloth it was made from to rebuild it to full condition."
	icon_state = "armourer_bench"
	selected_tool = "Armour"
	assembly_time = ARMOURER_FIT_TICKS
	var/tmp/rebuild_time = ARMOURER_REBUILD_TICKS

/obj/structure/component_workbench/armourer/persistence_runtime_var(key)
	return key == "rebuild_time" || ..(key)

// One job list, so recipe selection never retargets the bench.
/obj/structure/component_workbench/armourer/tool_recipes()
	return list("Armour" = null)

/obj/structure/component_workbench/armourer/after_load()
	..()
	selected_tool = "Armour"

/obj/structure/component_workbench/armourer/proc/is_piece(obj/item/clothing/C)
	return istype(C) && !QDELETED(C) && C.armor_family && (C.armourer_fittable() || C.armourer_stock_type())

/obj/structure/component_workbench/armourer/proc/stored_piece()
	for (var/obj/item/clothing/C in contents)
		if (is_piece(C)) return C

// A whole, positive stack of exactly this type (no relabelled subtypes).
/obj/structure/component_workbench/armourer/proc/stored_stock(stock_type)
	if (!stock_type) return null
	for (var/obj/item/stack/material/S in contents)
		if (S.type == stock_type && S.amount > 0 && S.amount == round(S.amount)) return S

/obj/structure/component_workbench/armourer/proc/is_stock(obj/item/I)
	if (!istype(I, /obj/item/stack/material)) return FALSE
	return I.type in list(/obj/item/stack/material/leather, /obj/item/stack/material/cloth, /obj/item/stack/material/iron, /obj/item/stack/material/bronze, /obj/item/stack/material/steel)

/obj/structure/component_workbench/armourer/insert(obj/item/I, mob/living/human/H)
	if (busy || !can_use(H) || QDELETED(I) || I.loc != H || !H.item_is_in_hands(I)) return FALSE
	if (is_piece(I))
		if (stored_piece()) return FALSE
	else if (is_stock(I))
		for (var/obj/item/stack/material/S in contents)
			if (S.type == I.type) return FALSE
		var/stacks = 0
		for (var/obj/item/stack/material/S in contents)
			stacks++
		if (stacks >= 2) return FALSE
	else
		return FALSE
	return H.transfer_held_item_to(I, src) && I.loc == src

/obj/structure/component_workbench/armourer/attackby(obj/item/I, mob/living/human/H)
	if (insert(I, H)) to_chat(H, "You place [I] on [src].")
	else to_chat(H, "Place one piece of padded, leather, lamellar, mail or plate armour, then load leather to fit it, or the metal, leather or cloth it was made from to rebuild it.")

/obj/structure/component_workbench/armourer/proc/work_time(mob/living/human/H, base)
	return round(base / max(0.5, min(2, H.getStatCoeff("crafting"))))

/// People standing beside the bench who can be fitted.
/obj/structure/component_workbench/armourer/proc/fit_candidates()
	. = list()
	for (var/mob/living/human/M in range(1, src))
		if (storey_out_of_reach(src, M))
			continue
		if (M.stat != DEAD && M.real_name && isturf(M.loc))
			. += M

/obj/structure/component_workbench/armourer/proc/can_fit(obj/item/clothing/C)
	if (!C || !C.armourer_fittable()) return FALSE
	var/obj/item/stack/material/L = stored_stock(/obj/item/stack/material/leather)
	return L && L.amount >= ARMOURER_FIT_LEATHER

/obj/structure/component_workbench/armourer/proc/can_rebuild(obj/item/clothing/C)
	if (!C || C.maxhealth <= 0 || C.health >= C.maxhealth) return FALSE
	var/obj/item/stack/material/S = stored_stock(C.armourer_stock_type())
	return S && S.amount >= C.armourer_rebuild_cost()

// Pays for and makes the fit. No sleeps from validation to the change.
/obj/structure/component_workbench/armourer/proc/commit_fit(mob/living/human/H, mob/living/human/wearer, obj/item/clothing/C, turf/site, datum/epoch)
	if (!busy || cancelled || assembler != H || !can_use(H) || loc != site || epoch != persistence_admission_identity) return FALSE
	if (C.loc != src || stored_piece() != C || !can_fit(C) || !(wearer in fit_candidates())) return FALSE
	var/obj/item/stack/material/L = stored_stock(/obj/item/stack/material/leather)
	L.use(ARMOURER_FIT_LEATHER)
	C.fitted_for = wearer.real_name
	return TRUE

/obj/structure/component_workbench/armourer/proc/commit_rebuild(mob/living/human/H, obj/item/clothing/C, turf/site, datum/epoch)
	if (!busy || cancelled || assembler != H || !can_use(H) || loc != site || epoch != persistence_admission_identity) return FALSE
	if (C.loc != src || stored_piece() != C || !can_rebuild(C)) return FALSE
	var/obj/item/stack/material/S = stored_stock(C.armourer_stock_type())
	S.use(C.armourer_rebuild_cost())
	C.health = C.maxhealth
	return TRUE

/obj/structure/component_workbench/armourer/proc/fit(mob/living/human/H, mob/living/human/wearer)
	var/obj/item/clothing/C = stored_piece()
	if (busy || !can_use(H) || !can_fit(C) || !(wearer in fit_candidates())) return FALSE
	var/turf/site = loc
	var/datum/epoch = persistence_admission_identity
	busy = TRUE
	cancelled = FALSE
	assembler = H
	. = FALSE
	if (do_after(H, work_time(H, assembly_time), src))
		. = commit_fit(H, wearer, C, site, epoch)
	busy = FALSE
	assembler = null
	cancelled = FALSE
	if (.)
		to_chat(H, "You fit [C] to [wearer == H ? "yourself" : wearer.real_name].")
		if (wearer != H) to_chat(wearer, "[H] fits [C] to you.")

/obj/structure/component_workbench/armourer/proc/rebuild(mob/living/human/H)
	var/obj/item/clothing/C = stored_piece()
	if (busy || !can_use(H) || !can_rebuild(C)) return FALSE
	var/turf/site = loc
	var/datum/epoch = persistence_admission_identity
	busy = TRUE
	cancelled = FALSE
	assembler = H
	. = FALSE
	if (do_after(H, work_time(H, rebuild_time), src))
		. = commit_rebuild(H, C, site, epoch)
	busy = FALSE
	assembler = null
	cancelled = FALSE
	if (.) to_chat(H, "You rebuild [C]. It is in full condition.")

/obj/structure/component_workbench/armourer/proc/bench_status()
	var/obj/item/clothing/C = stored_piece()
	if (!C) return "No armour on the bench. Place a piece of padded, leather, lamellar, mail or plate armour. [busy ? "Working" : "Idle"]."
	var/list/parts = list("[C]: condition [round(C.health)]/[round(C.maxhealth)]")
	if (C.armourer_fittable())
		parts += C.fitted_for ? "fitted for [C.fitted_for]" : "not fitted"
		parts += "fitting takes [ARMOURER_FIT_LEATHER] leather ([can_fit(C) ? "ready" : "load leather"])"
	var/stock = C.armourer_stock_type()
	if (stock)
		var/obj/item/stack/material/S = stock
		parts += "rebuilding takes [C.armourer_rebuild_cost()] [initial(S.name)] ([C.health >= C.maxhealth ? "not needed" : (can_rebuild(C) ? "ready" : "load it")])"
	return "[jointext(parts, "; ")]. [busy ? "Working" : "Idle"]. Retrieve returns everything and cancels work."

/obj/structure/component_workbench/armourer/attack_hand(mob/living/human/H)
	if (!can_use(H)) return
	var/obj/item/clothing/C = stored_piece()
	var/list/options = list("Status", "Retrieve / cancel")
	if (!busy && can_fit(C)) options += "Fit to wearer"
	if (!busy && can_rebuild(C)) options += "Rebuild"
	var/action = bench_action(H, bench_status(), options)
	if (QDELETED(src) || QDELETED(H) || !can_use(H)) return
	switch (action)
		if ("Retrieve / cancel") retrieve(H)
		if ("Status") to_chat(H, bench_status())
		if ("Rebuild") rebuild(H)
		if ("Fit to wearer")
			var/list/people = list()
			for (var/mob/living/human/M in fit_candidates())
				people[M == H ? "Yourself ([M.real_name])" : M.real_name] = M
			if (!people.len) return
			var/pick = bench_action(H, "Fit [C] to whom? They must stay beside the bench.", people)
			var/mob/living/human/wearer = pick ? people[pick] : null
			if (!QDELETED(src) && !QDELETED(H) && !QDELETED(wearer) && can_use(H)) fit(H, wearer)

#undef ARMOURER_FIT_RELIEF
#undef ARMOURER_FIT_LEATHER
#undef ARMOURER_FIT_TICKS
#undef ARMOURER_REBUILD_TICKS
#undef ARMOURER_MIN_STOCK
