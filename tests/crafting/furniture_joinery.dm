// Uses real catalog generation, produce_recipe, do_after and consumption.
// Existing handle_ci supplies inert character startup/stats/HUD adapters only.
/world
	maxx = 2

/proc/joinery_ci_outputs(result_path)
	var/count = 0
	for (var/obj/O in locate(2,1,1))
		if (O.type == result_path)
			count++
	return count
/mob/living/human/handle_ci/joinery_ci
	var/joinery_xp = 0

/mob/living/human/handle_ci/joinery_ci/adaptStat(statname, multiplier = 1)
	if (statname == "crafting")
		joinery_xp += multiplier

/datum/joinery_ci_case
	var/mob/living/human/handle_ci/joinery_ci/actor
	var/obj/item/stack/stock
	var/obj/item/stack/wooden_dowels/dowels
	var/obj/item/weapon/chisel/chisel
	var/obj/item/weapon/hammer/hammer
	var/datum/stack_recipe/recipe
	var/before_output
	var/component_cost
	var/obj/item/base

/datum/joinery_ci_case/New(title = "joinery: hewn table (wooden pegs)", delay = 0)
	..()
	actor = new(locate(2,1,1))
	actor.civilization = "recipe_ci"
	var/list/row
	for (var/list/R in craftlist_lists["global"])
		if (R[2] == title)
			row = R
	if (!row)
		throw EXCEPTION("Missing joinery catalog fixture")
	var/stock_path = text2path(row[1] == "/material/wood/" ? "/obj/item/stack/material/wood" : "/obj/item/stack/material/woodplank")
	stock = new stock_path(actor, 20, FALSE)
	actor.r_hand = stock
	recipe = new(title, text2path(row[3]), text2num(row[4]), 1, 1, delay, text2num(row[6]), text2num(row[7]))
	var/list/spec = furniture_joinery_spec(recipe)
	component_cost = spec["component_cost"]
	if (component_cost)
		dowels = new(actor, 10, FALSE)
		actor.l_hand = dowels
		// Legal bare-character setup: paid tools on the floor, no fake belt/back slots.
		chisel = new(locate(2,1,1))
		hammer = new /obj/item/weapon/hammer/tribalhammer(locate(2,1,1))
	else
		var/obj/item/weapon/flint/F = new(actor)
		F.sharp = TRUE
		F.sharpened = TRUE
		actor.l_hand = F
	// Upgrades build on a finished piece lying at the joiner's feet.
	if (spec["base_type"])
		var/base_path = text2path(spec["base_type"])
		base = new base_path(locate(2,1,1), "wood")
	before_output = joinery_ci_outputs(recipe.result_type)

/datum/joinery_ci_case/proc/craft()
	stock.produce_recipe(recipe, 1, actor)

/datum/joinery_ci_case/proc/unchanged()
	return stock.amount == 20 && (!dowels || dowels.amount == 10) && joinery_ci_outputs(recipe.result_type) == before_output

/datum/joinery_ci_case/proc/clean()
	for (var/obj/O in locate(2,1,1))
		if (O.type == recipe.result_type)
			qdel(O)
	qdel(actor)
	// The separate fixture tile belongs only to these cases. Retire dropped
	// inputs/tools too so the bounded ground scan is not testing old clutter.
	for (var/obj/item/I in locate(2,1,1))
		qdel(I)

/proc/joinery_ci_expect(condition, label)
	if (!condition)
		recipe_ci_fail("furniture joinery", label)

// Main-tree era-0 nodes are already granted by a real era-0 baseline, even
// with an incomplete entry. Move only this isolated control beyond baseline;
// callers restore the real node tier after the action. No gameplay gate changes.
/proc/joinery_ci_research_control(mob/living/human/H, node_id, completed)
	var/datum/research_node/N = get_research_node(node_id)
	var/original_tier = N.era_tier
	N.era_tier = map.ordinal_age + 1
	H.civilization = "joinery_research_ci"
	map.faction_baseline_era[H.civilization] = map.ordinal_age
	var/list/entry = map.ensure_node_entry(H.civilization, node_id)
	entry[RNODE_ENTRY_STATUS] = completed ? RNODE_DONE : RNODE_AVAILABLE
	return original_tier

/proc/recipe_ci_furniture_joinery()
	map.ordinal_age = 0
	var/datum/stack_recipe/seed = new("whittled wooden dowel set")
	furniture_joinery_spec(seed)
	// Existing fixture faction has every node done; locked controls use another.
	var/datum/joinery_ci_case/C
	for (var/title in furniture_joinery_specs)
		C = new(title, 4)
		C.craft()
		joinery_ci_expect(C.stock.amount == 20 - C.recipe.req_amount && (!C.dowels || C.dowels.amount == 10 - C.component_cost) && joinery_ci_outputs(C.recipe.result_type) == C.before_output + 1, "paid construction: [title]")
		joinery_ci_expect(C.actor.joinery_xp == C.recipe.req_amount, "paid construction XP: [title]")
		joinery_ci_expect(!C.chisel || (!QDELETED(C.chisel) && !QDELETED(C.hammer)), "assembly tools reused: [title]")
		joinery_ci_expect(!C.base || QDELETED(C.base), "upgrade built its base piece in: [title]")
		C.clean()
	// An upgrade with no base piece at the joiner's feet is refused and spends nothing.
	for (var/title in furniture_joinery_specs)
		var/list/upgrade = furniture_joinery_specs[title]
		if (!upgrade["base_type"])
			continue
		C = new(title, 4)
		qdel(C.base)
		C.base = null
		C.craft()
		joinery_ci_expect(C.unchanged() && C.actor.joinery_xp == 0, "upgrade without its base piece: [title]")
		C.clean()
	// Test every rejection through the production action, including post-wait changes.
	for (var/change in list("missing pegs", "nested chisel", "broken hammer", "locked research", "research revoked", "cancelled", "tool moved", "peg spent", "source spent", "occupied tile", "save crossed"))
		C = new("joinery: hewn table (wooden pegs)", 4)
		var/datum/research_node/controlled_node = null
		var/original_tier = null
		if (change == "missing pegs") C.actor.l_hand = null
		if (change == "nested chisel") C.chisel.loc = C.hammer
		if (change == "broken hammer") C.hammer.health = 0
		if (change in list("locked research", "research revoked"))
			var/node_id = get_recipe_node_req("[C.recipe.result_type]")
			controlled_node = get_research_node(node_id)
			original_tier = joinery_ci_research_control(C.actor, node_id, change == "research revoked")
			joinery_ci_expect(map.is_node_done(C.actor.civilization, node_id) == (change == "research revoked"), "research control begins in the intended state: [change]")
		if (change in list("research revoked", "cancelled", "tool moved", "peg spent", "source spent", "occupied tile", "save crossed"))
			spawn(1)
				switch (change)
					if ("cancelled") C.actor.stat = UNCONSCIOUS
					if ("tool moved") C.chisel.loc = C.hammer
					if ("peg spent") C.dowels.amount = 0
					if ("source spent") C.stock.amount = 0
					if ("occupied tile") new /obj/structure/table/wood(locate(2,1,1))
					if ("save crossed") persistence_admission_identity = new /datum
					if ("research revoked")
						var/list/entry = map.get_node_entry(C.actor.civilization, controlled_node.id)
						entry[RNODE_ENTRY_STATUS] = RNODE_AVAILABLE
		C.craft()
		if (controlled_node)
			controlled_node.era_tier = original_tier
		joinery_ci_expect((change == "source spent" || C.stock.amount == 20) && (change == "peg spent" || C.dowels.amount == 10) && joinery_ci_outputs(C.recipe.result_type) == C.before_output + (change == "occupied tile" ? 1 : 0), "no debit on rejection: [change]")
		joinery_ci_expect(C.actor.joinery_xp == 0, "no unpaid XP on rejection: [change]")
		C.clean()
	// Preset stack subtypes keep their ordinary material contract.
	for (var/title in list("joinery: hewn table (wooden pegs)", "whittled wooden dowel set"))
		C = new(title)
		qdel(C.stock)
		var/stock_path = C.component_cost ? /obj/item/stack/material/wood/twentyfive : /obj/item/stack/material/woodplank/twentyfive
		C.stock = new stock_path(C.actor, 20, FALSE)
		C.actor.r_hand = C.stock
		var/before_amount = C.stock.amount
		C.craft()
		joinery_ci_expect(C.stock.amount == before_amount - C.recipe.req_amount && joinery_ci_outputs(C.recipe.result_type) == C.before_output + 1, "preset stack subtype: [title]")
		C.clean()
	// Exhausted secondary stock clears its real hand; no free replacement appears.
	C = new
	C.dowels.amount = C.component_cost
	C.craft()
	joinery_ci_expect(C.stock.amount == 16 && QDELETED(C.dowels) && !C.actor.l_hand, "last dowel set consumed and hand cleared")
	C.clean()
	// Two waits sharing one last component can create only one result.
	C = new("joinery: hewn table (wooden pegs)", 4)
	C.dowels.amount = 1
	spawn(0) C.craft()
	spawn(0) C.craft()
	sleep(6)
	joinery_ci_expect(C.stock.amount == 16 && joinery_ci_outputs(C.recipe.result_type) == C.before_output + 1, "competing waits cannot spend one peg set twice")
	C.clean()
	// Existing stool constructor chooses wood, and disassembly returns only one
	// log, never metal or paid pegs. Native execution remains a separate check.
	C = new("joinery: pegged wooden stool")
	C.craft()
	var/obj/item/weapon/stool/wood/stool = locate() in locate(2,1,1)
	joinery_ci_expect(stool && stool.material && stool.material.name == "wood", "stool has actual wood material")
	if (stool)
		stool.dismantle()
	var/logs = 0
	var/metal = 0
	for (var/obj/item/stack/material/S in locate(2,1,1))
		if (istype(S, /obj/item/stack/material/wood)) logs += S.amount
		if (istype(S, /obj/item/stack/material/iron) || istype(S, /obj/item/stack/material/steel)) metal += S.amount
	joinery_ci_expect(logs == 1 && metal == 0, "stool refund is one paid wood log without metal")
	C.clean()
	recipe_ci_furniture_joints()
	recipe_ci_wooden_shelf()
	recipe_ci_wooden_refunds()
	recipe_ci_cloth_bedroll()
	recipe_ci_rope_hammock()
	recipe_ci_document_drawers()
	recipe_ci_sofa_materials()
	recipe_ci_canopy()
	recipe_ci_modular_furniture()

/proc/shelf_ci_clear()
	for (var/obj/O in locate(2,1,1))
		qdel(O)

/proc/shelf_ci_count(path)
	var/count = 0
	for (var/obj/O in locate(2,1,1))
		if (istype(O, path))
			count += istype(O, /obj/item/stack) ? O:amount : 1
	return count

/proc/recipe_ci_wooden_shelf()
	map.ordinal_age = 2
	var/mob/living/human/handle_ci/H = new(locate(2,1,1))
	H.civilization = "recipe_ci"
	var/datum/stack_recipe/R = recipe_ci_food_recipe(/material/wood/soft, /obj/structure/table/rack/shelf/wooden, H.civilization)
	joinery_ci_expect(R && R.req_amount == 6, "wooden shelf catalog offers six-plank route at Fine Furniture")
	if (!R)
		qdel(H)
		return
	// Normal production constructor/debit, with only build delay bounded to zero.
	R.time = 0
	var/obj/item/stack/material/woodplank/stock = new(H, 10, FALSE)
	H.r_hand = stock
	stock.produce_recipe(R, 1, H)
	var/obj/structure/table/rack/shelf/wooden/S = locate() in locate(2,1,1)
	joinery_ci_expect(S && stock.amount == 4, "wooden shelf constructor pays six planks")
	if (S)
		joinery_ci_expect(S.frame == /obj/structure/table_frame/wood && S.framestack == /obj/item/stack/material/woodplank && S.buildstack == /obj/item/stack/material/woodplank, "wooden shelf has only wood construction fields")
		S.table_destroy(3, H) // Existing complete deconstruction path.
		joinery_ci_expect(shelf_ci_count(/obj/item/stack/material/woodplank) == 3 && !shelf_ci_count(/obj/item/stack/material/iron) && !shelf_ci_count(/obj/item/stack/rods), "deconstruction yields three planks and no metal")
	shelf_ci_clear()
	S = new(locate(2,1,1))
	S.table_destroy(1, H) // Existing destruction path.
	joinery_ci_expect(shelf_ci_count(/obj/item/stack/material/woodplank) == 3, "destruction yields three wood units below six paid inputs")
	shelf_ci_clear()
	S = new(locate(2,1,1))
	S.break_to_parts()
	joinery_ci_expect(shelf_ci_count(/obj/item/stack/material/woodplank) == 1 && !shelf_ci_count(/obj/item/stack/material/iron), "broken parts return one plank without iron")
	shelf_ci_clear()
	S = new(locate(2,1,1))
	S.table_destroy(2, H) // Existing top/frame disassembly path.
	var/obj/structure/table_frame/wood/F = locate() in locate(2,1,1)
	joinery_ci_expect(F && shelf_ci_count(/obj/item/stack/material/woodplank) == 1 && !shelf_ci_count(/obj/item/stack/rods), "disassembly keeps a wooden frame and one plank")
	if (F)
		var/obj/item/weapon/wrench/W = new(H)
		H.l_hand = W
		F.attackby(W, H)
		joinery_ci_expect(shelf_ci_count(/obj/item/stack/material/wood) == 2 && !shelf_ci_count(/obj/item/stack/rods) && !shelf_ci_count(/obj/item/stack/material/iron), "wood frame completes as two logs without metal")
	shelf_ci_clear()
	S = new(locate(2,1,1))
	var/list/cancelled = list(FALSE)
	spawn(1)
		if (!QDELETED(H))
			H.stat = UNCONSCIOUS
			cancelled[1] = TRUE
	S.table_destroy(2, H)
	joinery_ci_expect(cancelled[1] && !QDELETED(S) && !shelf_ci_count(/obj/structure/table_frame) && !shelf_ci_count(/obj/item/stack), "cancelled shelf disassembly creates no refund")
	qdel(stock)
	qdel(H)
	shelf_ci_clear()
	map.ordinal_age = 0

/proc/recipe_ci_wooden_refunds()
	var/mob/living/human/handle_ci/H = new(locate(2,1,1))
	for (var/path in list(/obj/structure/table/fancy, /obj/structure/table/rack/coatrack))
		var/top = path == /obj/structure/table/fancy ? 1 : 0
		for (var/mode in list(1, 3))
			var/obj/structure/table/T = new path(locate(2,1,1))
			T.table_destroy(mode, H)
			joinery_ci_expect(shelf_ci_count(/obj/item/stack/material/woodplank) == 2 + top && !shelf_ci_count(/obj/item/stack/material/iron) && !shelf_ci_count(/obj/item/stack/rods), "wood furniture deconstruction/destruction: [path]")
			shelf_ci_clear()
		var/obj/structure/table/T = new path(locate(2,1,1))
		T.table_destroy(2, H)
		var/obj/structure/table_frame/wood/F = locate() in locate(2,1,1)
		joinery_ci_expect(F && shelf_ci_count(/obj/item/stack/material/woodplank) == top, "wood furniture frame without invented tabletop: [path]")
		if (F)
			var/obj/item/weapon/wrench/W = new(H)
			H.l_hand = W
			F.attackby(W, H)
			joinery_ci_expect(shelf_ci_count(/obj/item/stack/material/wood) == 2 && !shelf_ci_count(/obj/item/stack/rods), "wood furniture frame loses stock on recovery: [path]")
			qdel(W)
		shelf_ci_clear()
	qdel(H)

// Real modular placement/payment and persistence, with interruption injected
// at the work-wait boundary. The client preview is not part of this fixture.
/obj/item/furniture_project/joinery_ci
	var/cancel_wait = FALSE

/obj/item/furniture_project/joinery_ci/wait_for_furniture(mob/living/human/H, delay)
	return !cancel_wait

/proc/recipe_ci_modular_furniture()
	var/turf/site = locate(2,1,1)
	var/mob/living/human/handle_ci/joinery_ci/H = new(site)
	H.civilization = "recipe_ci"
	var/obj/item/furniture_project/joinery_ci/P = new(H)
	var/obj/item/stack/material/cloth/C = new(H, 2, FALSE)
	H.l_hand = P
	H.r_hand = C
	var/datum/save_epoch = persistence_admission_identity
	var/obj/item/stack/material/woolcloth/W = new(H, 2, FALSE)
	var/A = furniture_upholstery_record("cloth", "#7890a8")
	var/B = furniture_upholstery_record("woolcloth", "#74805a")
	joinery_ci_expect(P.fit_project_upholstery(C, site, 1, A) && P.fit_project_upholstery(W, site, 2, B) && C.amount == 1 && W.amount == 1, "modular project pays one matching sheet per slot")
	joinery_ci_expect(!P.fit_project_upholstery(C, site, 2, B) && C.amount == 1 && P.design_part_b == B, "wrong material never consumes or changes the slot")
	P.design_shape = "Chair"
	P.design_finish = "Dark"
	P.cancel_wait = TRUE
	joinery_ci_expect(!P.cut_parts(H, site, save_epoch) && !P.cut, "cancelled cut leaves project editable")
	P.cancel_wait = FALSE
	joinery_ci_expect(P.cut_parts(H, site, save_epoch) && P.cut, "cut locks the chair design")
	P.cancel_wait = TRUE
	joinery_ci_expect(!P.assemble(H, site, save_epoch) && H.l_hand == P && P.design_part_a == A && P.design_part_b == B, "cancelled assembly retains paid parts")
	P.cancel_wait = FALSE
	var/obj/structure/bed/chair/modular/chair = P.assemble(H, site, save_epoch)
	joinery_ci_expect(istype(chair) && chair.loc == site && chair.material.name == "wood" && chair.furniture_finish == "Dark" && chair.furniture_upholstery_a == A && chair.furniture_upholstery_b == B && !H.l_hand && QDELETED(P), "finished chair preserves materials, colours and hand cleanup")
	if (chair)
		var/savefile/F = new("modular-furniture.sav")
		F["/format_version"] << 2
		map_storage.clear_bookkeeping()
		map_storage.saving_z = 1
		var/ref = map_storage.BuildVarDirectory(F, chair, 1)
		map_storage.clear_bookkeeping()
		var/obj/structure/bed/chair/modular/restored = map_storage.Load_Entry(F, ref, starting_loc = site)
		if (restored)
			restored.after_load()
		joinery_ci_expect(istype(restored) && restored.furniture_finish == "Dark" && restored.furniture_upholstery_a == A && restored.furniture_upholstery_b == B, "chair disk entry retains both finishes")
		qdel(restored)
		var/obj/item/stack/material/leather/L = new(H, 2, FALSE)
		var/leather = furniture_upholstery_record("leather", "#7890a8")
		joinery_ci_expect(isnull(furniture_upholstery_dye(leather)) && !chair.commit_modular_upholstery(L, site, 1, null, "leather", leather) && L.amount == 2, "stale refit cannot debit leather")
		joinery_ci_expect(chair.commit_modular_upholstery(L, site, 1, A, "leather", leather) && L.amount == 1 && chair.furniture_upholstery_a == leather && chair.furniture_upholstery_b == B && (locate(/obj/item/stack/material/cloth) in site), "refit seat debits leather and returns only its old cloth")
		var/obj/item/weapon/wirecutters/cutters = new(H)
		joinery_ci_expect(chair.commit_modular_upholstery(cutters, site, 2, B, null, null) && !chair.furniture_upholstery_b && chair.furniture_upholstery_a == leather && (locate(/obj/item/stack/material/woolcloth) in site), "cutters recover only the back's wool")
		chair.strip_modular_upholstery()
		joinery_ci_expect(!chair.furniture_upholstery_a && !chair.furniture_upholstery_b && (locate(/obj/item/stack/material/leather) in site), "dismantling recovers the fitted leather once")
		qdel(cutters)
		qdel(L)
		qdel(chair)
	var/obj/item/furniture_project/joinery_ci/bed_project = new(H)
	H.l_hand = bed_project
	bed_project.design_shape = "Bed"
	bed_project.design_finish = "Honey"
	var/obj/structure/bed/wood/occupied = new(site)
	joinery_ci_expect(bed_project.cut_parts(H, site, save_epoch) && !bed_project.assemble(H, site, save_epoch) && H.l_hand == bed_project, "occupied tile retains cut project")
	qdel(occupied)
	var/obj/structure/bed/wood/modular/bed = bed_project.assemble(H, site, save_epoch)
	joinery_ci_expect(istype(bed) && bed.furniture_finish == "Honey" && !bed.padding_material && !H.l_hand, "bare bed comes from the same project without cloth")
	qdel(bed)
	var/obj/item/furniture_project/joinery_ci/bed_parts = new(H)
	H.l_hand = bed_parts
	bed_parts.design_shape = "Bed"
	joinery_ci_expect(bed_parts.fit_project_upholstery(W, site, 1, B) && bed_parts.fit_project_upholstery(C, site, 2, A) && bed_parts.cut_parts(H, site, save_epoch), "both mattress and cover are paid before cutting")
	var/obj/structure/bed/wood/modular/finished_bed = bed_parts.assemble(H, site, save_epoch)
	joinery_ci_expect(istype(finished_bed) && finished_bed.furniture_upholstery_a == B && finished_bed.furniture_upholstery_b == A, "mattress and cover are preserved independently")
	qdel(finished_bed)
	var/obj/item/furniture_project/joinery_ci/stool_project = new(H)
	H.l_hand = stool_project
	stool_project.design_shape = "Stool"
	stool_project.design_finish = "Honey"
	var/obj/item/stack/material/leather/seat_stock = new(H, 2, FALSE)
	var/seat_record = furniture_upholstery_record("leather")
	joinery_ci_expect(!stool_project.fit_project_upholstery(seat_stock, site, 2, seat_record) && seat_stock.amount == 2, "stool rejects a second slot without charging")
	joinery_ci_expect(stool_project.fit_project_upholstery(seat_stock, site, 1, seat_record) && seat_stock.amount == 1 && stool_project.cut_parts(H, site, save_epoch), "stool pays for its single seat")
	var/obj/item/weapon/stool/wood/modular/stool = stool_project.assemble(H, site, save_epoch)
	joinery_ci_expect(istype(stool) && stool.loc == site && stool.furniture_finish == "Honey" && stool.furniture_upholstery_a == seat_record, "assembled stool remains a portable item with its paid seat")
	if (stool)
		var/obj/item/weapon/wirecutters/seat_cutters = new(H)
		joinery_ci_expect(stool.commit_modular_seat(seat_cutters, site, seat_record, null, null) && !stool.furniture_upholstery_a && !stool.commit_modular_seat(seat_cutters, site, seat_record, null, null), "stool seat is recoverable only once")
		joinery_ci_expect(stool.commit_modular_seat(seat_stock, site, null, "leather", seat_record), "stool accepts a replacement seat from an exact sheet")
		stool.dismantle()
		joinery_ci_expect(QDELETED(stool), "modular stool retains ordinary dismantling")
		qdel(seat_cutters)
	qdel(seat_stock)
	qdel(C)
	qdel(W)
	for (var/obj/item/stack/material/S in site)
		qdel(S)
	qdel(H)

// Pegged furniture wears at its joints (furniture_joints.dm): the last-added
// part gives way and the rest stays; a dowel set re-pegs it.
/proc/recipe_ci_furniture_joints()
	var/datum/joinery_ci_case/C = new("joinery: wooden chair from a stool")
	C.craft()
	var/obj/structure/bed/chair/wood/chair = locate() in locate(2,1,1)
	joinery_ci_expect(chair && furniture_has_joints(chair) && isnull(chair.joint_condition) && isnum(chair.joint_life), "crafted chair has sound joints and the joiner's peg life")
	if (chair)
		furniture_joint_wear(chair, 0.5)
		joinery_ci_expect(chair.joint_condition > 0 && chair.joint_condition < 1, "sitting and blasts wear the joints")
		chair.joint_condition = 0
		joinery_ci_expect(furniture_joint_buckle_refusal(chair, C.actor) && QDELETED(chair), "worn-out chair gives way")
		joinery_ci_expect(locate(/obj/item/weapon/stool/wood) in locate(2,1,1), "the chair's back breaks away and leaves its stool")
	C.clean()
	C = new("joinery: hewn table (wooden pegs)")
	C.craft()
	var/obj/structure/table/wood/table = locate() in locate(2,1,1)
	joinery_ci_expect(table && furniture_has_joints(table), "pegged table has joints")
	if (table)
		furniture_climbed(table)
		joinery_ci_expect(table.joint_condition < 1, "climbing wears a table's joints")
		table.joint_condition = 0
		joinery_ci_expect(furniture_joint_climb_refusal(table, null) && QDELETED(table), "worn-out table sheds its top")
		joinery_ci_expect(locate(/obj/structure/table_frame/wood) in locate(2,1,1), "the table frame stays")
	for (var/obj/structure/table_frame/F in locate(2,1,1))
		qdel(F)
	C.clean()
	C = new("joinery: hewn bed (wooden pegs)")
	C.craft()
	var/obj/structure/bed/wood/bed = locate() in locate(2,1,1)
	joinery_ci_expect(bed && furniture_has_joints(bed), "pegged bed has joints")
	if (bed)
		bed.joint_condition = 0
		joinery_ci_expect(furniture_joint_buckle_refusal(bed, C.actor) && !QDELETED(bed), "a loose bed refuses a sleeper but stays whole")
		var/dowels_before = C.dowels.amount
		joinery_ci_expect(furniture_repeg(C.dowels, bed, C.actor) && isnull(bed.joint_condition) && C.dowels.amount == dowels_before - 1, "one dowel set re-pegs the bed")
		joinery_ci_expect(!furniture_joint_buckle_refusal(bed, C.actor), "a re-pegged bed takes a sleeper")
	C.clean()
	var/obj/structure/bed/chair/wood/wings/W = new(locate(2,1,1))
	joinery_ci_expect(!furniture_has_joints(W), "furniture with no pegged recipe is untracked")
	qdel(W)
