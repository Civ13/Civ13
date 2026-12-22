// The god's window > Signs: dreams, omens and prophecies (code/modules/divine/divine_portents.dm).
// Hidden mechanic: keep it out of changelog lines and the wiki.

// id: a follower's "account|name", or empty to pick one.
/client/proc/divine_dream_menu(god, id)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/why = divine_portent_refusal(god, "dream")
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
		return
	if (!length(id))
		var/list/options = list()
		for (var/one in god_flock_of(god))
			var/label = divine_staff_client(src) ? "[god_flock_name(one)] ([god_flock_account(one)])" : god_flock_name(one)
			var/n = 1
			while (options[n > 1 ? "[label] ([n])" : label])
				n++
			options[n > 1 ? "[label] ([n])" : label] = one
		if (!options.len)
			to_chat(src, SPAN_NOTICE("You have no follower to send a dream to."))
			return
		id = options[input(src, "Who will have the dream? They can be away or in another land.", "Send a dream") as null|anything in sortList(options)]
		if (!id || !divine_rights() || divine_claim_of(src) != god)
			return
	why = divine_dream_refusal(god, id, ckey)
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
		return
	var/words = sanitize(input(src, "What does [god_flock_name(id)] dream? Up to 300 characters.", "Send a dream") as message|null, 300)
	if (!words || !divine_rights() || divine_claim_of(src) != god)
		return
	if (divine_dream_send(god, id, words, ckey))
		to_chat(src, SPAN_NOTICE("[god_flock_name(id)] will dream it when they next wake from a sleep."))
	else
		to_chat(src, SPAN_WARNING("The dream was not sent. Your reserve or today's dreams may have run out."))

/client/proc/divine_omen_menu(god, kind)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/list/omen = divine_omens()[kind]
	if (!omen)
		return
	var/why = divine_portent_refusal(god, "omen")
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
		return
	if (alert(src, "Show this sign to everyone in this land? \"[omen[4]]\"", omen[1], "Show it", "Cancel") != "Show it")
		return
	if (!divine_rights() || divine_claim_of(src) != god)
		return
	var/seen = divine_omen_show(god, kind, ckey)
	to_chat(src, isnull(seen) ? SPAN_WARNING("The sign did not appear.") : SPAN_NOTICE("[seen] people in this land noticed it."))

/client/proc/divine_prophecy_menu(god)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/why = divine_portent_refusal(god, "prophecy")
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
		return
	var/words = sanitize(input(src, "What do you foretell? Up to 240 characters.", "Speak a prophecy") as message|null, 240)
	if (!words || !divine_rights() || divine_claim_of(src) != god)
		return
	var/most = god_balance_num("prophecy_days_max", 30)
	var/days = input(src, "Within how many days will it come to pass (1 to [most])? If you have not declared it fulfilled by then, your followers see that it failed.", "Speak a prophecy", 7) as null|num
	if (!isnum(days) || !divine_rights() || divine_claim_of(src) != god)
		return
	if (divine_prophecy_speak(god, words, days, ckey))
		to_chat(src, SPAN_NOTICE("Your prophecy is written down, and your followers have heard it."))
	else
		to_chat(src, SPAN_WARNING("The prophecy was not spoken. Your reserve or today's prophecy may have run out."))

/client/proc/divine_prophecy_fulfil_menu(god, id)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	if (alert(src, "Declare this prophecy fulfilled? Your followers in every land are told.", "Prophecy", "Declare it", "Cancel") != "Declare it")
		return
	if (!divine_rights() || divine_claim_of(src) != god)
		return
	if (!divine_prophecy_fulfil(god, id, ckey))
		to_chat(src, SPAN_WARNING("Its day has already passed."))
