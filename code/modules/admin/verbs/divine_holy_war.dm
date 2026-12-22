// Divine Patron > Holy war (staff gods plan PR 6; code/modules/divine/divine_holy_war.dm).
// Hidden mechanic: keep it out of changelog lines and the wiki.

/client/proc/divine_holy_war_menu(god)
	if (!divine_rights() || !god || divine_claim_of(src) != god)
		return
	var/list/W = divine_war_of(god)
	if (W && W["a"] != god && W["b"] != god)
		if (alert(src, "You fight this holy war [god_window_war_text(god, W)], beside [divine_label_for(W[divine_war_side(W, god)])]. Leave it?", "Holy war", "Leave the war", "Cancel") == "Leave the war" && divine_rights() && divine_claim_of(src) == god && divine_war_leave(god, ckey))
			to_chat(src, SPAN_NOTICE("You have left the holy war.")) // divine_alliances.dm
		return
	if (W)
		var/foe = W["a"] == god ? W["b"] : W["a"]
		var/mine = divine_war_sites(W, W["a"] == god ? "a" : "b") // divine_relics.dm
		var/theirs = divine_war_sites(W, W["a"] == god ? "b" : "a")
		var/action = input(src, "At holy war with [divine_label_for(foe)]: sites and relics taken [mine] to [theirs]; [round((W["until"] - world.realtime) / 36000, 0.1)] h left.", "Holy war") as null|anything in list("Yield the war")
		if (action == "Yield the war" && alert(src, "Yield? [divine_label_for(foe)] wins: +1 might for 30 days and 10% of your reserve.", "Holy war", "Yield", "Cancel") == "Yield")
			if (divine_rights() && divine_claim_of(src) == god && divine_war_end(W["id"], god, "yielded", ckey))
				to_chat(src, SPAN_NOTICE("You have yielded."))
		return
	var/list/L = pantheon_load()
	var/list/rivals = list()
	for (var/other in L["gods"])
		if (other != god && pantheon_relation(god, other) == "rival")
			rivals[divine_label_for(other)] = other
	if (!rivals.len)
		to_chat(src, SPAN_NOTICE("You are at rival with no god. Set a rival in Pantheon first."))
		return
	var/pick = input(src, "Declare a holy war on which rival?", "Holy war") as null|anything in rivals
	if (!pick)
		return
	var/foe = rivals[pick]
	var/why = divine_war_refusal(god, foe)
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
		return
	var/days = input(src, "For how many days (1 to [god_balance_num("war_days", 7)])?", "Holy war", god_balance_num("war_days", 7)) as null|num
	if (isnull(days) || !divine_rights() || divine_claim_of(src) != god)
		return
	to_chat(src, divine_war_declare(god, foe, days, ckey) ? SPAN_NOTICE("You have declared a holy war on [pick].") : SPAN_WARNING("It could not be declared."))
