// Divine Patron > Domain acts (code/modules/divine/divine_domains.dm).
// Hidden mechanic: keep it out of changelog lines and the wiki.

/client/proc/divine_domains_menu(god)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/list/row = pantheon_god(god)
	if (!row || !length(row["domains"]))
		to_chat(src, SPAN_WARNING("Pick your domains first (Divine Patron > Pantheon > Set my domains). Each one gives you an act."))
		return
	var/list/options = list()
	for (var/act in row["domains"])
		options["[divine_act_name(act)] ([act], costs [divine_act_cost(god, act)])"] = act
	var/cap = god_balance_num("act_daily", 3)
	var/picked = input(src, "Your reserve holds [round(divine_reserve_of(god))]. Domain acts left today: [max(0, cap - pantheon_daily_count(god, "act"))].", "Domain acts") as null|anything in options
	var/act = options[picked]
	if (act)
		divine_domain_act(god, act)

// Asks for the act's target and works it.
/client/proc/divine_domain_act(god, act)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/why = divine_act_refusal(god, act)
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
		return
	var/done = FALSE
	switch (divine_act_target(act))
		if ("site")
			var/list/places = divine_rite_altars(god)
			if (!places.len)
				to_chat(src, SPAN_WARNING("None of your faiths has a temple or holy site in this land."))
				return
			var/obj/A = places[input(src, "Around which temple or holy site?", divine_act_name(act)) as null|anything in sortList(places)]
			if (!A || divine_claim_of(src) != god || !divine_rights())
				return
			why = divine_site_refusal(god, act, A)
			if (!why)
				done = divine_act_at_site(god, act, A, ckey)
		if ("spot")
			var/turf/T = get_turf(mob)
			why = divine_lightning_refusal(god, T)
			if (!why)
				if (alert(src, "Call lightning onto the spot you are watching from ([T.x],[T.y])? People nearby get a 10 second warning.", divine_act_name(act), "Strike", "Cancel") != "Strike")
					return
				if (divine_claim_of(src) != god || !divine_rights())
					return
				done = divine_act_lightning(god, T, ckey)
		if ("wind")
			var/direction = input(src, "The wind blows from the [lowertext(map.winddirection)]. From where should it blow?", divine_act_name(act)) as null|anything in divine_winds()
			if (!direction || divine_claim_of(src) != god || !divine_rights())
				return
			why = divine_wind_refusal(direction)
			if (!why)
				done = divine_act_wind(god, direction, ckey)
		if ("follower")
			var/mob/living/human/H = divine_pick_human("Which follower?")
			if (!H || divine_claim_of(src) != god || !divine_rights())
				return
			why = divine_person_act_refusal(god, act, H, ckey)
			var/name = null
			if (!why && act == "trickery")
				name = divine_false_name_clean(input(src, "What name will strangers know [H.real_name] by?", divine_act_name(act)) as null|text)
				if (!name)
					why = "that name can't be used, or someone here already has it"
				if (divine_claim_of(src) != god || !divine_rights())
					return
			if (!why)
				done = divine_act_on_person(god, act, H, ckey, name)
		if ("pair")
			var/mob/living/human/A = divine_pick_human("Who is the first?")
			var/mob/living/human/B = A ? divine_pick_human("And the second?") : null
			if (!A || !B || divine_claim_of(src) != god || !divine_rights())
				return
			why = divine_pair_refusal(god, act, A, B, ckey)
			if (!why && divine_act_ask_pair(god, act, A, B, ckey))
				to_chat(src, SPAN_NOTICE("Both are asked. You pay only if both agree within a minute."))
				return
	if (done)
		to_chat(src, SPAN_NOTICE("Done: [lowertext(divine_act_name(act))]. Your reserve now holds [round(divine_reserve_of(god))]."))
	else
		to_chat(src, SPAN_WARNING(why ? "You can't: [why]." : "It did not take. Your reserve or today's acts may have run out."))
