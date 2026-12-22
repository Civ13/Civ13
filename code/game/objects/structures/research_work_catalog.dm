// The board stores only a stable catalogue key. Definitions come from the same
// bills, nodes, recipe data, and inventory contracts that research uses.
/datum/research_work_good
	should_save = FALSE
	var/label
	var/kind
	var/item_type
	var/material_type
	var/reagent_id
	var/sample_kind
	var/metal_name

/datum/research_work_good/proc/minimum_delivery()
	return kind == "water_sample" ? science_water_sample_minimum() : 1

/datum/research_work_good/proc/units(obj/item/I)
	switch (kind)
		if ("prototype")
			return istype(I, item_type) ? 1 : 0
		if ("fluid", "water_sample")
			return fluid_units(I)
		if ("sharp_flint")
			var/obj/item/weapon/flint/F = I
			return istype(F) && F.sharpened ? 1 : 0
	// A paper bundle of blank sheets of the ordered kind counts sheet by sheet
	// and travels whole, so nobody has to unclip it first.
	if (kind == "blank" && istype(I, /obj/item/weapon/paper_bundle))
		var/obj/item/weapon/paper_bundle/bundle = I
		var/list/sheets = bundle_blank_sheets(bundle)
		if (!sheets.len || sheets.len != bundle.pages.len || bundle.contents.len != sheets.len)
			return 0
		for (var/obj/item/weapon/paper/sheet in sheets)
			if (sheet.type != item_type)
				return 0
		return sheets.len
	if (I.type != item_type && !material_type && kind != "bill")
		return 0
	if ((kind == "bill" || material_type) && !istype(I, item_type))
		return 0
	if (kind == "blank")
		return blank_writing_sheet(I) ? 1 : 0
	if (kind == "clay_sample")
		var/obj/item/weapon/clay/unfired = I
		return unfired.amount == 1 && unfired.result == initial(unfired.result) ? 1 : 0
	var/obj/item/weapon/flint/flint = I
	if (istype(flint) && flint.sharpened)
		return 0
	var/obj/item/blackpowder_part/part = I
	if (istype(part) && (part.assembly_busy || part.assembly_consumed))
		return 0
	var/obj/item/blackpowder_part/stock/stock_part = I
	if (istype(stock_part) && stock_part.barrel_attached != (kind == "barrel_attached"))
		return 0
	var/obj/item/blackpowder_part/mechanism/mechanism = I
	if (istype(mechanism) && mechanism.has_flint != (kind == "flint_loaded"))
		return 0
	var/obj/item/weapon/clay/mold/mold = I
	if (istype(mold))
		if (mold.pouring || length(mold.contents_materials))
			return 0
		if (kind == "molten")
			return mold.fired && mold.current_material == metal_name && mold.capacity >= 1 && mold.capacity <= mold.max_capacity && mold.capacity == round(mold.capacity) ? mold.capacity : 0
		if (mold.capacity || mold.current_material)
			return 0
	if (material_type)
		var/material/M = I.get_material()
		if (M?.type != material_type)
			return 0
	else if (istype(I, /obj/item/stack/material))
		var/obj/item/stack/material/stock = I
		var/material/expected = get_material_by_name(initial(stock.default_type))
		if (expected && stock.material != expected)
			return 0
	var/obj/item/stack/S = I
	if (!istype(S))
		return 1
	return isnum(S.amount) && S.amount == round(S.amount) && S.amount > 0 && S.can_use(S.amount) ? S.amount : 0

/datum/research_work_good/proc/fluid_units(obj/item/weapon/reagent_containers/C)
	if (!istype(C) || !C.reagents || C.reagents.my_atom != C)
		return 0
	var/datum/reagents/R = C.reagents
	if (kind == "water_sample")
		if (science_water_kind(C) != sample_kind)
			return 0
	else
		if (reagent_id in stored_gases)
			if (!istype(C, /obj/item/weapon/reagent_containers/gas_vessel) || gas_held(R) != reagent_id)
				return 0
		else if (istype(C, /obj/item/weapon/reagent_containers/gas_vessel) || !C.is_open_container())
			return 0
		if (R.reagent_list.len != 1)
			return 0
	var/amount = R.get_reagent_amount(reagent_id)
	// Only whole game units are ordered. The vessel itself is the delivery.
	return amount >= 1 && abs(amount - round(amount)) < 0.0001 ? round(amount) : 0

/datum/research_work_catalog
	should_save = FALSE
	var/list/goods = list()
	// Source identities let the coverage fixture check both successful
	// resolutions and explicitly classified equipment.
	var/list/recipe_paths = list()
	var/list/non_inventory = list()
	var/list/unresolved = list()

/proc/faction_research_orders()
	var/static/datum/research_work_catalog/catalogue
	if (!catalogue && length(research_nodes) && length(chemical_reagents_list))
		catalogue = new
		catalogue.build()
	return catalogue

/datum/research_work_catalog/proc/add_good(key, label, kind, item_type, material_type, reagent_id, sample_kind, metal_name)
	if (!(key in goods))
		var/datum/research_work_good/good = new
		good.kind = kind
		good.label = label
		good.item_type = item_type
		good.material_type = material_type
		good.reagent_id = reagent_id
		good.sample_kind = sample_kind
		good.metal_name = metal_name
		goods[key] = good
	return key

/datum/research_work_catalog/proc/add_item(typepath, material_type, kind = "item")
	if (!ispath(typepath, /obj/item) || typepath == /obj/item)
		return null
	var/obj/item/I = typepath
	if (initial(I.anchored) || initial(I.nodrop) || initial(I.invisibility) >= 101)
		return null
	// A writing sheet is useful only before it bears a chapter or notes.
	if (typepath == /obj/item/weapon/paper || typepath == /obj/item/weapon/paper/parchment)
		kind = "blank"
	var/label = initial(I.name)
	if (material_type)
		var/material/M = material_type
		label = initial(M.display_name) || initial(M.name) || label
	var/key = "research-[md5("[kind]|[typepath]|[material_type]")]"
	return add_good(key, label, kind, typepath, material_type)

/datum/research_work_catalog/proc/add_fluid(id)
	var/datum/reagent/R = chemical_reagents_list[id]
	if (!R)
		return null
	return add_good("fluid:[id]", "[R.name] (measured fluid)", "fluid", reagent_id = id)

/datum/research_work_catalog/proc/add_material(typepath, list/resource)
	if (ispath(typepath, /material))
		var/material/M = typepath
		var/stack_path = initial(M.stack_type)
		if (ispath(stack_path, /obj/item/stack))
			return add_item(stack_path, typepath)
	// Some such inputs, including composite sheets, are physical stack
	// types with no /material datum. Use the atlas's resolved game type.
	var/stock_path = text2path(resource?["type"])
	if (ispath(stock_path, /obj/item/stack))
		return add_item(stock_path)
	return null

/datum/research_work_catalog/proc/add_stateful_input(raw, separator)
	var/typepath = text2path(copytext(raw, 1, separator))
	var/state = copytext(raw, separator + 1)
	var/obj/item/I = typepath
	var/key = "research-[md5(raw)]"
	if (state == "barrel_attached" && ispath(typepath, /obj/item/blackpowder_part/stock))
		return add_good(key, "[initial(I.name)] with barrel", state, typepath)
	if (state == "flint_loaded" && ispath(typepath, /obj/item/blackpowder_part/mechanism))
		return add_good(key, "Flint-loaded mechanism", state, typepath)
	if (findtext(state, "molten_") == 1 && ispath(typepath, /obj/item/weapon/clay/mold))
		var/metal = copytext(state, 8)
		if (get_material_by_name(metal))
			return add_good(key, "Molten [metal] (in a casting pot)", "molten", typepath, metal_name = metal)
	return null

/datum/research_work_catalog/proc/add_recipe_input(raw, list/resources)
	if ((raw in recipe_paths) || (raw in non_inventory) || (raw in unresolved))
		return
	var/key
	var/typepath = text2path(raw)
	if (raw == "category:hard_material")
		var/list/alternates = list()
		for (var/name in name_to_material)
			var/material/M = name_to_material[name]
			if (!M.processing_only && M.hardness >= 40 && ispath(M.stack_type, /obj/item/stack))
				var/option = add_material(M.type)
				if (option)
					alternates |= option
		recipe_paths[raw] = alternates
		return
	var/separator = findtext(raw, "#")
	if (separator)
		key = add_stateful_input(raw, separator)
	else if (typepath == /obj/item/weapon/flint/sharpened)
		key = add_good("research-sharpened-flint", "Sharpened flint", "sharp_flint", /obj/item/weapon/flint)
	else if (ispath(typepath, /obj/item))
		key = add_item(typepath)
	else if (findtext(raw, "/material/") == 1)
		key = add_material(typepath, resources[raw])
	else if (ispath(typepath, /obj/structure) || ispath(typepath, /turf))
		non_inventory[raw] = "Station or terrain, not a transferable item."
		return
	else
		key = add_fluid(raw)
	if (key)
		recipe_paths[raw] = list(key)
	else
		unresolved |= raw

/datum/research_work_catalog/proc/build()
	var/list/bill_specs = bill_materials()
	var/list/bills = capstone_bills()
	for (var/subject in bills)
		for (var/material_key in bills[subject])
			var/list/spec = bill_specs[material_key]
			if (spec && ispath(spec[2], /obj/item/stack))
				add_good("bill:[material_key]", "[spec[1]] (research bill)", "bill", spec[2])
			else
				unresolved |= "bill:[material_key]"
	for (var/node_id in research_nodes)
		var/datum/research_node/N = research_nodes[node_id]
		if (N.has_portable_research_prototype())
			var/obj/item/prototype = N.prototype_type
			add_good("prototype:[node_id]", "[initial(prototype.name)] ([N.name] prototype)", "prototype", N.prototype_type)

	populate_material_list()
	if (crafting_atlas_reference.load_catalog())
		for (var/list/recipe in crafting_atlas_reference.recipes)
			if (recipe["research_status"] != "gated")
				continue
			for (var/list/input in recipe["inputs"])
				add_recipe_input(input["id"], crafting_atlas_reference.resources)
	else
		unresolved |= "crafting catalogue"

	// These alternatives are admitted by the ordinary recipe helpers.
	for (var/declared in craft_need_alternates)
		for (var/alternate in craft_need_alternates[declared])
			add_item(alternate)
	add_samples()
	add_demonstration_supplies()

/datum/research_work_catalog/proc/add_samples()
	for (var/typepath in science_ore_samples())
		add_item(typepath)
	var/list/processed = science_processed_samples()
	for (var/input in processed)
		add_item(input)
		for (var/product in processed[input])
			add_item(product)
	for (var/typepath in typesof(/obj/item/weapon/clay))
		var/obj/item/weapon/clay/C = typepath
		var/result = initial(C.result)
		if (ispath(result, /obj/item) && result != typepath && !stone_mold_type(typepath))
			add_item(typepath, kind = "clay_sample")
			add_item(result)
	for (var/class in science_water_samples())
		add_good("water-sample:[class]", "[replacetext(class, "_", " ")] water (sample)", "water_sample", reagent_id = "water", sample_kind = class)
	for (var/reaction_type in controlled_reaction_paths())
		var/datum/chemical_reaction/R = new reaction_type()
		for (var/id in R.required_reagents)
			if (!add_fluid(id))
				unresolved |= "reaction:[id]"
		for (var/id in R.catalysts)
			if (!add_fluid(id))
				unresolved |= "catalyst:[id]"
		qdel(R)

/datum/research_work_catalog/proc/add_demonstration_supplies()
	for (var/typepath in capstone_demonstration_supplies())
		add_item(typepath)
	// The portable supplies for the live steam, vehicle, nuclear and
	// recording demonstrations use their ordinary inventory representations.
	add_item(/obj/item/stack/reactor_fuel)
	add_item(/obj/item/weapon/paper)
	add_item(/obj/item/weapon/paper/parchment)
	add_fluid("water")
	for (var/typepath in solid_fuel_kinds)
		if (solid_fuel_kinds[typepath] in heat_source_fuel_rates)
			add_item(typepath)
	var/list/fuels = heat_source_liquid_fuels()
	for (var/typepath in typesof(/obj/structure/engine/internal))
		var/obj/structure/engine/internal/E = typepath
		for (var/id in initial(E.fuels))
			fuels |= id
	for (var/id in fuels)
		if (!add_fluid(id))
			unresolved |= "fuel:[id]"

/proc/faction_research_order_good(key)
	if (!istext(key) || length(key) > 100)
		return null
	var/datum/research_work_catalog/catalogue = faction_research_orders()
	return catalogue?.goods?[key]

/proc/faction_research_order_choice(mob/living/human/H, query)
	if (!istext(query) || length(query) > 80)
		return null
	query = trim(lowertext(query))
	if (!query)
		return null
	var/datum/research_work_catalog/catalogue = faction_research_orders()
	var/list/matches = list()
	for (var/key in catalogue?.goods)
		var/datum/research_work_good/good = catalogue.goods[key]
		if (findtext(good.label, query))
			var/label = good.label
			// Two source contracts can name the same item but count it
			// differently. Keep both physical quantity rules selectable.
			if (label in matches)
				label += " ([good.item_type || good.reagent_id])"
			if (label in matches)
				label += " ([key])"
			matches[label] = key
			if (matches.len > 40)
				to_chat(H, SPAN_WARNING("Enter more of the research good's name to narrow your search."))
				return null
	if (matches.len == 1)
		return matches[matches[1]]
	if (matches.len)
		var/choice = player_input(H, "Which research good do you want to order?", "Research goods", null, "anything", matches, TRUE)
		return matches[choice]
	to_chat(H, SPAN_WARNING("No research goods match that name."))
	return null
