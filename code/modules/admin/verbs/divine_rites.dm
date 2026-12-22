// Divine Patron > Rites (code/modules/divine/divine_rites.dm).
// Hidden mechanic: keep it out of changelog lines and the wiki.

/client/proc/divine_rites_menu(god)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/list/kinds = divine_rite_kinds()
	var/list/options = list()
	for (var/kind in kinds)
		options["[kinds[kind]] (costs [divine_rite_cost(kind, god)])"] = kind
	var/picked = input(src, "Your reserve holds [round(divine_reserve_of(god))]. Rites left today: [max(0, god_balance_num("rite_daily", 3) - pantheon_daily_count(god, "rite"))].", "Divine rites") as null|anything in options
	var/kind = options[picked]
	if (kind)
		divine_rite_work(god, kind)

// Asks for one rite's target and works it.
/client/proc/divine_rite_work(god, kind)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/list/kinds = divine_rite_kinds()
	var/why = divine_rite_refusal(god, kind)
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
		return
	if (kind == "cure" || kind == "sicken")
		var/mob/living/human/H = divine_pick_human(kind == "cure" ? "Lift whose sickness?" : "Send a sickness to whom?")
		if (!H || !divine_rights() || divine_claim_of(src) != god)
			return
		why = divine_rite_sickness_refusal(god, H, kind, ckey)
		if (why)
			to_chat(src, SPAN_WARNING("You can't: [why]."))
			return
		if (divine_rite_sickness(god, H, kind, ckey))
			to_chat(src, SPAN_NOTICE("Done: [kinds[kind]] on [H.real_name]."))
		return
	var/list/altars = divine_rite_altars(god)
	if (!altars.len)
		to_chat(src, SPAN_WARNING("None of your faiths has a temple or holy site in this land."))
		return
	var/where = input(src, "Over which temple or holy site?", "Divine rites") as null|anything in sortList(altars)
	var/obj/A = altars[where]
	if (!A || !divine_rights() || divine_claim_of(src) != god)
		return
	if (divine_rite_sky(god, kind, A, ckey))
		to_chat(src, SPAN_NOTICE("The sky answers over [A.name]."))
	else
		to_chat(src, SPAN_WARNING("The sky did not answer: the reserve may be short, or the sky is full of storms."))
