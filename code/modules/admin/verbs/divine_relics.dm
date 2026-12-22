// The god's window > Faiths > Relics (code/modules/divine/divine_relics.dm).
// Hidden mechanic: keep it out of changelog lines and the wiki.

/client/proc/divine_relic_menu(god)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/why = divine_relic_refusal(god)
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
		return
	var/list/options = list()
	for (var/mob/living/human/H in god_window_followers(god))
		for (var/obj/item/I in list(H.l_hand, H.r_hand))
			if (!divine_relic_item_refusal(I))
				options["[I.name], held by [divine_who(H)][I == H.l_hand ? " (left hand)" : ""]"] = list(H, I)
	if (!options.len)
		to_chat(src, SPAN_WARNING("No follower in this land holds an object that could be a relic. It must be one lasting object, not a pile, a container or something to use up."))
		return
	var/picked = input(src, "Which object will you make holy? It costs [divine_relic_cost()].", "Make a relic") as null|anything in sortList(options)
	var/list/pair = options[picked]
	if (!pair || !divine_rights() || divine_claim_of(src) != god)
		return
	var/name = divine_clean_name(input(src, "What will it be called? Everyone sees this name on it.", "Make a relic") as text|null, 40)
	if (!name || !divine_rights() || divine_claim_of(src) != god)
		return
	var/mob/living/human/H = pair[1]
	why = divine_relic_make_refusal(god, H, pair[2], ckey)
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
	else if (divine_relic_make(god, H, pair[2], name, ckey))
		to_chat(src, SPAN_NOTICE("[name] is your relic. [H.real_name] holds it."))
	else
		to_chat(src, SPAN_WARNING("It did not take. Your reserve or today's relic may have run out."))

/client/proc/divine_relic_release_menu(god, id)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/list/R = divine_relic_row(god, id)
	if (!R || alert(src, "Let [R["name"]] go? It becomes an ordinary object, and you can make another in its place.", "Relics", "Let it go", "Cancel") != "Let it go")
		return
	if (!divine_rights() || divine_claim_of(src) != god)
		return
	if (divine_relic_release(god, id, ckey))
		to_chat(src, SPAN_NOTICE("[R["name"]] is no longer your relic."))
