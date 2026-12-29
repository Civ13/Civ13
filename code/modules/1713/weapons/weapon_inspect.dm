// Inspect Weapon window: one place to see a weapon's attachments and internal
// parts, what each part you carry would change, and to fit, remove or salvage
// them. The window only asks; install_configuration, remove_configuration,
// firearm_install, firearm_remove and firearm_salvage keep every rule.

#define WEAPON_INSPECT_KEY "inspect"

/obj/item/weapon/gun
	/// Gun part waiting for its salvage to be confirmed in the Inspect Weapon window.
	var/tmp/obj/item/weapon/gun_component/inspect_pending_salvage = null
	/// Optional per-type socket positions on the weapon picture: id = list(x, y) as fractions from the top left.
	var/list/inspect_anchors = null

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
	. = configuration_capacity(.)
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
	if (slots & ATTACH_BAYONET)
		. += "bayonet"
	if (slots & ATTACH_UNDER)
		. += "under"

/// Returns the player-facing label of socket id.
/proc/weapon_inspect_socket_label(id)
	switch (id)
		if ("optic") return "Optic"
		if ("rail") return "Rail adapter"
		if ("muzzle") return "Muzzle"
		if ("bayonet") return "Bayonet"
		if ("under") return "Underbarrel"
	return "Part"

/// Returns the part fitted in socket id, or null.
/obj/item/weapon/gun/proc/weapon_inspect_socket_part(id)
	if (id == "rail")
		return (optic_rail && optic_rail.loc == src) ? optic_rail : null
	var/want = weapon_inspect_socket_bit(id)
	if (!want)
		return null
	for (var/obj/item/P in configuration_parts())
		if (configuration_slot(P) == want && !istype(P, /obj/item/weapon/attachment/scope/iron_sights))
			return P
	return null

/// Returns the attachment slot bit of socket id, or 0 for the rail and unknown ids.
/proc/weapon_inspect_socket_bit(id)
	switch (id)
		if ("optic") return ATTACH_SCOPE
		if ("muzzle") return ATTACH_BARREL
		if ("bayonet") return ATTACH_BAYONET
		if ("under") return ATTACH_UNDER
	return 0

/// Returns the socket id part P goes into, or null.
/proc/weapon_inspect_socket_for(obj/item/P)
	if (istype(P, /obj/item/weapon/gun_mount))
		return "rail"
	if (istype(P, /obj/item/weapon/gun/launcher/grenade/underslung) || istype(P, /obj/item/weapon/attachment/under))
		return "under"
	if (istype(P, /obj/item/weapon/attachment/bayonet))
		return "bayonet"
	if (istype(P, /obj/item/weapon/attachment))
		var/obj/item/weapon/attachment/A = P
		switch (A.attachment_type)
			if (ATTACH_SCOPE) return "optic"
			if (ATTACH_BARREL) return "muzzle"
			if (ATTACH_BAYONET) return "bayonet"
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

/// Sends the picture of icon_file/state to H once per viewer and returns its file name, or "".
/proc/weapon_inspect_picture(mob/living/human/H, icon_file, state)
	var/client/C = H.client
	var/datum/agent_character/discord/play = discord_play_session(H)
	if ((!C && !play) || !icon_file || !istext(state))
		return ""
	// Same key and file name as the storage window, so the two share pictures.
	var/key = "[icon_file]|[state]"
	if (play)
		var/file_name = "stor_[md5(key)].png"
		return play.show_picture(file_name, icon_file, state) ? file_name : ""
	if (!islist(C.storage_icon_cache))
		C.storage_icon_cache = list()
	var/known = C.storage_icon_cache[key]
	if (known)
		return known == "-" ? "" : known
	var/icon/pic = icon(icon_file, state, SOUTH, 1)
	if (!pic)
		C.storage_icon_cache[key] = "-"
		return ""
	var/file_name = "stor_[md5(key)].png"
	C << browse_rsc(pic, file_name)
	C.storage_icon_cache[key] = file_name
	return file_name

/// Sends this weapon's current look, fitted attachments included, to H and returns its file name, or "".
/obj/item/weapon/gun/proc/weapon_inspect_diagram_picture(mob/living/human/H)
	var/client/C = H.client
	if (!C || !icon || !istext(icon_state))
		return ""
	var/list/key_parts = list("[icon]", icon_state)
	for (var/obj/item/P in configuration_parts())
		key_parts += "[P.type]"
	if (optic_rail)
		key_parts += "[optic_rail.type]"
	var/key = "winsp|[jointext(key_parts, "|")]"
	if (!islist(C.storage_icon_cache))
		C.storage_icon_cache = list()
	var/known = C.storage_icon_cache[key]
	if (known)
		return known
	var/file_name = "winsp_[md5(key)].png"
	C << browse_rsc(getFlatIcon(src, SOUTH), file_name)
	C.storage_icon_cache[key] = file_name
	return file_name

/// Returns where socket id sits on the weapon picture, list(x, y) as fractions from the top left.
/obj/item/weapon/gun/proc/weapon_inspect_anchor(id)
	if (islist(inspect_anchors) && islist(inspect_anchors[id]))
		return inspect_anchors[id]
	// Most gun sprites lie diagonally: stock bottom left, muzzle top right.
	switch (id)
		if ("optic") return list(0.56, 0.3)
		if ("rail") return list(0.46, 0.4)
		if ("muzzle") return list(0.9, 0.1)
		if ("bayonet") return list(0.82, 0.24)
		if ("under") return list(0.72, 0.44)
		if ("action") return list(0.46, 0.5)
		if ("barrel") return list(0.74, 0.26)
		if ("feed") return list(0.42, 0.68)
		if ("furniture") return list(0.16, 0.84)
	return list(0.5, 0.5)

/// Returns the reason a carried attachment P can't be fitted by H, with the rail hint, or null.
/obj/item/weapon/gun/proc/weapon_inspect_fit_reason(obj/item/P, mob/living/human/H, list/sockets)
	. = configuration_block_reason(P, H)
	if (istype(P, /obj/item/weapon/attachment/scope) && !optic_rail && ("rail" in sockets))
		var/obj/item/weapon/attachment/scope/O = P
		var/obj/item/weapon/gun_mount/M = /obj/item/weapon/gun_mount
		if (O.mount == initial(M.output_mount) && . == "needs a [O.mount] mount")
			. = "fit a rail adapter first"

/// Returns the Inspect Weapon window data for H. Pure apart from sending pictures.
/obj/item/weapon/gun/proc/weapon_inspect_data(mob/living/human/H)
	initialize_configuration()
	var/unloaded = configuration_unloaded()
	var/screwdriver = !!(locate(/obj/item/weapon/screwdriver) in H)
	var/bench = configuration_bench(H)
	// Someone else's weapon, or one lying nearby, can be looked at but not changed.
	var/readonly = loc != H
	var/list/data = list("name" = name, "image" = weapon_inspect_diagram_picture(H), "busy" = gun_work_busy ? 1 : 0,
		"handling" = round(ergonomics * 100), "weight" = round(weight, 0.01), "readonly" = readonly ? 1 : 0,
		"bench" = bench ? "[bench]" : null)
	if (readonly)
		var/mob/holder = loc
		data["where"] = istype(holder) ? "Held by [holder.name]. You can look but not change it." : "Pick it up to change it."
	var/list/status = list()
	if (firearm_parts_ready())
		var/block = firearm_fire_block()
		status += list(list("label" = "Fires", "value" = block ? "No - [block]" : "Yes", "tone" = block ? "warn" : "good"))
	if (istype(src, /obj/item/weapon/gun/projectile))
		var/obj/item/weapon/gun/projectile/G = src
		if (G.caliber)
			status += list(list("label" = "Cartridge", "value" = firearm_caliber_text(G.caliber)))
	status += list(list("label" = "Handling", "value" = weapon_inspect_percent(ergonomics)), list("label" = "Weight", "value" = weapon_inspect_kg(weight)))
	data["status"] = status
	if (!readonly) data["needs"] = list(
		list("label" = "Ammunition", "value" = unloaded ? "Unloaded" : "Loaded - unload it first", "tone" = unloaded ? "good" : "warn"),
		list("label" = "Screwdriver", "value" = screwdriver ? "Carried" : "Not carried", "tone" = screwdriver ? "good" : "muted"),
		list("label" = "Firearm bench", "value" = bench ? "Next to you" : "Not next to you", "tone" = bench ? "good" : "muted"))

	var/list/socket_ids = weapon_inspect_sockets()
	var/list/sockets = list()
	for (var/id in socket_ids)
		var/obj/item/P = weapon_inspect_socket_part(id)
		var/list/anchor = weapon_inspect_anchor(id)
		var/tool = weapon_inspect_socket_tool(id)
		// ready: the tool this slot needs is at hand, so it can be worked on here and now.
		var/ready = !readonly && (tool == "by hand" || (tool == "screwdriver" && screwdriver) || (tool == "firearm bench" && bench))
		var/list/row = list("id" = id, "label" = weapon_inspect_socket_label(id), "tool" = tool, "ready" = ready ? 1 : 0, "x" = anchor[1], "y" = anchor[2])
		if (id == "rail")
			row["parent"] = "optic"
		if (P && readonly)
			row["part"] = list("name" = P.name, "image" = weapon_inspect_picture(H, P.icon, P.icon_state))
		else if (P)
			var/reason = weapon_inspect_remove_reason(id, H)
			row["part"] = list("name" = P.name, "image" = weapon_inspect_picture(H, P.icon, P.icon_state), "block" = reason,
				"preview" = reason ? null : "Without it: [weapon_inspect_delta(weapon_inspect_remove_stats(P))]")
		sockets += list(row)
	data["sockets"] = sockets
	data["iron_sights"] = (attachment_slots & ATTACH_IRONSIGHTS) ? 1 : 0

	var/list/carried = list()
	if (socket_ids.len && !readonly)
		for (var/obj/item/P in weapon_inspect_carried(H))
			var/id = weapon_inspect_socket_for(P)
			var/reason = weapon_inspect_fit_reason(P, H, socket_ids)
			carried += list(list("ref" = "\ref[P]", "name" = P.name, "image" = weapon_inspect_picture(H, P.icon, P.icon_state),
				"socket" = (id in socket_ids) ? id : null, "block" = reason,
				"preview" = reason ? null : "Fits the [lowertext(weapon_inspect_socket_label(id))]: [weapon_inspect_delta(weapon_inspect_fit_stats(P))]"))
	data["carried"] = carried

	if (firearm_parts_ready())
		var/list/slots = list()
		for (var/slot in firearm_slot_order)
			var/datum/firearm_component/C = firearm_part(slot)
			var/list/anchor = weapon_inspect_anchor(slot)
			var/list/row = list("id" = slot, "label" = capitalize(slot), "tool" = firearm_slot_needs_bench(slot) ? "firearm bench" : "by hand",
				"required" = (slot in firearm_required_slots) ? 1 : 0, "ready" = (!readonly && (bench || !firearm_slot_needs_bench(slot))) ? 1 : 0, "x" = anchor[1], "y" = anchor[2])
			if (C && readonly)
				row["part"] = list("name" = C.name, "condition" = round(firearm_part_condition[slot] * 100))
			else if (C)
				var/can = firearm_work_access(H, slot) && !gun_work_busy
				row["part"] = list("name" = C.name, "condition" = round(firearm_part_condition[slot] * 100),
					"block" = can ? null : (firearm_slot_needs_bench(slot) ? "needs a firearm bench next to you and the weapon unloaded in hand" : "unload and hold the weapon"))
			slots += list(row)
		var/list/mags = list()
		var/datum/firearm_component/feed = firearm_part(FIREARM_SLOT_FEED)
		if (feed && feed.good_mags)
			for (var/mag_type in feed.good_mags)
				var/obj/item/M = mag_type
				mags += initial(M.name)
		if (inspect_pending_salvage && (QDELETED(inspect_pending_salvage) || inspect_pending_salvage.loc != H))
			SET_WEAK(inspect_pending_salvage, null)
		var/list/parts = list()
		for (var/obj/item/weapon/gun_component/P in (readonly ? list() : firearm_carried_parts(H)))
			var/datum/firearm_component/C = firearm_component_def(P.component_id)
			var/fit_block = firearm_install_block(P)
			if (!fit_block && C && !firearm_work_access(H, C.slot))
				fit_block = firearm_slot_needs_bench(C.slot) ? "needs a firearm bench next to you and the weapon unloaded in hand" : "unload and hold the weapon"
			var/preview_text = null
			if (C && C.family == firearm_family)
				var/list/preview = firearm_fit_preview(P)
				if (preview)
					var/handling_now = round(firearm_assembly_handling(firearm_part_ids) * 100)
					var/handling_then = round(preview["handling"] * 100)
					preview_text = "With it fitted: handling [handling_now == handling_then ? "stays [handling_now]%" : "[handling_now]% to [handling_then]%"], [preview["fire_block"] ? "would not fire - [preview["fire_block"]]" : "fires [firearm_caliber_text(preview["caliber"])]"]"
			var/salvage_block = bench ? (P.loc == H ? null : "take it out of your bag to salvage it") : "salvage at a firearm bench"
			parts += list(list("ref" = "\ref[P]", "name" = P.name, "image" = weapon_inspect_picture(H, P.icon, P.icon_state),
				"slot" = C ? C.slot : null, "condition" = round(P.condition * 100), "block" = fit_block, "preview" = preview_text,
				"salvage_block" = salvage_block, "pending" = (P == inspect_pending_salvage) ? firearm_salvage_preview(P) : null))
		data["internals"] = list("slots" = slots, "magazines" = mags, "carried" = parts)
	data["presets"] = weapon_inspect_presets_data(H)
	return data

/mob/living/human
	/// Named weapon attachment presets keyed by gun type path string -> list(name = list(attachment type paths)).
	var/tmp/list/weapon_presets

/// Returns the Weapon Presets list payload for H on this gun type.
/obj/item/weapon/gun/proc/weapon_inspect_presets_data(mob/living/human/H)
	var/list/out = list()
	if (!istype(H) || !islist(H.weapon_presets))
		return out
	var/list/gun_presets = H.weapon_presets["[type]"]
	if (!islist(gun_presets))
		return out
	for (var/pname in gun_presets)
		var/list/paths = gun_presets[pname]
		var/list/labels = list()
		if (islist(paths))
			for (var/pstr in paths)
				var/apath = text2path(pstr)
				if (ispath(apath, /obj/item))
					var/obj/item/proto = apath
					labels += initial(proto.name)
		out += list(list("name" = pname, "summary" = labels.len ? jointext(labels, ", ") : "Stock"))
	return out

/// Opens or refreshes the Inspect Weapon window for user.
/obj/item/weapon/gun/proc/weapon_inspect(mob/living/human/user, datum/nanoui/ui = null, force_open = TRUE)
	if (!istype(user) || (!user.client && !(islist(agent_characters) && agent_screen_viewer(user))))
		return
	if (loc != user && !weapon_inspect_can_look(user))
		return
	open_tgui(user, WEAPON_INSPECT_KEY, "weapon_inspect.tmpl", "Inspect: [name]", 720, 880, weapon_inspect_data(user), ui, force_open)

/// Returns TRUE when user stands close enough to look over this weapon without holding it.
/obj/item/weapon/gun/proc/weapon_inspect_can_look(mob/living/human/user)
	var/turf/T = get_turf(src)
	if (!T || !isturf(user.loc) || !within_reach(user, T) || user.incapacitated())
		return FALSE
	if (isturf(loc))
		return TRUE
	// In someone's hands, or on a rack or table; never inside a bag.
	var/mob/living/M = loc
	if (istype(M))
		return M.l_hand == src || M.r_hand == src
	return isobj(loc) && isturf(loc.loc) && !istype(loc, /obj/item/weapon/storage)

/obj/item/weapon/gun/Topic(href, href_list)
	if (href_list["weapon_inspect"])
		weapon_inspect(usr)
		return TRUE
	return ..()

/// Returns a chat link that opens the Inspect Weapon window on this weapon.
/obj/item/weapon/gun/proc/weapon_inspect_link(text = "Inspect it")
	return "<a href='?src=\ref[src];weapon_inspect=1'>[text]</a>"

/obj/item/weapon/gun/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	if (ui_key == WEAPON_INSPECT_KEY)
		return weapon_inspect(user, ui, force_open)
	return ..()

/obj/item/weapon/gun/ui_actions(ui_key)
	if (ui_key == WEAPON_INSPECT_KEY)
		return list("fit", "remove", "part_fit", "part_remove", "part_salvage", "part_salvage_confirm", "part_salvage_cancel", "save_preset", "apply_preset", "delete_preset")
	return ..()

/obj/item/weapon/gun/ui_action_fields(ui_key, action)
	if (ui_key == WEAPON_INSPECT_KEY)
		if (action in list("save_preset", "apply_preset", "delete_preset"))
			return list("name")
	return ..()

/obj/item/weapon/gun/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	if (!ui || ui.ui_key != WEAPON_INSPECT_KEY)
		return ..()
	var/val = (action in list("save_preset", "apply_preset", "delete_preset")) ? "[params["name"]]" : "[params["value"]]"
	var/done = weapon_inspect_act(user, action, val)
	if (done && (action in list("save_preset", "apply_preset", "delete_preset")))
		weapon_inspect(user, ui, FALSE)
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
			SET_WEAK(inspect_pending_salvage, null)
			return TRUE
		if ("save_preset")
			var/pname = trim(value)
			if (!length(pname) || length(pname) > 32)
				return FALSE
			var/list/paths = list()
			for (var/sid in weapon_inspect_sockets())
				var/obj/item/P = weapon_inspect_socket_part(sid)
				if (P)
					paths += "[P.type]"
			LAZYINITLIST(H.weapon_presets)
			var/list/gun_presets = H.weapon_presets["[type]"]
			if (!islist(gun_presets))
				gun_presets = list()
				H.weapon_presets["[type]"] = gun_presets
			if (gun_presets.len >= 12 && !(pname in gun_presets))
				to_chat(H, SPAN_WARNING("Preset limit reached (12) for [name]."))
				return FALSE
			gun_presets[pname] = paths
			to_chat(H, "Saved weapon preset '[pname]' ([paths.len] attachment\s).")
			return TRUE
		if ("apply_preset")
			var/pname = trim(value)
			var/list/gun_presets = islist(H.weapon_presets) ? H.weapon_presets["[type]"] : null
			var/list/paths = islist(gun_presets) ? gun_presets[pname] : null
			if (!islist(paths))
				return FALSE
			var/fitted = 0
			for (var/pstr in paths)
				var/apath = text2path(pstr)
				if (!ispath(apath, /obj/item))
					continue
				for (var/obj/item/P in weapon_inspect_carried(H))
					if (P.type == apath && !configuration_block_reason(P, H))
						if (install_configuration(P, H))
							fitted++
						break
			to_chat(H, "Applied preset '[pname]': fitted [fitted] of [paths.len] attachment\s.")
			return TRUE
		if ("delete_preset")
			var/pname = trim(value)
			var/list/gun_presets = islist(H.weapon_presets) ? H.weapon_presets["[type]"] : null
			if (!islist(gun_presets) || !(pname in gun_presets))
				return FALSE
			gun_presets -= pname
			to_chat(H, "Deleted weapon preset '[pname]'.")
			return TRUE
	return FALSE

#undef WEAPON_INSPECT_KEY
