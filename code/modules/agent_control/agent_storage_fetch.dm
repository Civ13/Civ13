// Agents and storage (craft_storage.dm): what chests, baskets, racks, open
// crates and parts cabinets hold, as far as the character knows, and taking a
// thing out of one into the empty active hand, as a player does by clicking it
// in the opened storage window. The autopilot's "fetch" step walks to the
// container first (tools/agent-control/autopilot.py).

/// Returns the storage a structure or loose bag keeps its things in, or null.
/proc/agent_storage_holder(atom/A)
	if (istype(A, /obj/structure))
		return storage_window_structure_holder(A)
	if (istype(A, /obj/item/weapon/storage) && isturf(A.loc))
		return A
	return null

// What a container within sight holds, limited to what H has seen in it (a
// parts cabinet's labelled drawers are always known). Stacks give their amount.
/// Returns up to limit rows (ref, name, amount for stacks) for the known things in container S.
/proc/agent_known_contents(mob/living/human/H, atom/S, limit = 12)
	. = list()
	if (!istype(H) || !S || !storage_window_access(H, S))
		return
	for (var/obj/item/I in S.contents)
		if (!craft_storage_item_usable(H, I, S))
			continue
		var/list/row = list("ref" = agent_ref(I), "name" = I.name)
		if (istype(I, /obj/item/stack))
			var/obj/item/stack/ST = I
			row["amount"] = ST.amount
		. += list(row)
		if (length(.) >= limit)
			break

// A click on a thing inside a chest, rack, open crate or parts cabinet beside
// the character takes it into the empty active hand. FALSE leaves the click to
// the usual ClickOn path (bags, carried storage, anything else).
/// Returns TRUE when a plain click by H on target should take it out of a structure's storage beside H.
/proc/agent_structure_storage_click(mob/living/human/H, atom/target)
	if (!istype(H) || !istype(target, /obj/item) || H.get_active_hand())
		return FALSE
	var/atom/S = craft_storage_holder_of(H, target)
	return S && (istype(S, /obj/structure/closet) || istype(S.loc, /obj/structure))

/// Takes target out of a structure's storage next to H into the empty active hand. Returns TRUE when it is held.
/proc/agent_take_from_structure_storage(mob/living/human/H, atom/target)
	if (!agent_structure_storage_click(H, target))
		return FALSE
	var/obj/item/I = target
	var/atom/S = I.loc
	if (!do_after(H, 5, S) || !agent_structure_storage_click(H, I))
		return FALSE
	storage_mark_seen(I, H)
	return craft_storage_take_to_hand(H, I)
