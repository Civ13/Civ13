// A textile variant of the staged component bench, not a second stack-crafting API.
/obj/item/armor_component
	icon = 'icons/obj/materials.dmi'
	w_class = ITEM_SIZE_NORMAL

/obj/item/armor_component/carrier
	name = "armor carrier"
	desc = "A sewn cloth carrier with leather fastenings. Fit aramid panels at an armor assembly workbench."
	icon_state = "sheet-cloth"

/obj/item/armor_component/aramid_panels
	name = "aramid armor panels"
	desc = "Layered woven aramid panels, ready to fit to an armor carrier."
	icon_state = "sheet-kevlar"

/obj/structure/component_workbench/armor
	name = "armor assembly workbench"
	desc = "Select a recipe, insert its listed materials or components, and assemble. Retrieve returns all stored inputs or the finished item."
	icon_state = "armor_bench"
	selected_tool = "Armor carrier"
	bench_domain = "armourer"
	assembly_time = 100

// Requirements are exact types, except that finished wool sheets can pay cloth
// and steel stack variants can pay steel.
// Material checks still reject relabelled stack subtypes.
/obj/structure/component_workbench/armor/proc/armor_recipes()
	return list(
		"Armor carrier" = list("node" = "weaving", "era" = 0, "result" = /obj/item/armor_component/carrier, "inputs" = list(/obj/item/stack/material/cloth = list(4, "cloth"), /obj/item/stack/material/leather = list(2, "leather"))),
		"Aramid panels" = list("node" = "modern_armor", "era" = 7, "result" = /obj/item/armor_component/aramid_panels, "inputs" = list(/obj/item/stack/material/kevlar = list(14, "kevlar"))),
		"Resin body shield" = list("node" = "trench_warfare", "era" = 5, "result" = /obj/item/clothing/accessory/armor/modern/resin_shield, "inputs" = list(/obj/item/stack/material/cloth = list(8, "cloth"), /obj/item/stack/material/resin = list(4, "resin"))),
		"Dayfield body armor" = list("node" = "trench_warfare", "era" = 5, "result" = /obj/item/clothing/accessory/armor/modern/british, "inputs" = list(/obj/item/stack/material/resin_laminate = list(4, "resin_laminate"), /obj/item/stack/material/steel = list(6, "steel"))),
		"Heavy Dayfield body armor" = list("node" = "trench_warfare", "era" = 5, "result" = /obj/item/clothing/accessory/armor/modern/british/heavy, "inputs" = list(/obj/item/stack/material/resin_laminate = list(6, "resin_laminate"), /obj/item/stack/material/steel = list(14, "steel"))),
		"Standard aramid vest" = list("node" = "modern_armor", "era" = 7, "result" = /obj/item/clothing/accessory/armor/nomads/kevlarblack, "inputs" = list(/obj/item/armor_component/carrier = list(1), /obj/item/armor_component/aramid_panels = list(1))))

/obj/structure/component_workbench/armor/tool_recipes()
	return armor_recipes()

/obj/structure/component_workbench/armor/recipe_picker_details(choice, product, list/recipe)
	var/datum/research_node/N = get_research_node(recipe["node"])
	return list(requirement_text(choice), map && map.persistence ? "Requires [N ? N.name : recipe["node"]]" : "From [ordinal_age_name(recipe["era"])]")

/obj/structure/component_workbench/armor/after_load()
	..()
	if (!(selected_tool in armor_recipes())) selected_tool = "Armor carrier"

/obj/structure/component_workbench/armor/can_use(mob/living/human/H)
	return !QDELETED(src) && ..() && !QDELETED(H) && anchored && !persistence_save_in_progress && !persistence_active_operation && !persistence_load_recovery_required

/obj/structure/component_workbench/armor/proc/recipe_available(mob/living/human/H, choice)
	var/list/R = armor_recipes()[choice]
	return R && map && (map.persistence || map.ordinal_age >= R["era"]) && crafting_node_allowed(H, R["node"])

// Type and material identity only; input_valid adds the amount checks.
/obj/structure/component_workbench/armor/proc/input_kind_matches(obj/item/I, input_type, list/cost)
	if (!islist(cost) || QDELETED(I)) return FALSE
	if (input_type == /obj/item/stack/material/cloth)
		if (!is_cloth_sheet(I)) return FALSE
	else if (input_type == /obj/item/stack/material/steel)
		if (!istype(I, /obj/item/stack/material/steel)) return FALSE
	else if (I.type != input_type) return FALSE
	if (istype(I, /obj/item/stack/material))
		var/obj/item/stack/material/S = I
		var/material/M = S.get_material()
		return M && (M.name == cost[2] || (input_type == /obj/item/stack/material/cloth && is_cloth_sheet(S)))
	return TRUE

/obj/structure/component_workbench/armor/proc/input_valid(obj/item/I, input_type, list/cost)
	if (!input_kind_matches(I, input_type, cost)) return FALSE
	if (istype(I, /obj/item/stack/material))
		var/obj/item/stack/material/S = I
		return S.amount == round(S.amount) && S.amount <= S.max_amount && S.can_use(cost[1])
	return TRUE

/// Returns the player-facing name of one recipe input.
/obj/structure/component_workbench/armor/proc/input_label(input_type)
	if (input_type == /obj/item/stack/material/steel) return "steel (any grade)"
	if (input_type == /obj/item/stack/material/resin_laminate) return "resin laminate sheets"
	return "[initial(input_type:name)]"

/// Returns the inputs of recipe choice as text, such as "6 resin laminate sheets, 14 steel".
/obj/structure/component_workbench/armor/proc/requirement_text(choice)
	var/list/R = armor_recipes()[choice]
	if (!R) return ""
	var/list/parts = list()
	for (var/input_type in R["inputs"])
		var/list/cost = R["inputs"][input_type]
		parts += "[cost[1]] [input_label(input_type)]"
	return jointext(parts, ", ")

/// Returns why held item I cannot be staged for the selected recipe, or null when nothing specific applies.
/obj/structure/component_workbench/armor/proc/input_refusal(obj/item/I, mob/living/human/H)
	if (QDELETED(I)) return null
	if (busy) return "[src] is busy. Wait for the work to finish, or retrieve to cancel it."
	var/list/R = armor_recipes()[selected_tool]
	if (!R) return null
	if (!recipe_available(H, selected_tool))
		var/datum/research_node/N = get_research_node(R["node"])
		return "[selected_tool] is not unlocked for you: it needs [N ? N.name : R["node"]] research[map && map.persistence ? "" : " in era [R["era"]] or later"]."
	var/list/requirements = R["inputs"]
	for (var/input_type in requirements)
		var/list/cost = requirements[input_type]
		if (!input_kind_matches(I, input_type, cost)) continue
		for (var/obj/item/stored in contents)
			if (input_requirement(stored, requirements) == input_type)
				return "[src] already holds the [input_label(input_type)] for [selected_tool]. Retrieve to swap it."
		if (istype(I, /obj/item/stack))
			var/obj/item/stack/S = I
			if (!S.can_use(cost[1]))
				return "[selected_tool] needs one stack of at least [cost[1]] [input_label(input_type)]; that stack holds only [S.amount]. Merge your stacks first."
		return null
	if (contents.len >= requirements.len)
		return "[src] already holds every input for [selected_tool]. Assemble it, or retrieve to clear the bench."
	for (var/other in armor_recipes())
		if (other == selected_tool) continue
		var/list/other_inputs = armor_recipes()[other]["inputs"]
		for (var/input_type in other_inputs)
			if (input_kind_matches(I, input_type, other_inputs[input_type]))
				return "[selected_tool] does not use [I]; it needs [requirement_text(selected_tool)]. Select a recipe that takes it, such as [other], first."
	return "[selected_tool] does not use [I]; it needs [requirement_text(selected_tool)]."

// Canonical requirement key, not the supplied item's identity. No new saved state.
/obj/structure/component_workbench/armor/proc/input_requirement(obj/item/I, list/requirements)
	for (var/input_type in requirements)
		if (input_valid(I, input_type, requirements[input_type])) return input_type
	return null

/obj/structure/component_workbench/armor/proc/staged_inputs(choice)
	var/list/R = armor_recipes()[choice]
	if (!R) return
	var/list/requirements = R["inputs"]
	if (contents.len != requirements.len) return
	var/list/staged = list()
	for (var/input_type in requirements)
		for (var/obj/item/I in contents)
			if (I.loc == src && input_valid(I, input_type, requirements[input_type]))
				staged += I
				break
	return staged.len == requirements.len ? staged : null

/obj/structure/component_workbench/armor/insert(obj/item/I, mob/living/human/H)
	if (busy || !can_use(H) || !recipe_available(H, selected_tool) || QDELETED(I) || I.loc != H || !H.item_is_in_hands(I)) return FALSE
	var/list/R = armor_recipes()[selected_tool]
	var/list/requirements = R["inputs"]
	var/input_type = input_requirement(I, requirements)
	if (contents.len >= requirements.len || !input_type) return FALSE
	for (var/obj/item/stored in contents)
		if (input_requirement(stored, requirements) == input_type) return FALSE
	// No floor staging: stack Crossed hooks could merge away a paid input.
	return H.transfer_held_item_to(I, src) && I.loc == src

/obj/structure/component_workbench/armor/attackby(obj/item/I, mob/living/human/H)
	if (insert(I, H))
		to_chat(H, "You stage [I] on [src].")
		return
	var/refusal = input_refusal(I, H)
	to_chat(H, refusal ? refusal : "Select an unlocked recipe, then insert one full stack of each listed material. Check Status for the recipe and amounts.")

/obj/structure/component_workbench/armor/proc/commit_armor(mob/living/human/H, choice, list/staged, list/amounts, turf/site, datum/epoch)
	if (!busy || cancelled || assembler != H || !can_use(H) || loc != site || selected_tool != choice || epoch != persistence_admission_identity || !recipe_available(H, choice)) return
	var/list/current = staged_inputs(choice)
	if (!current || current.len != staged.len) return
	for (var/obj/item/I in staged)
		if (!(I in current) || I.loc != src || (istype(I, /obj/item/stack) && I:amount != amounts[I])) return
	var/list/R = armor_recipes()[choice]
	var/list/requirements = R["inputs"]
	// Claim completion before payment/constructors. No sleeps from validation to output.
	cancelled = TRUE
	// Build and grade before payment, while the steel stack still exists:
	// nickel and maraging steel strengthen Dayfield as they do anvil armour.
	var/result_type = R["result"]
	var/obj/item/result = new result_type(src)
	var/obj/item/stack/material/steel/stock = locate() in staged
	if (stock) grade_forged_armor(result, stock)
	// crafting_quality.dm: fitted parts carry their makers' quality; raw stock takes the assembler's.
	var/list/parts = list()
	for (var/obj/item/I in staged)
		if (!istype(I, /obj/item/stack)) parts += I
	if (parts.len) apply_assembly_quality(H, result, parts)
	else apply_maker_quality(H, result)
	H.need_note_crafting() // needs_focus.dm
	for (var/obj/item/I in staged)
		if (istype(I, /obj/item/stack))
			var/obj/item/stack/S = I
			var/list/cost = requirements[input_requirement(I, requirements)]
			S.use(cost[1]) // Exact cost, no Production-religion discount.
		else
			qdel(I)
	return result

/obj/structure/component_workbench/armor/assemble(mob/living/human/H)
	if (busy || !can_use(H) || !recipe_available(H, selected_tool)) return
	var/list/staged = staged_inputs(selected_tool)
	if (!staged) return
	var/choice = selected_tool
	var/turf/site = loc
	var/datum/epoch = persistence_admission_identity
	var/list/amounts = list()
	for (var/obj/item/stack/S in staged) amounts[S] = S.amount
	busy = TRUE
	cancelled = FALSE
	assembler = H
	var/obj/item/result
	if (do_after(H, assembly_time, src)) result = commit_armor(H, choice, staged, amounts, site, epoch)
	busy = FALSE
	assembler = null
	if (result) to_chat(H, "You finish [result]. Retrieve it and any unused stock from [src].")
	return result

/obj/structure/component_workbench/armor/proc/recipe_status()
	var/list/R = armor_recipes()[selected_tool]
	var/list/requirements = R["inputs"]
	var/message = "[selected_tool] requires: "
	for (var/input_type in requirements)
		var/list/cost = requirements[input_type]
		var/staged = FALSE
		for (var/obj/item/stored in contents)
			if (input_requirement(stored, requirements) == input_type) staged = TRUE
		message += "[cost[1]] [input_label(input_type)][ispath(input_type, /obj/item/stack) ? " in one stack" : ""] ([staged ? "staged" : "missing"]); "
	return "[message]Research: [R["node"]][map && map.persistence ? "" : ", era [R["era"]]-8"]. [busy ? "Working" : "Idle"]. Retrieve returns stored items and cancels work."

/obj/structure/component_workbench/armor/attack_hand(mob/living/human/H)
	if (!can_use(H)) return
	var/list/options = list("Status", "Retrieve / cancel")
	if (!busy) options += "Select recipe"
	if (!busy && recipe_available(H, selected_tool) && staged_inputs(selected_tool)) options += "Assemble"
	var/action = bench_action(H, recipe_status(), options)
	if (QDELETED(src) || QDELETED(H) || !can_use(H)) return
	switch (action)
		if ("Retrieve / cancel") retrieve(H)
		if ("Status") to_chat(H, recipe_status())
		if ("Assemble") assemble(H)
		if ("Select recipe") recipe_prompt(H)
