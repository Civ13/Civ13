// Head, handle and binding wear for hafted work tools (component wear part 4,
// Val 2026-12-06): pickaxes, shovels, mattocks, sickles, scythes, pitchforks and
// their stone and bone versions wear as parts, like the hatchet already does
// (misc.dm). Whatever gives out first ends the tool, but the rest comes back:
//
// - a worn-out handle splinters and drops the head, keeping the head's wear,
//   ready for a new handle by hand or at the tool assembly workbench;
// - a worn-out lashing (stone, bone and other lashed heads) lets the head and
//   handle fall apart, both kept, to be lashed together again by hand;
// - a worn-out head breaks as the whole tool did before.
//
// A worn lashing can be renewed in place: use sinew, rope or crude twine on
// the tool. The grindstone and whetstone restore the head only.
//
// State is three numbers from 0 to 1 (tool_head_condition, tool_handle_condition,
// tool_binding_condition), so saves and region travel keep it as it is.
// tool_binding_condition stays null until the tool's parts are first tracked:
// a tool made before this tracks from its current health (Val 2026-12-06:
// existing tools get standard parts, worn as the tool is).

// A head outlasts its handle by this much; a lashing lasts this much of it.
#define TOOL_HEAD_LIFE 1.5
#define TOOL_BINDING_LIFE 0.75
#define TOOL_RELASH_TIME 30
#define TOOL_EDGE_DULL_RATIO 0.40
#define TOOL_EDGE_BLUNT_RATIO 0.15
#define TOOL_KNAP_CAP 0.85
#define TOOL_KNAP_STRAIN 0.03
#define TOOL_GRIND_STRAIN 0.02
#define TOOL_GRIND_FLOOR 0.30

/// Returns the base rhythmic work-wear multiplier for a tool's edge/head material.
/proc/tool_material_work_wear(material_name)
	switch (material_name)
		if ("flint", "stone", "sandstone", "obsidian", "volcanic glass")
			return 0.60 // ~40-45 tiles on stone/flint tools
		if ("bone", "wood", "chitin", "antler")
			return 0.55
		if ("copper")
			return 0.35
		if ("bronze", "brass")
			return 0.28 // ~90 tiles on bronze
		if ("iron")
			return 0.16 // ~160 tiles on iron
		if ("steel")
			return 0.09 // ~300 tiles when quenched
	return 0.25

/// Quantizes rhythmic work wear to 0.1 and applies it safely without spam or crashes.
/proc/tool_apply_work_wear(obj/item/I, base_amount = 1, mob/user = null)
	if (!istype(I) || QDELETED(I) || base_amount <= 0)
		return FALSE
	var/mat = null
	var/quenched = FALSE
	if (istype(I, /obj/item/weapon/material))
		var/obj/item/weapon/material/M = I
		if (M.unbreakable)
			return FALSE
		mat = M.tool_head_mat || M.tool_head_material || (M.material ? M.material.name : null)
		quenched = M.tool_quenched
	else
		mat = I.tool_material
	var/mult = tool_material_work_wear(mat)
	if (quenched)
		mult *= 0.8
	var/amt = max(0.1, round(base_amount * mult, 0.1))
	var/before = I.wear_fraction()
	var/broke = I.apply_wear(amt, WEAR_WORK)
	if (!broke && user && !isnull(before))
		var/after = I.wear_fraction()
		if (before > TOOL_EDGE_DULL_RATIO && after <= TOOL_EDGE_DULL_RATIO)
			to_chat(user, SPAN_WARNING("\The [I] is getting dull."))
		else if (before > TOOL_EDGE_BLUNT_RATIO && after <= TOOL_EDGE_BLUNT_RATIO)
			to_chat(user, SPAN_WARNING("\The [I] is badly blunted."))
	return broke

/// Returns the effective speed factor accounting for dulling thresholds (40% -> 0.90x, 15% -> 0.75x).
/proc/tool_effective_speed(obj/item/I, base_speed = 1)
	if (!istype(I))
		return base_speed
	var/frac = I.wear_fraction()
	var/wear_mult = 1
	if (!isnull(frac))
		if (frac <= TOOL_EDGE_BLUNT_RATIO)
			wear_mult = 0.75
		else if (frac <= TOOL_EDGE_DULL_RATIO)
			wear_mult = 0.90
	var/fit_mult = 1
	if (istype(I, /obj/item/weapon/material))
		var/obj/item/weapon/material/M = I
		if (isnum(M.tool_fit_q) && M.tool_fit_q > 0)
			fit_mult = clamp(M.tool_fit_q, 0.85, 1.15)
	return base_speed * tool_speed(I) * wear_mult * fit_mult

/// Field-knaps a brittle/stone head back toward 85% max at -3% ceiling (floor 30%).
/proc/tool_field_knap(obj/item/weapon/material/M, mob/user)
	if (!istype(M) || !M.tool_parts_split())
		return FALSE
	M.sync_tool_parts()
	var/base_max = max(1, M.maxhealth * TOOL_HEAD_LIFE)
	var/head_max = isnum(M.tool_head_max) ? M.tool_head_max : base_max
	var/floor_max = max(1, round(base_max * TOOL_GRIND_FLOOR, 0.1))
	if (head_max <= floor_max || M.tool_head_condition >= TOOL_KNAP_CAP)
		return FALSE
	head_max = max(floor_max, head_max * (1 - TOOL_KNAP_STRAIN))
	M.tool_head_max = head_max
	M.tool_head_condition = min(TOOL_KNAP_CAP, M.tool_head_condition + 0.35)
	M.health = M.maxhealth * min(M.tool_head_condition, M.tool_handle_condition, M.tool_binding_condition)
	if (user)
		to_chat(user, SPAN_NOTICE("You knap a fresh edge onto \the [M]."))
	return TRUE

/// Synchronizes legacy and unified scalar tool fields on demand without compounding tool_fit_q.
/obj/item/weapon/material/proc/sync_unified_tool_scalars()
	if (tool_head_material && !tool_head_mat)
		tool_head_mat = tool_head_material
	if (isnum(tool_head_quality) && !isnum(tool_head_q))
		tool_head_q = tool_head_quality
	if (tool_handle_material && !tool_handle_mat)
		tool_handle_mat = tool_handle_material
	if (isnum(tool_handle_quality) && !isnum(tool_handle_q))
		tool_handle_q = tool_handle_quality
	if (isnum(tool_head_condition) && !isnum(tool_head_hp))
		tool_head_hp = round(tool_head_condition * tool_head_life(), 0.1)
	if (isnum(tool_handle_condition) && !isnum(tool_handle_hp))
		tool_handle_hp = round(tool_handle_condition * max(1, maxhealth), 0.1)
	if (!isnum(tool_handle_max) && maxhealth > 0)
		tool_handle_max = maxhealth
	if (!isnum(tool_head_edge_max) && maxhealth > 0)
		tool_head_edge_max = tool_head_life()
	if (!tool_fasten_kind && !isnull(tool_binding_condition))
		tool_fasten_kind = tool_head_lashed() ? "lashed" : "wedged"
		tool_fasten_max = max(1, maxhealth * (tool_head_lashed() ? TOOL_BINDING_LIFE : 1.5))
		tool_fasten_hp = round(tool_binding_condition * tool_fasten_max, 0.1)

/obj/item/weapon/material
	var/tool_binding_condition
	// Remaining head durability ceiling after sharpening strain (null until first sharpened).
	var/tool_head_max

/// TRUE when this tool's head, handle and binding wear apart: a plain work
/// tool of a family made from a head part (tool_heads.dm), or its stone or
/// bone version. Hatchets keep their own head and handle (misc.dm).
/obj/item/weapon/material/proc/tool_parts_split()
	if (!material)
		return FALSE
	return (primitive_tool_family(type) in work_tool_head_parts()) ? TRUE : FALSE

/obj/item/weapon/material/hatchet/tool_parts_split()
	return FALSE

/// Brings the part numbers up to date before a lashing is renewed. FALSE when
/// this tool's parts are not tracked.
/obj/item/weapon/material/proc/tool_lashing_ready()
	if (!tool_parts_split())
		return FALSE
	sync_tool_parts()
	return TRUE

/obj/item/weapon/material/hatchet/tool_lashing_ready()
	if (!component_wear || !material)
		return FALSE
	init_hatchet_wear()
	return TRUE

/// Health again from the parts, after the lashing was renewed.
/obj/item/weapon/material/proc/tool_parts_refresh()
	health = maxhealth * min(tool_head_condition, tool_handle_condition, tool_binding_condition)

/obj/item/weapon/material/hatchet/tool_parts_refresh()
	sync_hatchet_wear()

/// TRUE when this tool's head is lashed on.
/obj/item/weapon/material/proc/tool_head_lashed()
	return tool_head_needs_binding(tool_head_material || (material ? material.name : null))

/// Starts tracking the parts once, preserving any preset head or handle condition.
/obj/item/weapon/material/proc/init_tool_parts()
	if (!isnull(tool_binding_condition))
		return
	var/condition = max(0, min(1, health / max(1, maxhealth)))
	var/parts_preset = isnum(tool_head_condition) || isnum(tool_handle_condition)
	if (!isnum(tool_head_condition))
		tool_head_condition = condition
	if (!isnum(tool_handle_condition))
		tool_handle_condition = condition
	tool_binding_condition = tool_head_lashed() ? (parts_preset ? 1 : condition) : 1
	if (!tool_head_material)
		tool_head_material = material.name
		tool_head_quality = max(0.5, min(2, crafting_quality))
	if (!tool_handle_material)
		tool_handle_material = "wood"
		tool_handle_quality = 1

/// Effective head durability pool, reduced only when the head itself is sharpened.
/obj/item/weapon/material/proc/tool_head_life()
	return isnum(tool_head_max) ? max(1, tool_head_max) : max(1, maxhealth * TOOL_HEAD_LIFE)

/// Health follows the weakest part. Direct damage (a parry, a hit) taken off
/// health since the last sync is put on the head, as on the hatchet.
/obj/item/weapon/material/proc/sync_tool_parts()
	init_tool_parts()
	var/expected = maxhealth * min(tool_head_condition, tool_handle_condition, tool_binding_condition)
	if (health < expected - 0.01)
		tool_head_condition = max(0, min(tool_head_condition, health / max(1, maxhealth)))
	health = maxhealth * min(tool_head_condition, tool_handle_condition, tool_binding_condition)

/// Splits amount of wear over the parts. TRUE when handled.
/obj/item/weapon/material/wear_split(amount)
	if (!tool_parts_split())
		return FALSE
	sync_tool_parts()
	var/life = max(1, maxhealth)
	tool_head_condition = max(0, tool_head_condition - amount / tool_head_life())
	tool_handle_condition = max(0, tool_handle_condition - amount / life)
	if (tool_head_lashed())
		tool_binding_condition = max(0, tool_binding_condition - amount / (life * TOOL_BINDING_LIFE))
	health = maxhealth * min(tool_head_condition, tool_handle_condition, tool_binding_condition)
	return TRUE

/// Breaking hook from check_health: a handle or lashing that gives out hands
/// back the head (and, for a lashing, the handle). TRUE when it dealt with it.
/obj/item/weapon/material/proc/tool_parts_break(consumed)
	if (!tool_parts_split() || isnull(tool_binding_condition))
		return FALSE
	if (tool_head_condition <= 0 || (health <= 0 && tool_handle_condition > 0 && tool_binding_condition > 0))
		return FALSE // the head itself is worn out or smashed: the tool breaks as before
	var/turf/T = get_turf(src)
	if (!consumed && T)
		var/obj/item/weapon/material/part/head = make_tool_head(T)
		if (tool_handle_condition <= 0)
			T.visible_message(SPAN_WARNING("The handle of \the [src] splinters[head ? ", leaving the head intact" : ""]."))
		else
			var/obj/item/weapon/material/handle/H = new(T, tool_handle_material || "wood")
			if (!QDELETED(H))
				H.crafting_quality = max(0.5, min(2, tool_handle_quality || 1))
				H.health = max(1, H.maxhealth * tool_handle_condition)
			T.visible_message(SPAN_WARNING("The lashing of \the [src] gives way and the head falls off its handle. Lash them together again with sinew, rope or crude twine."))
	if (isliving(loc))
		var/mob/living/M = loc
		M.drop_from_inventory(src)
	qdel(src)
	return TRUE

/// Makes this tool's head as a part at T with the head's metal, quality and wear, or null.
/obj/item/weapon/material/proc/make_tool_head(atom/T)
	var/part_type = work_tool_head_parts()[primitive_tool_family(type)]
	if (!part_type || tool_head_condition <= 0)
		return null
	var/obj/item/weapon/material/part/P = new part_type(T, tool_head_material || material.name)
	if (QDELETED(P))
		return null
	P.crafting_quality = max(0.5, min(2, tool_head_quality || crafting_quality))
	P.maker_quality = maker_quality
	P.masterwork = masterwork
	P.health = max(1, P.maxhealth * min(1, tool_head_condition))
	P.update_force()
	return P

/obj/item/weapon/material/wear_fraction()
	if (!tool_parts_split())
		return ..()
	sync_tool_parts()
	return min(tool_head_condition, tool_handle_condition, tool_binding_condition)

// Sharpening restores the head only; strain shrinks only the head's ceiling,
// leaving handle and lashing lifetime intact.
/obj/item/weapon/material/too_worn_to_repair(strain = 0)
	if (!tool_parts_split())
		return ..()
	var/head_life = tool_head_life()
	return head_life - min(strain, head_life * 0.1) < 1

/obj/item/weapon/material/repair_wear(amount, strain = 0)
	if (!tool_parts_split())
		return ..()
	sync_tool_parts()
	if (too_worn_to_repair(strain) || tool_head_condition >= 1)
		return FALSE
	var/head_life = tool_head_life()
	head_life -= min(strain, head_life * 0.1)
	tool_head_max = head_life
	tool_head_condition = min(1, tool_head_condition + amount / max(1, head_life))
	health = maxhealth * min(tool_head_condition, tool_handle_condition, tool_binding_condition)
	return TRUE

/// TRUE when the head is as good as it gets: nothing to sharpen.
/obj/item/weapon/material/proc/tool_head_full()
	if (!tool_parts_split())
		return health >= maxhealth
	sync_tool_parts()
	return tool_head_condition >= 1

/// Examine line for the parts.
/obj/item/weapon/material/proc/examine_tool_parts(mob/user)
	if (!tool_parts_split())
		return
	sync_tool_parts()
	var/lashing = tool_head_lashed() ? " <b>Lashing:</b> [round(100 * tool_binding_condition)]%." : ""
	to_chat(user, "<b>Head condition:</b> [round(100 * tool_head_condition)]%. <b>Handle condition:</b> [round(100 * tool_handle_condition)]%.[lashing]")

/// The hatchet's lashing condition, 1 when it has none or it is untracked.
/obj/item/weapon/material/hatchet/proc/hatchet_lashing()
	return isnull(tool_binding_condition) ? 1 : tool_binding_condition

/// A hatchet with a lashed head (flint, stone, bone) wears its lashing too.
/obj/item/weapon/material/hatchet/proc/wear_hatchet_lashing(amount)
	if (tool_head_lashed())
		tool_binding_condition = max(0, hatchet_lashing() - amount / max(1, hatchet_handle_max * TOOL_BINDING_LIFE))

/// Click hook (machine_click_maintain): sinew, rope or crude twine used on a
/// tool with a worn lashing lashes it again. TRUE when handled.
/proc/tool_relash(obj/item/stack/S, obj/item/weapon/material/M, mob/living/human/H)
	if (!istype(M) || !istype(H) || !is_tool_binding(S))
		return FALSE
	if (!M.tool_lashing_ready() || !M.tool_head_lashed())
		return FALSE
	if (!isnull(M.tool_binding_condition) && M.tool_binding_condition >= 1)
		to_chat(H, SPAN_NOTICE("The lashing of \the [M] is still tight."))
		return TRUE
	H.visible_message(SPAN_NOTICE("[H] starts lashing the head of \the [M] tight again."))
	if (!do_after(H, TOOL_RELASH_TIME, M) || QDELETED(M) || QDELETED(S) || !S.use(1))
		return TRUE
	M.tool_binding_condition = 1
	M.tool_parts_refresh()
	to_chat(H, SPAN_NOTICE("You lash the head of \the [M] tight again."))
	return TRUE

#undef TOOL_HEAD_LIFE
#undef TOOL_BINDING_LIFE
#undef TOOL_RELASH_TIME
