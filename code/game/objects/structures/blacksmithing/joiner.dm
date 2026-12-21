// Joiner's bench (Val 2026-12-06): the furniture maker's bench. It lists the
// pegged furniture of config/crafting/furniture_joinery.json, so a furniture
// piece added there (or a hand recipe converted to the bench later) shows up
// here with no code change. Load the wood stock and the wooden dowel sets,
// keep a chisel and a hammer or mallet equipped or at your feet, and the
// piece is built on your tile, a little faster than by hand. The hand recipes
// stay as they were.
//
// The bench keeps only its selected recipe title (text) and the stacks loaded
// into it, so world saves and region travel carry it; the recipe list is read
// from the JSON every time, never stored.

#define JOINER_BASE_TICKS 60
#define JOINER_TICKS_PER_STOCK 10

/// Returns the bench name of a furniture joinery recipe title.
/proc/joiner_bench_label(title)
	var/label = findtext(title, "joinery: ") == 1 ? copytext(title, 10) : title
	return uppertext(copytext(label, 1, 2)) + copytext(label, 2)

/obj/structure/component_workbench/joiner
	name = "joiner's bench"
	desc = "A furniture maker's bench. Select a piece of pegged furniture, load its wood and wooden dowel sets (and, to upgrade a piece such as a stool into a chair, the piece itself), and keep a chisel and a hammer or mallet equipped or at your feet. The finished piece is built where you stand."
	icon_state = "joiner_bench"
	selected_tool = null
	assembly_time = JOINER_BASE_TICKS // plus JOINER_TICKS_PER_STOCK per unit of stock

// Label -> recipe title for every joinery piece that is joined with dowels.
/obj/structure/component_workbench/joiner/proc/joiner_titles()
	. = list()
	// A missing or empty config (isolated builds, the load sweep) lists nothing.
	if (!furniture_joinery_specs)
		var/config_text = fexists("config/crafting/furniture_joinery.json") ? file2text("config/crafting/furniture_joinery.json") : null
		if (!length(config_text))
			return
		furniture_joinery_specs = json_decode(config_text)
	if (!islist(furniture_joinery_specs))
		return
	for (var/title in furniture_joinery_specs)
		var/list/spec = furniture_joinery_specs[title]
		if (findtext(title, "joinery: ") == 1 && islist(spec) && spec["component_type"] && text2path(spec["result_type"]) && text2path(spec["stock_type"]))
			.[joiner_bench_label(title)] = title

/obj/structure/component_workbench/joiner/proc/joiner_spec(choice)
	var/title = joiner_titles()[choice]
	return title ? furniture_joinery_specs[title] : null

/obj/structure/component_workbench/joiner/tool_recipes()
	var/list/titles = joiner_titles()
	. = list()
	for (var/label in titles)
		var/list/spec = furniture_joinery_specs[titles[label]]
		.[label] = list("result" = text2path(spec["result_type"]), "spec" = spec)

// The base picker offers items only; most furniture is a structure.
/obj/structure/component_workbench/joiner/recipe_picker_options(mob/living/human/H)
	var/list/recipes = tool_recipes()
	. = list()
	for (var/recipe_name in recipes)
		var/list/recipe = recipes[recipe_name]
		var/atom/product = recipe["result"]
		if (!ispath(product, /atom))
			continue
		var/list/details = recipe_picker_details(recipe_name, product, recipe)
		var/hint = recipe_manual_hint(H, recipe_name)
		if (hint)
			details += hint
		. += list(picker_option(recipe_name, null, product, details))

/obj/structure/component_workbench/joiner/proc/default_recipe()
	var/list/titles = joiner_titles()
	return titles.len ? titles[1] : null

/obj/structure/component_workbench/joiner/New()
	..()
	if (!selected_tool)
		selected_tool = default_recipe()

/obj/structure/component_workbench/joiner/after_load()
	..()
	// The base resets an unknown recipe to "Pickaxe"; use the first piece instead.
	if (!(selected_tool in joiner_titles())) selected_tool = default_recipe()

/obj/structure/component_workbench/joiner/can_use(mob/living/human/H)
	return !QDELETED(src) && ..() && !QDELETED(H) && anchored && !persistence_save_in_progress && !persistence_active_operation && !persistence_load_recovery_required

// Every piece shares the same wood and dowels, so retargeting keeps them loaded.
/obj/structure/component_workbench/joiner/select_recipe(mob/living/human/H, choice)
	if (busy || !can_use(H) || !(choice in joiner_titles())) return FALSE
	selected_tool = choice
	cancelled = FALSE
	return TRUE

/obj/structure/component_workbench/joiner/proc/stock_name(list/spec)
	return spec["stock_type"] == "/obj/item/stack/material/woodplank" ? "wood planks" : "wood logs"

/obj/structure/component_workbench/joiner/recipe_picker_details(choice, product, list/recipe)
	var/list/spec = recipe["spec"]
	. = list("[spec["stock_cost"]] [stock_name(spec)]", "[spec["component_cost"]] wooden dowel set\s", "Chisel and hammer or mallet")
	if (spec["base_type"])
		. += "1 [base_name(spec)] to build on"

// The finished piece an upgrade builds on, such as the stool under a chair.
/obj/structure/component_workbench/joiner/proc/base_name(list/spec)
	var/obj/base_type = text2path(spec["base_type"])
	return base_type ? "unpadded [initial(base_type.name)]" : "base piece"

// TRUE when I is the base piece of any listed upgrade.
/obj/structure/component_workbench/joiner/proc/is_base(obj/item/I)
	for (var/label in joiner_titles())
		var/list/spec = joiner_spec(label)
		if (furniture_joinery_base_ok(I, spec, null))
			return TRUE
	return FALSE

/obj/structure/component_workbench/joiner/proc/stored_base(list/spec)
	for (var/obj/item/I in contents)
		if (spec ? furniture_joinery_base_ok(I, spec, null) : is_base(I))
			return I

/obj/structure/component_workbench/joiner/recipe_manual_hint(mob/living/human/H, choice)
	var/list/spec = joiner_spec(choice)
	return spec ? crafting_recipe_manual_hint(H, spec["result_type"]) : null

/obj/structure/component_workbench/joiner/proc/recipe_research_allowed(mob/living/human/H, choice)
	var/list/spec = joiner_spec(choice)
	return spec && crafting_recipe_allowed(H, spec["result_type"])

// The stock family of I: logs or planks (preset stacks included), or null.
/obj/structure/component_workbench/joiner/proc/stock_family(obj/item/I)
	if (istype(I, /obj/item/stack/material/woodplank)) return /obj/item/stack/material/woodplank
	if (istype(I, /obj/item/stack/material/wood)) return /obj/item/stack/material/wood
	return null

// Plain wood and sawn planks only, the woods the hand joinery accepts.
/obj/structure/component_workbench/joiner/proc/is_stock(obj/item/I)
	if (!I || QDELETED(I) || !stock_family(I)) return FALSE
	var/obj/item/stack/material/S = I
	var/material/M = S.get_material()
	var/expected = stock_family(S) == /obj/item/stack/material/wood ? /material/wood : /material/wood/soft
	if (!M || M.type != expected || S.amount != round(S.amount) || S.amount <= 0) return FALSE
	if (istype(S, /obj/item/stack/material/wood) && (S:onfire || S:splitting_in_progress)) return FALSE
	return TRUE

/obj/structure/component_workbench/joiner/proc/is_dowels(obj/item/I)
	return I && !QDELETED(I) && I.type == /obj/item/stack/wooden_dowels && I:amount > 0

/obj/structure/component_workbench/joiner/proc/stored_stock(stock_type)
	for (var/obj/item/stack/material/S in contents)
		if (is_stock(S) && (!stock_type || stock_family(S) == stock_type)) return S

/obj/structure/component_workbench/joiner/proc/stored_dowels()
	for (var/obj/item/stack/wooden_dowels/D in contents)
		if (is_dowels(D)) return D

// A working tool of this role equipped by H or lying on H's tile.
/obj/structure/component_workbench/joiner/proc/find_tool(mob/living/human/H, role)
	for (var/slot in (list(slot_l_hand, slot_r_hand) + slot_equipment_priority))
		var/obj/item/I = H.get_equipped_item(slot)
		if (furniture_joinery_equipped(H, I) && furniture_joinery_tool(I, role, null))
			return I
	var/visited = 0
	for (var/obj/item/I in storey_contents(get_turf(H), src))
		if (++visited > 32)
			break
		if (furniture_joinery_available(H, I) && furniture_joinery_tool(I, role, null))
			return I
	return null

// Role -> tool H would use now, for every role the piece needs that H has.
/obj/structure/component_workbench/joiner/proc/chosen_tools(mob/living/human/H, list/spec)
	. = list()
	for (var/role in spec["tools"])
		var/obj/item/I = find_tool(H, role)
		if (I)
			.[role] = I

// TRUE while every tool chosen before the wait is still H's and still fit for its role.
/obj/structure/component_workbench/joiner/proc/tools_still_held(mob/living/human/H, list/spec, list/tools)
	for (var/role in spec["tools"])
		var/obj/item/I = tools[role]
		if (!furniture_joinery_available(H, I) || !furniture_joinery_tool(I, role, null))
			return FALSE
	return TRUE

/obj/structure/component_workbench/joiner/proc/missing_tools(mob/living/human/H, list/spec)
	. = list()
	for (var/role in spec["tools"])
		if (!find_tool(H, role))
			. += role == "hammer" ? "a hammer or mallet" : "a [role]"

/obj/structure/component_workbench/joiner/proc/ready(choice)
	var/list/spec = joiner_spec(choice)
	if (!spec) return FALSE
	var/obj/item/stack/material/S = stored_stock(text2path(spec["stock_type"]))
	var/obj/item/stack/wooden_dowels/D = stored_dowels()
	if (spec["base_type"] && !stored_base(spec)) return FALSE
	return S && D && S.amount >= spec["stock_cost"] && D.amount >= spec["component_cost"]

// Where the piece goes: the joiner's own tile, refused when one already stands there.
/obj/structure/component_workbench/joiner/proc/build_site(mob/living/human/H, list/spec)
	var/turf/T = get_turf(H)
	if (!T || T.density) return null
	if (locate(text2path(spec["result_type"])) in T) return null
	return T

/obj/structure/component_workbench/joiner/insert(obj/item/I, mob/living/human/H)
	if (busy || !can_use(H) || QDELETED(I) || I.loc != H || !H.item_is_in_hands(I)) return FALSE
	if (is_stock(I))
		if (stored_stock(stock_family(I))) return FALSE
	else if (is_dowels(I))
		if (stored_dowels()) return FALSE
	else if (is_base(I))
		if (stored_base(null)) return FALSE
	else
		return FALSE
	// No floor staging: stack Crossed hooks could merge away a loaded stack.
	return H.transfer_held_item_to(I, src) && I.loc == src

/obj/structure/component_workbench/joiner/attackby(obj/item/I, mob/living/human/H)
	if (insert(I, H)) to_chat(H, "You load [I] onto [src].")
	else to_chat(H, "Hold wood logs, wood planks, wooden dowel sets or a piece to upgrade (an unpadded wooden stool) to load them. The bench takes one stack of logs, one of planks, one of dowels and one piece to upgrade.")

// Pays for and builds one piece. No sleeps from validation to output.
/obj/structure/component_workbench/joiner/proc/commit_piece(mob/living/human/H, choice, turf/site, turf/bench_site, datum/epoch, list/tools)
	if (!busy || cancelled || assembler != H || !can_use(H) || loc != bench_site || selected_tool != choice || epoch != persistence_admission_identity || !recipe_research_allowed(H, choice) || !ready(choice)) return null
	var/list/spec = joiner_spec(choice)
	// The same tools as before the wait; a swapped-in replacement does not count.
	if (!tools_still_held(H, spec, tools) || build_site(H, spec) != site) return null
	var/obj/item/stack/material/S = stored_stock(text2path(spec["stock_type"]))
	var/obj/item/stack/wooden_dowels/D = stored_dowels()
	var/obj/item/base = spec["base_type"] ? stored_base(spec) : null
	var/material/M = S.get_material()
	var/material_name = M ? M.name : "wood"
	S.use(spec["stock_cost"])
	D.use(spec["component_cost"])
	// The base piece is built into the result.
	if (base)
		qdel(base)
	var/result_type = text2path(spec["result_type"])
	H.adaptStat("crafting", spec["stock_cost"], result_type)
	// A failed early attempt (subject_prototypes.dm) spends the materials.
	if (trial_craft_ruined(H, "[result_type]")) return null
	note_craft_practice(H, "[result_type]")
	// Material items (the stool) take their wood, as the hand recipe gives them.
	var/atom/O = ispath(result_type, /obj/item) ? new result_type(site, material_name) : new result_type(site)
	if (istype(O, /obj/structure/bed))
		var/obj/structure/bed/bed = O
		bed.note_persistence_bed_placement(H)
	furniture_joints_crafted(H, O) // furniture_joints.dm
	return O

/obj/structure/component_workbench/joiner/assemble(mob/living/human/H)
	if (busy || !can_use(H)) return null
	var/choice = selected_tool
	var/list/spec = joiner_spec(choice)
	if (!spec || !recipe_research_allowed(H, choice) || !ready(choice)) return null
	var/list/missing = missing_tools(H, spec)
	if (missing.len)
		to_chat(H, SPAN_WARNING("You need [english_list(missing)] equipped or at your feet."))
		return null
	var/turf/site = build_site(H, spec)
	if (!site)
		to_chat(H, SPAN_WARNING("There is no room to build that where you stand."))
		return null
	var/list/tools = chosen_tools(H, spec)
	var/turf/bench_site = loc
	var/datum/epoch = persistence_admission_identity
	busy = TRUE
	cancelled = FALSE
	assembler = H
	var/atom/O
	if (do_after(H, reference_build_time(H, spec["result_type"], assembly_time + JOINER_TICKS_PER_STOCK * spec["stock_cost"]), src))
		O = commit_piece(H, choice, site, bench_site, epoch, tools)
	busy = FALSE
	assembler = null
	cancelled = FALSE
	if (O) to_chat(H, "You finish \a [O].")
	return O

/obj/structure/component_workbench/joiner/proc/recipe_status(mob/living/human/H)
	var/list/spec = joiner_spec(selected_tool)
	if (!spec)
		return "This bench has no furniture to make."
	var/obj/item/stack/material/S = stored_stock(text2path(spec["stock_type"]))
	var/obj/item/stack/wooden_dowels/D = stored_dowels()
	var/list/missing = H ? missing_tools(H, spec) : list()
	var/needs = "[spec["stock_cost"]] [stock_name(spec)] and [spec["component_cost"]] wooden dowel set\s"
	var/loaded = "[S ? "[S.amount] [stock_name(spec)]" : "no [stock_name(spec)]"], [D ? "[D.amount] dowel set\s" : "no dowels"]"
	if (spec["base_type"])
		needs += " on 1 [base_name(spec)]"
		loaded += stored_base(spec) ? ", [base_name(spec)]" : ", no [base_name(spec)]"
	var/tools = missing.len ? " Missing [english_list(missing)]." : ""
	return "[selected_tool]: [needs]. Loaded: [loaded].[tools] [ready(selected_tool) ? "Ready" : "Not ready"]. [busy ? "Working" : "Idle"]. Retrieve returns stored items and cancels work."

/obj/structure/component_workbench/joiner/attack_hand(mob/living/human/H)
	if (!can_use(H)) return
	var/list/options = list("Status", "Retrieve / cancel")
	if (!busy) options += "Select recipe"
	if (!busy && ready(selected_tool)) options += "Make furniture"
	var/action = bench_action(H, recipe_status(H), options)
	if (QDELETED(src) || QDELETED(H) || !can_use(H)) return
	switch (action)
		if ("Retrieve / cancel") retrieve(H)
		if ("Status") to_chat(H, recipe_status(H))
		if ("Select recipe") recipe_prompt(H)
		if ("Make furniture") assemble(H)

#undef JOINER_BASE_TICKS
#undef JOINER_TICKS_PER_STOCK
