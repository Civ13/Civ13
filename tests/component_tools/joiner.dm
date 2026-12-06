// Joiner's bench (joiner.dm): furniture from the joinery config, exact costs,
// tools, retargeting keeps the stock, and a bench save keeps its loaded wood.

/proc/joiner_hold(mob/living/human/component_ci/H, obj/item/I)
	I.loc = H
	H.r_hand = I
	return I

/proc/run_joiner_checks(mob/living/human/component_ci/H, turf/T)
	map.civilizations = TRUE
	map.ordinal_age = 2
	H.may_do_after = TRUE
	H.l_hand = null
	H.r_hand = null
	var/obj/structure/component_workbench/joiner/W = new(T)
	W.assembly_time = 1
	var/list/titles = W.joiner_titles()
	component_check(("Hewn table (wooden pegs)" in titles) && ("Pegged wooden stool" in titles) && ("Wooden document drawers" in titles), "joiner recipes from config: [json_encode(titles)]")
	component_check(!("Whittled wooden dowel set" in titles) && !("whittled wooden dowel set" in titles), "joiner lists the dowel set")
	component_check(W.selected_tool in titles, "joiner default recipe")
	component_check(W.select_recipe(H, "Hewn table (wooden pegs)"), "joiner recipe select")
	component_check(!W.select_recipe(H, "Pickaxe"), "joiner took a tool recipe")
	// The picker offers every piece, structures as well as the stool.
	var/list/picker_names = list()
	for (var/list/option in W.recipe_picker_options(H))
		picker_names += option["name"]
	component_check(("Hewn table (wooden pegs)" in picker_names) && ("Hewn bed (wooden pegs)" in picker_names) && ("Pegged wooden stool" in picker_names), "joiner picker: [json_encode(picker_names)]")
	// A preset stack is the same logs.
	var/obj/item/stack/material/wood/twentyfive/preset = new(H)
	component_check(W.is_stock(preset) && W.stock_family(preset) == /obj/item/stack/material/wood, "joiner refused a preset log stack")
	qdel(preset)
	var/obj/item/stack/material/wood/logs = new(H, 10, FALSE)
	component_check(W.insert(joiner_hold(H, logs), H), "joiner log staging")
	var/obj/item/stack/material/wood/more = new(H, 3, FALSE)
	component_check(!W.insert(joiner_hold(H, more), H), "joiner took a second log stack")
	H.r_hand = null
	qdel(more)
	var/obj/item/stack/material/iron/iron = new(H, 5, FALSE)
	component_check(!W.insert(joiner_hold(H, iron), H), "joiner took iron")
	H.r_hand = null
	qdel(iron)
	var/obj/item/stack/wooden_dowels/dowels = new(H, 4)
	component_check(W.insert(joiner_hold(H, dowels), H), "joiner dowel staging")
	H.r_hand = null
	component_check(W.ready("Hewn table (wooden pegs)") && !W.ready("Wooden document drawers"), "joiner readiness")
	// Without tools nothing is made or spent.
	component_check(!W.assemble(H) && logs.amount == 10 && dowels.amount == 4, "joiner built without tools")
	var/obj/item/weapon/chisel/chisel = new(T)
	var/obj/item/weapon/hammer/hammer = new(T)
	// Tools chosen before the wait must be the ones still there after it.
	var/list/spec = W.joiner_spec("Hewn table (wooden pegs)")
	var/list/chosen = W.chosen_tools(H, spec)
	component_check(chosen["chisel"] == chisel && chosen["hammer"] == hammer && W.tools_still_held(H, spec, chosen), "joiner tool choice")
	var/obj/item/weapon/chisel/spare = new(T)
	chisel.loc = locate(3,1,1)
	component_check(!W.tools_still_held(H, spec, chosen), "joiner accepted a swapped-in chisel")
	chisel.loc = T
	qdel(spare)
	var/obj/structure/table/wood/table = W.assemble(H)
	component_check(istype(table) && table.loc == T && logs.amount == 6 && dowels.amount == 3, "joiner table exact costs")
	component_check(!W.assemble(H), "joiner built a second table on the same tile")
	// Retargeting keeps the shared stock loaded.
	component_check(W.select_recipe(H, "Pegged wooden stool") && logs.loc == W && dowels.loc == W, "joiner retarget dropped the stock")
	if (table) qdel(table)
	var/obj/item/weapon/stool/wood/stool = W.assemble(H)
	component_check(istype(stool) && logs.amount == 4 && dowels.amount == 2, "joiner stool exact costs")
	// A stool on the bench upgrades into a chair, and the stool is built in.
	if (stool)
		component_check(W.select_recipe(H, "Wooden chair from a stool") && !W.ready("Wooden chair from a stool"), "joiner chair upgrade ready without a stool")
		component_check(W.insert(joiner_hold(H, stool), H) && stool.loc == W, "joiner stool staging")
		H.r_hand = null
		component_check(W.ready("Wooden chair from a stool"), "joiner chair upgrade readiness")
		var/obj/structure/bed/chair/wood/chair = W.assemble(H)
		component_check(istype(chair) && QDELETED(stool) && logs.amount == 2 && dowels.amount == 1, "joiner chair upgrade exact costs")
		if (chair) qdel(chair)
		var/obj/item/weapon/stool/wood/padded = new(T, "wood", "cloth")
		component_check(!W.is_base(padded), "joiner took a padded stool")
		qdel(padded)
	// Planks feed the drawers.
	component_check(W.select_recipe(H, "Wooden document drawers"), "joiner drawers select")
	var/obj/item/stack/material/woodplank/planks = new(H, 6, FALSE)
	component_check(W.insert(joiner_hold(H, planks), H), "joiner plank staging")
	H.r_hand = null
	component_check(W.ready("Wooden document drawers"), "joiner drawers readiness")
	// Bench save/load keeps the recipe and the stock, and resets runtime state.
	var/savefile/S = new("joiner-roundtrip.sav")
	S["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(S, W, 1)
	map_storage.clear_bookkeeping()
	var/obj/structure/component_workbench/joiner/restored = map_storage.Load_Entry(S, ref, starting_loc = T)
	component_check(restored && restored.selected_tool == "Wooden document drawers" && restored.stored_stock(/obj/item/stack/material/woodplank) && restored.stored_dowels() && !restored.busy, "joiner bench save")
	if (restored)
		restored.selected_tool = "Pickaxe"
		restored.after_load()
		component_check(restored.selected_tool in restored.joiner_titles(), "joiner stale recipe not reset on load")
	component_check(W.retrieve(H) && logs.loc == T && planks.loc == T && (QDELETED(dowels) || dowels.loc == T), "joiner retrieve")
	for (var/obj/O in list(stool, restored, W, logs, planks, dowels, chisel, hammer))
		if (!QDELETED(O)) qdel(O)
	map.civilizations = FALSE
	map.ordinal_age = 0
