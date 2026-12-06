// Parts cabinet: a workshop cabinet of small labelled drawers that keeps
// crafting components - machine parts (gear sets, shafts, bushings, springs,
// drive belts, wheels), tool and weapon heads, wood handles, wooden dowel sets,
// arrowheads and bindings - and dispenses them one at a time. It is a storage
// container, so it opens the storage window and takes Dump Out and locks.
// Its drawers are labelled, so anyone at it knows what it holds without
// searching, and benches and hand crafting within reach draw from it like any
// other container (craft_storage.dm).
// Made by joinery (planks and dowel sets): config/crafting/furniture_joinery.json.
// Sprite: icons/obj/parts_cabinet.dmi, drawn by tests/sprites/create_parts_cabinet.py.

#define PARTS_CABINET_OPEN "Open the drawers"

/obj/structure/storage_container/parts_cabinet
	name = "parts cabinet"
	desc = "A cabinet of small labelled drawers for crafting parts: gears, shafts, bushings, springs, belts, wheels, tool heads, handles, dowels, arrowheads and bindings. Take a part from it with an empty hand."
	icon = 'icons/obj/parts_cabinet.dmi'
	icon_state = "parts_cabinet"
	base_state = "parts_cabinet"
	density = TRUE
	slots = 24
	max_item_size = ITEM_SIZE_NORMAL
	max_space = 48
	dump_time = 20

/// Returns TRUE when item I is a crafting component a parts cabinet keeps.
/proc/parts_cabinet_takes(obj/item/I)
	if (!istype(I))
		return FALSE
	if (istype(I, /obj/item/machine_part) || istype(I, /obj/item/weapon/material/part) || istype(I, /obj/item/weapon/material/handle))
		return TRUE
	if (istype(I, /obj/item/stack/wooden_dowels) || istype(I, /obj/item/stack/arrowhead))
		return TRUE
	return is_tool_binding(I)

/obj/structure/storage_container/parts_cabinet/internal_storage_accepts(obj/item/W, stop_messages = FALSE)
	if (!parts_cabinet_takes(W))
		if (!stop_messages)
			to_chat(usr, SPAN_WARNING("\The [src] is for crafting parts: machine parts, heads, handles, dowels, arrowheads and bindings."))
		return FALSE
	return ..()

/obj/structure/storage_container/parts_cabinet/examine(mob/user, distance = -1)
	..()
	var/list/kinds = parts_cabinet_kinds()
	if (!kinds.len)
		return
	var/list/names = list()
	for (var/key in kinds)
		var/list/kind = kinds[key]
		names += "[kind["count"]] [kind["name"]]"
	to_chat(user, SPAN_NOTICE("The labels read: [english_list(names)]."))

// What the drawers hold, one entry per kind of thing:
// "type|name" -> list("name", "count", "item" = the first one).
/// Returns the kinds of thing in the cabinet with how many of each.
/obj/structure/storage_container/parts_cabinet/proc/parts_cabinet_kinds()
	. = list()
	ensure_storage()
	for (var/obj/item/I in storage.contents)
		var/key = "[I.type]|[I.name]"
		var/list/kind = .[key]
		var/count = istype(I, /obj/item/stack) ? I:amount : 1
		if (!kind)
			.[key] = list("name" = I.name, "count" = count, "item" = I)
		else
			kind["count"] += count

/// Returns the first item of the kind named by key still in the cabinet, or null.
/obj/structure/storage_container/parts_cabinet/proc/parts_cabinet_find(key)
	ensure_storage()
	for (var/obj/item/I in storage.contents)
		if ("[I.type]|[I.name]" == key)
			return I
	return null

// An empty hand at the cabinet picks a part from its drawers; anything held
// goes in (the storage container's own attackby). Players without the modern
// picker, and agents, get the storage window or strip as before.
/obj/structure/storage_container/parts_cabinet/attack_hand(mob/user)
	if (!ishuman(user) || !user.Adjacent(src) || !storage_access_allowed(user))
		return
	var/mob/living/human/H = user
	ensure_storage()
	var/list/kinds = parts_cabinet_kinds()
	if (!kinds.len || !H.client || H.client.modern_ui_failed)
		return ..()
	var/list/rows = list(picker_option(PARTS_CABINET_OPEN, "Open the storage window to sort, put away or take several things."))
	for (var/key in kinds)
		var/list/kind = kinds[key]
		var/obj/item/I = kind["item"]
		var/count_text = istype(I, /obj/item/stack) ? "[kind["count"]] in the drawer" : "[kind["count"]] in the drawer[kind["count"] == 1 ? "" : "s"]"
		rows += list(picker_option(capitalize(kind["name"]), null, I, list(count_text), null, key))
	var/picked = pick_option(H, "Take a part from \the [src].", name, rows)
	if (!picked || QDELETED(src) || QDELETED(H) || !H.Adjacent(src) || !storage_access_allowed(H))
		return
	if (picked == PARTS_CABINET_OPEN)
		storage.open(H)
		return
	dispense(H, picked)

/// Hands H one part of the kind key: a single part, or a whole stack of dowels, arrowheads or binding. Returns it, or null.
/obj/structure/storage_container/parts_cabinet/proc/dispense(mob/living/human/H, key)
	if (H.get_active_hand() && H.get_inactive_hand())
		to_chat(H, SPAN_WARNING("Free a hand to take something from \the [src]."))
		return null
	var/obj/item/I = parts_cabinet_find(key)
	if (!I)
		to_chat(H, SPAN_WARNING("That drawer is empty now."))
		return null
	if (!do_after(H, 5, src) || QDELETED(src) || !H.Adjacent(src) || !storage_access_allowed(H))
		return null
	if (QDELETED(I) || I.loc != storage)
		I = parts_cabinet_find(key)
		if (!I)
			return null
	storage_mark_seen(I, H)
	if (!craft_storage_take_to_hand(H, I))
		return null
	update_icon()
	to_chat(H, SPAN_NOTICE("You take \the [I] from \the [src]."))
	return I

#undef PARTS_CABINET_OPEN
