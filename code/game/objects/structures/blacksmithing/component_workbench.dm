// Optional staged assembly. Components keep their native acquisition gates.
/obj/structure/component_workbench
	name = "tool assembly workbench"
	desc = "Select a tool, insert its head and a handle, then assemble it. To rehaft a tool, place it on the bench and take it apart, then fit a new handle. Inputs and finished tools can be retrieved."
	icon = 'icons/obj/assembly_benches.dmi'
	icon_state = "tool_bench"
	density = TRUE
	anchored = TRUE
	not_disassemblable = TRUE
	var/selected_tool = "Pickaxe"
	var/tmp/busy = FALSE
	var/tmp/cancelled = FALSE
	var/tmp/mob/living/human/assembler
	var/tmp/assembly_time = 100

/obj/structure/component_workbench/persistence_runtime_var(key)
	return (key in list("busy", "cancelled", "assembler", "assembly_time")) || ..(key)

/obj/structure/component_workbench/after_load()
	..()
	busy = FALSE
	cancelled = FALSE
	assembler = null
	if (!(selected_tool in tool_recipes())) selected_tool = "Pickaxe"

/obj/structure/component_workbench/proc/tool_recipes()
	return list("Pickaxe" = /obj/item/weapon/material/pickaxe, "Shovel" = /obj/item/weapon/material/shovel, "Hatchet" = /obj/item/weapon/material/hatchet, "Hoe" = /obj/item/weapon/plough/hoe, "Sickle" = /obj/item/weapon/material/kitchen/utensil/knife/sickle, "Scythe" = /obj/item/weapon/material/scythe/old, "Mattock" = /obj/item/weapon/material/shovel/mattock, "Pitchfork" = /obj/item/weapon/material/pitchfork, "Hammer" = /obj/item/weapon/hammer, "Adze" = /obj/item/weapon/material/hatchet/tribal/adze)

// Heads this bench takes. Subtypes (weapon assembly) widen the family.
/obj/structure/component_workbench/proc/accepts_head(obj/item/weapon/material/part/P)
	return P.is_work_tool_head()

/obj/structure/component_workbench/proc/can_use(mob/living/human/H)
	return istype(H) && isturf(loc) && H.Adjacent(src) && !H.incapacitated()

/obj/structure/component_workbench/proc/valid_component(obj/item/weapon/material/I)
	return I && I.loc && I.material && I.health > 0 && I.maxhealth > 0

/obj/structure/component_workbench/proc/find_head()
	for (var/obj/item/weapon/material/part/P in contents)
		if (P.result == tool_recipes()[selected_tool] && accepts_head(P) && valid_component(P)) return P

/obj/structure/component_workbench/proc/find_handle()
	for (var/obj/item/weapon/material/handle/H in contents)
		if (valid_component(H)) return H

/obj/structure/component_workbench/proc/insert(obj/item/weapon/material/I, mob/living/human/H)
	if (busy || !istype(I) || !can_use(H) || !valid_component(I) || I.loc != H || (H.l_hand != I && H.r_hand != I) || contents.len >= 2) return FALSE
	if (rehaftable(I))
		if (contents.len) return FALSE
	else if (istype(I, /obj/item/weapon/material/handle))
		if (find_handle()) return FALSE
	else if (istype(I, /obj/item/weapon/material/part))
		var/obj/item/weapon/material/part/P = I
		if (!accepts_head(P) || P.result != tool_recipes()[selected_tool] || find_head()) return FALSE
	else
		return FALSE
	H.drop_from_inventory(I)
	if (I.loc != get_turf(H)) return FALSE
	I.forceMove(src)
	return I.loc == src

/obj/structure/component_workbench/attackby(obj/item/I, mob/living/human/H)
	if (insert(I, H))
		to_chat(H, "You place [I] on [src].")
	else
		to_chat(H, "Select a matching recipe and hold one usable head or handle, or the finished tool alone to rehaft it.")

/obj/structure/component_workbench/proc/retrieve(mob/living/human/H)
	if (!can_use(H)) return FALSE
	cancelled = TRUE
	for (var/obj/item/I in contents.Copy()) I.forceMove(get_turf(src))
	return TRUE

// Retargeting returns everything stored (inputs or a finished item) to the
// floor, then switches. Refused while work is in progress.
/obj/structure/component_workbench/proc/select_recipe(mob/living/human/H, choice)
	if (busy || !can_use(H) || !(choice in tool_recipes())) return FALSE
	if (choice == selected_tool) return TRUE
	if (contents.len) retrieve(H)
	if (contents.len) return FALSE
	selected_tool = choice
	cancelled = FALSE
	return TRUE

// Subtypes may store their output alongside material requirements.
/obj/structure/component_workbench/proc/recipe_picker_details(choice, product, list/recipe)
	var/obj/item/weapon/material/part/head_part = work_tool_head_parts()[product]
	var/head_name = head_part ? initial(head_part.name) : "matching head"
	return list("1 [head_name]", "1 usable handle", "Stone or bone heads: 1 sinew, rope or crude twine, carried")

/obj/structure/component_workbench/proc/recipe_picker_options(mob/living/human/H)
	var/list/recipes = tool_recipes()
	. = list()
	for (var/recipe_name in recipes)
		var/entry = recipes[recipe_name]
		var/list/recipe = islist(entry) ? entry : null
		var/obj/item/product = recipe ? recipe["result"] : entry
		if (!ispath(product, /obj/item))
			continue
		var/list/details = recipe_picker_details(recipe_name, product, recipe)
		var/hint = recipe_manual_hint(H, recipe_name)
		if (hint)
			details += hint
		. += list(picker_option(recipe_name, null, product, details))

// Keep the scripted/headless action contract and the old client fallback.
/obj/structure/component_workbench/proc/bench_action(mob/living/human/H, message, list/options)
	if (!H.client || H.client.modern_ui_failed)
		return player_input(H, message, name, null, "anything", options, TRUE)
	var/list/rows = list()
	for (var/option in options)
		var/description
		switch (option)
			if ("Retrieve / cancel")
				description = "Return stored items and cancel any work in progress."
			if ("Select recipe")
				description = "Choose what to make. Changing recipes returns stored items."
			if ("Status")
				description = "Read what is loaded and what this bench needs."
		rows += list(picker_option(option, description))
	return pick_option(H, message, name, rows)

/obj/structure/component_workbench/proc/recipe_prompt(mob/living/human/H)
	if (QDELETED(src) || QDELETED(H) || busy || !can_use(H))
		return
	if (H.client && !H.client.modern_ui_failed)
		var/picked = pick_option(H, "Choose a recipe. Changing recipes returns stored items to the floor.", name, recipe_picker_options(H), selected_tool)
		if (picked && !QDELETED(src) && !QDELETED(H) && select_recipe(H, picked))
			to_chat(H, "[src] is now set to [selected_tool].")
		return
	var/list/choices = list()
	var/default_label = selected_tool
	for (var/recipe_name in tool_recipes())
		var/hint = recipe_manual_hint(H, recipe_name)
		var/label = hint ? "[recipe_name] - [hint]" : recipe_name
		choices[label] = recipe_name
		if (recipe_name == selected_tool) default_label = label
	var/selected_label = player_input(H, "Recipe (changing returns stored items)", name, default_label, "anything", choices, TRUE)
	var/choice = selected_label ? choices[selected_label] : null
	if (choice && !QDELETED(src) && !QDELETED(H) && select_recipe(H, choice)) to_chat(H, "[src] is now set to [selected_tool].")

// No sleeping operations in this commit. Exact references must still be staged.
/obj/structure/component_workbench/proc/finish_assembly(mob/living/human/H, obj/item/weapon/material/part/P, obj/item/weapon/material/handle/B, choice)
	if (!busy || cancelled || assembler != H || !can_use(H) || selected_tool != choice || !valid_component(P) || !valid_component(B) || P.loc != src || B.loc != src || P.result != tool_recipes()[choice] || !accepts_head(P)) return
	if (!crafting_recipe_allowed(H, "[P.result]")) return
	var/obj/item/stack/binding = null
	if (tool_head_needs_binding(P.material.name))
		binding = find_tool_binding(H)
		if (!binding)
			to_chat(H, SPAN_WARNING("A [P.material.display_name] head must be lashed on: carry sinew, rope or crude twine."))
			return
	var/tool_type = P.assembled_tool_type()
	var/obj/item/M = new tool_type(get_turf(src), P.material.name)
	if (QDELETED(M)) return
	if (!tool_took_head_material(M, P.material.name))
		qdel(M)
		return
	var/weak_binding = istype(binding, /obj/item/stack/crude_twine)
	if (binding && !binding.use(1))
		qdel(M)
		return
	fit_tool_components(M, P, B)
	apply_tool_binding(M, weak_binding)
	apply_assembly_quality(H, M, list(P, B)) // crafting_quality.dm
	qdel(P)
	qdel(B)
	M.forceMove(src)
	return M

/obj/structure/component_workbench/proc/assemble(mob/living/human/H)
	if (busy || !can_use(H)) return
	var/obj/item/weapon/material/part/P = find_head()
	var/obj/item/weapon/material/handle/B = find_handle()
	if (!P || !B || contents.len != 2 || !crafting_recipe_allowed(H, "[P.result]")) return
	if (tool_head_needs_binding(P.material.name) && !find_tool_binding(H))
		to_chat(H, SPAN_WARNING("A [P.material.display_name] head must be lashed on: carry sinew, rope or crude twine."))
		return
	var/choice = selected_tool
	busy = TRUE
	cancelled = FALSE
	assembler = H
	var/obj/item/M
	if (do_ship_fixture_after(H, reference_build_time(H, "[P.result]", assembly_time), src)) M = finish_assembly(H, P, B, choice)
	busy = FALSE
	assembler = null
	// A failed early attempt (subject_prototypes.dm) leaves nothing to retrieve.
	if (M && trial_craft_ruined(H, "[M.type]"))
		qdel(M)
		M = null
	if (M)
		to_chat(H, "You finish [M]. Retrieve it from [src].")
		note_craft_practice(H, "[M.type]")
	return M

/obj/structure/component_workbench/attack_hand(mob/living/human/H)
	if (!can_use(H)) return
	var/list/options = list("Status", "Retrieve / cancel")
	if (!busy) options += "Select recipe"
	if (!busy && find_head() && find_handle()) options += "Assemble"
	if (!busy && find_rehaft_tool()) options += "Take apart to rehaft"
	var/action = bench_action(H, "[selected_tool]: one matching usable head and one usable handle. [busy ? "Assembly in progress" : "Idle"].", options)
	if (QDELETED(src) || QDELETED(H) || !can_use(H)) return
	switch (action)
		if ("Retrieve / cancel") retrieve(H)
		if ("Assemble") assemble(H)
		if ("Take apart to rehaft") take_apart(H)
		if ("Select recipe") recipe_prompt(H)
		if ("Status")
			var/obj/item/weapon/material/part/head = find_head()
			var/binding_note = head && tool_head_needs_binding(head.material.name) ? " A [head.material.display_name] head also needs sinew, rope or crude twine that you carry: [find_tool_binding(H) ? "ready" : "missing"]." : ""
			to_chat(H, "[selected_tool] requires one matching head and one handle.[binding_note] Head: [head ? "ready" : "missing"]. Handle: [find_handle() ? "ready" : "missing"]. [contents.len] item(s) stored; retrieve to collect or cancel.")

/obj/structure/component_workbench/Destroy()
	cancelled = TRUE
	assembler = null
	for (var/obj/item/I in contents.Copy()) I.forceMove(get_turf(src))
	return ..()

/obj/structure/component_workbench/proc/recipe_manual_hint(mob/living/human/H, choice)
	var/list/recipes = tool_recipes()
	return crafting_recipe_manual_hint(H, "[recipes[choice]]")

// Rehafting (tool_heads.dm): a finished tool of the selected recipe, placed on
// the bench alone, is taken apart into its head, keeping the head's metal,
// quality and wear; the old handle is spent. Fit a new handle and assemble.
// Only the plain family tool or its stone-age variant (stone pickaxe, bone
// shovel), not another variant (jackhammer) or a plain tool such as a hoe or
// hammer, which records no separate head.
/obj/structure/component_workbench/proc/rehaftable(obj/item/I)
	var/result = tool_recipes()[selected_tool]
	if (!istype(I, /obj/item/weapon/material) || !result || primitive_tool_family(I.type) != result || !(result in work_tool_head_parts())) return FALSE
	var/obj/item/weapon/material/M = I
	return M.material && M.health > 0 && M.maxhealth > 0

/obj/structure/component_workbench/proc/find_rehaft_tool()
	if (contents.len != 1) return null
	var/obj/item/I = contents[1]
	return rehaftable(I) ? I : null

/obj/structure/component_workbench/proc/take_apart(mob/living/human/H)
	if (busy || !can_use(H)) return null
	var/obj/item/weapon/material/M = find_rehaft_tool()
	if (!M) return null
	var/obj/item/weapon/material/part/P = M.recover_tool_head(src, work_tool_head_parts()[primitive_tool_family(M.type)])
	if (!P)
		to_chat(H, SPAN_WARNING("[M]'s head is too worn to fit a new handle."))
		return null
	qdel(M)
	if (P.loc != src) P.forceMove(src)
	to_chat(H, "You knock the old handle out of [P]. Insert a new handle and assemble.")
	return P
