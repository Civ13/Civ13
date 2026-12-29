// Titan Bay Customizer TGUI bridge (tgui/src/interfaces/TitanBayCustomizer.tsx).

/obj/structure/dagger_terminal/titan_bay
	name = "Titan bay customizer"
	desc = "Configure your Titan chassis, orbital drop kit, Pilot tactical, and anti-Titan loadout."
	terminal_tab = "titan_bay"

/obj/structure/dagger_terminal/titan_bay/proc/titan_bay_tgui_data(mob/living/human/H)
	var/obj/item/pilot_jumpkit/kit = human_pilot_jumpkit(H)
	return list(
		"chassis" = H.titan_chassis_pref,
		"warpfall" = !!H.titan_drop_warpfall,
		"titan_meter" = H.titan_meter,
		"pilot_primary" = H.pilot_primary_pref,
		"pilot_antititan" = H.pilot_antititan_pref,
		"pilot_ordnance" = H.pilot_ordnance_pref,
		"pilot_tactical" = kit ? kit.tactical_mode : H.pilot_tactical_mode,
		"has_active_titan" = !!(H.active_titan && !QDELETED(H.active_titan)),
		"chassis_options" = list(
			list("id" = "stryder", "name" = "Stryder (Light)", "hull" = 350, "shield" = 150, "dashes" = 3, "core" = "Sword Core"),
			list("id" = "atlas", "name" = "Atlas (Medium)", "hull" = 500, "shield" = 200, "dashes" = 2, "core" = "Salvo Core"),
			list("id" = "ogre", "name" = "Ogre (Heavy)", "hull" = 700, "shield" = 250, "dashes" = 1, "core" = "Flame Core")),
		"tactical_options" = list("grapple", "stim", "cloak", "pulse_blade", "phase_shift", "a_wall", "holo_pilot"),
		"primary_options" = list("r201", "car_smg", "kraber"),
		"antititan_options" = list("charge_rifle", "archer", "mgl", "thunderbolt"),
		"ordnance_options" = list("arc_grenade", "firestar", "gravity_star"))

/obj/structure/dagger_terminal/titan_bay/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H))
		return
	open_tgui(H, TITAN_BAY_TGUI_KEY, "titan_bay_customizer.tmpl", "Titan Bay Customizer", 720, 560, titan_bay_tgui_data(H), null, TRUE)

/obj/structure/dagger_terminal/titan_bay/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	if (ui_key == TITAN_BAY_TGUI_KEY && istype(user, /mob/living/human))
		open_tgui(user, TITAN_BAY_TGUI_KEY, "titan_bay_customizer.tmpl", "Titan Bay Customizer", 720, 560, titan_bay_tgui_data(user), ui, force_open)
		return TRUE
	return ..()

/obj/structure/dagger_terminal/titan_bay/ui_actions(ui_key)
	if (ui_key == TITAN_BAY_TGUI_KEY)
		return list("set_chassis", "set_drop_kit", "set_tactical", "set_primary", "set_antititan", "set_ordnance", "issue_loadout", "call_titanfall")
	return ..()

/obj/structure/dagger_terminal/titan_bay/ui_action_fields(ui_key, action)
	if (ui_key == TITAN_BAY_TGUI_KEY)
		switch (action)
			if ("set_chassis") return list("chassis")
			if ("set_drop_kit") return list("warpfall")
			if ("set_tactical") return list("tactical")
			if ("set_primary") return list("weapon")
			if ("set_antititan") return list("weapon")
			if ("set_ordnance") return list("ordnance")
	return ..()

/obj/structure/dagger_terminal/titan_bay/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	if (!ui || ui.ui_key != TITAN_BAY_TGUI_KEY)
		return ..()
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H))
		return FALSE
	switch (action)
		if ("set_chassis")
			var/c = params["chassis"]
			if (c in list("stryder", "atlas", "ogre"))
				H.titan_chassis_pref = c
		if ("set_drop_kit")
			var/raw_warp = params["warpfall"]
			H.titan_drop_warpfall = (raw_warp == 1 || raw_warp == TRUE || raw_warp == "1" || raw_warp == "true")
		if ("set_tactical")
			var/t = params["tactical"]
			if (t in list("grapple", "stim", "cloak", "pulse_blade", "phase_shift", "a_wall", "holo_pilot"))
				H.pilot_tactical_mode = t
				var/obj/item/pilot_jumpkit/kit = human_pilot_jumpkit(H)
				if (kit)
					kit.tactical_mode = t
		if ("set_primary")
			var/w = params["weapon"]
			if (w in list("r201", "car_smg", "kraber"))
				H.pilot_primary_pref = w
		if ("set_antititan")
			var/at = params["weapon"]
			if (at in list("charge_rifle", "archer", "mgl", "thunderbolt"))
				H.pilot_antititan_pref = at
		if ("set_ordnance")
			var/o = params["ordnance"]
			if (o in list("arc_grenade", "firestar", "gravity_star"))
				H.pilot_ordnance_pref = o
		if ("issue_loadout")
			frontier_issue_pilot_arsenal(H)
		if ("call_titanfall")
			pilot_call_titanfall(H)
	if (H.client || (islist(agent_characters) && agent_screen_viewer(H)))
		open_tgui(H, TITAN_BAY_TGUI_KEY, "titan_bay_customizer.tmpl", "Titan Bay Customizer", 720, 560, titan_bay_tgui_data(H), ui, FALSE)
	return TRUE
