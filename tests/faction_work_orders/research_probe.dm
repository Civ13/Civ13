/proc/work_fixture_research_leader()
	var/mob/living/human/leader = work_fixture_human(15, 15, "Research Officer", "Wolves")
	map.custom_civs["Wolves"] = list(0, 0, 0, leader, 12, 0, 0, 0, 5, 5, list())
	return leader

/proc/work_fixture_research_coverage(datum/research_work_catalog/catalogue)
	var/list/expected = list()
	var/routes = 0
	for (var/list/recipe in crafting_atlas_reference.recipes)
		if (recipe["research_status"] != "gated")
			continue
		routes++
		for (var/list/input in recipe["inputs"])
			expected |= input["id"]
	var/mapped = 0
	var/list/missing = list()
	for (var/id in expected)
		var/list/keys = catalogue.recipe_paths[id]
		if (keys?.len)
			mapped++
			for (var/key in keys)
				if (!faction_research_order_good(key))
					missing |= id
		else if (!catalogue.non_inventory[id])
			missing |= id
	work_fixture_check(expected.len > 200 && !missing.len && !catalogue.unresolved.len, "[routes] gated recipe routes use [mapped] orderable identities and [catalogue.non_inventory.len] equipment/terrain identities. Missing [jointext(missing, ", ")] and unresolved [jointext(catalogue.unresolved, ", ")]")
	var/bill_entries = 0
	var/resolved_bills = 0
	var/list/bill_materials = list()
	for (var/node in capstone_bills())
		for (var/material_key in capstone_bills()[node])
			bill_entries++
			var/datum/research_work_good/good = faction_research_order_good("bill:[material_key]")
			var/list/spec = bill_materials()[material_key]
			if (good?.item_type == spec?[2] && ispath(good?.item_type, /obj/item/stack))
				resolved_bills++
				bill_materials |= good.item_type
	work_fixture_check(bill_entries > 0 && bill_entries == resolved_bills, "all [bill_entries] required era-bill entries match [bill_materials.len] canonical stack types")
	var/prototypes = 0
	var/resolved_prototypes = 0
	for (var/node in research_nodes)
		var/datum/research_node/N = research_nodes[node]
		if (N.mode != RESEARCH_MODE_PROTOTYPE)
			continue
		prototypes++
		var/datum/research_work_good/good = faction_research_order_good("prototype:[node]")
		if (good?.item_type == N.prototype_type && ispath(good?.item_type, /obj/item))
			resolved_prototypes++
	work_fixture_check(prototypes > 0 && prototypes == resolved_prototypes, "all [prototypes] consumable prototypes resolve to portable inventory types")
	var/list/reaction_inputs = list()
	for (var/typepath in controlled_reaction_paths())
		var/datum/chemical_reaction/R = new typepath()
		reaction_inputs |= R.required_reagents
		reaction_inputs |= R.catalysts
		qdel(R)
	var/matched = 0
	for (var/id in reaction_inputs)
		var/datum/research_work_good/good = faction_research_order_good("fluid:[id]")
		if (good?.reagent_id == id && chemical_reagents_list[id])
			matched++
	work_fixture_check(reaction_inputs.len > 0 && matched == reaction_inputs.len, "all [reaction_inputs.len] reaction-bench inputs and catalysts have a measured vessel order")
	var/sample_types = 0
	var/sample_matches = 0
	var/list/sample_paths = list()
	for (var/typepath in science_ore_samples())
		sample_paths |= typepath
	var/list/processed = science_processed_samples()
	for (var/typepath in processed)
		sample_paths |= typepath
		for (var/product in processed[typepath])
			sample_paths |= product
	for (var/typepath in typesof(/obj/item/weapon/clay))
		var/obj/item/weapon/clay/raw = typepath
		var/result = initial(raw.result)
		if (ispath(result, /obj/item) && result != typepath && !stone_mold_type(typepath))
			sample_paths |= typepath
			sample_paths |= result
	for (var/typepath in sample_paths)
		sample_types++
		for (var/key in catalogue.goods)
			var/datum/research_work_good/good = catalogue.goods[key]
			if (good.item_type == typepath)
				sample_matches++
				break
	work_fixture_check(sample_types > 0 && sample_types == sample_matches, "all [sample_types] solid science samples have an order path")
	var/water_matches = 0
	for (var/sample in science_water_samples())
		var/datum/research_work_good/good = faction_research_order_good("water-sample:[sample]")
		if (good?.sample_kind == sample && good.reagent_id == "water")
			water_matches++
	work_fixture_check(water_matches == science_water_samples().len, "all [water_matches] water-sample qualities use the real bench classifier")
	var/alternates = 0
	var/alternate_matches = 0
	for (var/typepath in craft_need_alternates)
		for (var/alternate in craft_need_alternates[typepath])
			alternates++
			for (var/key in catalogue.goods)
				var/datum/research_work_good/good = catalogue.goods[key]
				if (good.item_type == alternate)
					alternate_matches++
					break
	work_fixture_check(alternates > 0 && alternates == alternate_matches, "all [alternates] explicit secondary recipe alternatives are supported")
	var/list/demo_supplies = capstone_demonstration_supplies()
	for (var/typepath in solid_fuel_kinds)
		if (solid_fuel_kinds[typepath] in heat_source_fuel_rates)
			demo_supplies |= typepath
	var/portable = 0
	for (var/typepath in demo_supplies)
		for (var/key in catalogue.goods)
			var/datum/research_work_good/good = catalogue.goods[key]
			if (good.item_type == typepath)
				portable++
				break
	var/list/demo_fluids = heat_source_liquid_fuels()
	for (var/typepath in typesof(/obj/structure/engine/internal))
		var/obj/structure/engine/internal/E = typepath
		for (var/id in initial(E.fuels))
			demo_fluids |= id
	var/valid_fuels = 0
	for (var/id in demo_fluids)
		if (faction_research_order_good("fluid:[id]"))
			valid_fuels++
	work_fixture_check(demo_supplies.len && portable == demo_supplies.len && demo_fluids.len && valid_fuels == demo_fluids.len, "working demonstrations have [portable] direct items/solid fuels and [valid_fuels] liquid fuel alternatives")

/proc/work_fixture_clear_hands(mob/living/human/H)
	if (H.l_hand)
		H.drop_from_inventory(H.l_hand)
	if (H.r_hand)
		H.drop_from_inventory(H.r_hand)

/proc/work_fixture_research_create(savefile/F)
	var/datum/research_work_catalog/catalogue = faction_research_orders()
	work_fixture_research_coverage(catalogue)
	var/mob/living/human/leader = work_fixture_research_leader()
	var/mob/living/human/member = work_fixture_human(14, 15, "Research Supplier", "Wolves")
	var/obj/structure/noticeboard/B = new(locate(15, 14, 1))
	var/obj/structure/closet/crate/faction_strongbox/vault = new(locate(16, 15, 1))
	work_fixture_check(vault.designate(leader, "Wolves") && B.work_orders_designate(leader), "research orders use the faction's physical board and treasury")
	var/obj/item/stack/money/coppercoin/coins = new(vault)
	coins.amount = 60
	work_fixture_check(!B.work_orders_post(leader, "/obj/item/stack/material/copper", 5, "copper", 2, FALSE) && !B.work_orders_post(member, "bill:copper", 5, "copper", 2, FALSE) && coins.amount == 60, "raw paths and non-officer research posts leave the treasury intact")
	B.ui_act("work_research_post", list("commodity" = "Copper ingots (research bill)", "quantity" = "5", "denomination" = "copper", "pay" = "2", "priority" = "normal"), leader, null)
	var/obj/item/faction_work_order/copper_order = B.work_order_find(1)
	work_fixture_check(copper_order?.commodity == "bill:copper" && work_fixture_coins(copper_order) == 10, "the actual research order form reserves ten coins for a bill material")
	var/obj/item/stack/ore/copper/ore = new(member, 4, FALSE)
	member.put_in_hands(ore)
	work_fixture_check(!B.work_orders_deliver(member, 1, ore) && ore.amount == 4 && ore.loc == member && work_fixture_coins(copper_order) == 10, "copper ore cannot satisfy the ingot order")
	work_fixture_clear_hands(member)
	var/obj/item/stack/material/copper/ingots = new(member, 2, FALSE)
	member.put_in_hands(ingots)
	member.civilization = "Eagles"
	work_fixture_check(!B.work_orders_deliver(member, 1, ingots) && ingots.loc == member && work_fixture_coins(copper_order) == 10, "a changed membership cannot deliver research stock")
	member.civilization = "Wolves"
	work_fixture_check(B.work_orders_deliver(member, 1, ingots) == 2 && copper_order?.remaining == 3 && work_fixture_coins(copper_order) == 6 && work_fixture_coins(member) == 4 && !B.work_orders_deliver(member, 1, ingots), "bill partial fill pays for two units once and conserves the reserve")
	work_fixture_clear_hands(member)

	work_fixture_check(B.work_orders_post(leader, "prototype:bronze_working", 1, "copper", 3, FALSE), "a Bronze Age prototype can be ordered as one physical item")
	var/obj/item/weapon/clay/claybricks/wrong_mold = new(member)
	member.put_in_hands(wrong_mold)
	work_fixture_check(!B.work_orders_deliver(member, 2, wrong_mold) && wrong_mold.loc == member, "a different clay item cannot satisfy the prototype")
	work_fixture_clear_hands(member)
	var/obj/item/weapon/clay/mold/axehead/mold = new(member)
	member.put_in_hands(mold)
	work_fixture_check(B.work_orders_deliver(member, 2, mold) == 1 && !B.work_order_find(2) && work_fixture_coins(member) == 3, "the real early prototype pays once as one item")
	work_fixture_clear_hands(member)

	var/list/steel_keys = catalogue.recipe_paths["/material/steel"]
	var/steel_key = steel_keys?[1]
	work_fixture_check(B.work_orders_post(leader, steel_key, 2, "copper", 1, FALSE), "a recipe-derived steel input can be ordered")
	var/obj/item/stack/material/steel/sheets = new(member, 3, FALSE)
	member.put_in_hands(sheets)
	sheets.material = get_material_by_name("iron")
	work_fixture_check(!B.work_orders_deliver(member, 3, sheets) && sheets.amount == 3 && work_fixture_coins(B.work_order_find(3)) == 2, "a steel-shaped item with the wrong material does not pay")
	sheets.material = get_material_by_name("steel")
	work_fixture_check(B.work_orders_deliver(member, 3, sheets) == 2 && sheets.loc == member && sheets.amount == 1 && work_fixture_coins(member) == 2, "only the exact typed steel portion is accepted from a larger stack")
	work_fixture_clear_hands(member)

	work_fixture_check(B.work_orders_post(leader, "fluid:water", 5, "copper", 2, FALSE), "a recipe fluid can be ordered in measured units")
	var/obj/item/weapon/reagent_containers/glass/beaker/vessel = new(member)
	vessel.reagents.add_reagent("water", 6, null, TRUE)
	member.put_in_hands(vessel)
	work_fixture_check(!B.work_orders_deliver(member, 4, vessel) && vessel.reagents.get_reagent_amount("water") == 6 && work_fixture_coins(B.work_order_find(4)) == 10, "an oversized vessel is refused without removing any fluid or pay")
	vessel.reagents.remove_reagent("water", 2, TRUE)
	vessel.reagents.add_reagent("sodiumchloride", 1, null, TRUE)
	work_fixture_check(!B.work_orders_deliver(member, 4, vessel) && vessel.reagents.total_volume == 5 && vessel.loc == member, "a mixed vessel cannot satisfy a pure fluid order")
	vessel.reagents.remove_reagent("sodiumchloride", 1, TRUE)
	work_fixture_check(B.work_orders_deliver(member, 4, vessel) == 4 && vessel.reagents.get_reagent_amount("water") == 4 && work_fixture_coins(member) == 8 && B.work_order_find(4)?.remaining == 1, "an intact measured vessel moves and earns four units of the funded partial order")
	work_fixture_clear_hands(member)

	work_fixture_check(!B.work_orders_post(leader, "water-sample:salty", 1, "copper", 1, FALSE) && B.work_orders_post(leader, "water-sample:salty", 4, "copper", 1, FALSE), "a genuine science sample can be ordered by composition and meets the bench minimum")
	var/obj/item/weapon/reagent_containers/glass/beaker/sample = new(member)
	sample.reagents.add_reagent("water", 3, null, TRUE)
	member.put_in_hands(sample)
	work_fixture_check(!B.work_orders_deliver(member, 5, sample) && sample.loc == member, "fresh water cannot satisfy a saline sample order")
	sample.reagents.add_reagent("sodiumchloride", 1, null, TRUE)
	work_fixture_check(!B.work_orders_deliver(member, 5, sample) && work_fixture_coins(B.work_order_find(5)) == 4, "a partial sample delivery cannot strand one unfillable unit")
	sample.reagents.add_reagent("water", 1, null, TRUE)
	work_fixture_check(B.work_orders_deliver(member, 5, sample) == 4 && !B.work_order_find(5) && work_fixture_coins(member) == 4, "the bench's real saline composition pays once for its water units")
	work_fixture_clear_hands(member)

	var/list/barrel_keys = catalogue.recipe_paths["/obj/item/blackpowder_part/stock/musket#barrel_attached"]
	work_fixture_check(B.work_orders_post(leader, barrel_keys?[1], 1, "copper", 2, FALSE), "the catalogue offers the exact staged recipe component")
	var/obj/item/blackpowder_part/stock/musket/stock = new(member)
	member.put_in_hands(stock)
	work_fixture_check(!B.work_orders_deliver(member, 6, stock) && work_fixture_coins(B.work_order_find(6)) == 2, "a stock missing its required component does not satisfy a staged order")
	stock.barrel_attached = TRUE
	stock.assembly_busy = TRUE
	work_fixture_check(!B.work_orders_deliver(member, 6, stock), "a component reserved by a work action cannot pay out")
	stock.assembly_busy = FALSE
	work_fixture_check(B.work_orders_deliver(member, 6, stock) == 1 && work_fixture_coins(member) == 2, "the correct completed state delivers one original component")
	work_fixture_clear_hands(member)

	var/list/pot_keys = catalogue.recipe_paths["/obj/item/weapon/clay/mold/claypot/fired#molten_copper"]
	work_fixture_check(B.work_orders_post(leader, pot_keys?[1], 4, "copper", 2, FALSE), "the catalogue offers the actual measured casting material")
	var/obj/item/weapon/clay/mold/claypot/fired/pot = new(member)
	pot.current_material = "iron"
	pot.capacity = 3
	member.put_in_hands(pot)
	work_fixture_check(!B.work_orders_deliver(member, 7, pot) && pot.capacity == 3, "a casting pot of the wrong metal cannot pay out")
	pot.current_material = "copper"
	work_fixture_check(B.work_orders_deliver(member, 7, pot) == 3 && pot.capacity == 3 && work_fixture_coins(member) == 6, "the original pot and its three units transfer intact with exact pay")
	work_fixture_clear_hands(member)

	work_fixture_check(B.work_orders_post(leader, "fluid:oxygen", 3, "copper", 1, FALSE), "a measured laboratory gas can be ordered")
	var/obj/item/weapon/reagent_containers/glass/beaker/open_sample = new(member)
	open_sample.reagents.add_reagent("oxygen", 3, null, TRUE)
	member.put_in_hands(open_sample)
	work_fixture_check(!B.work_orders_deliver(member, 8, open_sample) && open_sample.loc == member, "a measured gas order requires its portable gas vessel")
	work_fixture_clear_hands(member)
	var/obj/item/weapon/reagent_containers/gas_vessel/bag = new(member)
	bag.reagents.add_reagent("helium", 3, null, TRUE)
	member.put_in_hands(bag)
	work_fixture_check(!B.work_orders_deliver(member, 8, bag) && work_fixture_coins(B.work_order_find(8)) == 3, "the wrong gas leaves the charged vessel and escrow intact")
	bag.reagents.remove_reagent("helium", 3, TRUE)
	bag.reagents.add_reagent("oxygen", 3, null, TRUE)
	work_fixture_check(B.work_orders_deliver(member, 8, bag) == 3 && bag.reagents.get_reagent_amount("oxygen") == 3 && work_fixture_coins(member) == 3, "the original gas vessel transfers its measured charge and pays once")
	work_fixture_clear_hands(member)

	var/paper_key = "research-[md5("blank|/obj/item/weapon/paper|")]"
	work_fixture_check(faction_research_order_good(paper_key) && B.work_orders_post(leader, paper_key, 3, "copper", 1, FALSE), "blank paper can be ordered for research")
	var/obj/item/weapon/paper_bundle/stack = new(member)
	for (var/i in 1 to 2)
		var/obj/item/weapon/paper/sheet = new(stack)
		stack.pages += sheet
	var/obj/item/weapon/paper/written = new(stack)
	written.info = "notes"
	stack.pages += written
	member.put_in_hands(stack)
	work_fixture_check(!B.work_orders_deliver(member, 9, stack) && stack.loc == member && stack.pages.len == 3, "a paper bundle holding a written page is not blank stock")
	stack.pages -= written
	qdel(written)
	work_fixture_check(B.work_orders_deliver(member, 9, stack) == 2 && B.work_order_find(9)?.remaining == 1 && work_fixture_coins(member) == 2, "a bundle of blank sheets delivers sheet by sheet without unclipping")
	work_fixture_clear_hands(member)

	var/datum/agent_character/inactive_slot/faction_work_fixture/J = new
	J.body = member
	var/obj/item/stack/material/copper/worker_stock = new(member, 2, FALSE)
	member.put_in_hands(worker_stock)
	work_fixture_check(faction_work_item_units(worker_stock, "bill:copper") == 2 && !J.work_order_choose(member, B.work_orders_read(member), null, null), "research goods stay manual-only even when the worker holds a qualifying input")
	F["/research_board"] << map_storage.BuildVarDirectory(F, B, 1)
	F["/research_vault"] << map_storage.BuildVarDirectory(F, vault, 1)

/proc/work_fixture_research_restore(savefile/F, mob/living/human/leader)
	var/board_id
	var/vault_id
	F["/research_board"] >> board_id
	F["/research_vault"] >> vault_id
	var/obj/structure/noticeboard/B = map_storage.Load_Entry(F, board_id, starting_loc = locate(15, 14, 1))
	var/obj/structure/closet/crate/faction_strongbox/vault = map_storage.Load_Entry(F, vault_id, starting_loc = locate(16, 15, 1))
	return list(B, vault)

/proc/work_fixture_research_restored(list/state, mob/living/human/leader)
	var/obj/structure/noticeboard/B = state[1]
	var/obj/structure/closet/crate/faction_strongbox/vault = state[2]
	work_fixture_check(B && B == faction_work_board("Wolves") && vault, "the research board and treasury reload in a fresh daemon")
	if (!B || !vault)
		return
	var/obj/item/faction_work_order/copper = B.work_order_find(1)
	var/obj/item/faction_work_order/water = B.work_order_find(4)
	work_fixture_check(copper?.commodity == "bill:copper" && copper.remaining == 3 && work_fixture_coins(copper) == 6 && water?.commodity == "fluid:water" && water.remaining == 1 && work_fixture_coins(water) == 2, "the saved catalogue keys, partial quantities and exact escrows survive restart")
	var/obj/item/stack/material/copper/recovered
	var/obj/item/weapon/reagent_containers/glass/beaker/vessel
	for (var/obj/item/faction_work_delivery/D in B)
		if (!recovered)
			recovered = locate() in D
		if (!vessel)
			vessel = locate() in D
	work_fixture_check(recovered?.amount == 2 && vessel?.reagents?.get_reagent_amount("water") == 4 && vessel.reagents.reagent_list.len == 1, "the board restores both the actual ingots and the original measured vessel")
	var/before = work_fixture_coins(vault)
	work_fixture_check(B.work_orders_cancel(leader, 4) && work_fixture_coins(vault) == before + 2 && !B.work_orders_cancel(leader, 4), "cancelling restored fluid demand refunds only its leftover two coins once")
