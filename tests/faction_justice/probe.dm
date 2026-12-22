// Native faction justice probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/game/mob/groups/faction_justice.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/justice_probe/New()
	map = src
/mob/living/human/justice_probe
	var/obj/item/probe_hand = null
/mob/living/human/justice_probe/New()
	icon_update = FALSE
	return
/mob/living/human/justice_probe/get_active_hand()
	return probe_hand
/mob/living/human/justice_probe/get_inactive_hand()
	return null
/mob/living/human/justice_probe/restrained()
	return FALSE
/mob/living/human/justice_probe/put_in_hands(obj/item/W)
	return FALSE
var/justice_p_failures = 0
var/justice_p_runtime_error = FALSE
/proc/justice_p_check(condition, label)
	if (!condition)
		justice_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	justice_p_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/justice_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		justice_p_checks()
	catch(var/exception/e)
		justice_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = justice_p_failures, "runtime_error" = justice_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/justice_p_member(name, ckey, x)
	var/mob/living/human/justice_probe/H = new(locate(x, 10, 1))
	H.real_name = name
	H.name = name
	H.stat = CONSCIOUS
	H.civilization = "Eagles"
	H.persistence_owner_ckey = ckey
	human_mob_list |= H
	return H

/proc/justice_p_checks()
	map.civilizations = TRUE // a civilization world, not a team round
	var/mob/living/human/justice_probe/L = justice_p_member("Ada Reeve", "adareeve", 10)
	map.custom_civs["Eagles"] = list(0, 0, 0, L, 0, 0, 0, 0, 5, 5, list())
	var/mob/living/human/justice_probe/J = justice_p_member("Bo Tanner", "botanner", 11)
	var/mob/living/human/justice_probe/A = justice_p_member("Cy Miller", "cymiller", 12)
	A.civilization = "Wolves"

	justice_p_check(!justice_can_judge("Eagles", J, "criminal"), "an ordinary member cannot judge")
	var/list/O = map.office_record("Eagles")
	O["offices"]["Judge"] = list("justice")
	map.office_appoint("Eagles", "Judge", "botanner", "Bo Tanner", 0)
	justice_p_check(justice_can_judge("Eagles", J, "criminal"), "a judge can")

	// Lawful custody (faction_custody.dm).
	justice_p_check(justice_custody_start(A, "Eagles", "sentence", 99, "Bo Tanner") == 30 && A.justice_custody_left == 30, "a custody ruling is capped at 30 minutes")
	justice_p_check(!justice_custody_start(A, "Eagles", "sentence", 10, "Bo Tanner"), "someone already held cannot be held twice")
	justice_p_check(findtext(justice_custody_examine_line(A), "lawfully held"), "examining a prisoner shows the lawful term")
	justice_custody_tick()
	justice_p_check(A.justice_custody_left == 30, "offline time does not count")
	justice_custody_release(A, "Bo Tanner")
	justice_p_check(!A.justice_custody_left && A.justice_custody_over == 0 && findtext(justice_custody_examine_line(A), "is over"), "after the term the holding is over")
	justice_p_check(justice_custody_start(A, "Eagles", "holding", 99, "Bo Tanner") == 30, "the day's custody across courts is capped at 60 minutes")
	justice_custody_release(A, "Bo Tanner")
	justice_p_check(!justice_custody_start(A, "Eagles", "sentence", 5, "Bo Tanner") && !map.justice_custody_room("cymiller"), "no more custody that day")
	A.stat = DEAD
	A.justice_custody_left = 5
	justice_custody_tick()
	justice_p_check(!A.justice_custody_left && A.justice_custody_over == -1, "custody ends with the body")
	A.stat = CONSCIOUS

	justice_p_check(map.justice_warrant("Eagles", "cymiller", "Cy Miller", "theft", "Bo Tanner"), "a warrant is issued")
	var/list/lines = justice_examine_lines(A)
	justice_p_check(lines.len == 1 && findtext(lines[1], "warrant"), "examining the wanted person shows the warrant")

	var/line = map.justice_sentence("Eagles", "cymiller", "Cy Miller", "theft", "Fine", 30, "Bo Tanner")
	var/list/R = map.justice_record("Eagles")
	justice_p_check(findtext(line, "fined 30 silver") && R["fines"]["cymiller"][2] == 30 && !R["warrants"]["cymiller"], "a fine is recorded and the warrant ends")
	justice_p_check(!justice_examine_lines(A).len, "a fined person is not wanted")
	map.justice_sentence("Eagles", "cymiller", "Cy Miller", "theft", "Fine", 9999, "Bo Tanner")
	justice_p_check(R["fines"]["cymiller"][2] == 530, "fines add up, each capped")
	justice_p_check(map.justice_pay_fine("Eagles", "cymiller", 30) == 500, "paying part leaves the rest")
	justice_p_check(map.justice_pay_fine("Eagles", "cymiller", 600) == 0 && !R["fines"]["cymiller"], "paying in full clears the fine")

	map.justice_sentence("Eagles", "cymiller", "Cy Miller", "murder", "Outlawry", 0, "Bo Tanner")
	lines = justice_examine_lines(A)
	justice_p_check(lines.len == 1 && findtext(lines[1], "outlaw of Eagles"), "an outlaw is shown as one")
	justice_p_check(findtext(map.justice_sentence("Eagles", "cymiller", "Cy Miller", "x", "Jail", 99, "Bo Tanner"), "30 minutes"), "jail is capped at 30 minutes")
	justice_p_check(map.justice_pardon("Eagles", "cymiller", "Ada Reeve") == "Cy Miller" && !justice_examine_lines(A).len, "a pardon clears everything")
	justice_p_check(!map.justice_pardon("Eagles", "nobody", "Ada Reeve"), "nobody to pardon, nothing happens")
	var/list/record = R["record"]
	justice_p_check(record.len >= 5 && findtext(record[record.len], "pardoned Cy Miller"), "the court record keeps every ruling")

	var/obj/item/weapon/paper/P = justice_paper(locate(5, 5, 1), "wanted: Cy Miller", justice_warrant_text("Eagles", "Cy <b>Miller</b>", "theft", "Bo Tanner"))
	justice_p_check(P.name == "wanted: Cy Miller" && findtext(P.info, "WANTED") && !findtext(P.info, "<b>Miller"), "a warrant prints as a wanted poster with names escaped")

	justice_p_check(justice_text_clean("  steal no horses  ") == "steal no horses", "laws are trimmed")
	R["warrants"]["bad"] = list("x")
	R["fines"]["zero"] = list("Z", 0)
	R["laws"] += 7
	map.justice_normalize()
	justice_p_check(!R["warrants"]["bad"] && !R["fines"]["zero"] && !(7 in R["laws"]), "malformed rows are dropped")
	var/list/laws = R["laws"]
	laws += list("Cancel", "Something else", "Cancel", "No theft")
	var/list/offered = laws.Copy()
	var/list/options = justice_law_choices(offered)
	justice_p_check(!("Cancel" in options) && !("Something else" in options) && options["1. Cancel"] == 1 && options["2. Something else"] == 2 && options["3. Cancel"] == 3, "reserved words and duplicate laws have independent choice labels")
	justice_p_check(isnull(justice_repeal_law_at(laws, offered, options["Cancel"])) && laws.len == 4, "the cancel control cannot repeal a law named Cancel")
	justice_p_check(justice_repeal_law_at(laws, offered, options["3. Cancel"]) == "Cancel" && laws.len == 3 && laws[1] == "Cancel", "repealing one duplicate leaves the other intact")
	justice_p_check(isnull(justice_repeal_law_at(laws, offered, options["2. Something else"])) && laws.len == 3 && laws[2] == "Something else", "a concurrent repeal invalidates a stale numbered choice")
	var/list/reordered = offered.Copy()
	reordered.Swap(1, 2)
	justice_p_check(isnull(justice_repeal_law_at(reordered, offered, options["3. Cancel"])) && reordered.len == 4, "an equal-length concurrent reorder also invalidates the menu")
	var/literal_warrant = offered[options["2. Something else"]]
	map.justice_warrant("Eagles", "cymiller", "Cy Miller", literal_warrant, "Bo Tanner")
	justice_p_check(R["warrants"]["cymiller"][2] == "Something else", "the warrant records the original law, not its numbered label or control")
	var/literal_trial = offered[options["1. Cancel"]]
	var/sentence = map.justice_sentence("Eagles", "cymiller", "Cy Miller", literal_trial, "Warning", 0, "Bo Tanner")
	var/latest_record = record[record.len]
	var/judgment = justice_judgment_text("Eagles", "Cy Miller", literal_trial, sentence, "Bo Tanner")
	justice_p_check(findtext(latest_record, "guilty of Cancel:") && findtext(judgment, "Cancel") && !findtext(judgment, "1. Cancel"), "the trial log and paper keep the original Cancel law without its display label")
	// Law books (faction_law_books.dm).
	justice_p_check(!justice_remedy_allowed("criminal", "theft", "Death") && justice_remedy_allowed("criminal", "violence", "Death"), "death is only for violence")
	justice_p_check(!justice_remedy_allowed("civil", "debt", "Custody") && justice_remedy_allowed("civil", "debt", "Distraint"), "civil laws give only civil remedies")
	var/now = recruitment_now()
	var/list/theft = justice_law_make("No stealing", "criminal", "theft", "Custody", "Ada Reeve", now)
	justice_p_check(!justice_law_in_force(theft) && justice_law_in_force(theft, now + 432000), "a new law takes effect twelve hours after it passes")
	justice_p_check(justice_sentences_for(theft) ~= list("Warning", "Fine", "Custody"), "a ruling cannot be heavier than the law allows")
	var/list/before = map.justice_laws_in_force("Eagles", "criminal")
	justice_p_check(map.justice_enact("Eagles", theft) && map.justice_laws_in_force("Eagles", "criminal").len == before.len, "a pending law cannot be charged yet")
	theft["effective"] = now - 1
	justice_p_check(map.justice_laws_in_force("Eagles", "criminal").len == before.len + 1, "it can be charged once in force")
	justice_p_check(!map.justice_laws_in_force("Eagles", "civil").len, "the civil book is separate")
	var/list/legacy = list("laws" = list("Old law", 5))
	map.justice_laws_normalize(legacy)
	var/list/old = legacy["laws"]
	justice_p_check(old.len == 1 && old[1]["book"] == "criminal" && justice_law_in_force(old[1]) && old[1]["text"] == "Old law", "laws written before the books become criminal laws in force")
	map.justice_allowance_grant("Eagles", "civil", 0, "probe")
	justice_p_check(!map.justice_enact("Eagles", justice_law_make("Pay debts", "civil", "debt", "Damages", "Ada Reeve", now)), "the allowance caps laws")
	map.justice_allowance_grant("Eagles", "civil", 25, "probe")
	justice_p_check(map.justice_allowance("Eagles", "civil") == 25 && map.justice_enact("Eagles", justice_law_make("Pay debts", "civil", "debt", "Damages", "Ada Reeve", now)), "staff raise the allowance")
	justice_p_check(justice_can_enact("Eagles", L, "criminal") && !justice_can_enact("Eagles", J, "criminal"), "the leader enacts")
	justice_p_check(justice_can_judge("Eagles", J, "criminal") && !justice_can_judge("Eagles", A, "criminal"), "the justice power judges")

	// Jurisdiction.
	justice_p_check(!justice_courts_at(locate(3, 3, 1)).len, "no court binds on open land")
	var/plot = map.land_register("Eagles", "Hall", locate(1, 1, 1), locate(8, 8, 1), "Ada Reeve")
	justice_p_check(istext(plot) && justice_jurisdiction(locate(3, 3, 1)) == "Eagles" && justice_binds("Eagles", locate(3, 3, 1)), "a court binds on its registered plot")
	justice_p_check(!justice_binds("Eagles", locate(20, 20, 1)), "and not beyond it")

	// Cases (faction_court_cases.dm).
	var/list/rob = justice_law_make("No robbery", "criminal", "theft", "Exile", "Ada Reeve", 0)
	rob["effective"] = 0
	var/case_id = map.justice_case_open("Eagles", "criminal", "cymiller", "Cy Miller", rob, list("Bo Tanner", "botanner"))
	var/list/CS = map.justice_case("Eagles", case_id)
	justice_p_check(justice_case_valid(CS) && CS["state"] == "open" && map.justice_open_case_of("Eagles", "cymiller") == case_id, "a summons opens a case")
	justice_p_check(justice_recusal(CS, "botanner") == "you opened this case" && justice_recusal(CS, "cymiller") == "you are the accused" && isnull(justice_recusal(CS, "adareeve")), "the judge who opened it, or the accused, cannot hear it")
	map.justice_case_enter("Eagles", case_id, "Bo Tanner", "botanner", "Seen near the barn", list())
	map.justice_case_warrant("Eagles", case_id, "Bo Tanner", "botanner")
	justice_p_check(CS["entries"][1]["kind"] == "text" && !CS["warrant"]["evidence"] && findtext(justice_warrant_line(CS["warrant"]), "issued without evidence"), "a warrant without evidence is marked so")
	justice_p_check(islist(R["warrants"]["cymiller"]), "the warrant is live")
	var/obj/item/weapon/paper/report = new(locate(4, 4, 1))
	report.court_evidence = justice_evidence_record("fingerprint register search", "the lifted print fits the card filed for Cy Miller")
	map.justice_case_enter("Eagles", case_id, "Bo Tanner", "botanner", "", list(report.court_evidence, list("forged" = TRUE)))
	justice_p_check(length(CS["entries"]) == 2 && CS["entries"][2]["kind"] == "evidence" && length(CS["entries"][2]["evidence"]) == 1 && justice_case_has_evidence(CS), "evidence entries keep only transcribed records")
	report.info = "Cy Miller is innocent"
	justice_p_check(findtext(justice_entry_line(CS["entries"][2]), "fits the card filed"), "rewriting the paper does not change the entry")
	justice_p_check(justice_hearing_sentences(rob, FALSE) ~= list("Warning", "Fine", "Exile") && ("Custody" in justice_hearing_sentences(rob, TRUE)), "body sentences need the accused present")
	justice_p_check(map.justice_silver_room("Eagles", "cymiller") == 1000, "a day allows 1000 silver")
	map.justice_silver_spend("Eagles", "cymiller", 700)
	justice_p_check(map.justice_silver_room("Eagles", "cymiller") == 300, "fines and costs count against it")
	map.justice_case_close("Eagles", case_id, "Guilty: exiled", "Ada Reeve")
	justice_p_check(CS["state"] == "closed" && map.justice_heard_recently("Eagles", "cymiller"), "one hearing per account per hour")
	map.justice_sentence("Eagles", "cymiller", "Cy Miller", "No robbery", "Exile", 99, "Ada Reeve")
	justice_p_check(islist(R["exiles"]["cymiller"]) && R["exiles"]["cymiller"][3] <= recruitment_now() + 7 * 864000 + 1, "exile is recorded for at most seven days")
	map.justice_pardon("Eagles", "cymiller", "Ada Reeve")
	justice_p_check(!R["exiles"]["cymiller"], "a pardon ends exile")
	CS["law"] = "broken"
	map.justice_normalize()
	justice_p_check(!map.justice_case("Eagles", case_id), "malformed cases are dropped")

	// Civil suits (faction_civil.dm).
	var/list/debt = justice_law_make("Pay what you owe", "civil", "debt", "Distraint", "Ada Reeve", 0)
	justice_p_check(justice_civil_remedies(debt, FALSE) ~= list("Damages", "Keep-off order", "Distraint") && ("Return of goods" in justice_civil_remedies(debt, TRUE)), "return of goods needs the defendant present")
	var/jid = map.justice_judgment_add("Eagles", "cymiller", "Cy Miller", "adareeve", "Ada Reeve", 120)
	justice_p_check(map.justice_judgment_pay("Eagles", jid, 20) == 100 && R["held"]["adareeve"] == 20, "a part payment is held for the creditor")
	var/turf/payout = locate(6, 6, 1)
	justice_p_check(map.justice_collect("Eagles", "adareeve", payout) == 20 && !R["held"]["adareeve"] && (locate(/obj/item/stack/money) in payout), "the creditor collects what the court holds")
	justice_p_check(!map.justice_distrainable("Eagles", "adareeve").len, "no distraint until the court orders it")
	R["judgments"][jid][7] = TRUE
	justice_p_check(map.justice_distrainable("Eagles", "adareeve") ~= list(jid), "distraint once ordered")
	// Garnishment: at most 49% per order, sold toward the judgment.
	map.custom_company["Mill Co"] = list(list(A, 80, 0))
	justice_p_check(map.justice_garnish("Eagles", jid, "Mill Co", 70, 60, A) == 49, "a garnishment takes at most 49%")
	var/list/order = R["garnish"][1]
	var/list/listing = null
	for (var/list/LST in map.sales_registry)
		if (LST.len >= 7 && LST[7] == order[1])
			listing = LST
	justice_p_check(listing && listing[4] == A && listing[2] == 49, "the stake is listed for sale in the debtor's name")
	map.custom_company["Mill Co"][1][3] = 60 // the market credits the seller
	justice_garnish_sold(listing, 60, "standard", A)
	justice_p_check(map.custom_company["Mill Co"][1][3] == 0 && R["judgments"][jid][5] == 40 && R["held"]["adareeve"] == 60 && !length(R["garnish"]), "the sale pays the creditor, not the debtor")
	// A sale above the debt leaves the rest with the debtor.
	map.justice_garnish("Eagles", jid, "Mill Co", 10, 100, A)
	order = R["garnish"][1]
	listing = null
	for (var/list/LST in map.sales_registry)
		if (LST.len >= 7 && LST[7] == order[1])
			listing = LST
	var/late_jid = map.justice_judgment_add("Eagles", "cymiller", "Cy Miller", "adareeve", "Ada Reeve", 10)
	map.justice_garnish("Eagles", late_jid, "Mill Co", 5, 10, A)
	var/list/late = R["garnish"][2]
	map.custom_company["Mill Co"][1][3] = 100
	justice_garnish_sold(listing, 100, "standard", A)
	justice_p_check(map.custom_company["Mill Co"][1][3] == 60 && !R["judgments"][jid] && R["held"]["adareeve"] == 100, "a sale above the debt leaves the rest with the seller")
	// A garnishment whose judgment was paid another way takes nothing.
	map.justice_judgment_pay("Eagles", late_jid, 10)
	map.justice_garnish_settle("Eagles")
	var/still_listed = FALSE
	for (var/list/LST in map.sales_registry)
		if (LST.len >= 7 && LST[7] == late[1])
			still_listed = TRUE
	justice_p_check(!still_listed && !length(R["garnish"]) && R["held"]["adareeve"] == 110, "a paid judgment takes its stake off the market and leaves held silver alone")
	late_jid = map.justice_judgment_add("Eagles", "cymiller", "Cy Miller", "adareeve", "Ada Reeve", 12)
	justice_p_check(map.justice_judgment_settle("Eagles", late_jid, 50) == 12 && !R["judgments"][late_jid] && R["held"]["adareeve"] == 110, "goods settle only what is owed, and no coin is held for them")
	// Coins: only what the debt needs leaves the hand, and the change is exact.
	var/obj/item/stack/money/silvercoin/purse = new(payout)
	purse.amount = 50
	var/obj/item/stack/money/given = justice_take_coins(purse, 12, A)
	justice_p_check(given != purse && given.amount == 12 && purse.amount == 38, "a stack pays only the coins owed")
	var/turf/change_at = locate(9, 9, 1)
	justice_pay_change(change_at, 2.3)
	var/change = 0
	for (var/obj/item/stack/money/C in change_at)
		change += C.amount * C.value
	justice_p_check(abs(change - 2.3) < 0.01, "change is paid in silver and copper")
	map.justice_keepoff("Eagles", "cymiller", "Cy Miller", "1", 99)
	justice_p_check(R["keepoff"]["cymiller"][3] <= recruitment_now() + 14 * 864000 + 1, "a keep-off order lasts at most 14 days")
	R["civil_fee"] = 999
	justice_p_check(map.justice_civil_fee("Eagles") == 50, "filing fees are capped")

	// Binding effects (faction_binding.dm).
	map.justice_sentence("Eagles", "cymiller", "Cy Miller", "No robbery", "Exile", 3, "Ada Reeve")
	justice_p_check(justice_exiled_at("cymiller", locate(3, 3, 1)) == "Eagles" && !justice_exiled_at("cymiller", locate(20, 20, 1)), "exile binds only on the court's land")
	justice_p_check(findtext(justice_exile_refusal(A, locate(3, 3, 1)), "exiled from the land of Eagles") && !justice_exile_refusal(L, locate(3, 3, 1)), "an exile cannot build, trade or claim a bed there")
	justice_p_check(justice_door_refuses(A, "Eagles") && !justice_door_refuses(A, "Wolves"), "the exiling faction's doors refuse them")
	justice_p_check(!justice_outlaw_at(A, locate(3, 3, 1)), "an exile is not yet an outlaw")
	A.justice_exile_court = "Eagles"
	A.justice_exile_minutes = 2
	justice_p_check(justice_outlaw_at(A, locate(3, 3, 1)) == "Eagles" && !justice_outlaw_at(A, locate(20, 20, 1)), "an exile who stays counts as an outlaw there only")
	A.justice_exile_court = null
	A.justice_exile_minutes = 0
	map.justice_pardon("Eagles", "cymiller", "Ada Reeve")
	map.justice_sentence("Eagles", "cymiller", "Cy Miller", "theft", "Fine", 20, "Bo Tanner")
	map.justice_fines_overdue("Eagles")
	justice_p_check(isnum(R["fine_due"]["cymiller"]) && !R["warrants"]["cymiller"], "a new fine starts its clock")
	R["fine_due"]["cymiller"] = recruitment_now() - 4 * 864000
	map.justice_fines_overdue("Eagles")
	justice_p_check(islist(R["warrants"]["cymiller"]) && findtext(R["warrants"]["cymiller"][2], "unpaid fine"), "an unpaid fine becomes a warrant after three days")
	map.justice_pardon("Eagles", "cymiller", "Ada Reeve")
	map.justice_normalize()
	justice_p_check(!R["fine_due"]["cymiller"], "a paid or pardoned fine stops its clock")
	map.justice_sentence("Eagles", "cymiller", "Cy Miller", "murder", "Outlawry", 0, "Bo Tanner")
	R["bounties"]["cymiller"] = list("Cy Miller", 50, "Ada Reeve")
	R["bounties"]["nobody"] = list("Nobody", 50, "Ada Reeve")
	map.justice_normalize()
	justice_p_check(islist(R["bounties"]["cymiller"]) && !R["bounties"]["nobody"], "a bounty lasts only while its outlaw does")
	map.justice_mark("Eagles", "cymiller", "Cy Miller", "theft")
	var/list/marks = justice_mark_lines(A, L)
	justice_p_check(marks.len >= 1 && findtext(marks[1], "court mark of Eagles"), "members see the court mark")
	var/mob/living/human/justice_probe/W = justice_p_member("Di Wolfe", "diwolfe", 13)
	W.civilization = "Wolves"
	justice_p_check(!justice_mark_lines(A, W).len, "strangers do not")
	map.justice_pardon("Eagles", "cymiller", "Ada Reeve")
	justice_p_check(!R["bounties"]["cymiller"] && !R["marks"]["cymiller"], "a pardon ends bounties and marks")
	var/obj/item/weapon/branding_iron/iron = new(locate(5, 5, 1))
	justice_p_check(!iron.is_branding_hot(), "a branding iron starts cold")
	iron.hot_until = world.time + 100
	J.probe_hand = iron
	justice_p_check(iron.is_branding_hot(), "heated, it can brand")
	J.probe_hand = null
	var/list/sentences = justice_hearing_sentences(justice_law_make("No murder", "criminal", "violence", "Brand", "Ada Reeve", 0), TRUE, J)
	justice_p_check(("Fine" in sentences) == !!research_node_known(J, "bronze_working") && ("Brand" in sentences) == !!research_node_known(J, "iron_smithing"), "fines and brands follow the judge's era")
	justice_p_check(!("Brand" in justice_hearing_sentences(justice_law_make("No murder", "criminal", "violence", "Brand", "Ada Reeve", 0), FALSE)), "a brand needs the convict present")

	// Mechanical laws and testimony (faction_witness.dm).
	var/list/assault = justice_law_make("No assault", "criminal", "violence", "Custody", "Ada Reeve", 0)
	assault["effective"] = 0
	R["laws"] += list(assault)
	justice_p_check(justice_signal_fits(assault, "harm") && !justice_signal_fits(assault, "lockpick"), "a signal must fit the law's class")
	justice_p_check(!justice_signal_laws("Eagles", "harm").len, "a law signals nothing until it is set to")
	assault["trigger"] = "harm"
	justice_p_check(justice_signal_laws("Eagles", "harm").len == 1, "a law in force with a signal is watched")
	assault["effective"] = recruitment_now() + 1000
	justice_p_check(!justice_signal_laws("Eagles", "harm").len, "no signal while the law waits to take effect")
	assault["effective"] = 0
	assault["trigger"] = "contraband"
	map.justice_normalize()
	justice_p_check(!assault["trigger"], "a signal that does not fit the class is dropped on load")
	assault["trigger"] = "harm"
	var/room = 0
	for (var/i in 1 to 25)
		if (map.justice_signal_room("Eagles"))
			room++
	justice_p_check(room == 20, "signals per court are capped each minute")
	var/inc_id = map.justice_incident("Eagles", "cymiller", "Cy Miller", "No assault", locate(4, 4, 1), list("botanner" = "Bo Tanner"))
	var/list/inc = R["incidents"][inc_id]
	justice_p_check(islist(inc) && findtext(justice_incident_facts(inc_id, inc), "Cy Miller was seen breaking No assault"), "a signal writes a witness record")
	justice_p_check(!map.justice_testify("Eagles", inc_id, "adareeve", "Ada Reeve", "I heard of it"), "only those who saw it may testify")
	justice_p_check(map.justice_testify("Eagles", inc_id, "botanner", "Bo Tanner", "He struck the miller"), "a witness testifies")
	justice_p_check(!map.justice_testify("Eagles", inc_id, "botanner", "Bo Tanner", "Again"), "once per witness per incident")
	var/list/evidence = justice_incident_evidence("Eagles", "cymiller")
	justice_p_check(evidence.len == 1 && justice_evidence_valid(evidence[1]) && findtext(evidence[1]["facts"], "He struck the miller"), "the record goes on a case as evidence")
	justice_p_check(!justice_incident_evidence("Eagles", "adareeve").len, "and only against the one seen")
	var/old_id = map.justice_incident("Eagles", "cymiller", "Cy Miller", "No assault", locate(4, 4, 1), list("botanner" = "Bo Tanner"))
	R["incidents"][old_id]["at"] = recruitment_now() - 4 * 864000
	justice_p_check(!map.justice_testify("Eagles", old_id, "botanner", "Bo Tanner", "Late"), "testimony has a filing window")
	justice_p_check(map.justice_find_false("Eagles", inc_id, "botanner", "Ada Reeve") && !map.justice_perjury_barred("Eagles", "botanner"), "one false finding is recorded")
	var/third = map.justice_incident("Eagles", "cymiller", "Cy Miller", "No assault", locate(4, 4, 1), list("botanner" = "Bo Tanner"))
	map.justice_testify("Eagles", third, "botanner", "Bo Tanner", "Lies")
	map.justice_find_false("Eagles", third, "botanner", "Ada Reeve")
	var/fourth = map.justice_incident("Eagles", "cymiller", "Cy Miller", "No assault", locate(4, 4, 1), list("botanner" = "Bo Tanner"))
	justice_p_check(map.justice_perjury_barred("Eagles", "botanner") && !map.justice_testify("Eagles", fourth, "botanner", "Bo Tanner", "More"), "two false findings bar the witness")
	var/obj/item/weapon/paper/lab = new(locate(5, 5, 1))
	lab.info = "<b>Fingerprint analysis</b><br>string abc"
	justice_forensic_evidence(lab, "microscope analysis")
	justice_p_check(justice_evidence_valid(lab.court_evidence) && findtext(lab.court_evidence["facts"], "string abc"), "forensic reports become court evidence")

	// Death sentences, estates, travel and extradition (faction_death.dm).
	var/list/killing = justice_law_make("No murder", "criminal", "violence", "Death", "Ada Reeve", 0)
	killing["effective"] = 0
	var/death_case = map.justice_case_open("Eagles", "criminal", "cymiller", "Cy Miller", killing, list("Bo Tanner", "botanner"))
	var/list/DC = map.justice_case("Eagles", death_case)
	justice_p_check(("Death" in justice_hearing_sentences(killing, FALSE)), "a death sentence may be passed in absence")
	justice_p_check(findtext(justice_death_refusal("Eagles", DC), "does not pass death sentences"), "a court must allow death sentences first")
	R["death_allowed"] = TRUE
	justice_p_check(findtext(justice_death_refusal("Eagles", DC), "Town or City"), "only a Town or City court")
	var/list/holders = map.province_holders()
	holders["P"] = list("faction:Eagles", 0, 0, null, 0)
	var/list/ranks = map.province_ranks()
	ranks["P"] = list(3, 0)
	justice_p_check(justice_court_rank("Eagles") == 3 && findtext(justice_death_refusal("Eagles", DC), "needs evidence"), "and only with evidence on the case")
	map.justice_case_enter("Eagles", death_case, "Bo Tanner", "botanner", "", list(justice_evidence_record("witness record", "seen")))
	justice_p_check(isnull(justice_death_refusal("Eagles", DC)), "then it may")
	map.justice_death_sentence("Eagles", "cymiller", "Cy Miller", "No murder", "Ada Reeve")
	justice_p_check(R["death"]["cymiller"][3] == "pending" && justice_death_live("cymiller") == "Eagles" && findtext(justice_death_refusal("Eagles", DC), "already under"), "one live death sentence per account")
	var/obj/item/weapon/paper/death_warrant/DW = justice_death_warrant(locate(11, 10, 1), "Eagles", "cymiller", "Cy Miller", "No murder", "Ada Reeve")
	J.probe_hand = DW
	A.loc = locate(12, 10, 1)
	J.loc = locate(11, 10, 1)
	justice_p_check(!justice_serve_death(J, A, DW) && R["death"]["cymiller"][3] == "pending", "a death warrant is not served outside the court's land")
	A.loc = locate(4, 3, 1)
	J.loc = locate(3, 3, 1)
	justice_p_check(!A.justice_death_until && justice_serve_death(J, A, DW), "serving the warrant in person on the court's land")
	justice_p_check(R["death"]["cymiller"][3] == "marked" && A.justice_death_until > recruitment_now() && A.justice_death_until <= recruitment_now() + 7 * 864000 + 1 && A.justice_death_court == "Eagles", "starts the death mark")
	justice_p_check(findtext(jointext(justice_mark_lines(A, L), " "), "marked for death"), "the court's members see the mark")
	var/list/travel = A.justice_travel_state()
	var/list/cleaned = justice_travel_clean(travel)
	justice_p_check(cleaned["death"] == "Eagles" && cleaned["until"] == A.justice_death_until, "the mark travels between regions")
	var/list/forged = justice_travel_clean(list("death" = "Eagles", "until" = recruitment_now() + 400 * 864000))
	justice_p_check(forged["until"] <= recruitment_now() + 14 * 864000, "a travelled mark is capped")
	var/jid2 = map.justice_judgment_add("Eagles", "cymiller", "Cy Miller", "adareeve", "Ada Reeve", 50)
	A.loc = locate(20, 20, 1)
	justice_on_death(A)
	justice_p_check(!A.justice_executed && A.justice_death_until > recruitment_now() && R["death"]["cymiller"][3] == "marked", "dying outside the court's land does not carry out the sentence")
	A.loc = locate(4, 3, 1)
	justice_on_death(A)
	justice_p_check(A.justice_executed == "Eagles" && R["death"]["cymiller"][3] == "carried out" && !A.justice_death_until, "dying while marked carries out the sentence")
	justice_p_check(R["judgments"][jid2][7], "the estate opens to distraint")
	A.justice_executed = null
	map.treaty_draft("Eagles", list("Wolves"), "Peace", "Peace and law", "Ada Reeve")
	var/list/treaties = map.treaty_list()
	var/list/TR = treaties[treaties[treaties.len]]
	TR["extradition"] = TRUE
	justice_p_check(!justice_extradition_partners("Eagles").len, "a draft binds nobody")
	TR["status"] = "in force"
	justice_p_check(justice_extradition_partners("Eagles") ~= list("Wolves"), "extradition partners")
	map.justice_warrant("Wolves", "diwolfe", "Di Wolfe", "theft", "Wolf judge")
	justice_p_check(justice_warrant_honoured("Eagles", "diwolfe") == "Wolves", "a partner's warrant is honoured")
	map.justice_sentence("Wolves", "diwolfe", "Di Wolfe", "theft", "Exile", 2, "Wolf judge")
	justice_p_check(justice_exiled_at("diwolfe", locate(3, 3, 1)) == "Wolves" && justice_door_refuses(W, "Eagles"), "and a partner's exile")
	justice_p_check(("exiled by Wolves" in justice_ledger_entries("diwolfe")) && ("owes a judgment of Eagles" in justice_ledger_entries("cymiller")), "the ledger says what follows an account to other lands")

	// Appeals and staff oversight (faction_appeals.dm).
	var/list/theft2 = justice_law_make("No stealing", "criminal", "theft", "Exile", "Ada Reeve", 0)
	theft2["effective"] = 0
	var/appeal_case = map.justice_case_open("Eagles", "criminal", "diwolfe", "Di Wolfe", theft2, list("Bo Tanner", "botanner"))
	map.justice_sentence("Eagles", "diwolfe", "Di Wolfe", "No stealing", "Exile", 3, "Bo Tanner")
	map.justice_fine("Eagles", "diwolfe", "Di Wolfe", 20)
	map.justice_case_close("Eagles", appeal_case, "Guilty: exiled", "Bo Tanner")
	map.justice_ruling_note("Eagles", appeal_case, "Guilty", "Exile", 3, 20, null)
	justice_p_check(justice_appealable(map.justice_case("Eagles", appeal_case)), "a fresh guilty ruling can be appealed")
	TR["status"] = "renounced" // only this court's exile counts below
	justice_p_check(justice_exiled_at("diwolfe", locate(3, 3, 1)) == "Eagles", "the exile binds before an appeal")
	justice_p_check(map.justice_appeal_file("Eagles", appeal_case, "Di Wolfe", "I was elsewhere") && !justice_appealable(map.justice_case("Eagles", appeal_case)), "it can be appealed once")
	justice_p_check(justice_paused("Eagles", "diwolfe") && !justice_exiled_at("diwolfe", locate(3, 3, 1)), "a pending appeal pauses the exile")
	var/list/AC = map.justice_case("Eagles", appeal_case)
	AC["appeal"]["filed"] = recruitment_now() - 4 * 864000
	map.justice_normalize()
	justice_p_check(findtext(AC["appeal"]["state"], "upheld") && justice_exiled_at("diwolfe", locate(3, 3, 1)) == "Eagles", "an appeal not heard in time stands upheld")
	AC["appeal"] = null
	map.justice_appeal_file("Eagles", appeal_case, "Di Wolfe", "Again")
	R["fines"]["diwolfe"][2] = 5 // 15 of the 20 already paid
	var/undone = map.justice_appeal_decide("Eagles", appeal_case, "Overturn", "Nation judge")
	justice_p_check(findtext(undone, "overturned") && !R["exiles"]["diwolfe"] && !R["fines"]["diwolfe"] && R["held"]["diwolfe"] == 15, "overturning ends the exile, strikes the costs and holds what was paid")
	justice_p_check(!map.justice_ruling_undo("Eagles", appeal_case, "staff"), "a ruling is undone only once")
	var/fine_case = map.justice_case_open("Eagles", "criminal", "diwolfe", "Di Wolfe", theft2, list("Bo Tanner", "botanner"))
	map.justice_sentence("Eagles", "diwolfe", "Di Wolfe", "No stealing", "Fine", 100, "Bo Tanner")
	map.justice_case_close("Eagles", fine_case, "Guilty: fined", "Bo Tanner")
	map.justice_ruling_note("Eagles", fine_case, "Guilty", "Fine", 100, 0, null)
	justice_p_check(findtext(map.justice_ruling_reduce("Eagles", fine_case, 40, "staff"), "reduced") && R["fines"]["diwolfe"][2] == 40, "staff can reduce a fine")
	R["frozen_until"] = recruitment_now() + 864000
	justice_p_check(map.justice_frozen("Eagles") && !justice_can_judge("Eagles", J, "criminal") && !justice_can_enact("Eagles", L, "criminal"), "a frozen court cannot judge or make laws")
	R["frozen_until"] = null
	justice_p_check(justice_can_judge("Eagles", J, "criminal"), "until it is unfrozen")
	justice_lift_immunity("botanner", "staff", "bribes")
	justice_p_check(justice_immunity_lifted("@2botanner")[2] == "bribes", "lifting immunity covers every character of the player")

	// Warded laws (faction_magic_law.dm).
	justice_p_check(justice_magic_row_valid(list("action" = "harm", "binds" = "everyone", "effect" = "Prevent")) && !justice_magic_row_valid(list("action" = "fly", "binds" = "everyone", "effect" = "Prevent")), "a ward names a known act, whom it binds and its effect")
	justice_p_check(justice_magic_cost("harm") == magic_era_cost(10) && justice_magic_cost("lockpick") == magic_era_cost(3), "harm costs the ward most (scaled by the land's era)")
	var/list/guard = justice_law_make("No brawling", "civil", "injury", "Damages", "Ada Reeve", 0)
	guard["ward"] = list("action" = "harm", "binds" = "everyone", "effect" = "Prevent")
	R["laws"] += list(guard)
	map.justice_normalize()
	justice_p_check(!guard["ward"], "only criminal laws are warded")
	justice_p_check(justice_magic_binds_on("Eagles", "everyone but members", W) && !justice_magic_binds_on("Eagles", "everyone but members", J), "members can be spared")
	justice_p_check(!justice_magic_check(W, "harm", J), "no repository, no ward")
	justice_magic_struck(W, J)
	justice_p_check(islist(J.justice_struck_at) && J.justice_struck_at["\ref[W]"] == world.time, "a blow lets the victim strike back")
	map.justice_ward_sentence("Eagles", "diwolfe", "Di Wolfe", 99, "Ada Reeve")
	justice_p_check(R["ward_sentences"]["diwolfe"][2] <= recruitment_now() + 7 * 864000 + 1, "a warded hunger lasts at most seven days")
	W.justice_ward_hunger = 1.5
	W.nutrition = 400
	W.water = 400
	justice_p_check(W.justice_ward_hunger_m() == 1.5, "it quickens hunger")
	W.nutrition = 100
	justice_p_check(W.justice_ward_hunger_m() == 1, "but never below a safe floor")
	map.justice_pardon("Eagles", "diwolfe", "Ada Reeve")
	justice_p_check(!R["ward_sentences"]["diwolfe"], "a pardon lifts it")
	map.justice_ward_sentence("Eagles", "diwolfe", "Di Wolfe", 2, "Ada Reeve", list("weariness", "dullness", "plenty", "weariness", "hunger"))
	justice_p_check(R["ward_sentences"]["diwolfe"][3] ~= list("weariness", "dullness", "hunger"), "a sentence carries up to three banes and never a blessing")
	R["ward_sentences"]["old"] = list("Old One", recruitment_now() + 600)
	map.justice_normalize()
	justice_p_check(R["ward_sentences"]["old"][3] ~= list("hunger"), "an older sentence keeps its hunger")
	W.justice_ward_hunger = 0.75
	justice_p_check(W.justice_ward_hunger_m() == 0.75, "plenty slows hunger even when fed little")
	W.justice_ward_hunger = 1
	var/full_cap = W.diet_stamina_cap()
	W.justice_ward_pool = 0.75
	justice_p_check(W.diet_stamina_cap() < full_cap, "weariness shrinks the store of stamina")
	W.justice_ward_pool = 1
	var/sharp = W.getStatCoeff("crafting")
	W.justice_ward_dull = 20
	justice_p_check(W.getStatCoeff("crafting") < sharp && W.getStatCoeff("crafting") > 0, "dullness lowers skills but never to nothing")
	W.justice_ward_dull = 0
	R["border_wards"] = list(list("kind" = "entry", "binds" = "everyone"), list("kind" = "fly", "binds" = "everyone"), list("kind" = "exit", "binds" = "everyone"), list("kind" = "goods", "binds" = "everyone"), list("kind" = "entry", "binds" = "everyone but members"))
	map.justice_normalize()
	justice_p_check(length(R["border_wards"]) == 3 && map.justice_border_live >= 1, "at most three border wards, and the world knows to check them")
	justice_p_check(!justice_border_stops(W, locate(W.x + 1, W.y, W.z)), "no repository, no border ward")
	var/list/NR = map.justice_record("nation:probe")
	NR["nation_effects"] = list(list("effect" = "vigour", "target" = "its members"), list("effect" = "storms", "target" = "everyone"))
	map.justice_normalize()
	justice_p_check(length(NR["nation_effects"]) == 1, "a nation lays only known blessings and banes")
	justice_p_check(justice_nation_target_on("nation:probe", "everyone", W) && !justice_nation_target_on("nation:probe", "its members", W), "a nation's effect touches only whom it names")
	var/list/wards_listed = justice_magic_laws_listing()
	var/border_name = null
	for (var/name in wards_listed)
		if (wards_listed[name][1] == "border_wards")
			border_name = name
	justice_p_check(border_name && wards_listed.len >= 4, "staff see every border ward and nation effect")
	justice_magic_switch_off(wards_listed[border_name])
	justice_p_check(length(R["border_wards"]) == 2, "staff switch a border ward off")
	R["border_wards"] = list()
	map.justice_border_count()
	justice_p_check(!map.justice_border_live, "with no border wards nobody's steps are checked")
	map.justice_pardon("Eagles", "diwolfe", "Ada Reeve")

	// Court offices (faction_court_offices.dm).
	var/mob/living/human/justice_probe/K = justice_p_member("Kit Clerk", "kitclerk", 14)
	var/mob/living/human/justice_probe/B = justice_p_member("Ben Bailiff", "benbailiff", 15)
	O["offices"]["Clerk"] = list("records")
	O["offices"]["Bailiff"] = list("warrants")
	map.office_appoint("Eagles", "Clerk", "kitclerk", "Kit Clerk", 0)
	map.office_appoint("Eagles", "Bailiff", "benbailiff", "Ben Bailiff", 0)
	map.office_normalize()
	justice_p_check(("records" in O["offices"]["Clerk"]) && ("warrants" in faction_power_label_list()), "court office powers are kept as office powers")
	justice_p_check(justice_can_record("Eagles", K) && !justice_can_judge("Eagles", K, "criminal") && justice_office_allows("Eagles", K, "Enter on a case") && !justice_office_allows("Eagles", K, "Sign a warrant"), "a clerk enters evidence but does not judge")
	justice_p_check(justice_can_serve("Eagles", B) && justice_can_serve("Eagles", J) && !justice_can_serve("Eagles", K), "judges and bailiffs serve death warrants")
	justice_p_check(justice_holds_office(K) && justice_holds_office(B), "court officers share judicial immunity")
	var/list/brawl = justice_law_make("No brawling in court", "criminal", "violence", "Fine", "Ada Reeve", 0)
	var/jury_case = map.justice_case_open("Eagles", "criminal", "evaloft", "Eva Loft", brawl, list("Bo Tanner", "botanner"))
	var/list/JC = map.justice_case("Eagles", jury_case)
	JC["master"] = list("kitclerk", "Kit Clerk", "Bo Tanner")
	justice_p_check(justice_office_recusal(JC, "kitclerk") == "you are its special master" && justice_recusal(JC, "kitclerk") == "you are its special master", "a special master cannot hear the case")
	JC["advocate_account"] = "benbailiff"
	justice_p_check(justice_recusal(JC, "benbailiff") == "you speak for the accused", "nor can its public advocate")
	JC["advocate_account"] = null
	R["jury_trials"] = TRUE
	justice_p_check(justice_jury_required("Eagles"), "a Town court may require juries")
	justice_p_check(isnull(J.justice_office_verdicts("Eagles", jury_case, JC, "Guilty", "Not guilty")), "no verdict before a jury is called")
	justice_p_check(map.justice_jury_call("Eagles", jury_case, "botanner") && !map.justice_jury_call("Eagles", jury_case, "botanner"), "one jury per case")
	justice_p_check(!map.justice_jury_vote("Eagles", jury_case, "evaloft", "Not guilty") && !map.justice_jury_vote("Eagles", jury_case, "botanner", "Guilty") && !map.justice_jury_vote("Eagles", jury_case, "kitclerk", "Guilty"), "the accused, the judge who called it and the master do not sit")
	justice_p_check(map.justice_jury_vote("Eagles", jury_case, "adareeve", "Guilty") && !map.justice_jury_vote("Eagles", jury_case, "adareeve", "Not guilty"), "one vote per house")
	map.justice_jury_vote("Eagles", jury_case, "benbailiff", "Guilty")
	justice_p_check(justice_jury_verdict(JC) == "open" && isnull(J.justice_office_verdicts("Eagles", jury_case, JC, "Guilty", "Not guilty")), "the hearing waits while the jury sits")
	JC["jury"]["closes"] = recruitment_now() - 1
	justice_p_check(justice_jury_verdict(JC) == "few", "too few jurors leave it to the judge")
	var/list/judge_alone = J.justice_office_verdicts("Eagles", jury_case, JC, "Guilty", "Not guilty")
	justice_p_check(judge_alone && judge_alone.len == 2 && findtext(JC["jury_result"], "too few"), "and the record says so")
	JC["jury"]["votes"]["diwolfe"] = "Not guilty"
	justice_p_check(justice_jury_verdict(JC) == "Guilty", "the majority decides")
	JC["jury"]["votes"]["zedquill"] = "Not guilty"
	justice_p_check(justice_jury_verdict(JC) == "Not guilty", "a tie acquits")
	JC["master_finding"] = list("by" = "Kit Clerk", "verdict" = "Guilty", "text" = "Seen.", "evidence" = list(), "at" = recruitment_now(), "decision" = "accepted by Bo Tanner")
	var/list/bound = J.justice_office_verdicts("Eagles", jury_case, JC, "Guilty", "Not guilty")
	justice_p_check(bound && bound.len == 1 && bound[1] == "Not guilty", "the jury stands over a master's finding")
	R["jury_trials"] = null
	bound = J.justice_office_verdicts("Eagles", jury_case, JC, "Guilty", "Not guilty")
	justice_p_check(bound && bound.len == 1 && bound[1] == "Guilty", "an accepted finding decides the verdict")
	JC["master"] = list(1, 2, 3)
	map.justice_normalize()
	justice_p_check(isnull(JC["master"]), "a broken master row is dropped")
	justice_p_check(findtext(jointext(justice_case_text("Eagles", jury_case, JC), " "), "Master's finding"), "the case shows the master's finding")

	map.justice_rename("Eagles", "Hawks")
	justice_p_check(islist(map.justice_state()["Hawks"]) && !map.justice_state()["Eagles"], "the court follows a faction rename")
