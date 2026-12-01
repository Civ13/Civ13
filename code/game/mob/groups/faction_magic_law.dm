// ============================================================
// Warded laws (binding law plan PR 9). Hidden mechanic: keep it out of
// changelog lines, the wiki, the Crafting Atlas and anything an ordinary
// player sees.
// ------------------------------------------------------------
// A court whose faction (or nation) keeps a settlement or greater repository
// (repository_tiers.dm) can tie a criminal law to a real action where that
// repository's reach covers (ward_covers(), repository_wards.dm):
//   action  harm a person, pick a lock (justice_magic_actions(), a registry)
//   binds   everyone, everyone but members, everyone without its papers, or
//           only its exiles and outlaws
//   effect  Prevent (the act fails: "Your hand stops short.") or Witness (the
//           act happens and the court's witness records gain an incident).
// Only a lawmaker who can see magic sets it, only those who can see magic
// see it, and it waits for the law's 12 hours like any law. Each prevented
// attempt drains the paying repository (ward_drain) by the action's cost
// (config/magic_law_balance.json "law_drain"); a witness record costs a
// little. With too little charge the law simply fails. The court's officers
// are never stopped, and nobody is stopped from striking back at someone who
// struck them first.
//
// Warded sentence: a judge who can see magic, on a guilty criminal ruling,
// may add a hunger on the convict's account (up to 7 days): hunger and thirst
// drain 1.5x, but only while they stand within the reach of the court's
// repository, never below a safe floor, drawing a little charge each minute.
// Paused by an appeal, ended by a pardon or an overturn. Staff switch any
// warded law off in Admin > Courts.
//
// State, in the court's record: a law row's "ward" = list(action, binds,
// effect); "ward_sentences" = list(account -> list(name, until)).
// ============================================================

#define JUSTICE_WARD_SENTENCE_DAYS 7
#define JUSTICE_WARD_HUNGER 1.5
#define JUSTICE_WARD_FLOOR 150 // nutrition and water below which the hunger stops
#define JUSTICE_WARD_STRIKE_BACK 1200 // deciseconds a victim may answer a blow

/mob/living/human
	var/tmp/justice_ward_hunger = 1 // set each minute by justice_magic_tick()
	var/tmp/list/justice_struck_at = null // attacker -> world.time, for striking back

// action -> list(description, default drain). Later plans add to it.
/proc/justice_magic_actions()
	return list(
		"harm" = list("harming a person", 10),
		"lockpick" = list("picking a lock", 3))

/proc/justice_magic_binds()
	return list("everyone", "everyone but members", "everyone without its papers", "only its exiles and outlaws")

/proc/justice_magic_cost(action)
	var/list/costs = magic_balance("law_drain")
	if (islist(costs) && isnum(costs[action]) && costs[action] >= 0)
		return costs[action]
	var/list/A = justice_magic_actions()
	var/list/row = A[action]
	return islist(row) ? row[2] : 5

/proc/justice_magic_row_valid(list/W)
	return islist(W) && (W["action"] in justice_magic_actions()) && (W["binds"] in justice_magic_binds()) && (W["effect"] in list("Prevent", "Witness"))

/obj/map_metadata/proc/justice_magic_normalize(list/R)
	if (!islist(R["ward_sentences"]))
		R["ward_sentences"] = list()
	for (var/list/law in R["laws"])
		if (law["ward"] && (!justice_magic_row_valid(law["ward"]) || law["book"] != "criminal"))
			law -= "ward"
	var/list/WS = R["ward_sentences"]
	for (var/account in WS.Copy())
		var/list/row = WS[account]
		if (!islist(row) || row.len != 2 || !isnum(row[2]) || row[2] <= recruitment_now())
			WS -= account

// The court's live repository of settlement tier or more covering T, or null.
/proc/justice_court_ward(court, turf/T)
	if (!istext(court) || !T)
		return null
	var/group = findtext(court, "nation:") == 1 ? court : null
	for (var/obj/O in wards_at(T))
		if (O.magic_repo_tier < 3)
			continue
		if (O.magic_repo_faction == court || (group && O.magic_repo_group == group) || O.magic_repo_group == "faction:[court]")
			return O
	return null

/proc/justice_magic_binds_on(court, binds, mob/living/human/H)
	var/account = faction_roster_account(H)
	switch (binds)
		if ("everyone")
			return TRUE
		if ("everyone but members")
			return H.civilization != court
		if ("everyone without its papers")
			return H.civilization != court && !papers_admit(H, court, PAPERS_ADMIT_PASSES)
		if ("only its exiles and outlaws")
			var/list/R = map.justice_record(court)
			return account && (islist(R["outlaws"][account]) || justice_row_live(R["exiles"][account], 3))
	return FALSE

// Called before action happens. Returns TRUE when a warded law stops it.
// preventable FALSE (a shot already fired): only Witness laws act.
/proc/justice_magic_check(mob/living/human/offender, action, mob/living/human/victim = null, preventable = TRUE)
	if (!map || !istype(offender) || offender.stat != CONSCIOUS)
		return FALSE
	var/turf/T = get_turf(offender)
	if (!T)
		return FALSE
	if (istype(victim) && islist(offender.justice_struck_at) && isnum(offender.justice_struck_at["\ref[victim]"]) && world.time < offender.justice_struck_at["\ref[victim]"] + JUSTICE_WARD_STRIKE_BACK)
		return FALSE // striking back is never stopped
	for (var/court in justice_courts_at(T))
		if (map.justice_frozen(court) || justice_can_judge(court, offender, "criminal"))
			continue
		var/obj/repo = null
		var/list/R = map.justice_record(court)
		for (var/list/law in R["laws"])
			var/list/W = law["ward"]
			if (!justice_magic_row_valid(W) || W["action"] != action || !justice_law_in_force(law) || !justice_magic_binds_on(court, W["binds"], offender))
				continue
			if (!repo)
				repo = justice_court_ward(court, T)
			if (!repo)
				break
			if (W["effect"] == "Prevent")
				if (!preventable)
					continue
				var/cost = justice_magic_cost(action)
				if (ward_charge(repo) < cost)
					continue
				ward_drain(repo, cost, offender)
				to_chat(offender, SPAN_WARNING(action == "harm" ? "Your hand stops short." : "Your fingers will not close on it."))
				return TRUE
			if (ward_charge(repo) >= 1)
				ward_drain(repo, 1, offender)
				map.justice_incident(court, faction_roster_account(offender), offender.real_name, law["text"], T, list())
	return FALSE

// Called once harm is done, so the victim may strike back past any ward.
/proc/justice_magic_struck(mob/living/human/attacker, mob/living/human/victim)
	if (!istype(attacker) || !istype(victim) || attacker == victim)
		return
	if (!victim.justice_struck_at)
		victim.justice_struck_at = list()
	victim.justice_struck_at["\ref[attacker]"] = world.time
	if (victim.justice_struck_at.len > 20)
		victim.justice_struck_at.Cut(1, 2)

// --- Warded sentences ------------------------------------------------------------------------

/obj/map_metadata/proc/justice_ward_sentence(court, account, name, days, judge)
	var/list/R = justice_record(court)
	days = clamp(round(days), 1, JUSTICE_WARD_SENTENCE_DAYS)
	R["ward_sentences"][account] = list(name, recruitment_now() + days * 864000)
	log_game("COURT (ward): [judge] of [court] set a warded hunger on [name] ([account]) for [days] days.")
	return days

// Once a minute (justice_binding_tick()): who hungers where.
/proc/justice_magic_tick()
	if (!map)
		return
	var/list/sentenced = list()
	var/list/S = map.justice_state()
	for (var/court in S)
		var/list/R = map.justice_record(court)
		var/list/WS = R["ward_sentences"]
		if (!islist(WS))
			continue
		for (var/account in WS)
			var/list/row = WS[account]
			if (islist(row) && isnum(row[2]) && row[2] > recruitment_now() && !justice_paused(court, account))
				if (!sentenced[account])
					sentenced[account] = list()
				sentenced[account] += court
	for (var/mob/living/human/H in human_mob_list)
		var/before = H.justice_ward_hunger
		H.justice_ward_hunger = 1
		if (!sentenced.len || !H.client || H.stat == DEAD)
			continue
		var/list/courts = sentenced[faction_roster_account(H)]
		if (!islist(courts))
			continue
		var/turf/T = get_turf(H)
		for (var/court in courts)
			var/obj/repo = justice_court_ward(court, T)
			if (repo && ward_charge(repo) >= 1)
				ward_drain(repo, 0.1, null)
				H.justice_ward_hunger = JUSTICE_WARD_HUNGER
				if (before == 1)
					to_chat(H, SPAN_WARNING("You feel unusually hungry here."))
				break

// human_life.dm: the food and water drain multiplier; never below the floor.
/mob/living/human/proc/justice_ward_hunger_m()
	if (justice_ward_hunger <= 1 || nutrition < JUSTICE_WARD_FLOOR || water < JUSTICE_WARD_FLOOR)
		return 1
	return justice_ward_hunger

// --- Menus (only for those who can see magic) -------------------------------------------------

// Faction Justice > Warded laws (lawmaker).
/mob/living/human/proc/justice_magic_menu(faction)
	if (!magic_allowed())
		return
	var/list/R = map.justice_record(faction)
	var/list/offered = list()
	var/list/choices = list()
	for (var/list/law in R["laws"])
		if (law["book"] != "criminal")
			continue
		offered += list(law)
		var/list/W = law["ward"]
		var/list/A = justice_magic_actions()
		choices["[offered.len]. [law["text"]] - [justice_magic_row_valid(W) ? "[lowertext(W["effect"])]s [A[W["action"]][1]] by [W["binds"]]" : "no ward"]"] = offered.len
	if (!offered.len)
		to_chat(src, SPAN_NOTICE("[faction] has no criminal law to ward."))
		return
	if (!justice_court_ward(faction, get_turf(src)))
		to_chat(src, SPAN_NOTICE("No repository of [faction] of settlement reach or more covers this place. A warded law works only where one does."))
	var/pick = WWinput(src, "Ward which law?", "Wards", "Cancel", choices + "Cancel")
	if (!(pick in choices))
		return
	var/list/law = offered[choices[pick]]
	var/list/actions = list()
	var/list/known = justice_magic_actions()
	for (var/action in known)
		var/list/row = known[action]
		actions[capitalize(row[1])] = action
	var/what = WWinput(src, "Which act does the ward watch?", "Wards", "Cancel", actions + list("Remove the ward", "Cancel"))
	if (what == "Remove the ward")
		if (civilization == faction && justice_can_enact(faction, src, "criminal") && (law in R["laws"]))
			law -= "ward"
			log_game("COURT (ward): [key_name(src)] removed the ward of [faction]'s law [law["text"]].")
		return
	if (!(what in actions))
		return
	var/binds = WWinput(src, "Whom does it bind?", "Wards", "Cancel", justice_magic_binds() + "Cancel")
	if (!(binds in justice_magic_binds()))
		return
	var/effect = WWinput(src, "Prevent the act, or witness it for the court?", "Wards", "Cancel", list("Prevent", "Witness", "Cancel"))
	if (!(effect in list("Prevent", "Witness")) || civilization != faction || !justice_can_enact(faction, src, "criminal") || !magic_allowed() || !(law in R["laws"]))
		return
	law["ward"] = list("action" = actions[what], "binds" = binds, "effect" = effect)
	to_chat(src, SPAN_NOTICE("The ward will [lowertext(effect)] [lowertext(what)] by [binds] once the law is in force."))
	log_game("COURT (ward): [key_name(src)] warded [faction]'s law [law["text"]]: [effect] [actions[what]] by [binds].")

// Hearing (faction_court_cases.dm): after a guilty criminal ruling.
/mob/living/human/proc/justice_magic_sentence_offer(court, list/C)
	if (!magic_allowed() || !justice_court_ward(court, get_turf(src)) || !justice_can_judge(court, src, "criminal"))
		return null
	var/days = player_input(src, "Lay a warded hunger on [C["name"]] for some days (0 for none, at most [JUSTICE_WARD_SENTENCE_DAYS])? It works only within the reach of your repository.", "Ward", 0, "num", null, TRUE)
	if (!isnum(days) || days < 1)
		return null
	return map.justice_ward_sentence(court, C["account"], C["name"], days, real_name)

// Admin > Courts: switch a warded law off.
/proc/justice_magic_laws_listing()
	. = list()
	var/list/S = map.justice_state()
	for (var/court in S)
		var/list/R = map.justice_record(court)
		for (var/list/law in R["laws"])
			if (justice_magic_row_valid(law["ward"]))
				.["[justice_court_name(court)]: [law["text"]] ([law["ward"]["effect"]] [law["ward"]["action"]] by [law["ward"]["binds"]])"] = law

#undef JUSTICE_WARD_SENTENCE_DAYS
#undef JUSTICE_WARD_HUNGER
#undef JUSTICE_WARD_FLOOR
#undef JUSTICE_WARD_STRIKE_BACK
