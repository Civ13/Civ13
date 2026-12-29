// Live Frontier Tactical Squad & Mission HUD TGUI bridge (tgui/src/interfaces/FrontierSquadHud.tsx).
// Uses a dedicated /datum/frontier_squad_hud_controller so /mob/living/human keeps
// weighted_stamina.dm as its single ui_interact/ui_actions/ui_act definition.

/proc/frontier_squad_hud_data(mob/living/human/H)
	var/list/members = list()
	members += list(list(
		"callsign" = H.real_name || "Pilot Lead",
		"role" = "leader",
		"rank" = "Lead",
		"hp" = round(H.health),
		"max_hp" = round(H.maxHealth),
		"cover" = frontier_cover_label(H),
		"overwatch" = !!H.overwatch_active,
		"suppressed" = frontier_is_suppressed(H),
		"downed" = !!H.frontier_downed,
		"order" = H.frontier_squad_order || "form_up"))
	for (var/mob/living/simple_animal/hostile/human/frontier/commando/C in frontier_get_leader_squad(H))
		members += list(list(
			"callsign" = C.callsign,
			"role" = C.commando_role,
			"rank" = C.commando_rank,
			"hp" = round(C.health),
			"max_hp" = round(C.maxHealth),
			"cover" = frontier_cover_label(C),
			"overwatch" = !!C.overwatch_active,
			"suppressed" = frontier_is_suppressed(C),
			"downed" = !!C.frontier_downed,
			"order" = C.current_order))
	var/datum/frontier_mission/M = frontier_current_mission()
	return list(
		"members" = members,
		"current_order" = H.frontier_squad_order || "form_up",
		"titan_meter" = H.titan_meter,
		"mission" = M.to_tgui_data())

/mob/living/human
	var/tmp/datum/frontier_squad_hud_controller/squad_hud_controller

/datum/frontier_squad_hud_controller
	var/tmp/mob/living/human/owner

/datum/frontier_squad_hud_controller/New(mob/living/human/H)
	..()
	SET_WEAK(owner, H)

/datum/frontier_squad_hud_controller/proc/open_hud(datum/nanoui/ui = null, force_open = TRUE)
	if (!istype(owner) || QDELETED(owner))
		return FALSE
	if (!owner.client && !(islist(agent_characters) && agent_screen_viewer(owner)))
		return FALSE
	open_tgui(owner, FRONTIER_SQUAD_HUD_TGUI_KEY, "frontier_squad_hud.tmpl", "Frontier Squad Command", 520, 480, frontier_squad_hud_data(owner), ui, force_open)
	return TRUE

/datum/frontier_squad_hud_controller/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	if (ui_key == FRONTIER_SQUAD_HUD_TGUI_KEY && user == owner)
		return open_hud(ui, force_open)
	return ..()

/datum/frontier_squad_hud_controller/ui_actions(ui_key)
	if (ui_key == FRONTIER_SQUAD_HUD_TGUI_KEY)
		return list("order_form_up", "order_search_destroy", "order_hold_overwatch", "order_revive", "toggle_overwatch", "call_titanfall", "refresh")
	return ..()

/datum/frontier_squad_hud_controller/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	if (!ui || ui.ui_key != FRONTIER_SQUAD_HUD_TGUI_KEY || user != owner)
		return ..()
	if (!istype(owner) || owner.stat != CONSCIOUS)
		return FALSE
	switch (action)
		if ("order_form_up")
			frontier_issue_squad_order(owner, "form_up")
		if ("order_search_destroy")
			frontier_issue_squad_order(owner, "search_destroy")
		if ("order_hold_overwatch")
			frontier_issue_squad_order(owner, "hold_overwatch")
		if ("order_revive")
			frontier_issue_squad_order(owner, "revive")
		if ("toggle_overwatch")
			if (owner.overwatch_active)
				frontier_clear_overwatch(owner, "cancelled")
			else
				frontier_set_overwatch(owner, 10)
		if ("call_titanfall")
			pilot_call_titanfall(owner)
	open_hud(ui, FALSE)
	return TRUE

/mob/living/human/verb/frontier_squad_hud_verb()
	set name = "Squad Tactical HUD"
	set category = "Frontier"
	set desc = "Open the XCOM/Commando squad status, order bar, and mission goals HUD."
	if (!squad_hud_controller)
		squad_hud_controller = new(src)
	squad_hud_controller.open_hud(null, TRUE)
