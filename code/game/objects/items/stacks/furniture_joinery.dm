// Explicit recipe namespace: missing configuration fails closed. Existing recipes
// retain their behavior. JSON is shared with the Atlas/Help projector.
var/global/list/furniture_joinery_specs

// The dowel recipe has a plain player-facing label; its output still
// identifies the guarded joinery route even if its configuration is missing.
/// Returns TRUE when R is a furniture joinery recipe.
/proc/is_furniture_joinery_recipe(datum/stack_recipe/R)
	return R && (R.result_type == /obj/item/stack/wooden_dowels || findtext(R.title, "joinery: ") == 1)

/// Returns the configured joinery specification for recipe R, or null.
/proc/furniture_joinery_spec(datum/stack_recipe/R)
	if (!is_furniture_joinery_recipe(R))
		return null
	if (!furniture_joinery_specs)
		furniture_joinery_specs = json_decode(file2text("config/crafting/furniture_joinery.json"))
	return furniture_joinery_specs ? furniture_joinery_specs[R.title] : null

/obj/item/stack/wooden_dowels
	name = "wooden dowel sets"
	singular_name = "wooden dowel set"
	desc = "Whittled wooden pegs for furniture joints, a frame's worth to a set. Hold the sets with the wood stock and keep a chisel and hammer or mallet equipped or at your feet."
	icon = 'icons/obj/stone_age_traps.dmi'
	icon_state = "weir_stakes"
	max_amount = 50
	w_class = ITEM_SIZE_SMALL
	flammable = TRUE
	value = 0

// Real hands/equipment only. Never search closed or nested storage.
/// Returns TRUE when I is equipped by H and still in working order.
/proc/furniture_joinery_equipped(mob/living/human/H, obj/item/I)
	return !QDELETED(H) && !QDELETED(I) && I.loc == H && H.get_inventory_slot(I) && (isnull(I.health) || I.health > 0)

/// Returns TRUE when I is equipped by H or lies on H's tile and is usable for joinery.
/proc/furniture_joinery_available(mob/living/human/H, obj/item/I)
	return furniture_joinery_equipped(H, I) || (!QDELETED(H) && !QDELETED(I) && isturf(I.loc) && I.loc == get_turf(H))

// Sawn planks (/material/wood/soft) keep hardness 90 for walls and doors, more
// than any everyday blade, so no flint, bronze or iron knife could whittle
// dowels. A blade is judged against the wood the plank was sawn from instead.
/// Returns the material used to pick carving tools for stock, treating softwood as plain wood.
/proc/furniture_joinery_carving_material(material/stock)
	if (istype(stock, /material/wood/soft))
		var/material/wood = get_material_by_name("wood")
		if (wood)
			return wood
	return stock

// Upgrades build on a finished piece (a stool becomes a chair): spec
// "base_type" names it. Only the plain piece, unpadded and not mid-work.
/// Returns TRUE when B is a usable base piece for spec, lying on site (or anywhere when site is null).
/proc/furniture_joinery_base_ok(obj/item/B, list/spec, turf/site)
	if (!spec || !spec["base_type"] || QDELETED(B) || B.woodwork_owner || B.type != text2path(spec["base_type"]))
		return FALSE
	if (site && B.loc != site)
		return FALSE
	if (istype(B, /obj/item/weapon/stool))
		var/obj/item/weapon/stool/S = B
		if (S.padding_material)
			return FALSE
	return isnull(B.health) || B.health > 0

/// Returns the crafting-window note for spec's base piece, or "" when it has none.
/proc/furniture_joinery_base_note(list/spec)
	if (!spec || !spec["base_type"])
		return ""
	var/obj/base_type = text2path(spec["base_type"])
	return base_type ? " + 1 [initial(base_type.name)] (unpadded) at your feet" : ""

/// Returns TRUE when I is a working tool that fits the joinery role for stock.
/proc/furniture_joinery_tool(obj/item/I, role, material/stock)
	if (QDELETED(I) || I.woodwork_owner || (!isnull(I.health) && I.health <= 0))
		return FALSE
	switch (role)
		if ("shaping") return woodwork_shaping_tool(I, furniture_joinery_carving_material(stock))
		if ("chisel") return istype(I, /obj/item/weapon/chisel)
		if ("hammer") return istype(I, /obj/item/weapon/hammer)
	return FALSE

/datum/furniture_joinery_action
	should_save = FALSE
	var/list/spec
	var/list/tools = list()
	var/mob/living/human/actor
	var/obj/item/stack/stock
	var/obj/item/stack/component
	var/obj/item/base
	var/datum/stack_recipe/recipe
	var/atom/stock_loc
	var/turf/site
	var/datum/save_epoch

/datum/furniture_joinery_action/New(obj/item/stack/S, mob/living/human/H, datum/stack_recipe/R)
	..()
	actor = H
	stock = S
	recipe = R
	spec = furniture_joinery_spec(R)
	stock_loc = S.loc
	site = get_turf(H)
	save_epoch = persistence_admission_identity
	if (!spec || !istype(H))
		return
	if (spec["component_type"])
		component = H.l_hand == S ? H.r_hand : H.l_hand
	if (spec["base_type"])
		// At most 32 movable atoms at the actor's feet, as for tools.
		var/scanned = 0
		for (var/obj/item/B in storey_contents(site, H))
			if (++scanned > 32)
				break
			if (furniture_joinery_base_ok(B, spec, site))
				base = B
				break
	for (var/role in spec["tools"])
		for (var/slot in (list(slot_l_hand, slot_r_hand) + slot_equipment_priority))
			var/obj/item/I = H.get_equipped_item(slot)
			if (furniture_joinery_equipped(H, I) && furniture_joinery_tool(I, role, S.get_material()))
				tools[role] = I
				break
		if (!tools[role])
			// At most 32 movable atoms at the actor's feet; no containers or range scan.
			var/visited = 0
			for (var/atom/movable/A in storey_contents(site, H))
				if (++visited > 32)
					break
				var/obj/item/I = A
				if (istype(I) && furniture_joinery_available(H, I) && furniture_joinery_tool(I, role, S.get_material()))
					tools[role] = I
					break

/// Returns TRUE when the joinery action is still valid: the actor, stock, tools and site are unchanged.
/datum/furniture_joinery_action/proc/valid()
	if (!spec || QDELETED(actor) || QDELETED(stock) || actor.incapacitated())
		return FALSE
	if (persistence_admission_changed(save_epoch))
		return FALSE
	if (actor.woodwork_owner || stock.woodwork_owner || stock.loc != stock_loc || !stock.crafting_stack_accessible(actor) || get_turf(actor) != site)
		return FALSE
	if (!istype(stock, text2path(spec["stock_type"])) || recipe.result_type != text2path(spec["result_type"]) || recipe.req_amount != spec["stock_cost"] || !stock.can_use(recipe.req_amount))
		return FALSE
	var/material/expected = istype(stock, /obj/item/stack/material/wood) ? /material/wood : /material/wood/soft
	var/material/actual = stock.get_material()
	if (!actual || actual.type != expected)
		return FALSE
	if (istype(stock, /obj/item/stack/material/wood) && (stock:onfire || stock:splitting_in_progress))
		return FALSE
	var/node = get_recipe_node_req("[recipe.result_type]")
	if (!map || (node && !crafting_node_allowed(actor, node)))
		return FALSE
	if (recipe.one_per_turf && (storey_locate(recipe.result_type, site, actor)))
		return FALSE
	for (var/role in spec["tools"])
		var/obj/item/I = tools[role]
		if (!furniture_joinery_available(actor, I) || !furniture_joinery_tool(I, role, stock.get_material()))
			return FALSE
	if (spec["base_type"] && !furniture_joinery_base_ok(base, spec, site))
		return FALSE
	if (spec["component_type"])
		if (!furniture_joinery_equipped(actor, component) || !actor.item_is_in_hands(component) || component.type != text2path(spec["component_type"]) || component.woodwork_owner || !component.can_use(spec["component_cost"]))
			return FALSE
	return TRUE

/// Uses up the component needed for this joinery action.
/datum/furniture_joinery_action/proc/consume_component()
	// Caller revalidates immediately before the primary debit; no yields here.
	if (component)
		if (component.amount == spec["component_cost"])
			actor.remove_from_mob(component)
		component.use(spec["component_cost"])
	// The base piece is built into the result.
	if (base)
		qdel(base)
		base = null
	var/obj/item/weapon/material/blade = tools["shaping"]
	if (istype(blade))
		blade.apply_wear(0.25, WEAR_WORK)
