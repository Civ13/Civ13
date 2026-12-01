// Armourer's bench (armourer.dm): fitting cuts its own wearer's slowdown,
// rebuilding restores condition with the piece's own stock, and a fitted,
// rebuilt piece comes out of a world save and region travel as it went in.

/proc/armourer_hold(mob/living/human/component_ci/H, obj/item/I)
	I.loc = H
	H.r_hand = I
	return I

/proc/armourer_state(obj/item/clothing/C)
	return list("type" = "[C.type]", "fitted" = C.fitted_for, "tier" = C.armor_tier, "health" = C.health, "maxhealth" = C.maxhealth, "slowdown" = C.slowdown)

/proc/run_armourer_checks(mob/living/human/component_ci/H, turf/T)
	H.may_do_after = TRUE
	H.l_hand = null
	H.r_hand = null
	if (!H.real_name) H.real_name = "Armourer CI"
	var/obj/structure/component_workbench/armourer/W = new(T)
	W.assembly_time = 1
	W.rebuild_time = 1
	var/obj/item/clothing/suit/armor/medieval/chainmail/mail = new(H)
	component_check(mail.armourer_fittable() && mail.armourer_stock_type() == /obj/item/stack/material/iron && mail.armourer_rebuild_cost() == 3, "mail fitting and rebuild data: [mail.armourer_rebuild_cost()]")
	var/obj/item/clothing/head/helmet/medieval/helm = new(T)
	component_check(!helm.armourer_fittable() && helm.armourer_stock_type() == /obj/item/stack/material/iron && helm.armourer_rebuild_cost() == 4, "helmet must rebuild but not fit")
	component_check(W.insert(armourer_hold(H, mail), H), "armourer piece staging")
	H.r_hand = null
	var/obj/item/stack/material/iron/stray = new(H, 2, FALSE)
	var/obj/item/clothing/suit/armor/medieval/chainmail/second = new(H)
	component_check(!W.insert(armourer_hold(H, second), H), "armourer took a second piece")
	H.r_hand = null
	qdel(second)
	// Fitting: 2 leather, the named wearer beside the bench.
	var/obj/item/stack/material/leather/leather = new(H, 3, FALSE)
	component_check(W.insert(armourer_hold(H, leather), H), "armourer leather staging")
	component_check(W.fit(H, H) && mail.fitted_for == H.real_name && leather.amount == 1, "armourer fit cost or record")
	component_check(!W.can_fit(mail), "armourer fit with one leather")
	component_check(findtext(mail.armourer_fit_note(), H.real_name), "fit examine note")
	// Rebuilding: full condition, max condition kept, exact iron.
	mail.maxhealth = 50
	mail.health = 20
	component_check(W.insert(armourer_hold(H, stray), H), "armourer iron staging")
	component_check(!W.can_rebuild(mail), "rebuild with too little iron")
	H.r_hand = null
	stray.amount = 5
	component_check(W.rebuild(H) && mail.health == 50 && mail.maxhealth == 50 && stray.amount == 2, "armourer rebuild: [mail.health]/[mail.maxhealth] iron [stray.amount]")
	component_check(!W.rebuild(H), "armourer rebuilt a whole piece")
	component_check(mail.armor_tier == ARMOR_TIER_IRON && mail.fitted_for == H.real_name, "rebuild changed tier or fit")
	W.retrieve(H)
	component_check(mail.loc == T && stray.loc == T && leather.loc == T && !W.contents.len, "armourer retrieve")
	// The wrong metal never rebuilds.
	mail.health = 10
	mail.forceMove(H)
	component_check(W.insert(armourer_hold(H, mail), H), "armourer restaging")
	H.r_hand = null
	var/obj/item/stack/material/steel/steel = new(H, 10, FALSE)
	component_check(W.insert(armourer_hold(H, steel), H) && !W.can_rebuild(mail) && !W.rebuild(H) && steel.amount == 10, "armourer rebuilt iron mail with steel")
	H.r_hand = null
	W.retrieve(H)
	mail.health = mail.maxhealth
	// Only the wearer it was fitted for moves more easily.
	mail.forceMove(H)
	H.wear_suit = mail
	component_check(abs(H.armour_fit_relief() - 0.15) < 0.001, "fitted wearer relief: [H.armour_fit_relief()]")
	mail.fitted_for = "Someone Else"
	component_check(H.armour_fit_relief() == 0, "borrowed armour gave relief")
	mail.fitted_for = H.real_name
	H.wear_suit = null
	mail.forceMove(T)
	// Region travel and world saves keep the fit, tier and condition.
	mail.health = 40
	var/list/before = armourer_state(mail)
	var/obj/item/clothing/travelled = tool_head_travelled(mail, locate(2,1,1))
	component_check(istype(travelled) && tool_head_same(before, armourer_state(travelled)), "fitted mail changed in region travel: [json_encode(before)] -> [travelled ? json_encode(armourer_state(travelled)) : "nothing"]")
	qdel(travelled)
	var/obj/item/clothing/loaded = tool_head_saved(mail, T, "fitted-mail")
	component_check(istype(loaded) && tool_head_same(before, armourer_state(loaded)), "fitted mail changed in a world save: [loaded ? json_encode(armourer_state(loaded)) : "nothing"]")
	qdel(loaded)
	// Bench save/load resets its runtime state and keeps what it holds.
	mail.forceMove(H)
	W.insert(armourer_hold(H, mail), H)
	H.r_hand = null
	W.busy = TRUE
	W.assembler = H
	var/savefile/S = new("armourer-roundtrip.sav")
	S["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(S, W, 1)
	map_storage.clear_bookkeeping()
	var/obj/structure/component_workbench/armourer/restored = map_storage.Load_Entry(S, ref, starting_loc = T)
	if (restored) restored.after_load()
	var/obj/item/clothing/kept = restored ? restored.stored_piece() : null
	component_check(restored && !restored.busy && !restored.assembler && restored.selected_tool == "Armour" && kept && kept.fitted_for == H.real_name, "armourer bench save")
	for (var/obj/O in list(restored, W, mail, helm, stray, leather, steel))
		if (!QDELETED(O)) qdel(O)
