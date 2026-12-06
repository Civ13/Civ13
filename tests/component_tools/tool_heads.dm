// More work-tool heads, stone heads and rehafting at the tool assembly
// workbench (tool_heads.dm). Each fitted tool must come out of a world save
// and region travel as it went in (the gunsmith bug in #8256 lost a list).

/proc/tool_head_travelled(obj/item/I, turf/T)
	var/kind = region_travel_generic_kind(I)
	if (!kind)
		return null
	return region_travel_make_generic(kind, T)

/proc/tool_head_saved(obj/item/I, turf/T, label)
	var/savefile/S = new("tool-head-[label].sav")
	S["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(S, I, 0)
	map_storage.clear_bookkeeping()
	return ref > 0 ? map_storage.Load_Entry(S, ref, starting_loc = T) : null

// Numbers and text a fitted tool must keep through saves and travel.
/proc/tool_head_state(obj/item/I)
	var/list/state = list("type" = "[I.type]", "name" = I.name, "health" = I.health, "maxhealth" = I.maxhealth, "tool_material" = I.tool_material)
	if ("usespeed" in I.vars)
		state["usespeed"] = I.vars["usespeed"]
	if (istype(I, /obj/item/weapon/material))
		var/obj/item/weapon/material/M = I
		state["material"] = M.material ? M.material.name : null
		state["head"] = M.tool_head_material
		state["handle"] = M.tool_handle_material
		state["head_quality"] = M.tool_head_quality
		state["handle_quality"] = M.tool_handle_quality
		state["quality"] = M.crafting_quality
		state["force"] = M.force
	return state

/proc/tool_head_same(list/a, list/b)
	if (!a || !b || a.len != b.len)
		return FALSE
	for (var/key in a)
		var/x = a[key]
		var/y = b[key]
		if (isnum(x) && isnum(y))
			if (abs(x - y) > 0.0001)
				return FALSE
		else if (x != y)
			return FALSE
	return TRUE

/proc/run_tool_head_checks(mob/living/human/component_ci/H, turf/T)
	H.may_do_after = TRUE
	H.l_hand = null
	H.r_hand = null
	var/list/heads = list(
		/obj/item/weapon/material/part/hoe = "iron",
		/obj/item/weapon/material/part/sickle = "bronze",
		/obj/item/weapon/material/part/scythe = "steel",
		/obj/item/weapon/material/part/mattock = "bronze",
		/obj/item/weapon/material/part/pitchfork = "iron",
		/obj/item/weapon/material/part/hammer = "bronze")
	for (var/head_type in heads)
		var/metal = heads[head_type]
		var/obj/item/weapon/material/part/A = new head_type(T, metal)
		component_check(A.is_work_tool_head(), "[head_type] is not a work-tool head")
		component_check(work_tool_head_parts()[A.result] == head_type, "[head_type] not the head of its tool")
		var/obj/item/weapon/material/handle/B = component_handle(H, "woodplank")
		var/obj/item/M = A.assemble_work_tool(B, H)
		component_check(M && M.type == A.result, "[head_type] made the wrong tool")
		if (!M)
			continue
		component_check(!A.loc && !B.loc, "[head_type] ingredients not consumed")
		if (istype(M, /obj/item/weapon/material))
			var/obj/item/weapon/material/W = M
			component_check(W.material.name == metal && W.tool_head_material == metal && W.tool_handle_material == "woodplank", "[head_type] provenance missing")
		else
			component_check(M.tool_material == metal, "[head_type] plain tool not in [metal]: [M.tool_material]")
		var/list/before = tool_head_state(M)
		var/obj/item/arrived = tool_head_travelled(M, locate(2,1,1))
		component_check(arrived && tool_head_same(before, tool_head_state(arrived)), "[head_type] changed in region travel: [json_encode(before)] -> [arrived ? json_encode(tool_head_state(arrived)) : "nothing"]")
		qdel(arrived)
		var/obj/item/loaded = tool_head_saved(M, T, "[A.result_name]")
		component_check(loaded && loaded != M && tool_head_same(before, tool_head_state(loaded)), "[head_type] changed in a world save")
		qdel(loaded)
		qdel(M)
	// A mattock's handle scales the mattock's own speeds, not a shovel's.
	var/obj/item/weapon/material/part/mattock/MH = new(T, "steel")
	var/obj/item/weapon/material/shovel/mattock/mattock = MH.assemble_work_tool(component_handle(H, "wood"), H)
	component_check(mattock && abs(mattock.usespeed - 2.5) < 0.001, "mattock handle used shovel speeds")
	qdel(mattock)
	// Stone heads for the Stone Age: lashed on with a binding (Val 2026-12-06).
	for (var/stone_head in list(/obj/item/weapon/material/part/axehead/hatchet, /obj/item/weapon/material/part/pickaxe, /obj/item/weapon/material/part/hoe, /obj/item/weapon/material/part/hammer))
		component_check(!tool_head_refusal(stone_head, "stone"), "stone [stone_head] refused")
		var/obj/item/weapon/material/part/S = new stone_head(T, "stone")
		var/obj/item/weapon/material/handle/unbound = component_handle(H)
		component_check(!S.assemble_work_tool(unbound, H) && S.loc && unbound.loc == H, "stone [stone_head] fitted without a binding")
		qdel(unbound)
		var/obj/item/stack/material/rope/cord = new(H, 2, FALSE)
		var/obj/item/stone_tool = S.assemble_work_tool(component_handle(H), H)
		component_check(stone_tool && tool_material_name(stone_tool) == "stone" && cord.amount == 1, "stone [stone_head] made no stone tool or kept its binding")
		component_check(stone_tool && stone_tool.type == primitive_tool_type(S.result, "stone"), "stone [stone_head] made [stone_tool ? stone_tool.type : "nothing"]")
		qdel(stone_tool)
		qdel(cord)
	component_check(primitive_tool_type(/obj/item/weapon/material/pickaxe, "stone") == /obj/item/weapon/material/pickaxe/stone && primitive_tool_type(/obj/item/weapon/material/hatchet, "sandstone") == /obj/item/weapon/material/hatchet/tribal, "stone heads make the stone-age tools")
	// Bone heads make the bone tools; sinew lashes them as well as rope.
	for (var/bone_head in list(/obj/item/weapon/material/part/pickaxe, /obj/item/weapon/material/part/shovel, /obj/item/weapon/material/part/axehead/hatchet))
		var/obj/item/weapon/material/part/BH = new bone_head(T, "bone")
		var/obj/item/stack/sinew/tendon = new(H, 1, FALSE)
		var/obj/item/bone_tool = BH.assemble_work_tool(component_handle(H), H)
		component_check(bone_tool && bone_tool.type == primitive_tool_type(BH.result, "bone") && bone_tool.type != BH.result && QDELETED(tendon), "bone [bone_head] made [bone_tool ? bone_tool.type : "nothing"]")
		qdel(bone_tool)
	// Crude grass twine holds a head loosely: half the durability.
	var/obj/item/weapon/material/part/pickaxe/strong_head = new(T, "stone")
	var/obj/item/stack/material/rope/strong_cord = new(H, 1, FALSE)
	var/obj/item/weapon/material/pickaxe/strong = strong_head.assemble_work_tool(component_handle(H), H)
	var/obj/item/weapon/material/part/pickaxe/weak_head = new(T, "stone")
	var/obj/item/stack/crude_twine/twine = new(H, 1, FALSE)
	var/obj/item/weapon/material/pickaxe/weak = weak_head.assemble_work_tool(component_handle(H), H)
	component_check(strong && weak && QDELETED(strong_cord) && QDELETED(twine) && weak.maxhealth == max(1, round(strong.maxhealth * 0.5)), "twine binding did not halve durability", strong && weak ? list("rope"=strong.maxhealth,"twine"=weak.maxhealth) : null)
	qdel(strong)
	qdel(weak)
	// A metal head needs no binding.
	var/obj/item/weapon/material/part/pickaxe/metal_head = new(T, "iron")
	var/obj/item/metal_tool = metal_head.assemble_work_tool(component_handle(H), H)
	component_check(metal_tool && metal_tool.type == /obj/item/weapon/material/pickaxe, "iron head needed a binding")
	qdel(metal_tool)
	component_check(recipe_needs_crafting_handle("stone hatchet") && !recipe_needs_crafting_handle("stone hatchet head") && !recipe_needs_crafting_handle("stone pickaxe head") && !recipe_needs_crafting_handle("bone shovel head") && !recipe_needs_crafting_handle("stone adze blade"), "stone heads must not need a handle")
	// A plain tool refuses a metal that cannot do its job; the head is kept.
	for (var/metal in list("gold", "lead", "tin"))
		if (!tool_head_refusal(/obj/item/weapon/material/part/hoe, metal))
			continue
		var/obj/item/weapon/material/part/hoe/soft = new(T, metal)
		var/obj/item/weapon/material/handle/keep = component_handle(H)
		component_check(!soft.assemble_work_tool(keep, H) && soft.loc && keep.loc == H, "[metal] hoe head consumed")
		qdel(soft)
		qdel(keep)
	component_check(!tool_head_refusal(/obj/item/weapon/material/part/mattock, "gold"), "material tool head refused a metal")
	// The tool assembly workbench makes all ten tools. The adze blade is
	// stone and is lashed on with the assembler's binding.
	var/obj/structure/component_workbench/W = new(T)
	W.assembly_time = 1
	component_check(W.tool_recipes().len == 10, "tool bench recipes: [W.tool_recipes().len]")
	for (var/choice in W.tool_recipes())
		component_check(W.select_recipe(H, choice), "bench refused recipe [choice]")
		var/head_type = work_tool_head_parts()[W.tool_recipes()[choice]]
		var/head_material = choice == "Adze" ? "stone" : "iron"
		var/obj/item/weapon/material/part/P = new head_type(H, head_material)
		H.r_hand = P
		var/obj/item/weapon/material/handle/B = component_handle(H)
		component_check(W.insert(P, H) && W.insert(B, H), "bench staging [choice]")
		var/obj/item/stack/material/rope/bench_cord = null
		if (choice == "Adze")
			component_check(!W.assemble(H) && P.loc == W && B.loc == W, "bench lashed an adze without a binding")
			bench_cord = new(H, 1, FALSE)
		var/obj/item/M = W.assemble(H)
		component_check(M && M.type == W.tool_recipes()[choice] && M.loc == W && (!bench_cord || QDELETED(bench_cord)), "bench assembly [choice]")
		W.retrieve(H)
		qdel(M)
	// Rehafting: a worn, high-quality steel pickaxe gets a reinforced handle.
	W.select_recipe(H, "Pickaxe")
	var/obj/item/weapon/material/part/pickaxe/PH = new(T, "steel")
	PH.crafting_quality = 1.8
	var/obj/item/weapon/material/pickaxe/old = PH.assemble_work_tool(component_handle(H), H)
	old.health = old.maxhealth * 0.5
	old.forceMove(H)
	H.r_hand = old
	component_check(W.insert(old, H) && W.find_rehaft_tool() == old, "rehaft staging")
	var/obj/item/weapon/material/part/pickaxe/recovered = W.take_apart(H)
	component_check(recovered && QDELETED(old) && recovered.loc == W && W.contents.len == 1, "rehaft take apart")
	if (recovered)
		component_check(recovered.material.name == "steel" && recovered.crafting_quality == 1.8 && abs(recovered.health / recovered.maxhealth - 0.5) < 0.01, "rehaft lost head metal, quality or wear")
		var/obj/item/weapon/material/handle/iron_handle = component_handle(H, "iron")
		component_check(W.insert(iron_handle, H), "rehaft handle staging")
		var/obj/item/weapon/material/pickaxe/rehafted = W.assemble(H)
		component_check(rehafted && rehafted.tool_handle_material == "iron" && rehafted.tool_head_quality == 1.8 && abs(rehafted.health / rehafted.maxhealth - 0.5) < 0.01, "rehafted pickaxe wrong")
		W.retrieve(H)
		qdel(rehafted)
	// A hatchet keeps its head's own wear and stock grade.
	W.select_recipe(H, "Hatchet")
	var/obj/item/weapon/material/part/axehead/hatchet/AH = new(T, "iron")
	AH.hatchet_stock_grade = 1.1
	var/obj/item/weapon/material/hatchet/hatchet = AH.assemble_work_tool(component_handle(H), H)
	hatchet.forceMove(H)
	H.r_hand = hatchet
	component_check(W.insert(hatchet, H), "hatchet rehaft staging")
	var/obj/item/weapon/material/part/axehead/hatchet/hatchet_head = W.take_apart(H)
	component_check(hatchet_head && hatchet_head.hatchet_stock_grade == 1.1 && hatchet_head.health > 0, "hatchet rehaft lost its head")
	W.retrieve(H)
	qdel(hatchet_head)
	// Plain tools and variants are not taken apart.
	W.select_recipe(H, "Hoe")
	var/obj/item/weapon/plough/hoe/hoe = new(H, "iron")
	H.r_hand = hoe
	component_check(!W.rehaftable(hoe) && !W.insert(hoe, H), "hoe accepted for rehafting")
	W.select_recipe(H, "Pickaxe")
	var/obj/item/weapon/material/pickaxe/jackhammer/variant = new(H)
	H.r_hand = variant
	component_check(!W.rehaftable(variant), "jackhammer variant accepted for rehafting")
	qdel(hoe)
	qdel(variant)
	// A stone-age variant is rehafted into its own head.
	var/obj/item/weapon/material/pickaxe/stone/stone_pick = new(H)
	H.r_hand = stone_pick
	component_check(W.rehaftable(stone_pick) && W.insert(stone_pick, H), "stone pickaxe refused for rehafting")
	var/obj/item/weapon/material/part/pickaxe/stone_pick_head = W.take_apart(H)
	component_check(stone_pick_head && stone_pick_head.material.name == "stone" && QDELETED(stone_pick), "stone pickaxe rehaft lost its head")
	W.retrieve(H)
	qdel(stone_pick_head)
	qdel(W)
