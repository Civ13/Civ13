// More work-tool heads for the tool assembly workbench (Val 2026-12-01).
//
// Hoe, sickle, scythe, mattock, pitchfork and hammer heads are forged at the
// anvil ("tool heads"), cast in an axehead mold, or (hoe, hatchet, pickaxe,
// hammer) knapped from stone. A head plus a handle makes the same tool as the
// stack recipe, but the tool keeps the head's metal and quality and gets the
// handle's durability and speed (apply_tool_handle). The stack recipes stay.
//
// Every value a fitted tool keeps is a number or text (tool_head_material,
// tool_head_quality, usespeed, ...), so world saves and region travel carry
// it as it is; nothing is derived from a list of types.

// Finished tool type -> the head part that makes it. Built on first use: the
// world's global initialiser is at its size limit (civ13-global-init-limit).
/proc/work_tool_head_parts()
	var/static/list/parts
	if (!parts)
		parts = list(
			/obj/item/weapon/material/pickaxe = /obj/item/weapon/material/part/pickaxe,
			/obj/item/weapon/material/shovel = /obj/item/weapon/material/part/shovel,
			/obj/item/weapon/material/hatchet = /obj/item/weapon/material/part/axehead/hatchet,
			/obj/item/weapon/plough/hoe = /obj/item/weapon/material/part/hoe,
			/obj/item/weapon/material/kitchen/utensil/knife/sickle = /obj/item/weapon/material/part/sickle,
			/obj/item/weapon/material/scythe/old = /obj/item/weapon/material/part/scythe,
			/obj/item/weapon/material/shovel/mattock = /obj/item/weapon/material/part/mattock,
			/obj/item/weapon/material/pitchfork = /obj/item/weapon/material/part/pitchfork,
			/obj/item/weapon/hammer = /obj/item/weapon/material/part/hammer,
			/obj/item/weapon/material/hatchet/tribal/adze = /obj/item/weapon/material/part/adze)
	return parts

// Stone-age heads (Val 2026-12-06). A stone or bone tool is made from a shaped
// head, a handle and a binding: the stack recipes make only the head. Metal
// heads are socketed or wedged and need no binding.

/// TRUE when a head of this material has to be lashed to its handle.
/proc/tool_head_needs_binding(material_name)
	return material_name in list("stone", "sandstone", "bone", "flint", "obsidian", "marble", "granite", "basalt", "chitin", "antler")

/// TRUE when S can lash a tool head: sinew, rope or crude twine.
/proc/is_tool_binding(obj/item/stack/S)
	return istype(S) && !QDELETED(S) && S.amount >= 1 && (istype(S, /obj/item/stack/sinew) || istype(S, /obj/item/stack/material/rope) || istype(S, /obj/item/stack/crude_twine))

/// A binding user carries (hands, pockets, worn), stands on or keeps in storage within reach, or null.
/proc/find_tool_binding(mob/user)
	var/turf/site = get_turf(user)
	if (!user || !site)
		return null
	for (var/obj/item/stack/S in user.contents + site.contents)
		if (is_tool_binding(S))
			return S
	if (ishuman(user))
		for (var/obj/item/stack/S in craft_storage_items(user))
			if (is_tool_binding(S))
				return S
	return null

// Crude grass twine holds a head loosely, as on the flint axe: the tool keeps
// half its durability (a hatchet: half its handle).
/// Applies the binding's effect to a freshly fitted tool.
/proc/apply_tool_binding(obj/item/tool, weak_binding)
	if (!weak_binding || !istype(tool, /obj/item/weapon/material))
		return
	if (istype(tool, /obj/item/weapon/material/hatchet))
		var/obj/item/weapon/material/hatchet/axe = tool
		if (axe.component_wear && axe.material)
			axe.init_hatchet_wear()
			axe.hatchet_handle_max = max(1, axe.hatchet_handle_max * 0.5)
			axe.hatchet_handle_hp = min(axe.hatchet_handle_hp, axe.hatchet_handle_max)
			axe.sync_hatchet_wear()
			tool.desc += " Its crude grass binding wears out quickly."
			return
	var/obj/item/weapon/material/M = tool
	M.maxhealth = max(1, round(M.maxhealth * 0.5))
	M.health = min(M.health, M.maxhealth)
	tool.desc += " Its crude grass binding wears out quickly."

/// The tool a head of material_name makes when fitted: stone and bone heads
/// make the stone-age tool with its own look and stats.
/proc/primitive_tool_type(result, material_name)
	if (material_name == "stone" || material_name == "sandstone")
		if (result == /obj/item/weapon/material/pickaxe)
			return /obj/item/weapon/material/pickaxe/stone
		if (result == /obj/item/weapon/material/hatchet)
			return /obj/item/weapon/material/hatchet/tribal
	else if (material_name == "bone")
		if (result == /obj/item/weapon/material/pickaxe)
			return /obj/item/weapon/material/pickaxe/bone
		if (result == /obj/item/weapon/material/shovel)
			return /obj/item/weapon/material/shovel/bone
		if (result == /obj/item/weapon/material/hatchet)
			return /obj/item/weapon/material/hatchet/tribal/bone
	return result

/// The family tool a stone-age variant belongs to, for rehafting; else tool_type.
/proc/primitive_tool_family(tool_type)
	if (tool_type == /obj/item/weapon/material/pickaxe/stone || tool_type == /obj/item/weapon/material/pickaxe/bone)
		return /obj/item/weapon/material/pickaxe
	if (tool_type == /obj/item/weapon/material/shovel/bone)
		return /obj/item/weapon/material/shovel
	if (tool_type == /obj/item/weapon/material/hatchet/tribal || tool_type == /obj/item/weapon/material/hatchet/tribal/bone)
		return /obj/item/weapon/material/hatchet
	return tool_type

/// The tool this head makes when fitted.
/obj/item/weapon/material/part/proc/assembled_tool_type()
	return material ? primitive_tool_type(result, material.name) : result

/obj/item/weapon/material/part/examine(mob/user)
	..()
	if (material && is_work_tool_head() && tool_head_needs_binding(material.name))
		to_chat(user, SPAN_NOTICE("A [material.display_name] head must be lashed to its handle: carry sinew, rope or crude twine when you fit it."))

/obj/item/weapon/material/part/adze
	name = "adze blade"
	icon_state = "crude_axehead"
	desc = "A ground stone adze blade. Lash it crosswise to a handle with sinew, rope or crude twine."
	result = /obj/item/weapon/material/hatchet/tribal/adze
	result_name = "adze"
	material = null

/obj/item/weapon/material/part/hoe
	name = "hoe blade"
	icon = 'icons/obj/tool_heads.dmi'
	icon_state = "hoe_head"
	desc = "A hoe blade. Fit a handle to it by hand or at a tool assembly workbench."
	result = /obj/item/weapon/plough/hoe
	result_name = "hoe"
	material = null

/obj/item/weapon/material/part/sickle
	name = "sickle blade"
	icon = 'icons/obj/tool_heads.dmi'
	icon_state = "sickle_head"
	desc = "A curved sickle blade. Fit a handle to it by hand or at a tool assembly workbench."
	result = /obj/item/weapon/material/kitchen/utensil/knife/sickle
	result_name = "sickle"
	material = null

/obj/item/weapon/material/part/scythe
	name = "scythe blade"
	icon = 'icons/obj/tool_heads.dmi'
	icon_state = "scythe_head"
	desc = "A long scythe blade. Fit a handle to it by hand or at a tool assembly workbench."
	result = /obj/item/weapon/material/scythe/old
	result_name = "scythe"
	material = null

/obj/item/weapon/material/part/mattock
	name = "mattock head"
	icon = 'icons/obj/tool_heads.dmi'
	icon_state = "mattock_head"
	desc = "A pick-mattock head, adze blade on one side and pick on the other. Fit a handle to it by hand or at a tool assembly workbench."
	result = /obj/item/weapon/material/shovel/mattock
	result_name = "mattock"
	material = null

/obj/item/weapon/material/part/pitchfork
	name = "pitchfork head"
	icon = 'icons/obj/tool_heads.dmi'
	icon_state = "pitchfork_head"
	desc = "The tines of a pitchfork. Fit a handle to it by hand or at a tool assembly workbench."
	result = /obj/item/weapon/material/pitchfork
	result_name = "pitchfork"
	material = null

/obj/item/weapon/material/part/hammer
	name = "hammer head"
	icon = 'icons/obj/tool_heads.dmi'
	icon_state = "hammer_head"
	desc = "A hammer head. Fit a handle to it by hand or at a tool assembly workbench."
	result = /obj/item/weapon/hammer
	result_name = "hammer"
	sharp = FALSE
	edge = FALSE
	attack_verb = list("bashed", "struck")
	material = null

// Gives a finished tool its head and handle. Material tools record both; a
// plain tool (hoe, hammer) carries its head metal in tool_material already and
// takes the handle's durability and speed.
/proc/fit_tool_components(obj/item/tool, obj/item/weapon/material/part/head_part, obj/item/weapon/material/handle/HANDLE)
	if (istype(tool, /obj/item/weapon/material))
		var/obj/item/weapon/material/M = tool
		M.record_tool_components(head_part, HANDLE)
		return
	apply_tool_handle(tool, HANDLE.material.name, HANDLE.crafting_quality, HANDLE.health / HANDLE.maxhealth)

// Takes a fitted tool apart at the tool assembly workbench: makes its head as
// a part of part_type at T, keeping the head's metal, quality and wear. The
// old handle is spent. Returns the part, or null.
/obj/item/weapon/material/proc/recover_tool_head(atom/T, part_type)
	if (!material || !part_type)
		return null
	var/condition
	if (tool_parts_split())
		sync_tool_parts()
		condition = tool_head_condition
	else if (istype(src, /obj/item/weapon/material/hatchet))
		var/obj/item/weapon/material/hatchet/H = src
		if (H.component_wear)
			H.init_hatchet_wear()
			condition = H.hatchet_head_hp / max(1, H.hatchet_head_max)
		else
			condition = wear_fraction()
	else
		condition = wear_fraction()
	if (isnull(condition) || condition <= 0)
		return null
	var/obj/item/weapon/material/part/P = new part_type(T, tool_head_material || material.name)
	if (QDELETED(P))
		return null
	P.crafting_quality = max(0.5, min(2, tool_head_quality || crafting_quality))
	P.maker_quality = maker_quality
	P.masterwork = masterwork
	P.health = max(1, P.maxhealth * min(1, condition))
	P.update_force()
	return P

// A plain tool (hoe, hammer) only takes a head metal that can do its job
// (set_tool_material); material tools take any metal. FALSE when the tool
// was left in its usual material instead of the head's.
/proc/tool_took_head_material(obj/item/tool, material_name)
	if (!isitem(tool) || istype(tool, /obj/item/weapon/material) || !tool.tool_noun)
		return TRUE
	return tool.tool_material == material_name

// Why the anvil will not make this tool head in this metal, or null. Keeps a
// smith from casting a head that no handle could turn into a tool.
/proc/tool_head_refusal(part_path, material_name)
	if (!ispath(part_path, /obj/item/weapon/material/part) || !material_name)
		return null
	var/obj/item/weapon/material/part/head = part_path
	var/obj/item/result = initial(head.result)
	if (!ispath(result) || ispath(result, /obj/item/weapon/material) || !(result in work_tool_head_parts()))
		return null
	var/role = initial(result.tool_role)
	if (!role || part_rating(role, material_name))
		return null
	return "[material_name] is too poor a metal for a working [initial(head.result_name)]."

/// Assembles a flint axe from this handle and a sharpened flint head for user.
/obj/item/weapon/material/handle/proc/assemble_flint_axe(mob/user, obj/item/weapon/flint/head)
	if (!user || !user.may_do_after || QDELETED(src) || QDELETED(head) || !istype(head) || !head.sharpened)
		return
	if (!(user.client || agent_character_for(user)))
		return
	var/obj/item/stack/binding = find_tool_binding(user)
	if (!binding)
		to_chat(user, SPAN_WARNING("You need one portion of sinew, rope or crude twine in your inventory or on the ground beneath you to bind the axe head."))
		return
	if (user.stat != CONSCIOUS || (loc != user && !isturf(loc)) || !within_reach(user, src) || head.loc != user)
		return
	to_chat(user, SPAN_NOTICE("You start binding the flint head to \the [src]..."))
	if (!do_after(user, 100, src))
		return
	if (QDELETED(src) || QDELETED(user) || QDELETED(head) || !head.sharpened || user.stat != CONSCIOUS)
		return
	if ((loc != user && !isturf(loc)) || !within_reach(user, src) || head.loc != user)
		return
	binding = is_tool_binding(binding) ? binding : find_tool_binding(user)
	if (!binding || !binding.use(1))
		to_chat(user, SPAN_WARNING("You need one portion of sinew, rope or crude twine in your inventory or on the ground beneath you to bind the axe head."))
		return
	var/weak_binding = istype(binding, /obj/item/stack/crude_twine)
	var/recovered_head_max = head.recovered_hatchet_head_max
	var/recovered_head_hp = head.recovered_hatchet_head_hp
	head.sharpened = FALSE
	qdel(head)
	var/turf/T = get_turf(user)
	var/obj/item/weapon/material/hatchet/tribal/flint/axe = new(T)
	axe.init_hatchet_wear()
	apply_tool_handle(axe, material ? material.name : "wood", crafting_quality, maxhealth > 0 ? clamp(health / maxhealth, 0, 1) : 1)
	if (weak_binding)
		axe.hatchet_handle_max = max(1, axe.hatchet_handle_max * 0.25)
		axe.hatchet_handle_hp = min(axe.hatchet_handle_hp, axe.hatchet_handle_max)
		axe.desc += " Its crude grass binding wears out quickly."
	if (recovered_head_max)
		axe.hatchet_head_max = recovered_head_max
		axe.hatchet_head_hp = recovered_head_hp
	axe.sync_hatchet_wear()
	if (loc == user)
		user.drop_from_inventory(src)
	qdel(src)
	to_chat(user, SPAN_NOTICE("You finish making the bound flint axe."))
	offer_crafted_axe_to_active_hand(user, axe)
