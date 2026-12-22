// The god's window > Other gods: pledges, joint trials, joining a holy war and the
// council (code/modules/divine/divine_alliances.dm, divine_council.dm). Hidden
// mechanic: keep it out of changelog lines and the wiki.

/client/proc/divine_pledge_menu(god, ally)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	if (!divine_allied(god, ally))
		to_chat(src, SPAN_WARNING("You are not allied."))
		return
	var/most = god_balance_num("pledge_max", 300)
	var/amount = input(src, "How much of your reserve may [divine_label_for(ally)] draw on (0 to [most])? Half of each of its acts is paid from it, for [god_balance_num("pledge_days", 7)] days. 0 takes it back.", "Pledge", divine_pledge_left(god, ally)) as null|num
	if (isnull(amount) || !divine_rights() || divine_claim_of(src) != god)
		return
	if (divine_pledge_set(god, ally, amount, ckey))
		var/left = divine_pledge_left(god, ally)
		to_chat(src, SPAN_NOTICE(left ? "You have pledged [left] to [divine_label_for(ally)]." : "You have pledged nothing to [divine_label_for(ally)] now."))
	else
		to_chat(src, SPAN_WARNING("The pledge could not be made."))

/client/proc/divine_joint_menu(god, ally)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/list/options = list()
	for (var/list/T in divine_trials_open(god))
		if (!divine_joint_refusal(god, ally, T["id"]))
			options["[capitalize(divine_trial_kind_text(T))], for [T["faith"]] ([options.len + 1])"] = T["id"]
	if (!options.len)
		to_chat(src, SPAN_WARNING("You have no open trial to share. Set one under Faiths first. A pilgrimage or a house can't be shared."))
		return
	var/pick = input(src, "Which trial shall [divine_label_for(ally)] set too? Each of you rewards your own followers.", "Joint trial") as null|anything in options
	if (!pick || !divine_rights() || divine_claim_of(src) != god)
		return
	var/why = divine_joint_refusal(god, ally, options[pick])
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
	else if (divine_joint_ask(god, ally, options[pick], ckey))
		to_chat(src, SPAN_NOTICE("You have asked [divine_label_for(ally)]."))
	else
		to_chat(src, SPAN_WARNING("[divine_label_for(ally)] has too many such requests waiting."))

/client/proc/divine_joint_answer_menu(god, id, agree)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/faith = null
	if (agree)
		var/list/faiths = faith_god_faiths(god)
		if (!faiths.len)
			to_chat(src, SPAN_WARNING("You have no faith to set a trial to."))
			return
		faith = input(src, "To which of your faiths will you set it?", "Joint trial") as null|anything in faiths
		if (!faith || !divine_rights() || divine_claim_of(src) != god)
			return
	if (divine_joint_answer(god, id, faith, ckey))
		to_chat(src, SPAN_NOTICE(agree ? "The trial is set to [faith]." : "You have refused."))
	else
		to_chat(src, SPAN_WARNING("It could not be set. The trial may be closed, or [faith || "your faith"] has as many as it can hold."))

/client/proc/divine_war_join_menu(god, ally)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/why = divine_war_join_refusal(god, ally)
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
		return
	if (alert(src, "Join the holy war of [divine_label_for(ally)], [god_window_war_text(ally, divine_war_of(ally))]? Your followers and altars become part of it. You can leave again.", "Holy war", "Join", "Cancel") != "Join")
		return
	if (!divine_rights() || divine_claim_of(src) != god)
		return
	to_chat(src, divine_war_join(god, ally, ckey) ? SPAN_NOTICE("You have joined the holy war.") : SPAN_WARNING("The war is over, or you can no longer join it."))

/client/proc/divine_council_menu(god)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/why = divine_council_refusal(god)
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
		return
	var/list/options = list()
	var/list/matters = divine_council_matters()
	for (var/matter in matters)
		options[matters[matter]] = matter
	var/pick = input(src, "What will you put to the gods? They have [god_balance_num("council_vote_days", 2)] days to vote.", "Council") as null|anything in options
	if (!pick || !divine_rights() || divine_claim_of(src) != god)
		return
	var/words = null
	if (options[pick] == "words")
		words = sanitize(input(src, "What should the gods decide? Write it so that yes or no answers it.", "Council") as text|null, 200)
		if (!words || !divine_rights() || divine_claim_of(src) != god)
			return
	if (!divine_council_call(god, options[pick], words, ckey))
		to_chat(src, SPAN_WARNING("The council could not be called. Another god may have called one first."))
