// Divine Patron > Saints (code/modules/divine/divine_saints.dm).
// Hidden mechanic: keep it out of changelog lines and the wiki.

/client/proc/divine_saints_menu(god)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/list/saints = divine_saints_of(god)
	var/list/names = list()
	for (var/list/S in saints)
		names += "[S["name"]] ([S["kind"]][S["faith"] ? ", [S["faith"]]" : ""])"
	var/action = input(src, names.len ? "Your saints: [english_list(names)]." : "You have no saints yet.", "Saints") as null|anything in list("Raise a saint", "Let a saint go")
	if (!action || !divine_rights() || divine_claim_of(src) != god)
		return
	if (action == "Raise a saint")
		var/why = divine_saint_refusal(god)
		if (why)
			to_chat(src, SPAN_WARNING("You can't: [why]."))
			return
		var/list/C = divine_saint_candidates(god)
		if (!C.len)
			to_chat(src, SPAN_WARNING("None of your dead can be raised here: only your fallen Champion or a martyr offered at an altar of one of your faiths, whose body lies in this world."))
			return
		var/picked = input(src, "Raise whom to a saint? The faithful will pray to them, and you will answer.", "Saints") as null|anything in sortList(C)
		if (!picked || !divine_rights() || divine_claim_of(src) != god)
			return
		if (divine_saint_raise(god, C[picked], ckey))
			to_chat(src, SPAN_NOTICE("[C[picked]["name"]] is now a saint of yours."))
		return
	var/list/options = list()
	for (var/list/S in saints)
		options += S["name"]
	if (!options.len)
		return
	var/name = input(src, "Let which saint go? Their name leaves the Pray list.", "Saints") as null|anything in options
	if (name && divine_rights() && divine_claim_of(src) == god && divine_saint_remove(god, name, ckey))
		to_chat(src, SPAN_NOTICE("[name] is no longer among your saints."))
