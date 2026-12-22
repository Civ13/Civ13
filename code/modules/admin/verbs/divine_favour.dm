// Divine Patron > Grant favour, Send disfavour, Lift a favour, Divine reserve
// (staff gods plan PR 3; code/modules/divine/divine_favour.dm).
// Hidden mechanic: keep it out of changelog lines and the wiki.

// Divine Patron > Grant favour / Send disfavour.
/client/proc/divine_favour_menu(god, sign, mob/living/human/chosen = null)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/mob/living/human/H = chosen || divine_pick_human(sign > 0 ? "Favour whom?" : "Send disfavour to whom?")
	if (!H)
		return
	var/why = divine_favour_refusal(god, H, sign, ckey)
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
		return
	var/reserve = round(divine_reserve_of(god))
	var/list/options = list()
	var/list/T = divine_favour_tiers()
	var/high_left = god_balance_num("favour_high_daily", 3) - pantheon_daily_count(god, "favour_high")
	for (var/i in 1 to 4)
		var/list/row = T[i]
		var/cost = divine_favour_cost(god, i, sign)
		options["[divine_favour_name(i, sign)]: [row["hours"]] h, costs [cost][i >= 3 ? " ([max(0, high_left)] high left today)" : ""]"] = i
	var/picked = input(src, "[H.real_name]: which [sign > 0 ? "favour" : "disfavour"]? Your reserve holds [reserve].", "Divine Patron") as null|anything in options
	if (!picked || !divine_rights() || divine_claim_of(src) != god)
		return
	if (divine_favour_lay(god, H, options[picked], sign, ckey))
		to_chat(src, SPAN_NOTICE("[H.real_name] now carries your [lowertext(divine_favour_name(options[picked], sign))]."))
	else
		to_chat(src, SPAN_WARNING("It did not take: the reserve may be short, or today's high favours are spent."))

/client/proc/divine_favour_lift_menu(god)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/list/options = list()
	for (var/mob/living/human/H in human_mob_list)
		var/list/F = !QDELETED(H) ? H.divine_favour_now() : null
		if (F && F["god"] == god)
			options["[divine_who(H)]: [divine_favour_name(F["tier"], F["sign"])]"] = H
	if (!options.len)
		to_chat(src, SPAN_NOTICE("No one in this world carries your favour or disfavour."))
		return
	var/picked = input(src, "Lift which? Nothing is refunded.", "Divine Patron") as null|anything in options
	var/mob/living/human/H = options[picked]
	if (H && divine_rights() && divine_claim_of(src) == god && H.divine_favour_lift(god, ckey))
		to_chat(src, SPAN_NOTICE("Lifted from [H.real_name]."))

/client/proc/divine_reserve_page(god)
	var/list/L = divine_reserve_load()
	var/list/row = L[divine_book_key(god)]
	to_chat(src, "<b>Reserve of [divine_label_for(god)]:</b> [round(divine_reserve_of(god))] of [divine_reserve_capacity(god)]. Fed today: [islist(row) && row["day"] == pantheon_today() ? round(row["fed"]) : 0] of [god_balance_num("reserve_daily", 1000)]. High favours left today: [max(0, god_balance_num("favour_high_daily", 3) - pantheon_daily_count(god, "favour_high"))].")
