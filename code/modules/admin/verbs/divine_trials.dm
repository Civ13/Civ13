// Divine Patron > Trials, Promote or demote, Champion (staff gods plan PR 5;
// code/modules/divine/divine_trials.dm). Hidden mechanic: keep it out of
// changelog lines and the wiki.

/client/proc/divine_trials_menu(god)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/list/open = divine_trials_open(god)
	var/list/actions = list("Post a trial")
	if (open.len)
		actions += list("List open trials", "Judge a trial fulfilled", "Close a trial")
	var/action = input(src, "[open.len] trial\s open.", "Trials") as null|anything in actions
	if (!action || !divine_rights() || divine_claim_of(src) != god)
		return
	switch (action)
		if ("Post a trial")
			divine_trial_post_menu(god)
		if ("List open trials")
			for (var/list/T in open)
				var/list/done = T["done"]
				to_chat(src, "<b>[T["faith"]]</b>: [divine_trial_kind_text(T)]; reward [divine_trial_reward_text(T)]; [done.len] of [T["winners"]] fulfilled; closes in [round((T["until"] - world.realtime) / 36000, 0.1)] h. [T["story"] ? "<i>[html_encode(T["story"])]</i>" : ""]")
		if ("Judge a trial fulfilled")
			var/list/T = divine_trial_pick(open)
			if (!T)
				return
			var/mob/living/human/H = divine_pick_human("Who fulfilled it?")
			if (H && divine_rights() && divine_claim_of(src) == god)
				if (divine_trial_judge(god, T["id"], H, ckey))
					to_chat(src, SPAN_NOTICE("[H.real_name] has fulfilled it."))
				else
					to_chat(src, SPAN_WARNING("It did not take: they must be a verified member of [T["faith"]] who has not fulfilled it yet."))
		if ("Close a trial")
			var/list/T = divine_trial_pick(open)
			if (T && divine_trial_close(god, T["id"], ckey))
				to_chat(src, SPAN_NOTICE("Closed."))

/client/proc/divine_trial_pick(list/open)
	var/list/choices = list()
	for (var/list/T in open)
		choices["[T["faith"]]: [divine_trial_kind_text(T)] ([T["id"]])"] = T
	var/pick = input(src, "Which trial?", "Trials") as null|anything in choices
	return pick ? choices[pick] : null

/client/proc/divine_trial_post_menu(god)
	var/list/faiths = faith_god_faiths(god)
	if (!faiths.len)
		to_chat(src, SPAN_WARNING("Take up a faith first."))
		return
	var/faith = input(src, "Post a trial to which faith?", "Trials") as null|anything in faiths
	if (!faith)
		return
	if (divine_trials_open(god, faith).len >= god_balance_num("trials_open", 3))
		to_chat(src, SPAN_WARNING("[faith] already has [god_balance_num("trials_open", 3)] open trials."))
		return
	var/kind = input(src, "What must they do?", "Trials") as null|anything in divine_trial_kinds()
	if (!kind)
		return
	var/need = 1
	var/place = null
	switch (kind)
		if ("offer")
			need = input(src, "Total value of gifts (gold is 5 a sheet)?", "Trials", 50) as null|num
		if ("worship", "burial")
			need = input(src, "How many times?", "Trials", 3) as null|num
		if ("pilgrimage")
			var/turf/T = get_turf(mob)
			var/obj/structure/altar/A = T ? locate(/obj/structure/altar) in range(1, T) : null
			if (!A || A.religion != faith)
				to_chat(src, SPAN_WARNING("Stand beside the altar of [faith] they must reach, then post again."))
				return
			place = divine_trial_place(A)
			need = input(src, "How many worship sessions there?", "Trials", 1) as null|num
		if ("house")
			var/grade = input(src, "Which grade must the house reach?", "Trials") as null|anything in faith_house_grade_names()
			if (!grade)
				return
			need = faith_house_grade_names().Find(grade) - 1
	if (isnull(need))
		return
	var/story = input(src, "The story that goes with it (what followers read):", "Trials") as null|message
	var/reward_kind = input(src, "Reward?", "Trials") as null|anything in list("faith points", "favour", "rank step", "none")
	if (!reward_kind)
		return
	var/list/reward = list("kind" = "none")
	switch (reward_kind)
		if ("faith points")
			reward = list("kind" = "points", "amount" = clamp(round(input(src, "How many faith points?", "Trials", 20) as null|num), 1, 200))
		if ("favour")
			var/list/T = divine_favour_tiers()
			var/list/names = list()
			for (var/i in 1 to 4)
				names["[divine_favour_name(i, 1)] (costs [round(magic_era_cost(T[i]["cost"]))] when earned)"] = i
			var/pick = input(src, "Which favour? It is paid from your reserve when earned.", "Trials") as null|anything in names
			if (!pick)
				return
			reward = list("kind" = "favour", "amount" = names[pick])
		if ("rank step")
			reward = list("kind" = "rank")
	var/winners = input(src, "How many may fulfil it?", "Trials", 3) as null|num
	if (isnull(winners) || !divine_rights() || divine_claim_of(src) != god)
		return
	var/list/posted = divine_trial_post(god, faith, kind, need, sanitize(story), reward, winners, place, ckey)
	to_chat(src, posted ? SPAN_NOTICE("Posted to [faith]: [divine_trial_kind_text(posted)].") : SPAN_WARNING("It could not be posted."))

/client/proc/divine_promote_menu(god)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/list/faiths = faith_god_faiths(god)
	var/list/choices = list()
	for (var/mob/living/human/H in human_mob_list)
		if (!QDELETED(H) && H.stat != DEAD && (H.religion in faiths))
			choices["[divine_who(H)]: [H.faith_rank_now()] of [H.religion]"] = H
	if (!choices.len)
		to_chat(src, SPAN_WARNING("No living members of your faiths are in this world."))
		return
	var/pick = input(src, "Whose rank?", "Promote or demote") as null|anything in choices
	var/mob/living/human/H = pick ? choices[pick] : null
	if (!H)
		return
	var/rank = input(src, "Set [H.real_name] to which rank? The head keeps the faith's own succession.", "Promote or demote") as null|anything in list("member", "novice", "clergy")
	if (!rank || !divine_rights() || divine_claim_of(src) != god)
		return
	to_chat(src, divine_promote(god, H, rank, ckey) ? SPAN_NOTICE("[H.real_name] is now [rank].") : SPAN_WARNING("No change (already that rank, the head, or not in your faiths)."))

/client/proc/divine_champion_menu(god)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/list/C = divine_champion_of(god)
	var/list/actions = list("Name a Champion")
	if (C)
		actions += list("Set the Champion aside", "Raise to godhood")
	var/action = input(src, C ? "Your Champion is [C["name"]][divine_staff_client(src) ? " ([C["account"]])" : ""]. Served so far: [divine_rising_progress(god)]." : "You have no Champion.", "Champion") as null|anything in actions
	if (!action || !divine_rights() || divine_claim_of(src) != god)
		return
	if (action == "Raise to godhood")
		divine_rising_menu(god) // divine_rising.dm
		return
	if (action == "Set the Champion aside")
		if (divine_champion_set(god, null, ckey))
			to_chat(src, SPAN_NOTICE("You have no Champion now."))
		return
	var/mob/living/human/H = divine_pick_human("Name whom your Champion?")
	if (!H)
		return
	var/why = divine_champion_refusal(god, H)
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
		return
	if (divine_champion_set(god, H, ckey))
		to_chat(src, SPAN_NOTICE("[H.real_name] is your Champion."))
