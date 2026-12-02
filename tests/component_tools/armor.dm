// Production armor bench, inventory transfer, waits, debits and serializer.
/obj/map_metadata/armor_ci
	New()
		return

/mob/living/human/component_ci/u_equip(obj/item/I)
	if (l_hand == I) l_hand = null
	if (r_hand == I) r_hand = null
	return TRUE

/proc/armor_stage(obj/structure/component_workbench/armor/W, mob/living/human/H, path, count = 1)
	var/obj/item/I
	if (ispath(path, /obj/item/stack)) I = new path(H, count, FALSE)
	else I = new path(H)
	H.l_hand = I
	component_check(W.insert(I, H), "armor insertion [path]")
	return I

/proc/run_armor_checks(mob/living/human/component_ci/H, turf/T)
	map = new /obj/map_metadata/armor_ci
	map.ordinal_age = 7
	build_research_tree()
	H.civilization = "armor_ci"
	map.complete_node(H.civilization, "weaving")
	var/obj/structure/component_workbench/armor/W = new(T)
	W.assembly_time = 1
	component_check(!W.recipe_available(H, "Aramid panels"), "armor specialist research bypass")
	map.complete_node(H.civilization, "modern_armor")
	map.ordinal_age = 6
	component_check(!W.recipe_available(H, "Aramid panels"), "armor early era bypass")
	map.ordinal_age = 9
	// Armour never goes out of date (Val 2026-11-18): later eras keep every recipe.
	component_check(W.recipe_available(H, "Aramid panels"), "armor late era lost recipe")
	map.ordinal_age = 7
	component_check(W.recipe_available(H, "Aramid panels"), "armor unlocked recipe unavailable")
	var/obj/item/stack/material/cloth/C = armor_stage(W, H, /obj/item/stack/material/cloth, 5)
	var/obj/item/stack/material/leather/L = armor_stage(W, H, /obj/item/stack/material/leather, 3)
	var/obj/item/armor_component/carrier/carrier = W.assemble(H)
	component_check(istype(carrier) && carrier.loc == W && C.amount == 1 && L.amount == 1, "armor carrier exact costs/excess")
	component_check(!W.assemble(H), "armor duplicate carrier")
	W.retrieve(H)
	W.selected_tool = "Aramid panels"
	var/obj/item/stack/material/kevlar/K = armor_stage(W, H, /obj/item/stack/material/kevlar, 14)
	var/obj/item/armor_component/aramid_panels/panels = W.assemble(H)
	component_check(istype(panels) && !K.loc, "armor panels paid fourteen sheets")
	W.retrieve(H)
	W.selected_tool = "Standard aramid vest"
	H.l_hand = carrier
	carrier.forceMove(H)
	component_check(W.insert(carrier, H), "armor existing carrier insertion")
	H.l_hand = panels
	panels.forceMove(H)
	component_check(W.insert(panels, H), "armor existing panels insertion")
	var/obj/item/clothing/accessory/armor/nomads/kevlarblack/vest = W.assemble(H)
	component_check(istype(vest) && vest.loc == W && !carrier.loc && !panels.loc, "armor exact final components consumed")
	component_check(vest && vest.armor["gun"] == 65 && vest.slowdown == 0.4, "armor legacy vest stats")
	W.retrieve(H)
	qdel(vest)
	// Exercise the actual insertion, timer and debit for both Dayfields.
	map.complete_node(H.civilization, "trench_warfare")
	var/list/dayfield_stock = list(
		/obj/item/stack/material/steel = "Heavy Dayfield body armor",
		/obj/item/stack/material/steel/twentyfive = "Heavy Dayfield body armor",
		/obj/item/stack/material/steel/fine = "Heavy Dayfield body armor",
		/obj/item/stack/material/steel/nickel = "Heavy Dayfield body armor",
		/obj/item/stack/material/steel/maraging = "Dayfield body armor",
		/obj/item/stack/material/steel/blister = "Dayfield body armor")
	for (var/stock_type in dayfield_stock)
		var/recipe = dayfield_stock[stock_type]
		component_check(W.select_recipe(H, recipe), "select [recipe]")
		var/is_heavy = (recipe == "Heavy Dayfield body armor")
		var/steel_cost = is_heavy ? 14 : 6
		var/board_cost = is_heavy ? 6 : 4
		var/result_type = is_heavy ? /obj/item/clothing/accessory/armor/modern/british/heavy : /obj/item/clothing/accessory/armor/modern/british
		var/obj/item/stack/material/resin_laminate/laminate = armor_stage(W, H, /obj/item/stack/material/resin_laminate, board_cost + 1)
		var/obj/item/stack/material/steel/short_stock = new(H, steel_cost - 1, FALSE)
		H.l_hand = short_stock
		component_check(!W.insert(short_stock, H) && short_stock.loc == H, "[recipe] rejects a short steel stack")
		qdel(short_stock)
		var/obj/item/stack/material/iron/nonsteel = new(H, steel_cost, FALSE)
		H.l_hand = nonsteel
		component_check(!W.insert(nonsteel, H) && nonsteel.loc == H, "[recipe] rejects iron")
		qdel(nonsteel)
		var/obj/item/stack/material/steel/stock = armor_stage(W, H, stock_type, steel_cost + 2)
		var/obj/item/armor = W.assemble(H)
		component_check(armor && armor.type == result_type && armor.loc == W, "[recipe] assembles with [stock_type]")
		component_check(laminate.amount == 1 && stock.amount == 2, "[recipe] pays exact laminate and steel cost")
		// Graded steel strengthens Dayfield like anvil armour; ordinary grades leave it as is.
		var/base_gun = is_heavy ? 65 : 40
		if (armor && stock.armor_pierce_grade > 1)
			component_check(armor:armor["gun"] > base_gun && findtext(armor.desc, "forged from"), "[recipe] ignores [stock_type] grade")
		else if (armor)
			component_check(armor:armor["gun"] == base_gun, "[recipe] changed by ungraded [stock_type]")
		W.retrieve(H)
		qdel(armor)
		qdel(laminate)
		qdel(stock)
	for (var/scenario in list("cancel", "remove", "amount", "move", "bench_move", "epoch", "delete"))
		W.selected_tool = "Armor carrier"
		C = armor_stage(W, H, /obj/item/stack/material/cloth, 4)
		L = armor_stage(W, H, /obj/item/stack/material/leather, 2)
		W.assembly_time = 5
		var/list/state = list()
		spawn(1)
			state["concurrent"] = !W.assemble(H)
			switch (scenario)
				if ("cancel") W.retrieve(H)
				if ("remove") C.forceMove(T)
				if ("amount") C.amount = 5
				if ("move") H.loc = locate(3,1,1)
				if ("bench_move") W.forceMove(locate(2,1,1))
				if ("epoch") persistence_admission_identity = new /datum
				if ("delete") qdel(W)
		component_check(!W.assemble(H), "armor failed action produced output [scenario]")
		component_check(state["concurrent"], "armor concurrent assembly [scenario]")
		component_check(C.loc && L.loc && C.amount >= 4 && L.amount == 2, "armor failure consumed inputs [scenario]")
		H.loc = T
		H.civilization = "armor_ci"
		map.ordinal_age = 7
		if (scenario == "delete")
			component_check(C.loc == T && L.loc == T, "armor destruction lost stock")
			W = new(T)
		else
			W.forceMove(T)
			W.retrieve(H)
		qdel(C)
		qdel(L)
	// Weaving is an era-baseline Main node, so changing faction cannot revoke it.
	// Exercise actual post-wait research loss with the specialist panel recipe.
	W.selected_tool = "Aramid panels"
	K = armor_stage(W, H, /obj/item/stack/material/kevlar, 14)
	W.assembly_time = 5
	spawn(1)
		H.civilization = "locked_armor_ci"
	component_check(!W.assemble(H), "armor post-wait specialist research loss")
	component_check(K.loc == W && K.amount == 14, "armor lost research consumed panels stock")
	H.civilization = "armor_ci"
	W.retrieve(H)
	qdel(K)
	run_armor_refusal_checks(W, H)
	W.selected_tool = "Armor carrier"
	var/obj/item/stack/material/cloth/wrong = new(H, 4, FALSE)
	H.l_hand = wrong
	wrong.material = get_material_by_name("kevlar")
	component_check(!W.insert(wrong,H) && wrong.loc == H, "armor material identity bypass")
	qdel(wrong)
	C = armor_stage(W, H, /obj/item/stack/material/cloth, 4)
	L = armor_stage(W, H, /obj/item/stack/material/leather, 2)
	W.busy = TRUE
	W.assembler = H
	var/savefile/S = new("armor-roundtrip.sav")
	S["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(S, W, 1)
	map_storage.clear_bookkeeping()
	var/obj/structure/component_workbench/armor/loaded = map_storage.Load_Entry(S, ref, starting_loc = T)
	if (loaded) loaded.after_load()
	component_check(loaded && loaded.contents.len == 2 && !loaded.busy && !loaded.assembler && loaded.staged_inputs("Armor carrier"), "armor save paid inputs/runtime reset")
	if (loaded)
		loaded.assembly_time = 1
		component_check(loaded.assemble(H), "armor restored inputs assemble")
	qdel(loaded)
	qdel(W)

// A refused input says why (player report 2026-12-01: the bench refused steel
// silently). Locked recipe, wrong recipe, short stack, wrong material, duplicate.
/proc/run_armor_refusal_checks(obj/structure/component_workbench/armor/W, mob/living/human/component_ci/H)
	W.retrieve(H)
	map.ordinal_age = 4
	W.selected_tool = "Heavy Dayfield body armor"
	var/obj/item/stack/material/steel/S = new(H, 14, FALSE)
	H.l_hand = S
	var/refusal = W.input_refusal(S, H)
	component_check(!W.insert(S, H) && findtext(refusal, "not unlocked"), "armor locked recipe gives no reason: [refusal]")
	map.ordinal_age = 7
	W.selected_tool = "Armor carrier"
	refusal = W.input_refusal(S, H)
	component_check(!W.insert(S, H) && findtext(refusal, "Select a recipe that takes it"), "armor wrong recipe gives no reason: [refusal]")
	W.selected_tool = "Heavy Dayfield body armor"
	component_check(findtext(W.recipe_status(), "missing"), "armor status hides missing inputs")
	var/obj/item/stack/material/steel/fine/short = new(H, 13, FALSE)
	H.l_hand = short
	refusal = W.input_refusal(short, H)
	component_check(!W.insert(short, H) && findtext(refusal, "at least 14"), "armor short stack gives no reason: [refusal]")
	qdel(short)
	var/obj/item/stack/material/iron/iron = new(H, 14, FALSE)
	H.l_hand = iron
	refusal = W.input_refusal(iron, H)
	component_check(!W.insert(iron, H) && findtext(refusal, "does not use"), "armor wrong material gives no reason: [refusal]")
	qdel(iron)
	H.l_hand = S
	component_check(W.insert(S, H), "armor refusal checks steel staging")
	var/obj/item/stack/material/steel/nickel/again = new(H, 14, FALSE)
	H.l_hand = again
	refusal = W.input_refusal(again, H)
	component_check(!W.insert(again, H) && findtext(refusal, "already holds"), "armor duplicate input gives no reason: [refusal]")
	component_check(findtext(W.recipe_status(), "staged"), "armor status hides staged inputs")
	qdel(again)
	W.retrieve(H)
	qdel(S)
