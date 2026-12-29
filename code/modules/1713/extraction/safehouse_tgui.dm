// TGUI bridge for the EFT Safehouse Terminal (tgui/src/interfaces/EftSafehouseTerminal.tsx).
// Preserves WWinput fallback when TGUI is unavailable or for headless tests.

/// Builds the TGUI state payload for H's private safehouse terminal.
/obj/effect/extraction_house_marker/proc/safehouse_tgui_data(mob/living/human/H)
	var/obj/map_metadata/extraction_survival/M = map
	var/datum/extraction_session/S = session
	if (!istype(M) || !S || !islist(S.profile))
		return list()
	var/list/P = S.profile
	var/list/rooms_data = list()
	var/list/rooms_table = extraction_safehouse_rooms()
	for (var/room_id in rooms_table)
		var/list/spec = rooms_table[room_id]
		var/lvl = extraction_room_level(P, room_id)
		var/max_lvl = length(spec["costs"])
		rooms_data += list(list(
			"id" = room_id,
			"name" = spec["name"],
			"about" = spec["about"],
			"level" = lvl,
			"max_level" = max_lvl,
			"next_cost" = lvl < max_lvl ? extraction_needs_text(spec["costs"][lvl + 1]) : null))
	var/list/jobs_data = list()
	var/now = extraction_minutes_now()
	if (islist(P["jobs"]))
		var/list/recipes = extraction_safehouse_recipes()
		for (var/list/job in P["jobs"])
			var/list/recipe = recipes[job["recipe"]]
			var/left = max(0, text2num(job["done"]) - now)
			jobs_data += list(list(
				"id" = job["id"],
				"label" = recipe ? recipe["label"] : job["recipe"],
				"room" = job["room"],
				"minutes_left" = left,
				"ready" = left <= 0))
	var/list/balances = list()
	for (var/cur in list("RUB", "EUR", "GBP", "USD"))
		balances += list(list("code" = cur, "amount" = M.money_total(S, cur)))
	var/list/insurance_entries = list()
	var/insurance_expiration = "[EXTRACTION_INSURANCE_EXPIRE_ROUNDS] rounds after arrival"
	if (M.ensure_round())
		var/list/mail_data = S.inspect_insurance_mail(null)
		if (islist(mail_data))
			insurance_expiration = mail_data["expiration"]
			if (islist(mail_data["entries"]))
				for (var/list/E in mail_data["entries"])
					insurance_entries += list(list(
						"item_id" = E["item_id"],
						"name" = E["name"],
						"state" = E["state"],
						"rounds_remaining" = E["rounds_remaining"],
						"found_in_raid" = !!E["found_in_raid"]))
	var/list/range_targets = list()
	for (var/obj/structure/extraction_shooting_range_target/T in range(16, src))
		range_targets += list(T.telemetry())
	return list(
		"house_level" = P["level"],
		"stash_count" = islist(P["stash"]) ? P["stash"].len : 0,
		"stash_capacity" = S.capacity(),
		"carried_count" = M.player_roots(H).len,
		"map_title" = M.title,
		"round_briefing" = M.round_briefing(),
		"conditions" = M.conditions_text(),
		"scav_minutes_left" = extraction_scav_minutes_left(P),
		"scav_standing" = extraction_standing(P, "fence"),
		"has_car" = islist(P["garage"]) && P["garage"].len > 0,
		"rooms" = rooms_data,
		"jobs" = jobs_data,
		"balances" = balances,
		"insurance_expiration" = insurance_expiration,
		"insurance_entries" = insurance_entries,
		"range_targets" = range_targets)

/// Opens or refreshes the EFT Safehouse Terminal TGUI window for H.
/obj/effect/extraction_house_marker/proc/open_safehouse_tgui(mob/living/human/H, datum/nanoui/ui = null, force_open = TRUE)
	if (!istype(H) || !interaction_current(H, session))
		return FALSE
	if (!H.client && !(islist(agent_characters) && agent_screen_viewer(H)))
		return FALSE
	open_tgui(H, EFT_SAFEHOUSE_TGUI_KEY, "eft_safehouse_terminal.tmpl", "Safehouse Terminal", 780, 620, safehouse_tgui_data(H), ui, force_open)
	return TRUE

/obj/effect/extraction_house_marker/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	if (ui_key == EFT_SAFEHOUSE_TGUI_KEY)
		return open_safehouse_tgui(user, ui, force_open)
	return ..()

/obj/effect/extraction_house_marker/ui_actions(ui_key)
	if (ui_key == EFT_SAFEHOUSE_TGUI_KEY)
		return list(
			"deploy_pmc", "deploy_insured", "deploy_scav_run", "deploy_car",
			"raid_group", "visit_hub", "save_stash", "inspect_stash",
			"upgrade_house", "room_upgrade", "room_collect", "manage_rooms",
			"buy_car", "supplies", "traders", "money_desk", "raid_record",
			"claim_insurance", "manage_insurance", "reset_range", "classic_menu")
	return ..()

/obj/effect/extraction_house_marker/ui_action_fields(ui_key, action)
	if (ui_key == EFT_SAFEHOUSE_TGUI_KEY)
		switch (action)
			if ("room_upgrade") return list("room")
			if ("claim_insurance") return list("item_id")
	return ..()

/obj/effect/extraction_house_marker/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	if (!ui || ui.ui_key != EFT_SAFEHOUSE_TGUI_KEY)
		return ..()
	var/mob/living/human/H = user
	var/obj/map_metadata/extraction_survival/M = map
	if (!istype(H) || !istype(M) || !interaction_current(H, session))
		return FALSE
	switch (action)
		if ("deploy_pmc") M.deploy(H)
		if ("deploy_insured") M.deploy(H, "PMC", TRUE)
		if ("deploy_scav_run") M.deploy_scav_run(H)
		if ("deploy_car") M.deploy_vehicle(H)
		if ("raid_group") M.manage_party(H)
		if ("visit_hub") M.visit_hub(H)
		if ("save_stash") M.save_home(session)
		if ("inspect_stash") M.inspect_home_stash(H)
		if ("upgrade_house") M.upgrade_house(session)
		if ("room_upgrade")
			var/room_id = params["room"]
			if (istext(room_id)) M.room_upgrade(H, room_id)
		if ("room_collect") M.room_collect(H)
		if ("manage_rooms") M.manage_rooms(H)
		if ("buy_car") M.buy_car(H)
		if ("supplies") M.manage_supplies(H)
		if ("traders") M.manage_traders(H)
		if ("money_desk") M.manage_exchange(H)
		if ("raid_record") M.show_raid_record(H)
		if ("claim_insurance")
			var/item_id = params["item_id"]
			if (istext(item_id)) M.claim_mail(H, list(item_id))
		if ("manage_insurance") M.manage_insurance_mail(H)
		if ("reset_range")
			var/cleared = 0
			for (var/obj/structure/extraction_shooting_range_target/T in range(16, src))
				T.reset_stats()
				cleared++
			to_chat(H, "Reset [cleared] shooting range target\s.")
		if ("classic_menu")
			attack_hand_classic(H)
	if (interaction_current(H, session))
		open_safehouse_tgui(H, ui, FALSE)
	return TRUE

/// Opens the classic WWinput menu on the private house terminal.
/obj/effect/extraction_house_marker/proc/attack_hand_classic(mob/living/human/H)
	var/obj/map_metadata/extraction_survival/M = map
	if (!istype(M) || !interaction_current(H, session))
		return
	var/datum/extraction_session/initiating = session
	var/choice = WWinput(H, "Carry your loadout to deploy. Insured deployment costs one workshop part per reusable equipment component, paid from parts left at home. Ammunition never returns. [M.round_briefing()] [M.conditions_text()] Leave equipment here before visiting the shared hub. House upgrades consume 5, 10, then 15 workshop parts. A level-two garage car costs 25 parts and has no fuel. Supplies buys spare parts and sells crafting materials, gear and fuel for roubles. Traders each deal in their own currency at real exchange rates, and the money desk holds your cash box and exchanges currencies. Rooms add storage, crafting and better trader prices.", "Private safe house", "Cancel", list("Deploy", "Deploy car", "Raid group", "Deploy as Scav", "Scav run", "Insure and deploy", "Inspect stash", "Insurance mail", "Visit hub", "Upgrade", "Buy car", "Supplies", "Traders", "Money desk", "Rooms", "Raid record", "Link Discord", "Save stash", "Cancel"))
	if (!interaction_current(H, initiating)) return
	switch (choice)
		if ("Deploy") M.deploy(H)
		if ("Deploy car") M.deploy_vehicle(H)
		if ("Raid group") M.manage_party(H)
		if ("Deploy as Scav") M.deploy(H, "Scav")
		if ("Scav run") M.offer_scav_run(H)
		if ("Insure and deploy") M.deploy(H, "PMC", TRUE)
		if ("Insurance mail") M.manage_insurance_mail(H)
		if ("Inspect stash") M.inspect_home_stash(H)
		if ("Save stash") M.save_home(session)
		if ("Upgrade") M.upgrade_house(session)
		if ("Buy car") M.buy_car(H)
		if ("Supplies") M.manage_supplies(H)
		if ("Traders") M.manage_traders(H)
		if ("Money desk") M.manage_exchange(H)
		if ("Rooms") M.manage_rooms(H)
		if ("Raid record") M.show_raid_record(H)
		if ("Link Discord") M.link_discord(H)
		if ("Visit hub") M.visit_hub(H)
