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
			var/raw_done = job["done"]
			var/done_min = isnum(raw_done) ? raw_done : (istext(raw_done) ? (text2num(raw_done) || 0) : 0)
			var/left = max(0, done_min - now)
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
	var/list/traders_data = list()
	var/list/spec_traders = extraction_specialist_traders()
	var/restock_min = extraction_trader_restock_remaining()
	for (var/tid in spec_traders)
		var/list/ts = spec_traders[tid]
		traders_data += list(list(
			"id" = tid,
			"name" = ts["name"],
			"currency" = ts["currency"],
			"standing" = extraction_standing(P, tid),
			"loyalty_level" = extraction_trader_loyalty_level(P, tid),
			"restock_minutes" = restock_min))
	var/list/barters_data = list()
	var/list/all_barters = extraction_trader_barters()
	for (var/bid in all_barters)
		var/list/bs = all_barters[bid]
		var/ll = extraction_trader_loyalty_level(P, bs["trader"])
		barters_data += list(list(
			"id" = bid,
			"trader" = bs["trader"],
			"ll" = bs["ll"],
			"label" = bs["label"],
			"give_text" = bs["give_text"],
			"stock" = extraction_barter_remaining(bid),
			"unlocked" = ll >= bs["ll"]))
	var/list/tasks_data = list()
	var/list/all_tasks = extraction_tasks()
	var/list/profile_tasks = islist(P["tasks"]) ? P["tasks"] : list()
	for (var/task_id in all_tasks)
		var/list/tspec = all_tasks[task_id]
		var/list/rec = profile_tasks[task_id]
		var/done = islist(rec) && !!rec["done"]
		var/list/goals_out = list()
		var/list/raw_goals = tspec["goals"]
		var/list/counts = islist(rec) && islist(rec["counts"]) ? rec["counts"] : list()
		if (islist(raw_goals))
			for (var/i in 1 to raw_goals.len)
				var/list/g = raw_goals[i]
				var/cur = (i <= counts.len) ? (counts[i] || 0) : 0
				goals_out += list(list("text" = g["text"], "current" = cur, "target" = g["count"]))
		tasks_data += list(list(
			"id" = task_id,
			"trader" = tspec["trader"],
			"name" = tspec["name"],
			"text" = tspec["text"],
			"done" = done,
			"goals" = goals_out))
	var/list/fence_data = list()
	for (var/list/fo in extraction_fence_uninsured_pool())
		fence_data += list(list(
			"id" = fo["id"],
			"name" = fo["name"],
			"price_rub" = fo["price_rub"],
			"condition" = fo["condition"]))
	var/tier_key = istext(P["secure_container"]) ? P["secure_container"] : "alpha"
	var/list/container_spec = extraction_secure_container_specs()[tier_key]
	extraction_sync_hideout_props(src, P)
	return list(
		"house_level" = P["level"],
		"raid_level" = extraction_raid_level(P),
		"stash_count" = islist(P["stash"]) ? P["stash"].len : 0,
		"stash_capacity" = S.capacity(),
		"carried_count" = M.player_roots(H).len,
		"map_title" = M.title,
		"round_briefing" = M.round_briefing(),
		"conditions" = M.conditions_text(),
		"scav_minutes_left" = extraction_scav_minutes_left(P),
		"scav_standing" = extraction_standing(P, "fence"),
		"has_car" = islist(P["garage"]) && P["garage"].len > 0,
		"secure_container" = container_spec ? "[container_spec["name"]] ([container_spec["grid"]])" : "Secure Pouch",
		"secure_slots" = extraction_effective_pouch_slots(P),
		"rooms" = rooms_data,
		"jobs" = jobs_data,
		"balances" = balances,
		"traders" = traders_data,
		"barters" = barters_data,
		"tasks" = tasks_data,
		"fence_pool" = fence_data,
		"flea_fee_percent" = EXTRACTION_FLEA_FEE_PERCENT,
		"restock_minutes" = restock_min,
		"insurance_expiration" = insurance_expiration,
		"insurance_entries" = insurance_entries,
		"range_targets" = range_targets,
		"career" = warzone_career_tgui_data(H, P),
		"shared_market" = warzone_shared_market().to_tgui_data(H, M.home_roots(S)),
		"reserves" = warzone_get_reserves(P))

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
	if (ui_key == EFT_POST_RAID_TGUI_KEY)
		var/mob/living/human/H = user
		if (istype(H) && interaction_current(H, session) && islist(session.last_raid_summary))
			open_tgui(H, EFT_POST_RAID_TGUI_KEY, "eft_post_raid.tmpl", "Post-Raid Report", 680, 560, session.last_raid_summary, ui, force_open)
			return TRUE
	return ..()

/obj/effect/extraction_house_marker/ui_actions(ui_key)
	if (ui_key == EFT_SAFEHOUSE_TGUI_KEY)
		return list(
			"deploy_pmc", "deploy_insured", "deploy_scav_run", "deploy_car",
			"raid_group", "visit_hub", "save_stash", "inspect_stash",
			"upgrade_house", "room_upgrade", "room_collect", "manage_rooms",
			"buy_car", "supplies", "traders", "money_desk", "raid_record",
			"claim_insurance", "manage_insurance", "reset_range", "classic_menu",
			"execute_barter", "buy_fence_item", "therapist_heal", "open_post_raid",
			"set_career", "buy_shared_market", "sell_shared_market",
			"turn_in_water", "turn_in_power", "recharge_reserve")
	if (ui_key == EFT_POST_RAID_TGUI_KEY)
		return list("therapist_heal", "scav_transfer", "scav_sell_fence", "close_report")
	return ..()

/obj/effect/extraction_house_marker/ui_action_fields(ui_key, action)
	if (ui_key == EFT_SAFEHOUSE_TGUI_KEY)
		switch (action)
			if ("room_upgrade") return list("room")
			if ("claim_insurance") return list("item_id")
			if ("execute_barter") return list("barter_id")
			if ("buy_fence_item") return list("offer_id")
			if ("set_career") return list("career")
			if ("buy_shared_market", "sell_shared_market") return list("item_id")
			if ("recharge_reserve") return list("kind")
	return ..()

/obj/effect/extraction_house_marker/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	if (ui && ui.ui_key == EFT_POST_RAID_TGUI_KEY)
		var/mob/living/human/PH = user
		var/obj/map_metadata/extraction_survival/PM = map
		if (!istype(PH) || !istype(PM) || !interaction_current(PH, session))
			return FALSE
		switch (action)
			if ("therapist_heal") PM.therapist_post_raid_heal(PH)
			if ("scav_transfer") PM.transfer_scav_loot_to_stash(PH)
			if ("scav_sell_fence") PM.sell_scav_loot_to_fence(PH)
		if (interaction_current(PH, session) && islist(session.last_raid_summary))
			open_tgui(PH, EFT_POST_RAID_TGUI_KEY, "eft_post_raid.tmpl", "Post-Raid Report", 680, 560, session.last_raid_summary, ui, FALSE)
		return TRUE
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
		if ("execute_barter")
			var/barter_id = params["barter_id"]
			if (istext(barter_id)) M.execute_trader_barter(H, barter_id)
		if ("buy_fence_item")
			var/offer_id = params["offer_id"]
			if (istext(offer_id)) M.buy_fence_uninsured(H, offer_id)
		if ("therapist_heal") M.therapist_post_raid_heal(H)
		if ("open_post_raid")
			if (islist(session.last_raid_summary))
				open_tgui(H, EFT_POST_RAID_TGUI_KEY, "eft_post_raid.tmpl", "Post-Raid Report", 680, 560, session.last_raid_summary, null, TRUE)
		if ("set_career")
			var/career = params["career"]
			if (career in list("scav", "pilot"))
				warzone_set_career(H, career, session)
		if ("buy_shared_market")
			var/item_id = params["item_id"]
			if (istext(item_id) && warzone_shared_market().buy_with_parts(H, item_id, M.home_roots(session), "Hideout Terminal", get_turf(H), TRUE))
				M.save_home(session)
		if ("sell_shared_market")
			var/item_id = params["item_id"]
			if (istext(item_id) && warzone_shared_market().sell_for_parts(H, item_id, M.home_roots(session), "Hideout Terminal", get_turf(H)))
				M.save_home(session)
		if ("turn_in_water")
			if (warzone_turn_in_reserve_item(H, "water", session, M.home_roots(session)))
				M.save_home(session)
		if ("turn_in_power")
			if (warzone_turn_in_reserve_item(H, "power", session, M.home_roots(session)))
				M.save_home(session)
		if ("recharge_reserve")
			var/kind = params["kind"]
			if ((kind in list("water", "power")) && warzone_recharge_reserve(H, kind, session, M.home_roots(session)))
				M.save_home(session)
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
