// Tools and second materials a stack recipe needs, declared as data.
//
// config/craft_needs.json maps a product's type path to
// - "tools": tool qualities (names in craft_tool_qualities) the builder must
//   have. A tool is reused, never consumed.
// - "inputs": item type path = amount per product, paid when the build
//   completes: units of a stack, or whole items of any other type. Nothing is
//   taken if the build is cancelled.
// - "hold_inputs" (optional): restricts second materials to the user's hands.
// - "metal_parts" (optional): machine part inputs must be metal, so a drive
//   belt has to be a drive chain (power tools: the chainsaw and jackhammer).
// - "water" (optional): units of water per product, from an open container
//   held or at the builder's feet, or free beside running water
//   (station_water.dm).
// - "lacing" (optional): units of sinew, rope or crude twine per product,
//   from one pile held or within reach (lamellar and scale armour).
// Tools and inputs count when held, worn in a real equipment slot, loose
// within reach, or inside a container within reach that the character has
// looked in (craft_storage.dm). The same file feeds the
// Crafting Atlas, and the guard below reports each line to the Crafting window.
// A new product that needs a hammer or a second material adds a JSON entry
// instead of another block in produce_recipe().

var/global/list/craft_need_specs
var/global/list/craft_tool_qualities = list(
	"wrench" = TOOL_WRENCH,
	"hammer" = TOOL_HAMMER,
	"crowbar" = TOOL_CROWBAR,
	"wirecutter" = TOOL_WIRECUTTER,
	"screwdriver" = TOOL_SCREWDRIVER,
	"welder" = TOOL_WELDER,
	"knife" = TOOL_KNIFE,
	"hatchet" = TOOL_HATCHET,
	"shovel" = TOOL_SHOVEL,
	"pickaxe" = TOOL_PICKAXE,
	"chisel" = TOOL_CHISEL,
)

// Other stacks that pay for a declared stack input, and the name the
// requirement line shows. Logs (/stack/material/wood, once called "wooden
// plank") and sawn planks are both wood for a handle, so either one counts.
var/global/list/craft_need_alternates = list(
	/obj/item/stack/material/wood = list(/obj/item/stack/material/woodplank),
	/obj/item/stack/hay = list(/obj/item/stack/material/straw),
	/obj/item/stack/material/cloth = list(/obj/item/stack/material/woolcloth, /obj/item/stack/material/leather),
	/obj/item/stack/material/wool = list(/obj/item/stack/material/cotton, /obj/item/stack/material/flax),
)
var/global/list/craft_need_input_names = list(
	/obj/item/stack/material/wood = "wood (a log or a plank)",
	/obj/item/stack/hay = "hay or straw",
	/obj/item/stack/material/bronze = "bronze ingots",
	/obj/item/stack/material/cloth = "cloth, wool cloth or leather",
	/obj/item/stack/material/wool = "stuffing: wool, cotton or flax",
)

/// Returns the configured extra crafting needs for result_type, loading the specs on first use.
/proc/craft_needs_for(result_type)
	if (!craft_need_specs)
		var/text = file2text("config/craft_needs.json")
		craft_need_specs = text ? json_decode(text) : null
		if (!islist(craft_need_specs))
			craft_need_specs = list()
	return craft_need_specs["[result_type]"]

// A loose object must be on a reachable tile, not inside a container, on the
// other side of a blocked edge, or part of the scenery.
/// Returns TRUE when loose item I is on the ground within reach of H and usable for crafting.
/proc/craft_nearby_loose_item(mob/living/human/H, obj/item/I)
	if (QDELETED(H) || QDELETED(I) || I.anchored || !isturf(I.loc))
		return FALSE
	// Claimed surface loot and bound repositories use their own pickup paths.
	if (I.extraction_surface_source || I.magic_repo_id || I.invisibility > H.see_invisible)
		return FALSE
	// Not on a loft above or in a cellar below the same tile (loft_storeys.dm).
	if (storey_out_of_reach(I, H))
		return FALSE
	var/turf/site = get_turf(H)
	var/turf/target = I.loc
	return site && (target == site || (isturf(H.loc) && !target.density && I.Adjacent(H)))

// Owned equipment or a loose object that the character could touch.
/// Returns TRUE when H can reach item I, carried or loose nearby.
/proc/craft_need_reachable(mob/living/human/H, obj/item/I)
	if (QDELETED(H) || QDELETED(I))
		return FALSE
	if (I.loc == H)
		return H.get_inventory_slot(I) ? TRUE : FALSE
	return craft_nearby_loose_item(H, I) || (craft_storage_holder_of(H, I) ? TRUE : FALSE)

// Prefer the hands, then owned equipment, then loose items underfoot and
// nearby, then the contents of containers within reach. Bound the scan even
// around cluttered work areas.
/// Returns the list of items H carries or has within reach that could satisfy crafting needs.
/proc/craft_need_candidates(mob/living/human/H)
	var/list/found = list()
	if (QDELETED(H))
		return found
	var/datum/craft_reach/kept = craft_reach_for(H)
	if (kept)
		if (kept.candidates)
			return kept.candidates
		kept.candidates = found
	for (var/slot in (list(slot_l_hand, slot_r_hand) + slot_equipment_priority))
		var/obj/item/I = H.get_equipped_item(slot)
		if (istype(I) && craft_need_reachable(H, I))
			found |= I
	var/turf/site = get_turf(H)
	if (!site)
		return found
	var/list/sites = list(site)
	if (isturf(H.loc))
		for (var/turf/T in range(1, site))
			if (T != site && !T.density && T.Adjacent(H))
				sites += T
	var/visited = 0
	for (var/turf/T in sites)
		for (var/obj/item/I in storey_contents(T, H))
			if (++visited > 64)
				break
			if (craft_nearby_loose_item(H, I))
				found |= I
		if (visited > 64)
			break
	found |= craft_storage_items(H)
	return found

/// Returns a usable tool of quality quality_name from candidates, or null.
/proc/craft_need_tool(mob/living/human/H, quality_name, list/candidates)
	var/quality = craft_tool_qualities[quality_name]
	if (!quality)
		return null
	for (var/obj/item/I in candidates)
		if (is_tool(I, quality) && (isnull(I.health) || I.health > 0))
			return I
	return null

/// Returns a stack from candidates holding at least amount of stack_type or an accepted alternate, or null.
/proc/craft_need_stack(stack_type, amount, list/candidates, obj/item/stack/paying)
	var/list/accepted = list(stack_type)
	if (craft_need_alternates[stack_type])
		accepted += craft_need_alternates[stack_type]
	for (var/obj/item/stack/S in candidates)
		if (S == paying || !S.can_use(amount))
			continue
		for (var/accepted_type in accepted)
			if (istype(S, accepted_type))
				return S
	return null

// The pile of sinew, rope or crude twine (tool_heads.dm) that pays amount
// lacing, or null.
/// Returns a binding stack from candidates holding at least amount, or null.
/proc/craft_need_lacing(amount, list/candidates)
	for (var/obj/item/stack/S in candidates)
		if (is_tool_binding(S) && S.can_use(amount))
			return S
	return null

// The loose items that pay for an input which is not a stack, or null when
// there are too few. With metal_parts, a machine part counts only when it is
// metal.
/// Returns amount items of item_type from candidates, or fewer if not enough exist.
/proc/craft_need_items(item_type, amount, list/candidates, metal_parts = FALSE)
	var/list/found = list()
	for (var/obj/item/I in candidates)
		if (istype(I, item_type))
			if (metal_parts && istype(I, /obj/item/machine_part))
				var/obj/item/machine_part/P = I
				if (!P.part_is_metal())
					continue
			found += I
			if (found.len >= amount)
				return found
	return null

// One list("kind", "label", "met", "item", "amount") per requirement, in file
// order, or null when the product needs nothing extra.
/// Returns the list of need lines for R, each showing whether H currently meets it.
/proc/craft_need_lines(mob/living/human/H, datum/stack_recipe/R, quantity = 1, obj/item/stack/paying = null)
	if (!R)
		return null
	var/list/spec = craft_needs_for(R.result_type)
	if (!spec)
		return null
	var/list/lines = list()
	var/list/candidates = craft_need_candidates(H)
	for (var/quality_name in spec["tools"])
		var/obj/item/tool = craft_need_tool(H, quality_name, candidates)
		lines[++lines.len] = list("kind" = "tool", "label" = "a [quality_name] (held, worn, or within reach or in storage beside you)", "met" = tool ? TRUE : FALSE, "item" = tool, "amount" = 0)
	var/list/inputs = spec["inputs"]
	var/hold_inputs = spec["hold_inputs"]
	var/list/input_candidates = hold_inputs && H ? list(H.l_hand, H.r_hand) : candidates
	for (var/type_text in inputs)
		var/input_type = text2path(type_text)
		var/amount = inputs[type_text] * max(1, quantity)
		var/obj/item/input_name = input_type
		var/shown_name = craft_need_input_names[input_type]
		if (!shown_name)
			shown_name = input_type ? lowertext(initial(input_name.name)) : type_text
		var/metal_parts = spec["metal_parts"] && ispath(input_type, /obj/item/machine_part)
		if (metal_parts)
			shown_name = ispath(input_type, /obj/item/machine_part/belt) ? "metal drive chain" : "metal [shown_name]"
		// A stack pays from one pile; anything else pays whole items.
		var/found = null
		if (ispath(input_type, /obj/item/stack))
			found = craft_need_stack(input_type, amount, input_candidates, paying)
		else if (input_type)
			found = craft_need_items(input_type, amount, input_candidates, metal_parts)
		var/label = "[amount] [shown_name] (held, worn, or within reach or in storage beside you)"
		if (hold_inputs)
			label = "[amount] [shown_name] ([ispath(input_type, /obj/item/stack) ? "in one stack in your hand" : "held in your hands"])"
		lines[++lines.len] = list("kind" = "input", "label" = label, "met" = found ? TRUE : FALSE, "item" = found, "amount" = amount)
	if (spec["water"])
		var/water = spec["water"] * max(1, quantity)
		var/source = craft_need_water(H, water, candidates)
		lines[++lines.len] = list("kind" = "water", "label" = "[water] units of water (an open container within reach, or running water beside you)", "met" = source ? TRUE : FALSE, "item" = source, "amount" = water)
	if (spec["lacing"])
		var/lacing = spec["lacing"] * max(1, quantity)
		var/obj/item/stack/cord = craft_need_lacing(lacing, candidates)
		lines[++lines.len] = list("kind" = "lacing", "label" = "[lacing] lacing: sinew, rope or crude twine in one pile (held, worn or loose within reach)", "met" = cord ? TRUE : FALSE, "item" = cord, "amount" = lacing)
	return lines

// The message for the first thing missing, or null when everything is there.
/// Returns a warning message naming the first unmet need for R, or null when all are met.
/proc/craft_needs_refusal(mob/living/human/H, datum/stack_recipe/R, quantity = 1, obj/item/stack/paying = null)
	for (var/list/line in craft_need_lines(H, R, quantity, paying))
		if (!line["met"])
			return "<span class = 'warning'>You need [line["label"]] to make this.</span>"
	return null

// Take the second materials. Call only right after craft_needs_refusal()
// returned null, with no wait in between.
/// Consumes the supplies required by R's needs from H.
/// paid_parts, when given, gets machine_part_record() of each machine part used (machine_record_built_parts).
/proc/craft_needs_pay(mob/living/human/H, datum/stack_recipe/R, quantity = 1, obj/item/stack/paying = null, list/paid_materials = null, list/paid_parts = null)
	craft_reach_end() // pay from what is there now
	for (var/list/line in craft_need_lines(H, R, quantity, paying))
		if (line["kind"] == "water")
			var/obj/item/weapon/reagent_containers/C = line["item"]
			if (istype(C))
				C.reagents.remove_reagent("water", line["amount"])
			continue
		if (line["kind"] == "lacing")
			var/obj/item/stack/cord = line["item"]
			if (istype(cord))
				cord.use(line["amount"])
			continue
		if (line["kind"] != "input")
			continue
		var/obj/item/stack/S = line["item"]
		if (istype(S))
			var/stack_type = S.type
			if (craft_storage_use_stack(S, line["amount"]) && paid_materials)
				paid_materials["[stack_type]"] += line["amount"]
		else if (islist(line["item"]))
			for (var/obj/item/I in line["item"])
				if (paid_materials)
					paid_materials["[I.type]"]++
				if (islist(paid_parts) && istype(I, /obj/item/machine_part))
					paid_parts[++paid_parts.len] = machine_part_record(I)
				else if (islist(paid_parts) && istype(I, /obj/item/armor_part))
					paid_parts[++paid_parts.len] = armor_part_record(I)
				craft_storage_spend(H, I)

// Hafted tools: the recipe also uses up one wood handle, held or worn in a
// real equipment slot, or kept in storage within reach (craft_storage.dm),
// never one lying loose on the floor. A title needs a
// handle when it contains one of the words, or equals one of the titles, and
// contains none of the exclusions. produce_recipe() takes the handle, the
// guard below shows it in the Crafting window, and the Crafting Atlas reads
// these three lists.
var/global/list/crafting_handle_title_words = list("hatchet", "shovel", "pickaxe", "spear", "battle axe", "stone sledgehammer", "lead sledgehammer", "bronze sledgehammer", "iron sledgehammer", "steel sledgehammer", "uranium sledgehammer")
var/global/list/crafting_handle_titles = list("stone rammer", "stone-headed club", "copper hammer", "bronze hammer", "steel hammer", "clawhammer", "copper hoe", "bronze hoe", "iron hoe", "steel hoe", "pitchfork", "fire hook")
var/global/list/crafting_handle_title_exclusions = list("wood spear", "mold", "steam shovel", " head")

/// Returns TRUE when a recipe with this title needs a crafting handle.
/proc/recipe_needs_crafting_handle(title)
	if (!title)
		return FALSE
	for (var/word in crafting_handle_title_exclusions)
		if (findtext(title, word))
			return FALSE
	if (title in crafting_handle_titles)
		return TRUE
	for (var/word in crafting_handle_title_words)
		if (findtext(title, word))
			return TRUE
	return FALSE

/// Returns TRUE when handle is held by H, or in storage beside H, and can be used up for crafting.
/proc/crafting_handle_usable(mob/living/human/H, obj/item/weapon/material/handle/handle)
	if (QDELETED(H) || QDELETED(handle) || handle.nodrop || handle.nodrop_special_check())
		return FALSE
	if (handle.loc != H)
		return craft_storage_holder_of(H, handle) ? TRUE : FALSE
	var/slot = H.get_inventory_slot(handle)
	return slot && handle.mob_can_unequip(H, slot, TRUE)

// Hands first, left before right, then the usual equipment order.
/// Returns the usable crafting handle H has equipped, or null.
/proc/crafting_handle_on(mob/living/human/H)
	if (QDELETED(H))
		return null
	var/datum/craft_reach/kept = craft_reach_for(H)
	if (kept)
		if (!kept.handle_known)
			kept.handle = crafting_handle_find(H)
			kept.handle_known = TRUE
		return kept.handle
	return crafting_handle_find(H)

/// Looks for the handle crafting_handle_on() returns: equipped first, then in storage within reach.
/proc/crafting_handle_find(mob/living/human/H)
	for (var/slot in (list(slot_l_hand, slot_r_hand) + slot_equipment_priority))
		var/obj/item/weapon/material/handle/handle = H.get_equipped_item(slot)
		if (istype(handle) && crafting_handle_usable(H, handle))
			return handle
	for (var/obj/item/weapon/material/handle/stored in craft_storage_items(H))
		if (crafting_handle_usable(H, stored))
			return stored
	return null

/// Takes up handle for a craft: off the body, or out of the container it was stored in.
/proc/crafting_handle_release(mob/living/human/H, obj/item/weapon/material/handle/handle)
	if (handle.loc == H)
		return H.remove_from_mob(handle)
	return craft_storage_take_out(handle, get_turf(H))

// Lists the handle in the Crafting window and keeps the recipe out of Ready
// (and "Only what I can make") until a handle is held or worn. Only the menu
// is judged here: produce_recipe() refuses a real build with its own message.
/datum/craft_guard/handle
	order = 94
	hides_recipe = TRUE

/datum/craft_guard/handle/refusal(mob/living/human/H, datum/stack_recipe/R, phase)
	if (phase != CRAFT_GUARD_MENU || !R || !recipe_needs_crafting_handle(R.title) || crafting_handle_on(H))
		return null
	return "Needs a wood handle held, worn or in storage beside you"

/datum/craft_guard/handle/describe_lines(mob/living/human/H, datum/stack_recipe/R)
	if (!R || !recipe_needs_crafting_handle(R.title))
		return null
	var/obj/item/weapon/material/handle/handle = crafting_handle_on(H)
	var/label = "A wood handle (held, worn or in storage beside you)"
	if (handle && handle.material && handle.material.name != "wood")
		label += ": your [handle.material.display_name] handle [tool_handle_effect_text(handle.material.name)]"
	return list(list("kind" = "[type]", "label" = label, "met" = handle ? TRUE : FALSE))

// Refuse at the start. The menu passes the selected stack to craft_needs_refusal
// itself, so it does not need to scan for a second material twice.
/datum/craft_guard/needs
	order = 95

/datum/craft_guard/needs/refusal(mob/living/human/H, datum/stack_recipe/R, phase)
	return craft_needs_refusal(H, R)

/datum/craft_guard/needs/describe_lines(mob/living/human/H, datum/stack_recipe/R, obj/item/stack/paying)
	var/list/found = list()
	for (var/list/line in craft_need_lines(H, R, 1, paying))
		found[++found.len] = list("kind" = "[type]", "label" = capitalize(line["label"]), "met" = line["met"])
	return found
