/mob/living/human/check_HUD()
	var/mob/living/human/H = src
	if (!H.client)
		return

	var/recreate_flag = FALSE

	if (!check_HUDdatum())
		log_debug("[H] trying to check a HUD, but HUDdatums does not have \"[H.client.prefs.UI_style]!\"")
		to_chat(H, "Some problem has occurred, use default HUD type.")
		H.defaultHUD = "1713Style"
		++recreate_flag
	else if (H.client.prefs.UI_style != H.defaultHUD)
		H.defaultHUD = H.client.prefs.UI_style
		++recreate_flag

	// World persistence excludes client screen objects, while defaultHUD persists.
	if (!H.HUDinventory.len || !H.HUDneed.len)
		recreate_flag = TRUE

	if (recreate_flag)
		H.destroy_HUD()
		H.create_HUD()

	H.show_HUD()

	if (!recreate_flag && !check_HUD_style())
		H.recolor_HUD(H.client.prefs.UI_style_color, H.client.prefs.UI_style_alpha)

	return recreate_flag

/mob/living/human/check_HUD_style()
	var/mob/living/human/H = src


	for (var/obj/screen/inventory/HUDinv in H.HUDinventory)

		if (HUDinv.color != H.client.prefs.UI_style_color || HUDinv.alpha != H.client.prefs.UI_style_alpha)
			return FALSE

	for (var/p in HUDneed)
		var/obj/screen/HUDelm = HUDneed[p]
		if (HUDelm.color != H.client.prefs.UI_style_color || HUDelm.alpha != H.client.prefs.UI_style_alpha)
			return FALSE
	return TRUE

/mob/living/human/check_HUDdatum()//correct a datum?
	var/mob/living/human/H = src

	if (H.client.prefs.UI_style && !(H.client.prefs.UI_style == ""))
		if (global.HUDdatums.Find(H.client.prefs.UI_style))
			return TRUE

	return FALSE

/mob/living/human/update_hud()	//TODO: do away with this if possible
	if (client)
		var/rebuilt_planes = FALSE
		if (!hud_used)
			hud_used = new /datum/hud(src)
			rebuilt_planes = TRUE
		if (client.prefs && client.prefs.cursor && client.prefs.cursor != client.mouse_pointer_icon)
			client.mouse_pointer_icon = client.prefs.cursor
		var/rebuilt_controls = check_HUD()
		// A new client starts with the HUD locked; the key may show the last one's state.
		hud_lock_refresh()
		// Items equipped or redrawn while the HUD was missing (restore, spawn
		// before login) carry a stale slot position; realign before showing.
		sync_inventory_screen_locs()
		client.screen |= contents
		// Reconnect rebuilds clear screen; restored actions can already have
		// this owner, so Grant() intentionally returns before adding buttons.
		update_action_buttons()
		if (rebuilt_planes || rebuilt_controls)
			// New controls must obey an active scope; renderer/camera leases
			// stay client-owned and are reconciled after the new members exist.
			handle_ui_visibility()

// Places every equipped item on its current HUD slot. Hidden slots and
// slots this HUD style lacks get no position, so they are never drawn.
/// Places each inventory slot icon on this human's screen to match the item it holds.
/mob/living/human/proc/sync_inventory_screen_locs()
	for (var/obj/screen/inventory/HUDinv in HUDinventory)
		if (!HUDinv.slot_id)
			continue
		var/obj/item/I = get_equipped_item(HUDinv.slot_id)
		if (!I || I.loc != src)
			continue
		if (HUDinv.invisibility == 101)
			I.screen_loc = null
		else
			I.screen_loc = HUDinv.screen_loc
		hud_scale_item(I, HUDinv)

/mob/living/human/create_HUD()

	create_HUDinventory()
	create_HUDneed()
	create_HUDfrippery()
	create_HUDtech()
	recolor_HUD(client.prefs.UI_style_color, client.prefs.UI_style_alpha)
	apply_hud_layout()

/mob/living/human/create_HUDinventory()
	var/mob/living/human/H = src
	var/datum/hud/human/HUDdatum = global.HUDdatums[H.defaultHUD]

	for (var/gear_slot in species.hud.gear)
		if (!HUDdatum.slot_data.Find(gear_slot))
			log_debug("[usr] tring to make inventory data for [gear_slot], but HUDdatum does not have it!")
			to_chat(src, "Sorry, but something went wrong while creating the inventory slots, we recomendend that you change the HUD type or contact the admins.")
			return
		else
			var/HUDtype
			if (HUDdatum.slot_data[gear_slot]["type"])
				HUDtype = HUDdatum.slot_data[gear_slot]["type"]
			else
				HUDtype = /obj/screen/inventory

			var/obj/screen/inventory/inv_box = new HUDtype(HUDdatum.slot_data[gear_slot]["name"], HUDdatum.slot_data[gear_slot]["loc"], species.hud.gear[gear_slot], HUDdatum.icon, HUDdatum.slot_data[gear_slot]["state"], H)
			if (HUDdatum.slot_data[gear_slot]["dir"])
				inv_box.set_dir(HUDdatum.slot_data[gear_slot]["dir"])
			if (HUDdatum.slot_data[gear_slot]["hideflag"])
				inv_box.hideflag = HUDdatum.slot_data[gear_slot]["hideflag"]
			H.HUDinventory += inv_box
	return

/mob/living/human/create_HUDneed()
	var/mob/living/human/H = src
	var/datum/hud/human/HUDdatum = global.HUDdatums[H.defaultHUD]

	for (var/HUDname in species.hud.ProcessHUD)
		if (!(HUDdatum.HUDneed.Find(HUDname)))
		else
			var/HUDtype = HUDdatum.HUDneed[HUDname]["type"]
			var/obj/screen/HUD = new HUDtype(HUDname, HUDdatum.HUDneed[HUDname]["loc"], H, HUDdatum.HUDneed[HUDname]["icon"] ? HUDdatum.HUDneed[HUDname]["icon"] : HUDdatum.icon, HUDdatum.HUDneed[HUDname]["icon_state"] ? HUDdatum.HUDneed[HUDname]["icon_state"] : null)

			if (HUDdatum.HUDneed[HUDname]["hideflag"])
				HUD.hideflag = HUDdatum.HUDneed[HUDname]["hideflag"]
			// Filed under the style's key, not the tile's name: a tile may rename
			// itself for its hover text (the stance button names its stance).
			H.HUDneed[HUDname] = HUD
			if (HUD.process_flag)
				H.HUDprocess += HUD

	var/obj/screen/hover_name/hover_label = new("hover name", null, H)
	// The base screen constructor selects the preference icon; this is text only.
	hover_label.icon = null
	H.HUDneed["hover name"] = hover_label
	H.HUDprocess += hover_label
	return
/mob/living/human/create_HUDfrippery()
	var/mob/living/human/H = src
	var/datum/hud/human/HUDdatum = global.HUDdatums[H.defaultHUD]

	for (var/list/whistle in HUDdatum.HUDfrippery)
		var/obj/screen/frippery/perdelka = new (whistle["icon_state"],whistle["loc"], whistle["dir"],H)
		perdelka.icon = HUDdatum.icon
		if (whistle["hideflag"])
			perdelka.hideflag = whistle["hideflag"]
		H.HUDfrippery += perdelka
	return

/mob/living/human/create_HUDtech()
	var/mob/living/human/H = src
	var/datum/hud/human/HUDdatum = global.HUDdatums[H.defaultHUD]

	for (var/techobject in HUDdatum.HUDoverlays)
		var/HUDtype = HUDdatum.HUDoverlays[techobject]["type"]
		var/obj/screen/HUD = new HUDtype(techobject, HUDdatum.HUDoverlays[techobject]["loc"], H)
		if (HUDdatum.HUDoverlays[techobject]["icon"])
			HUD.icon = HUDdatum.HUDoverlays[techobject]["icon"]
		else
			HUD.icon = HUDdatum.icon
		if (HUDdatum.HUDoverlays[techobject]["icon_state"])
			HUD.icon_state = HUDdatum.HUDoverlays[techobject]["icon_state"]
		H.HUDtech[HUD.name] += HUD
		if (HUD.process_flag)
			H.HUDprocess += HUD
	return

/* Using the HUD procs is simple. Call these procs in the life.dm of the intended mob.
Use the regular_hud_updates() proc before process_faction_hud(mob) so
the HUD updates properly! */

// faction HUDs processing and stuff

/client/var/tmp/list/faction_hud_images_shown

/// Updates the faction HUD images that M sees, with Alt as the viewpoint when given.
/proc/process_faction_hud(var/mob/M, var/mob/Alt)
	if (!ishuman(M))
		return
	var/mob/living/human/viewer = M
	var/client/viewer_client = viewer.client
	if (!viewer_client)
		return
	var/list/previous = viewer_client.faction_hud_images_shown
	var/list/want
	if (can_process_hud(viewer) && viewer.original_job && viewer.base_faction)
		want = faction_hud_visible_images(viewer, Alt)
	if (want && viewer_client.free_view)
		want = viewer_client.free_view.badges(want)
	if (previous)
		var/list/removed = want ? previous - want : previous
		if (removed.len)
			viewer_client.images -= removed
	var/list/added = previous && want ? want - previous : want
	if (length(added))
		viewer_client.images |= added
	viewer_client.faction_hud_images_shown = length(want) ? want : null

/proc/faction_hud_visible_images(mob/living/human/viewer, mob/Alt)
	#ifdef PROCESS_FACTION_HUD_DEBUG
	to_chat(world, "[viewer] processing faction huds.")
	#endif

	var/list/hud_users = faction_hud_users
	hud_users |= viewer
	var/list/want = list()
	var/mob/M = viewer
	var/mob/hud_observer = Alt ? Alt : M
	var/turf/view_turf = get_turf(hud_observer)
	for (var/mob/living/human/perp in hud_observer.in_view(view_turf))

		if (hud_observer.see_invisible < perp.invisibility)
			continue
		if (!perp.original_job)
			continue

		var/image/badge
		var/shared_job_check = FALSE

		if (viewer == perp)
			shared_job_check = TRUE
		else if (viewer.original_job.base_type_flag() == perp.original_job.base_type_flag())
			shared_job_check = TRUE
		if (M.original_job_title != perp.original_job_title && map.civilizations == TRUE)
			shared_job_check = FALSE
		else if (M.original_job_title == perp.original_job_title && map.civilizations == TRUE && perp.original_job_title != "Nomad")
			shared_job_check = TRUE
		if ((perp.original_job_title == "Nomad" && viewer.civilization == perp.civilization) && perp.civilization != "none")
			shared_job_check = TRUE
		if(!map.nomads)
			if (map.ID == MAP_AFRICAN_WARLORDS)
				if(viewer.nationality == perp.nationality)
					shared_job_check = TRUE
				else
					shared_job_check = FALSE
			if (shared_job_check)
				badge = perp.hud_list[BASE_FACTION]
			else
				badge = perp.hud_list[FACTION_TO_ENEMIES]
		else
			var/image/holderf = perp.hud_list[BASE_FACTION]
			holderf.icon = 'icons/mob/hud_1713.dmi'
			holderf.plane = HUD_PLANE
			holderf.icon_state = ""
			if (perp.original_job_title == "Nomad" && viewer.original_job_title == "Nomad")
				if (viewer == perp)
					holderf.icon_state = "civp" //player hud
				else if (perp.civilization == "none")
					holderf.icon_state = "" //nomads are yellow
				else if (perp.civilization == viewer.civilization && viewer.civilization != "none" && perp.leader == FALSE)
					holderf.icon_state = "civp" //same faction is green
				else if (perp.civilization == viewer.civilization && viewer.civilization != "none" && perp.leader == TRUE)
					holderf.icon_state = "civpl" //same faction is green
				else
					holderf.icon_state = "" //other factions are red
				perp.hud_list[BASE_FACTION] = holderf
				if (perp.civilization == viewer.civilization && viewer.civilization != "none" && perp.leader == FALSE)
					badge = perp.hud_list[BASE_FACTION]
				else if (perp.civilization == viewer.civilization && viewer.civilization != "none" && perp.leader == TRUE)
					badge = perp.hud_list[BASE_FACTION]
				else
					badge = perp.hud_list[FACTION_TO_ENEMIES]
		if (badge)
			want[badge] = TRUE
	return want

/datum/arranged_hud_process
	var/client/Client
	var/mob/Mob
	var/turf/Turf

/// Adds M to hud_list and queues a HUD update for M, using Alt as the viewpoint when given.
/proc/arrange_hud_process(var/mob/M, var/mob/Alt, var/list/hud_list)
	hud_list |= M
	var/datum/arranged_hud_process/P = new
	P.Client = M.client
	P.Mob = Alt ? Alt : M
	P.Turf = get_turf(P.Mob)
	return P

/// Returns TRUE when M has a client and is conscious, so HUD images can be shown to them.
/proc/can_process_hud(var/mob/M)
	if (!M)
		return FALSE
	if (!M.client)
		return FALSE
	if (M.stat != CONSCIOUS)
		return FALSE
	return TRUE

/// Returns the mobs in view of T.
/mob/proc/in_view(var/turf/T)
	return view(T)

/mob/observer/eye/in_view(var/turf/T)
	var/list/viewed = new
	for (var/mob/living/human/H in mob_list)
		if (get_dist(H, T) <= 7)
			viewed += H
	return viewed
