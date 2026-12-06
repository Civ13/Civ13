// Inspect Weapon window: one place to see a weapon's attachments and internal
// parts, what each part you carry would change, and to fit, remove or salvage
// them. The window only asks; install_configuration, remove_configuration,
// firearm_install, firearm_remove and firearm_salvage keep every rule.

#define WEAPON_INSPECT_KEY "inspect"

/obj/item/weapon/gun
	/// Gun part waiting for its salvage to be confirmed in the Inspect Weapon window.
	var/tmp/obj/item/weapon/gun_component/inspect_pending_salvage = null

/obj/item/weapon/gun/persistence_runtime_var(key)
	return key == "inspect_pending_salvage" || ..()

/obj/item/weapon/gun/verb/inspect_weapon()
	set name = "Inspect Weapon"
	set desc = "See this weapon's attachments and parts, and fit or remove them."
	set category = null
	weapon_inspect(usr)

/// Returns the attachment slot bits this weapon has, fitted or free.
/obj/item/weapon/gun/proc/weapon_inspect_slots()
	. = attachment_slots
	for (var/obj/item/P in configuration_parts())
		. |= configuration_slot(P)
	if (optic_rail || scope)
		. |= ATTACH_SCOPE

/// Returns the socket ids the window shows for this weapon, in display order.
/obj/item/weapon/gun/proc/weapon_inspect_sockets()
	. = list()
	var/slots = weapon_inspect_slots()
	if (slots & ATTACH_SCOPE)
		. += "optic"
		var/obj/item/weapon/gun_mount/M = /obj/item/weapon/gun_mount
		if (optic_rail || ((initial(M.input_mount) in scope_mounts) && !(initial(M.output_mount) in scope_mounts)))
			. += "rail"
	if (slots & ATTACH_BARREL)
		. += "muzzle"
	if (slots & ATTACH_UNDER)
		. += "under"

/// Returns the player-facing label of socket id.
/proc/weapon_inspect_socket_label(id)
	switch (id)
		if ("optic") return "Optic"
		if ("rail") return "Rail adapter"
		if ("muzzle") return "Muzzle"
		if ("under") return "Underbarrel"
	return "Part"

/// Returns the part fitted in socket id, or null.
/obj/item/weapon/gun/proc/weapon_inspect_socket_part(id)
	if (id == "rail")
		return (optic_rail && optic_rail.loc == src) ? optic_rail : null
	var/want = id == "optic" ? ATTACH_SCOPE : (id == "muzzle" ? ATTACH_BARREL : (id == "under" ? ATTACH_UNDER : 0))
	if (!want)
		return null
	for (var/obj/item/P in configuration_parts())
		if (configuration_slot(P) == want && !istype(P, /obj/item/weapon/attachment/scope/iron_sights))
			return P
	return null

/// Returns the socket id part P goes into, or null.
/proc/weapon_inspect_socket_for(obj/item/P)
	if (istype(P, /obj/item/weapon/gun_mount))
		return "rail"
	if (istype(P, /obj/item/weapon/gun/launcher/grenade/underslung) || istype(P, /obj/item/weapon/attachment/under))
		return "under"
	if (istype(P, /obj/item/weapon/attachment))
		var/obj/item/weapon/attachment/A = P
		switch (A.attachment_type)
			if (ATTACH_SCOPE) return "optic"
			if (ATTACH_BARREL) return "muzzle"
			if (ATTACH_UNDER) return "under"
	return null

/// Returns the tool socket id needs, as text.
/proc/weapon_inspect_socket_tool(id)
	switch (id)
		if ("optic", "rail") return "screwdriver"
		if ("under") return "firearm bench"
	return "by hand"

/// Returns the loose attachments H carries in hands, worn slots or carried bags.
/obj/item/weapon/gun/proc/weapon_inspect_carried(mob/living/human/H)
	. = list()
	var/list/places = list(H)
	for (var/obj/item/weapon/storage/S in H)
		places += S
	for (var/atom/A in places)
		for (var/obj/item/P in A)
			if (P == src || QDELETED(P))
				continue
			if (istype(P, /obj/item/weapon/attachment))
				var/obj/item/weapon/attachment/T = P
				if (T.A_attached || istype(T, /obj/item/weapon/attachment/scope/iron_sights))
					continue
				. += P
			else if (istype(P, /obj/item/weapon/gun/launcher/grenade/underslung))
				var/obj/item/weapon/gun/launcher/grenade/underslung/L = P
				if (!L.A_attached)
					. += P
			else if (istype(P, /obj/item/weapon/gun_mount))
				. += P

/// Returns why H cannot remove the part in socket id now, or null when they can.
/obj/item/weapon/gun/proc/weapon_inspect_remove_reason(id, mob/living/human/H)
	var/obj/item/P = weapon_inspect_socket_part(id)
	if (!P)
		return "nothing is fitted"
	if (gun_work_busy || configuration_part_busy(P))
		return "someone is already working on it"
	if (P == optic_rail && P.contents.len)
		return "remove the optic first"
	if (!configuration_actor(H))
		return "hold the weapon to work on it"
	if (!configuration_unloaded())
		return "unload it first"
	return configuration_tool_reason(P, H)

/// Returns handling as a whole percentage.
/proc/weapon_inspect_percent(value)
	return "[round(value * 100)]%"

/// Returns weight in kilograms as short text.
/proc/weapon_inspect_kg(value)
	return "[round(value, 0.01)] kg"

/// Returns text describing how fitting or removing a part moves handling and weight from now to stats.
/obj/item/weapon/gun/proc/weapon_inspect_delta(list/stats)
	return "handling [weapon_inspect_percent(ergonomics)] to [weapon_inspect_percent(stats["ergonomics"])], weight [weapon_inspect_kg(weight)] to [weapon_inspect_kg(stats["weight"])]"

/// Returns the stats this weapon would have with part P fitted. Pure.
/obj/item/weapon/gun/proc/weapon_inspect_fit_stats(obj/item/P)
	var/rail = (optic_rail && optic_rail.loc == src) ? optic_rail.weight : 0
	var/list/parts = configuration_parts()
	if (istype(P, /obj/item/weapon/gun_mount))
		rail = P.weight
	else
		parts += P
	return configuration_stats_for(parts, rail)

/// Returns the stats this weapon would have with part P removed. Pure.
/obj/item/weapon/gun/proc/weapon_inspect_remove_stats(obj/item/P)
	var/rail = (optic_rail && optic_rail.loc == src && P != optic_rail) ? optic_rail.weight : 0
	var/list/parts = configuration_parts()
	parts -= P
	return configuration_stats_for(parts, rail)

/// Sends part P's picture to H and returns its file name for a panel item, or null.
/obj/item/weapon/gun/proc/weapon_inspect_image(obj/item/P, mob/living/human/H)
	if (!H.client || !P.icon || !P.icon_state)
		return null
	var/file_name = "weapon_inspect_[md5("[P.icon]|[P.icon_state]")].png"
	H << browse_rsc(icon(P.icon, P.icon_state, SOUTH, 1), file_name)
	return file_name

/// Builds the Inspect Weapon window sections for H.
/obj/item/weapon/gun/proc/weapon_inspect_sections(mob/living/human/H)
	initialize_configuration()
	var/list/sections = list()
	var/unloaded = configuration_unloaded()
	var/screwdriver = !!(locate(/obj/item/weapon/screwdriver) in H)
	var/bench = configuration_bench(H)
	// What the weapon is now, then what the player needs before changing it.
	var/list/status = list()
	if (firearm_parts_ready())
		var/block = firearm_fire_block()
		status += list(panel_row("Fires", block ? "No - [block]" : "Yes", block ? "warn" : "good"))
	if (istype(src, /obj/item/weapon/gun/projectile))
		var/obj/item/weapon/gun/projectile/G = src
		if (G.caliber)
			status += list(panel_row("Cartridge", firearm_caliber_text(G.caliber)))
	status += list(panel_row("Handling", weapon_inspect_percent(ergonomics)),
		panel_row("Weight", weapon_inspect_kg(weight)))
	sections += list(panel_section("Status", rows = status))
	sections += list(panel_section("To work on it", rows = list(
		panel_row("Ammunition", unloaded ? "Unloaded" : "Loaded - unload it first", unloaded ? "good" : "warn"),
		panel_row("Screwdriver", screwdriver ? "Carried" : "Not carried", screwdriver ? "good" : "muted"),
		panel_row("Firearm bench", bench ? "Next to you" : "Not next to you", bench ? "good" : "muted"))))

	var/list/sockets = weapon_inspect_sockets()
	var/list/socket_rows = list()
	var/list/screwdriver_slots = list()
	var/list/bench_slots = list()
	var/list/hand_slots = list()
	for (var/id in sockets)
		var/obj/item/P = weapon_inspect_socket_part(id)
		var/label = weapon_inspect_socket_label(id)
		switch (weapon_inspect_socket_tool(id))
			if ("screwdriver") screwdriver_slots += lowertext(label)
			if ("firearm bench") bench_slots += lowertext(label)
			else hand_slots += lowertext(label)
		if (!P)
			socket_rows += list(panel_row(label, "Empty", "muted"))
			continue
		var/reason = weapon_inspect_remove_reason(id, H)
		var/value = reason ? "[P.name] - can't remove: [reason]" : "[P.name] - without it: [weapon_inspect_delta(weapon_inspect_remove_stats(P))]"
		socket_rows += list(panel_row(label, value, null, list(panel_button("Remove", "remove", id, !!reason))))
	if (attachment_slots & ATTACH_IRONSIGHTS)
		socket_rows += list(panel_row("Iron sights", "Built in", "muted"))
	// The tool each slot needs is said once here, so the row labels stay short.
	var/list/socket_tools = list()
	if (screwdriver_slots.len)
		socket_tools += "[capitalize(jointext(screwdriver_slots, " and "))] [screwdriver_slots.len > 1 ? "need" : "needs"] a screwdriver."
	if (hand_slots.len)
		socket_tools += "[capitalize(jointext(hand_slots, " and "))] [hand_slots.len > 1 ? "fit" : "fits"] by hand."
	if (bench_slots.len)
		socket_tools += "[capitalize(jointext(bench_slots, " and "))] [bench_slots.len > 1 ? "need" : "needs"] a firearm bench."
	sections += list(panel_section("Attachments", notes = socket_tools.len ? list(jointext(socket_tools, " ")) : null, rows = socket_rows, empty = "This weapon takes no attachments."))

	if (sockets.len)
		var/list/items = list()
		var/list/carried = weapon_inspect_carried(H)
		for (var/obj/item/P in carried)
			var/id = weapon_inspect_socket_for(P)
			var/reason = configuration_block_reason(P, H)
			if (istype(P, /obj/item/weapon/attachment/scope) && !optic_rail && ("rail" in sockets))
				var/obj/item/weapon/attachment/scope/O = P
				var/obj/item/weapon/gun_mount/M = /obj/item/weapon/gun_mount
				if (O.mount == initial(M.output_mount) && reason == "needs a [O.mount] mount")
					reason = "fit a rail adapter first"
			var/detail
			if (reason)
				detail = "Can't fit: [reason]."
			else
				detail = "Fits the [lowertext(weapon_inspect_socket_label(id))]: [weapon_inspect_delta(weapon_inspect_fit_stats(P))]."
			items += list(panel_item(P.name, detail, list(panel_button("Fit", "fit", "\ref[P]", !!reason)), weapon_inspect_image(P, H)))
		sections += list(panel_section("Attachments you carry", items = items, empty = "You carry no weapon attachments."))

	if (firearm_parts_ready())
		var/list/rows = list()
		var/list/bench_parts = list()
		var/list/hand_parts = list()
		for (var/slot in firearm_slot_order)
			var/datum/firearm_component/C = firearm_part(slot)
			var/label = capitalize(slot)
			if (firearm_slot_needs_bench(slot))
				bench_parts += slot
			else
				hand_parts += slot
			if (C)
				var/can = firearm_work_access(H, slot) && !gun_work_busy
				rows += list(panel_row(label, "[C.name], [round(firearm_part_condition[slot] * 100)]% condition", null,
					list(panel_button("Remove", "part_remove", slot, !can))))
			else
				rows += list(panel_row(label, (slot in firearm_required_slots) ? "Missing" : "Empty - optional", (slot in firearm_required_slots) ? "warn" : "muted"))
		var/datum/firearm_component/feed = firearm_part(FIREARM_SLOT_FEED)
		var/list/part_tools = list()
		if (hand_parts.len)
			part_tools += "[capitalize(jointext(hand_parts, " and "))] [hand_parts.len > 1 ? "swap" : "swaps"] by hand."
		if (bench_parts.len)
			part_tools += "[capitalize(jointext(bench_parts, " and "))] [bench_parts.len > 1 ? "need" : "needs"] a firearm bench."
		var/list/notes = list(jointext(part_tools, " "))
		if (feed && feed.good_mags && feed.good_mags.len)
			var/list/mags = list()
			for (var/mag_type in feed.good_mags)
				var/obj/item/M = mag_type
				mags += initial(M.name)
			notes += "Takes: [jointext(mags, ", ")]."
		sections += list(panel_section("Internal parts", notes = notes, rows = rows))

		var/list/items = list()
		if (inspect_pending_salvage && (QDELETED(inspect_pending_salvage) || inspect_pending_salvage.loc != H))
			inspect_pending_salvage = null
		for (var/obj/item/weapon/gun_component/P in firearm_carried_parts(H))
			var/list/detail = list("[round(P.condition * 100)]% condition.")
			var/datum/firearm_component/C = firearm_component_def(P.component_id)
			var/fit_block = firearm_install_block(P)
			if (!fit_block && C && !firearm_work_access(H, C.slot))
				fit_block = firearm_slot_needs_bench(C.slot) ? "needs a firearm bench next to you, an unloaded weapon in hand" : "unload and hold the weapon"
			if (fit_block)
				detail += "Can't fit: [fit_block]."
			if (C && C.family == firearm_family)
				var/list/preview = firearm_fit_preview(P)
				if (preview)
					var/handling_now = round(firearm_assembly_handling(firearm_part_ids) * 100)
					var/handling_then = round(preview["handling"] * 100)
					detail += "With it fitted: handling [handling_now == handling_then ? "stays [handling_now]%" : "[handling_now]% to [handling_then]%"], [preview["fire_block"] ? "would not fire - [preview["fire_block"]]" : "fires [firearm_caliber_text(preview["caliber"])]"]."
			var/list/buttons = list(panel_button("Fit", "part_fit", "\ref[P]", !!fit_block))
			var/can_salvage = bench && P.loc == H
			if (P == inspect_pending_salvage)
				detail += firearm_salvage_preview(P)
				buttons += list(panel_button("Confirm salvage", "part_salvage_confirm", "\ref[P]"), panel_button("Cancel", "part_salvage_cancel"))
			else
				buttons += list(panel_button("Salvage", "part_salvage", "\ref[P]", !can_salvage))
				if (!can_salvage)
					detail += P.loc == H ? "Salvage at a firearm bench." : "Take it out of your bag to salvage it."
			items += list(panel_item(P.name, jointext(detail, " "), buttons, weapon_inspect_image(P, H)))
		sections += list(panel_section("Internal parts you carry", items = items, empty = "You carry no internal parts."))
	return sections

/// Opens or refreshes the Inspect Weapon window for user.
/obj/item/weapon/gun/proc/weapon_inspect(mob/living/human/user, datum/nanoui/ui = null, force_open = TRUE)
	if (!istype(user) || (!user.client && !(islist(agent_characters) && agent_screen_viewer(user))))
		return
	open_panel(user, "Inspect: [name]", 560, 700, weapon_inspect_sections(user),
		list("Hold the weapon unloaded to change it. Parts are taken from your hands, pockets or bags. Removed parts go to a free hand or a bag."),
		ui_key = WEAPON_INSPECT_KEY, ui = ui, force_open = force_open)

/obj/item/weapon/gun/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	if (ui_key == WEAPON_INSPECT_KEY)
		return weapon_inspect(user, ui, force_open)
	return ..()

/obj/item/weapon/gun/ui_actions(ui_key)
	if (ui_key == WEAPON_INSPECT_KEY)
		return list("fit", "remove", "part_fit", "part_remove", "part_salvage", "part_salvage_confirm", "part_salvage_cancel")
	return ..()

/obj/item/weapon/gun/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	if (!ui || ui.ui_key != WEAPON_INSPECT_KEY)
		return ..()
	weapon_inspect_act(user, action, "[params["value"]]")
	return TRUE

/// Handles one Inspect Weapon window press by H. Returns TRUE when the work was done.
/obj/item/weapon/gun/proc/weapon_inspect_act(mob/living/human/H, action, value)
	if (!istype(H) || H.stat || loc != H)
		return FALSE
	switch (action)
		if ("fit")
			var/obj/item/P = locate(value)
			if (!P || !(P in weapon_inspect_carried(H)))
				return FALSE
			var/reason = configuration_block_reason(P, H)
			if (reason)
				to_chat(H, SPAN_WARNING("You can't fit [P.name]: [reason]."))
				return FALSE
			return install_configuration(P, H)
		if ("remove")
			if (!(value in weapon_inspect_sockets()))
				return FALSE
			var/obj/item/P = weapon_inspect_socket_part(value)
			var/reason = weapon_inspect_remove_reason(value, H)
			if (reason)
				to_chat(H, SPAN_WARNING("You can't remove that: [reason]."))
				return FALSE
			return remove_configuration(P, H)
		if ("part_fit")
			return firearm_panel_act(H, list("firearm_action" = "fit", "part" = value))
		if ("part_remove")
			return firearm_panel_act(H, list("firearm_action" = "remove", "slot" = value))
		if ("part_salvage")
			return firearm_panel_act(H, list("firearm_action" = "salvage", "part" = value))
		if ("part_salvage_confirm")
			return firearm_panel_act(H, list("firearm_action" = "salvage_confirm", "part" = value))
		if ("part_salvage_cancel")
			inspect_pending_salvage = null
			return TRUE
	return FALSE

#undef WEAPON_INSPECT_KEY
