// The questions of rising to godhood (code/modules/divine/divine_rising.dm).
// Hidden mechanic: keep it out of changelog lines and the wiki.

// The god's window > Followers > Champion: call the Champion, or call it off.
/client/proc/divine_rising_menu(god)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/list/R = divine_rising_of(god)
	if (R)
		if (alert(src, R["god"] ? "[R["name"]] would become [R["god"]], of [R["domain"]]. Staff have yet to decide. Call it off?" : "[R["name"]] has not answered your call yet. Call it off?", "Rising", "Call it off", "Leave it") != "Call it off")
			return
		if (divine_rights() && divine_claim_of(src) == god && divine_rising_drop(god, ckey))
			to_chat(src, SPAN_NOTICE("You have called it off."))
		return
	var/why = divine_rising_refusal(god)
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
		return
	var/list/C = divine_champion_of(god)
	if (alert(src, "Call [C["name"]] to become a minor god under you? If they accept and staff approve, it costs you [god_balance_num("rise_cost", 500)] and you lose your Champion.", "Rising", "Call them", "Cancel") != "Call them")
		return
	if (!divine_rights() || divine_claim_of(src) != god)
		return
	to_chat(src, divine_rising_call(god, ckey) ? SPAN_NOTICE("You have called [C["name"]].") : SPAN_WARNING("They could not be called."))

// The Champion's verb, given by divine_champion_refresh_verbs while a call waits.
/mob/living/human/proc/divine_rising_answer_verb()
	set name = "Answer your god's call"
	set category = "IC"
	set desc = "Your god calls you to become a god beside it."
	var/god = divine_champion_god()
	var/list/R = god ? divine_rising_of(god) : null
	if (!R || R["god"] || !client)
		to_chat(src, SPAN_NOTICE("No call waits for you."))
		return
	switch (alert(src, "[divine_label_for(god)] would make you a minor god. You would play that god, and this character would live on as an ordinary person you can't use your powers on. Staff must approve.", "Your god's call", "Accept", "Refuse", "Not now"))
		if ("Refuse")
			divine_rising_drop(god, null)
			return
		if ("Accept")
			var/name = divine_clean_name(input(src, "What name will you be known by as a god?", "Your god's call") as text|null, 40)
			if (!name)
				return
			var/why = divine_rising_name_refusal(name)
			if (why)
				to_chat(src, SPAN_WARNING("You can't take it: [why]."))
				return
			var/domain = input(src, "What will you be the god of? It gives you one act no other domain has.", "Your god's call") as null|anything in pantheon_domains()
			if (!domain)
				return
			to_chat(src, divine_rising_answer(name, domain) ? SPAN_NOTICE("You have answered. Staff will decide, and you will be told.") : SPAN_WARNING("The call has faded."))

// Divine Patron > Pantheon > Answer a rising.
/client/proc/divine_rising_staff_menu()
	if (!check_rights(R_PERMISSIONS))
		return
	var/list/options = list()
	for (var/god in pantheon_all_gods())
		var/list/R = divine_rising_of(god)
		if (R && R["god"])
			options["[R["god"]], of [R["domain"]]: [R["name"]], Champion of [divine_label_for(god)]"] = god
	if (!options.len)
		to_chat(src, SPAN_NOTICE("No Champion waits for an answer."))
		return
	var/pick = input(src, "Which one?", "Answer a rising") as null|anything in options
	if (!pick)
		return
	var/god = options[pick]
	var/list/R = divine_rising_of(god)
	if (!R)
		return
	var/why = divine_rising_refusal(god)
	var/answer = alert(src, "[R["name"]] ([R["account"]]) would play [R["god"]], of [R["domain"]], under [divine_label_for(god)]. As Champion: [divine_rising_progress(god)]. They get the god verbs and no staff rights. Retire a god takes them away again.[why ? " Can't be approved now: [why]." : ""]", "Answer a rising", "Approve", "Refuse", "Cancel")
	if (!check_rights(R_PERMISSIONS))
		return
	switch (answer)
		if ("Approve")
			if (divine_rising_approve(god, ckey))
				to_chat(src, SPAN_NOTICE("[R["account"]] now plays [R["god"]]."))
				log_admin("[key_name(src)] approved [R["account"]] as the minor god [R["god"]] under [god].")
			else
				to_chat(src, SPAN_WARNING("It could not be done[why ? ": [why]" : ""]."))
		if ("Refuse")
			if (divine_rising_drop(god, ckey, TRUE))
				to_chat(src, SPAN_NOTICE("Refused. They stay Champion."))
