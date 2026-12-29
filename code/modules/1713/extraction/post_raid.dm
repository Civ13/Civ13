// Post-raid summary, Therapist post-raid healing, Scav-to-Stash transfer,
// and TGUI bridge for EftPostRaid.tsx.

/datum/extraction_session
	/// Most recent post-raid summary payload shown in EftPostRaid.tsx.
	var/tmp/list/last_raid_summary

/// Computes the rouble cost for Therapist to heal H's post-raid injuries (free for level <= 5).
/proc/extraction_therapist_heal_cost(mob/living/human/H, list/P)
	if (!istype(H))
		return 0
	var/missing = max(0, H.maxHealth - H.health)
	if (missing <= 0)
		return 0
	if (islist(P) && extraction_raid_level(P) <= 5)
		return 0
	return max(500, round(missing * 45))

/// Builds and stores the structured post-raid summary for S, then opens EftPostRaid TGUI if possible.
/obj/map_metadata/extraction_survival/proc/present_post_raid_summary(datum/extraction_session/S, alive, outcome, total_xp, list/earned, list/learned, was_scav = FALSE)
	var/mob/living/human/H = S?.body
	if (!istype(H) || !S.active())
		return FALSE
	var/list/xp_lines = list()
	if (islist(earned))
		for (var/line in earned)
			xp_lines += list(list("label" = line, "xp" = earned[line]))
	var/list/scav_loot = list()
	if (was_scav && alive)
		for (var/obj/item/I in player_roots(H))
			var/list/worth = extraction_goods_values()["[I.type]"]
			var/val_rub = islist(worth) && isnum(worth["value"]) ? max(200, round(worth["value"] * 85)) : 350
			scav_loot += list(list(
				"ref" = "\ref[I]",
				"name" = I.name,
				"sell_rub" = val_rub,
				"found_in_raid" = !!I.extraction_found_in_raid))
	var/heal_cost = extraction_therapist_heal_cost(H, S.profile)
	S.last_raid_summary = list(
		"outcome" = outcome ? outcome : (alive ? "Survived" : "Killed in Action"),
		"alive" = !!alive,
		"was_scav" = !!was_scav,
		"map_title" = title,
		"raid_level" = extraction_raid_level(S.profile),
		"total_xp" = total_xp || 0,
		"xp_lines" = xp_lines,
		"skills_learned" = islist(learned) ? learned : list(),
		"scav_standing" = extraction_standing(S.profile, "fence"),
		"health" = round(H.health),
		"max_health" = round(H.maxHealth),
		"heal_cost_rub" = heal_cost,
		"free_heal" = extraction_raid_level(S.profile) <= 5,
		"scav_loot" = scav_loot)
	if (S.house && (H.client || (islist(agent_characters) && agent_screen_viewer(H))))
		S.house.open_tgui(H, EFT_POST_RAID_TGUI_KEY, "eft_post_raid.tmpl", "Post-Raid Report", 680, 560, S.last_raid_summary, null, TRUE)
	return TRUE

/// Heals H via Therapist post-raid medical service. Returns TRUE when healed.
/obj/map_metadata/extraction_survival/proc/therapist_post_raid_heal(mob/living/human/H)
	if (!owned(H) || !supply_access(H))
		return FALSE
	var/datum/extraction_session/S = H.extraction_session
	var/cost = extraction_therapist_heal_cost(H, S.profile)
	if (cost > 0)
		var/list/plan = money_payment(S, "RUB", cost)
		if (!plan)
			to_chat(H, "Therapist care costs [currency_text("RUB", cost)].")
			return FALSE
		if (!trader_commit(S, plan["take"], list(), list(), 0, null, plan["money"]))
			return FALSE
	H.rejuvenate()
	if (islist(S.last_raid_summary))
		S.last_raid_summary["health"] = round(H.health)
		S.last_raid_summary["heal_cost_rub"] = 0
	to_chat(H, cost > 0 ? "Therapist patched you up for [currency_text("RUB", cost)]." : "Therapist patched you up free of charge.")
	return TRUE

/// Moves all carried Scav raid items onto the safehouse floor and saves stash.
/obj/map_metadata/extraction_survival/proc/transfer_scav_loot_to_stash(mob/living/human/H)
	if (!owned(H) || !supply_access(H))
		return FALSE
	var/datum/extraction_session/S = H.extraction_session
	var/turf/T = get_turf(S.house)
	if (!T)
		return FALSE
	var/moved = 0
	for (var/obj/item/I in player_roots(H))
		if (I.loc == H)
			H.unEquip(I, TRUE)
		I.forceMove(T)
		moved++
	save_home(S)
	if (islist(S.last_raid_summary))
		S.last_raid_summary["scav_loot"] = list()
	to_chat(H, "Transferred [moved] Scav item\s to your safehouse stash.")
	return TRUE

/// Sells remaining carried Scav items directly to Fence for roubles.
/obj/map_metadata/extraction_survival/proc/sell_scav_loot_to_fence(mob/living/human/H)
	if (!owned(H) || !supply_access(H))
		return FALSE
	var/datum/extraction_session/S = H.extraction_session
	var/total_rub = 0
	var/sold = 0
	for (var/obj/item/I in player_roots(H))
		var/list/worth = extraction_goods_values()["[I.type]"]
		total_rub += islist(worth) && isnum(worth["value"]) ? max(200, round(worth["value"] * 85)) : 350
		if (I.loc == H)
			H.unEquip(I, TRUE)
		qdel(I)
		sold++
	if (sold > 0)
		var/list/notes = extraction_make_notes("RUB", total_rub)
		var/turf/T = get_turf(S.house)
		if (islist(notes) && T)
			for (var/obj/item/N in notes)
				N.forceMove(T)
		save_home(S)
		if (islist(S.last_raid_summary))
			S.last_raid_summary["scav_loot"] = list()
		to_chat(H, "Sold [sold] Scav item\s to Fence for [currency_text("RUB", total_rub)].")
	return sold > 0
