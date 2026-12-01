// Bowyer's bench (bowyer.dm): exact costs, draw from materials, and every
// bench-made bow coming out of a world save and region travel as it went in.

/proc/bowyer_hold(mob/living/human/component_ci/H, obj/item/I)
	I.loc = H
	H.r_hand = I
	return I

/proc/bowyer_bow_state(obj/item/weapon/gun/projectile/bow/B)
	return list("type" = "[B.type]", "stave" = B.bow_stave, "string" = B.bow_string, "backed" = B.bow_backed, "draw" = B.bow_draw, "damage" = B.damage_modifier, "load" = B.load_delay, "fire" = B.fire_delay, "accuracy" = B.accuracy)

/proc/run_bowyer_checks(mob/living/human/component_ci/H, turf/T)
	map.civilizations = TRUE
	map.ordinal_age = 2
	H.may_do_after = TRUE
	H.l_hand = null
	H.r_hand = null
	var/obj/structure/component_workbench/bowyer/W = new(T)
	W.assembly_time = 1
	component_check(W.select_recipe(H, "Longbow"), "bowyer recipe select")
	var/obj/item/stack/material/wood/stave = new(H, 12, FALSE)
	component_check(W.insert(bowyer_hold(H, stave), H), "bowyer stave staging")
	var/obj/item/stack/rope_yarn/hemp/hemp = new(H, 3)
	component_check(W.insert(bowyer_hold(H, hemp), H), "bowyer string staging")
	var/obj/item/stack/rope_yarn/flax/flax = new(H, 3)
	component_check(!W.insert(bowyer_hold(H, flax), H), "bowyer took a second string")
	H.r_hand = null
	var/obj/item/stack/material/iron/iron = new(H, 5, FALSE)
	component_check(!W.insert(bowyer_hold(H, iron), H), "bowyer took iron")
	H.r_hand = null
	qdel(iron)
	component_check(W.ready("Longbow") && !W.ready("Composite bow"), "bowyer readiness")
	var/obj/item/weapon/gun/projectile/bow/longbow/L = W.assemble(H)
	component_check(istype(L) && L.loc == T && stave.amount == 2 && hemp.amount == 2, "bowyer longbow exact costs")
	if (L)
		component_check(L.bow_stave == "wood" && L.bow_string == "hemp" && !L.bow_backed && abs(L.bow_draw - 0.95) < 0.001, "longbow draw recorded")
		component_check(L.damage_modifier == -1 && L.load_delay == round(12 * (0.7 + 0.3 * 0.95), 1), "longbow draw stats: [L.damage_modifier] [L.load_delay]")
	component_check(!W.assemble(H), "bowyer made a bow without enough stave")
	// Composite: hardwood would need a hardwood stack; bamboo + sinew string + bone/sinew backing.
	component_check(W.select_recipe(H, "Composite bow") && stave.loc == T && hemp.loc == T, "bowyer retarget returns stock")
	var/obj/item/stack/material/bamboo/bamboo = new(H, 5, FALSE)
	component_check(W.insert(bowyer_hold(H, bamboo), H), "bowyer bamboo staging")
	var/obj/item/stack/sinew/sinew = new(H, 3)
	component_check(W.insert(bowyer_hold(H, sinew), H), "bowyer sinew staging")
	component_check(!W.ready("Composite bow"), "composite ready without bone")
	var/obj/item/stack/material/bone/bone = new(H, 3, FALSE)
	component_check(W.insert(bowyer_hold(H, bone), H), "bowyer bone staging")
	component_check(W.sinew_needed("Composite bow") == 3 && W.ready("Composite bow"), "composite sinew string and backing")
	var/obj/item/weapon/gun/projectile/bow/composite/C = W.assemble(H)
	component_check(istype(C) && bamboo.amount == 1 && sinew.amount == 0 && bone.amount == 1, "composite exact costs")
	if (C)
		var/expected = round(1.05 * 1.05 * 1.15, 0.01)
		component_check(C.bow_backed && C.bow_string == "sinew" && abs(C.bow_draw - expected) < 0.001 && C.damage_modifier == round((expected - 1) * 20, 1), "composite draw: [C.bow_draw] [C.damage_modifier]")
		component_check(findtext(C.bowyer_summary(), "backed with bone and sinew"), "composite summary")
		// Region travel and world saves keep the draw and rebuild the stats.
		var/list/before = bowyer_bow_state(C)
		var/obj/item/weapon/gun/projectile/bow/travelled = tool_head_travelled(C, locate(2,1,1))
		component_check(istype(travelled) && tool_head_same(before, bowyer_bow_state(travelled)), "composite changed in region travel: [json_encode(before)] -> [travelled ? json_encode(bowyer_bow_state(travelled)) : "nothing"]")
		qdel(travelled)
		var/obj/item/weapon/gun/projectile/bow/loaded = tool_head_saved(C, T, "composite")
		component_check(istype(loaded) && tool_head_same(before, bowyer_bow_state(loaded)), "composite changed in a world save")
		qdel(loaded)
	if (L)
		var/list/long_before = bowyer_bow_state(L)
		var/obj/item/weapon/gun/projectile/bow/long_travelled = tool_head_travelled(L, locate(2,1,1))
		component_check(istype(long_travelled) && tool_head_same(long_before, bowyer_bow_state(long_travelled)), "longbow changed in region travel")
		qdel(long_travelled)
	// A hand-made bow is untouched, and a stale draw is clamped on load.
	var/obj/item/weapon/gun/projectile/bow/shortbow/plain = new(T)
	plain.after_load()
	component_check(!plain.bow_draw && !plain.damage_modifier && plain.load_delay == 10 && !plain.bowyer_summary(), "plain bow changed")
	plain.bow_draw = 9
	plain.after_load()
	component_check(plain.bow_draw == 1.4 && plain.damage_modifier == 8, "draw not clamped on load")
	// Bench save/load resets its runtime state and keeps the stock.
	var/savefile/S = new("bowyer-roundtrip.sav")
	S["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(S, W, 1)
	map_storage.clear_bookkeeping()
	var/obj/structure/component_workbench/bowyer/restored = map_storage.Load_Entry(S, ref, starting_loc = T)
	component_check(restored && restored.selected_tool == "Composite bow" && restored.stored_stave() && restored.stored_bone() && !restored.busy, "bowyer bench save")
	for (var/obj/O in list(L, C, plain, restored, W, stave, hemp, flax, bamboo, sinew, bone))
		if (!QDELETED(O)) qdel(O)
	map.civilizations = FALSE
	map.ordinal_age = 0
