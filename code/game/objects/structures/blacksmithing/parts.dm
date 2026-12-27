//weapon parts (arrowheads, spearheads, etc) that need to be finished with hood handles and others
/obj/item/weapon/material/part
	name = "weapon part"
	icon = 'icons/obj/metallurgy.dmi'
	icon_state = "crude_axehead"
	desc = "An unfinished weapon part."
	flags = CONDUCT
	sharp = TRUE
	edge = TRUE
	force_divisor = 0.10 // 9 when wielded with hardness 60 (steel)
	attack_verb = list("slashed","sliced")
	unbreakable = TRUE
	w_class = ITEM_SIZE_TINY
	slot_flags = SLOT_BELT|SLOT_POCKET
	var/result = null
	var/result_name = ""
	material = "iron"

/obj/item/weapon/material/part/axehead
	name = "crude axe head"
	icon_state = "crude_axehead"
	desc = "A metallic axe head. Needs a handle to be useful."
	result = /obj/item/weapon/material/hatchet
	result_name = "axe"
	material = null

/obj/item/weapon/material/part/axehead/hatchet
	name = "hatchet head"
	result = /obj/item/weapon/material/hatchet

/obj/item/weapon/material/part/axehead/battleaxe
	name = "battleaxe head"
	result = /obj/item/weapon/material/hatchet/battleaxe

/obj/item/weapon/material/part/axehead/throwing
	name = "throwing axe head"
	result = /obj/item/weapon/material/thrown/throwing_axe

/obj/item/weapon/material/part/shovel
	name = "crude shovel head"
	icon_state = "crude_shovel"
	desc = "A metal shovel head. Use a held wood handle on it to assemble a shovel."
	result = /obj/item/weapon/material/shovel
	result_name = "shovel"
	material = null

/obj/item/weapon/material/part/pickaxe
	name = "crude pickaxe head"
	icon_state = "crude_pickaxe"
	desc = "A metallic pickaxe head. Needs a handle to be useful."
	result = /obj/item/weapon/material/pickaxe
	result_name = "pickaxe"
	material = null

/obj/item/weapon/material/part/spearhead
	name = "crude spearhead"
	icon_state = "crude_spearhead"
	desc = "A metallic spearhead. Needs a handle to be useful."
	result = /obj/item/weapon/material/spear
	result_name = "spear"
	material = null

/obj/item/weapon/material/part/attackby(obj/item/weapon/material/handle/HANDLE, mob/living/human/H)
	if (is_work_tool_head())
		if (assemble_work_tool(HANDLE, H))
			to_chat(H, "You finish assembling the [result_name].")
		return
	if (result && material && src && istype(HANDLE, /obj/item/weapon/material/handle) && crafting_recipe_allowed(H, "[result]"))
		var/obj/item/weapon/material/M = new result(get_turf(H),material.name)
		M.loc = H.loc
		qdel(HANDLE)
		qdel(src)
		to_chat(H, "You finish assembling the [result_name].")
		return

/// Returns TRUE when this part is the head of a work tool.
/obj/item/weapon/material/part/proc/is_work_tool_head()
	return !isnull(result) && (result in work_tool_head_parts())

// Shared whitelist for newly forged and genuinely restored work-tool heads.
/proc/note_craftsman_head_work(mob/user, obj/item/item, lesson, effort)
	var/obj/item/weapon/material/part/P = item
	var/mob/living/human/H = user
	if (!istype(H) || !istype(P) || QDELETED(P) || !P.material || P.health <= 0 || !P.is_work_tool_head())
		return
	H.note_craftsman_work(lesson, P.result, effort)

// No waits or prompts between validation and consumption: a second callback
// cannot reuse a queued-for-deletion ingredient or produce another output.
/// Assembles this head with HANDLE into a work tool for H.
/obj/item/weapon/material/part/proc/assemble_work_tool(obj/item/weapon/material/handle/HANDLE, mob/living/human/H)
	if (!is_work_tool_head() || QDELETED(src) || QDELETED(HANDLE) || !istype(HANDLE) || !istype(H))
		return
	if (!crafting_recipe_allowed(H, "[result]")) return
	if (istype(src, /obj/item/weapon/material/part/axehead/hatchet) && health <= 0)
		to_chat(H, SPAN_WARNING("Sharpen the worn head before fitting a new handle."))
		return
	if (!material || !HANDLE.material || health <= 0 || maxhealth <= 0 || HANDLE.health <= 0 || HANDLE.maxhealth <= 0)
		return
	if (HANDLE.loc != H || (H.l_hand != HANDLE && H.r_hand != HANDLE) || !within_reach(H, src))
		return
	if (loc != H && !isturf(loc))
		return
	var/obj/item/stack/binding = null
	if (tool_head_needs_binding(material.name))
		binding = find_tool_binding(H)
		if (!binding)
			to_chat(H, SPAN_WARNING("A [material.display_name] head must be lashed on: carry sinew, rope or crude twine, or stand on it."))
			return
	var/weak_binding = istype(binding, /obj/item/stack/crude_twine)
	to_chat(H, SPAN_NOTICE("You start lashing [src] to [HANDLE]..."))
	if (!do_after(H, 25, src))
		return
	if (QDELETED(src) || QDELETED(HANDLE) || QDELETED(H) || HANDLE.loc != H || !within_reach(H, src))
		return
	if (loc != H && !isturf(loc))
		return
	var/turf/T = get_turf(H)
	if (!T)
		return
	var/tool_type = assembled_tool_type()
	var/obj/item/M = new tool_type(T, material.name)
	if (QDELETED(M))
		return
	if (!tool_took_head_material(M, material.name))
		qdel(M)
		to_chat(H, SPAN_WARNING("[material.display_name] is too poor a metal for a working [result_name]."))
		return
	if (binding && !binding.use(1))
		qdel(M)
		return
	var/floor = storey_of_own(H)
	if (floor && !QDELETED(M) && M.loc == T)
		M.loft_item_put_up(floor)
	fit_tool_components(M, src, HANDLE)
	apply_tool_binding(M, weak_binding)
	if (istype(M, /obj/item/weapon/material))
		var/obj/item/weapon/material/WM = M
		WM.tool_fit_q = 1.0
	apply_assembly_quality(H, M, list(src, HANDLE)) // crafting_quality.dm
	H.need_note_crafting() // needs_focus.dm
	H.drop_from_inventory(HANDLE)
	if (loc == H)
		H.drop_from_inventory(src)
	qdel(HANDLE)
	qdel(src)
	return M

// A recoverable head can always be honed at least once, without restoring
// material already lost to earlier sharpenings or giving it a new ceiling.
/obj/item/weapon/material/part/axehead/hatchet/too_worn_to_repair(strain = 0)
	if (material && !material.is_brittle() && material.name != "flint" && health <= 0 && maxhealth >= 1)
		return FALSE
	return ..()

/obj/item/weapon/material/part/axehead/hatchet/repair_wear(amount, strain = 0)
	if (material && !material.is_brittle() && material.name != "flint" && health <= 0 && maxhealth >= 1)
		strain = min(strain, maxhealth - 1)
	return ..(amount, strain)
