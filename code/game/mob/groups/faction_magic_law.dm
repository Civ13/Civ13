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
// may lay up to JUSTICE_WARD_EFFECTS_MAX banes on the convict's account (up to
// 7 days): quickened hunger and thirst (1.5x), a smaller store of stamina
// (75%) or dulled skills (two levels, 20 points). They work only while the
// convict stands within the reach of the court's repository, never below a
// safe floor and never lethal by themselves, drawing a little charge each
// minute per bane. Paused by an appeal, ended by a pardon or an overturn.
//
// Border wards: a court whose provincial or national repository covers the
// crossing may ward its border (at most JUSTICE_BORDER_WARDS): deny entry,
// deny exit, or stop banned goods at the crossing (the carrier is held until
// they drop them; containers whose hidden_from_wards() is TRUE are skipped).
// Each stop drains the repository; at too little charge, or once the court no
// longer rules the province, the ward fails. An exit ward holds a person at
// most JUSTICE_EXIT_HOLDS times in ten minutes, so it never traps anyone.
//
// Nation blessings and banes: a nation whose national repository covers a
// place may lay up to JUSTICE_NATION_EFFECTS effects there on chosen people
// (its members, everyone but its members, its exiles and outlaws, everyone).
// Upkeep each minute: per effect, per person it touches, drawn through
// ward_draw_nation(); unpaid, the nation's effects lapse that minute. A person
// feels one nation's effects at a time, and a bane outweighs a blessing.
//
// Staff switch any warded law, border ward or nation effect off in Admin >
// Courts.
//
// State, in the court's record: a law row's "ward" = list(action, binds,
// effect); "ward_sentences" = list(account -> list(name, until, effects));
// "border_wards" = list(list("kind", "binds")); a nation court's
// "nation_effects" = list(list("effect", "target")).
// ============================================================

#define JUSTICE_WARD_SENTENCE_DAYS 7
#define JUSTICE_WARD_HUNGER 1.5
#define JUSTICE_WARD_FLOOR 150 // nutrition and water below which the hunger stops
#define JUSTICE_WARD_STRIKE_BACK 1200 // deciseconds a victim may answer a blow
#define JUSTICE_WARD_EFFECTS_MAX 3
#define JUSTICE_BORDER_WARDS 3
#define JUSTICE_NATION_EFFECTS 3
#define JUSTICE_EXIT_HOLDS 3
#define JUSTICE_WARD_POOL_BANE 0.75
#define JUSTICE_WARD_POOL_BLESSING 1.1
#define JUSTICE_WARD_DULL 20 // two skill levels
#define JUSTICE_WARD_KEEN 10
#define JUSTICE_WARD_PLENTY 0.75

/mob/living/human
	var/tmp/justice_ward_hunger = 1 // set each minute by justice_magic_tick()
	var/tmp/justice_ward_pool = 1 // stamina store multiplier, set by justice_magic_tick()
	var/tmp/justice_ward_dull = 0 // skill points lost (negative: gained), set by justice_magic_tick()
	var/tmp/list/justice_struck_at = null // attacker -> world.time, for striking back
	var/tmp/list/justice_exit_held = null // world.time of each exit ward hold
	var/tmp/justice_border_stopped_at = 0 // world.time of the last charged stop

/obj/map_metadata
	var/tmp/justice_border_live = 0 // courts with border wards; 0 skips the movement check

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
		return magic_era_cost(costs[action]) // magic_era.dm
	var/list/A = justice_magic_actions()
	var/list/row = A[action]
	return magic_era_cost(islist(row) ? row[2] : (action == "goods" ? 3 : 5))

// effect -> list(description, "bane" or "blessing").
/proc/justice_magic_effects()
	return list(
		"hunger" = list("quickened hunger and thirst", "bane"),
		"weariness" = list("a smaller store of stamina", "bane"),
		"dullness" = list("dulled skills", "bane"),
		"seal" = list("a seal on forbidden powers", "bane"), // taboo_law.dm: sentences only, never a nation's
		"plenty" = list("slower hunger and thirst", "blessing"),
		"vigour" = list("a larger store of stamina", "blessing"),
		"keenness" = list("sharper skills", "blessing"))

/proc/justice_magic_banes()
	. = list()
	var/list/E = justice_magic_effects()
	for (var/effect in E)
		if (E[effect][2] == "bane")
			. += effect

/proc/justice_border_kinds()
	return list("entry" = "deny entry", "exit" = "deny exit", "goods" = "stop banned goods")

/proc/justice_nation_targets()
	return list("its members", "everyone but its members", "its exiles and outlaws", "everyone")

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
		if (islist(row) && row.len == 2)
			row += list(list("hunger")) // before sentences named their banes
		if (!islist(row) || row.len != 3 || !isnum(row[2]) || row[2] <= recruitment_now() || !islist(row[3]))
			WS -= account
			continue
		var/list/effects = row[3]
		for (var/effect in effects.Copy())
			if (!(effect in justice_magic_banes()))
				effects -= effect
		if (!effects.len)
			WS -= account
		else if (effects.len > JUSTICE_WARD_EFFECTS_MAX)
			effects.Cut(JUSTICE_WARD_EFFECTS_MAX + 1)
	if (!islist(R["border_wards"]))
		R["border_wards"] = list()
	var/list/BW = R["border_wards"]
	for (var/list/B in BW.Copy())
		if (!islist(B) || !(B["kind"] in justice_border_kinds()) || !(B["binds"] in justice_magic_binds()))
			BW -= list(B)
	if (BW.len > JUSTICE_BORDER_WARDS)
		BW.Cut(JUSTICE_BORDER_WARDS + 1)
	if (!islist(R["nation_effects"]))
		R["nation_effects"] = list()
	var/list/NE = R["nation_effects"]
	for (var/list/N in NE.Copy())
		if (!islist(N) || !(N["effect"] in justice_magic_effects()) || !(N["target"] in justice_nation_targets()))
			NE -= list(N)
	if (NE.len > JUSTICE_NATION_EFFECTS)
		NE.Cut(JUSTICE_NATION_EFFECTS + 1)
	justice_border_count()

/obj/map_metadata/proc/justice_border_count()
	justice_border_live = 0
	var/list/S = justice_state()
	for (var/court in S)
		var/list/R = S[court]
		if (islist(R) && islist(R["border_wards"]) && length(R["border_wards"]))
			justice_border_live++

// The court's live repository of min_tier or more (settlement) covering T, or null.
/proc/justice_court_ward(court, turf/T, min_tier = 3)
	if (!istext(court) || !T)
		return null
	var/group = findtext(court, "nation:") == 1 ? court : null
	for (var/obj/O in wards_at(T))
		if (O.magic_repo_tier < min_tier)
			continue
		if (O.magic_repo_faction == court || (group && O.magic_repo_group == group) || O.magic_repo_group == "faction:[court]")
			return O
	return null

/mob/living/human/proc/has_oath_charter_for(court)
	if (!istext(court) || !length(court))
		return FALSE
	for (var/obj/item/weapon/paper/P in list(l_hand, r_hand))
		if (P && P.oath_witnessed && findtext(P.name, "Oath Charter") && findtext("[P.info]", court))
			return TRUE
	return FALSE

/proc/justice_magic_binds_on(court, binds, mob/living/human/H)
	var/account = faction_roster_account(H)
	switch (binds)
		if ("everyone")
			return TRUE
		if ("everyone but members")
			if (real_life_parity_world())
				return (!papers_admit(H, court, PAPERS_ADMIT_PASSES) && !H.has_oath_charter_for(court)) || H.taboo_shunned()
			return H.civilization != court || H.taboo_shunned() // taboo_stain.dm: wards take the deeply stained for outsiders
		if ("everyone without its papers")
			if (real_life_parity_world())
				return !papers_admit(H, court, PAPERS_ADMIT_PASSES) && !H.has_oath_charter_for(court)
			return (H.civilization != court || H.taboo_shunned()) && !papers_admit(H, court, PAPERS_ADMIT_PASSES)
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
			if (!justice_magic_row_valid(W) || W["action"] != action || !justice_law_in_force(law) || !justice_magic_binds_on(court, W["binds"], offender) || offender.taboo_allegiance_fools(court, W["binds"]))
				continue
			if (!repo)
				repo = justice_court_ward(court, T)
			if (!repo)
				break
			if (W["effect"] == "Prevent")
				if (!preventable)
					continue
				var/cost = justice_magic_cost(action)
				if (!ward_spend(repo, cost, "laws", offender)) // repository_theft.dm
					continue
				to_chat(offender, SPAN_WARNING(action == "harm" ? "Your hand stops short." : "Your fingers will not close on it."))
				return TRUE
			if (ward_charge(repo) >= 1 && ward_spend(repo, min(ward_spendable(repo, "laws"), magic_era_cost(1)), "laws", offender))
				map.justice_incident(court, faction_roster_account(offender), offender.real_name, law["text"], T, list())
	return FALSE

// Called once harm is done, so the victim may strike back past any ward.
/proc/justice_magic_struck(mob/living/human/attacker, mob/living/human/victim)
	if (!istype(attacker) || !istype(victim) || attacker == victim)
		return
	divine_oath_struck(attacker, victim) // divine_domains.dm
	if (!victim.justice_struck_at)
		victim.justice_struck_at = list()
	victim.justice_struck_at["\ref[attacker]"] = world.time
	if (victim.justice_struck_at.len > 20)
		victim.justice_struck_at.Cut(1, 2)

// --- Warded sentences ------------------------------------------------------------------------

/obj/map_metadata/proc/justice_ward_sentence(court, account, name, days, judge, list/effects = null)
	var/list/R = justice_record(court)
	days = clamp(round(days), 1, JUSTICE_WARD_SENTENCE_DAYS)
	var/list/chosen = list()
	for (var/effect in (islist(effects) ? effects : list("hunger")))
		if ((effect in justice_magic_banes()) && !(effect in chosen) && chosen.len < JUSTICE_WARD_EFFECTS_MAX)
			chosen += effect
	if (!chosen.len)
		chosen += "hunger"
	R["ward_sentences"][account] = list(name, recruitment_now() + days * 864000, chosen)
	log_game("COURT (ward): [judge] of [court] laid [jointext(chosen, ", ")] on [name] ([account]) for [days] days.")
	return days

// Whom a nation's effect touches.
/proc/justice_nation_target_on(nation, target, mob/living/human/H)
	var/member = justice_nation_court_of(H.civilization) == nation
	switch (target)
		if ("everyone")
			return TRUE
		if ("its members")
			return member
		if ("everyone but its members")
			return !member
		if ("its exiles and outlaws")
			return justice_magic_binds_on(nation, "only its exiles and outlaws", H)
	return FALSE

// The national repository of a nation with effects that covers T, or null.
/proc/justice_nation_ward_at(turf/T, list/nations)
	for (var/obj/O in wards_at(T))
		if (O.magic_repo_tier == 5 && (O.magic_repo_group in nations))
			return O
	return null

// Once a minute (justice_binding_tick()): sentences and nation effects, by place.
/proc/justice_magic_tick()
	if (!map)
		return
	var/list/sentenced = list() // account -> court -> effects
	var/list/nations = list() // nation court -> effects
	var/list/S = map.justice_state()
	for (var/court in S)
		var/list/R = S[court]
		if (!islist(R) || map.justice_frozen(court))
			continue
		var/list/WS = R["ward_sentences"]
		if (islist(WS))
			for (var/account in WS)
				var/list/row = WS[account]
				if (islist(row) && row.len >= 3 && isnum(row[2]) && row[2] > recruitment_now() && islist(row[3]) && !justice_paused(court, account))
					if (!sentenced[account])
						sentenced[account] = list()
					sentenced[account][court] = row[3]
		if (justice_court_nation(court) && islist(R["nation_effects"]) && length(R["nation_effects"]))
			nations[court] = R["nation_effects"]
	var/upkeep = magic_balance("nation_upkeep")
	if (!isnum(upkeep) || upkeep < 0)
		upkeep = 0.05
	var/list/felt = list() // human -> effects
	var/list/owed = list() // nation -> charge
	var/list/owing = list() // human -> nation
	for (var/mob/living/human/H in human_mob_list)
		if (!H.client || H.stat == DEAD)
			continue
		var/turf/T = get_turf(H)
		if (!T)
			continue
		var/list/effects = list()
		var/list/courts = sentenced.len ? sentenced[faction_roster_account(H)] : null
		if (islist(courts))
			for (var/court in courts)
				var/obj/repo = justice_court_ward(court, T)
				var/list/banes = courts[court]
				if (repo && ward_spendable(repo, "laws") >= 1)
					ward_spend(repo, min(ward_spendable(repo, "laws"), magic_era_cost(0.1 * banes.len)), "laws")
					effects |= banes
					break
		if (nations.len)
			var/obj/repo = justice_nation_ward_at(T, nations)
			if (repo)
				var/nation = repo.magic_repo_group
				var/list/mine = list()
				for (var/list/N in nations[nation])
					if (justice_nation_target_on(nation, N["target"], H))
						mine |= N["effect"]
				if (mine.len)
					owed[nation] = (owed[nation] || 0) + upkeep * mine.len
					owing[H] = nation
					felt[H] = mine
		if (effects.len)
			felt[H] = islist(felt[H]) ? (effects | felt[H]) : effects
	var/list/unpaid = list()
	for (var/nation in owed)
		if (ward_draw_nation(nation, owed[nation]) < owed[nation])
			unpaid += nation
	var/list/axes = list(list("hunger", "plenty"), list("weariness", "vigour"), list("dullness", "keenness"))
	for (var/mob/living/human/H in human_mob_list)
		var/list/had = list("hunger" = H.justice_ward_hunger > 1, "plenty" = H.justice_ward_hunger < 1, "weariness" = H.justice_ward_pool < 1, "vigour" = H.justice_ward_pool > 1, "dullness" = H.justice_ward_dull > 0, "keenness" = H.justice_ward_dull < 0)
		H.justice_ward_hunger = 1
		H.justice_ward_pool = 1
		H.justice_ward_dull = 0
		H.taboo_sealed = FALSE
		var/list/mine = felt[H]
		if (!islist(mine))
			continue
		if ("seal" in mine)
			H.taboo_sealed = TRUE // taboo_law.dm
		if (owing[H] in unpaid)
			mine = mine.Copy()
			for (var/list/N in nations[owing[H]])
				var/kept = FALSE
				var/list/courts = sentenced[faction_roster_account(H)]
				if (islist(courts))
					for (var/court in courts)
						if (N["effect"] in courts[court])
							kept = TRUE
				if (!kept)
					mine -= N["effect"]
		for (var/list/axis in axes)
			var/effect = (axis[1] in mine) ? axis[1] : ((axis[2] in mine) ? axis[2] : null)
			if (!effect)
				continue
			switch (effect)
				if ("hunger")
					H.justice_ward_hunger = JUSTICE_WARD_HUNGER
				if ("plenty")
					H.justice_ward_hunger = JUSTICE_WARD_PLENTY
				if ("weariness")
					H.justice_ward_pool = JUSTICE_WARD_POOL_BANE
				if ("vigour")
					H.justice_ward_pool = JUSTICE_WARD_POOL_BLESSING
				if ("dullness")
					H.justice_ward_dull = JUSTICE_WARD_DULL
				if ("keenness")
					H.justice_ward_dull = -JUSTICE_WARD_KEEN
			if (!had[effect])
				to_chat(H, SPAN_WARNING(justice_magic_feeling(effect)))
		if (H.justice_ward_pool < 1 && islist(H.stats["stamina"]))
			H.stats["stamina"][1] = min(H.stats["stamina"][1], H.diet_stamina_cap())
	taboo_ward_tick() // taboo_powers.dm: Ruin and Lean belly, within the same caps

/proc/justice_magic_feeling(effect)
	switch (effect)
		if ("hunger")
			return "You feel unusually hungry here."
		if ("plenty")
			return "You feel strangely well fed here."
		if ("weariness")
			return "Your limbs feel heavy here."
		if ("vigour")
			return "You feel light on your feet here."
		if ("dullness")
			return "Your thoughts feel slow here."
		if ("keenness")
			return "Your mind feels unusually clear here."
	return "You feel strange here."

// human_life.dm: the food and water drain multiplier; quickened never below the floor.
/mob/living/human/proc/justice_ward_hunger_m()
	if (justice_ward_hunger < 1)
		return max(0.1, justice_ward_hunger)
	if (justice_ward_hunger == 1 || nutrition < JUSTICE_WARD_FLOOR || water < JUSTICE_WARD_FLOOR)
		return 1
	return justice_ward_hunger

// --- Border wards ----------------------------------------------------------------------------

// human.dm Move(): TRUE (after telling them) when a border ward stops this step.
/proc/justice_border_stops(mob/living/human/H, atom/newloc)
	if (!map || !istype(H) || !H.client || H.stat == DEAD || H.handcuffed || H.pulledby)
		return FALSE
	var/turf/from = get_turf(H)
	var/turf/dest = get_turf(newloc)
	if (!from || !dest || from == dest)
		return FALSE
	var/c1 = magic_repo_province_at(from)
	var/c2 = magic_repo_province_at(dest)
	if (c1 == c2)
		return FALSE
	var/list/before = justice_courts_at(from)
	var/list/after = justice_courts_at(dest)
	for (var/court in before | after)
		if (map.justice_frozen(court) || justice_can_judge(court, H, "criminal"))
			continue
		var/list/S = map.justice_state()
		var/list/R = S[court]
		if (!islist(R) || !islist(R["border_wards"]) || !length(R["border_wards"]))
			continue
		for (var/list/B in R["border_wards"])
			var/kind = B["kind"]
			var/turf/at = null
			if (kind == "exit")
				if ((court in before) && !(court in after))
					at = from
			else if ((court in after) && !(court in before))
				at = dest
			if (!at || !justice_magic_binds_on(court, B["binds"], H))
				continue
			if (kind != "goods" && H.taboo_allegiance_fools(court, B["binds"])) // taboo_powers_vow_fire.dm: False allegiance
				H.taboo_allegiance_crossed(court, at)
				continue
			var/obj/item/goods = null
			if (kind == "goods")
				var/list/veiled = list()
				for (var/obj/item/I in H.get_contents())
					if (!justice_item_banned(I, dest))
						continue
					var/obj/item/weapon/storage/box = I.loc
					var/hidden = FALSE
					while (istype(box) && box != H)
						if (box.hidden_from_wards())
							hidden = TRUE
							veiled |= box
							break
						box = box.loc
					if (!hidden)
						goods = I
						break
				if (!goods)
					var/obj/repo_v = veiled.len ? justice_court_ward(court, at, 4) : null
					if (repo_v)
						for (var/obj/item/weapon/storage/V in veiled)
							V.arcane_veil_crossed(repo_v, H)
					continue
			if (kind == "exit")
				if (!H.justice_exit_held)
					H.justice_exit_held = list()
				for (var/held in H.justice_exit_held.Copy())
					if (!isnum(held) || held + 6000 < world.time)
						H.justice_exit_held -= held
				if (H.justice_exit_held.len >= JUSTICE_EXIT_HOLDS)
					continue
			var/obj/repo = justice_court_ward(court, at, 4)
			if (!repo)
				continue
			var/cost = justice_magic_cost(kind == "goods" ? "goods" : "border")
			if (ward_spendable(repo, "laws") < cost)
				continue
			if (world.time >= H.justice_border_stopped_at + 20)
				ward_spend(repo, cost, "laws", H) // repository_theft.dm
				H.justice_border_stopped_at = world.time
				if (kind == "exit")
					H.justice_exit_held += world.time
				switch (kind)
					if ("entry")
						to_chat(H, SPAN_WARNING("Something unseen bars your way."))
					if ("exit")
						to_chat(H, SPAN_WARNING("Something holds you back at the edge of this land."))
					if ("goods")
						to_chat(H, SPAN_WARNING("Something will not let [goods] pass."))
			return TRUE
	return FALSE

// --- Menus (only for those who can see magic) -------------------------------------------------

// Faction Justice > Warded laws (lawmaker).
/mob/living/human/proc/justice_magic_menu(faction)
	if (!magic_allowed())
		return
	var/what = WWinput(src, "Ward a law, or the borders of [faction]?", "Wards", "Cancel", list("Ward a law", "Border wards", "Cancel"))
	if (what == "Border wards")
		justice_border_menu(faction)
		return
	if (what != "Ward a law")
		return
	justice_law_ward_menu(faction)

/mob/living/human/proc/justice_law_ward_menu(faction)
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

// Faction Justice > Warded laws > Border wards (lawmaker).
/mob/living/human/proc/justice_border_menu(faction)
	if (!magic_allowed())
		return
	var/list/R = map.justice_record(faction)
	var/list/kinds = justice_border_kinds()
	var/list/choices = list()
	for (var/list/B in R["border_wards"])
		choices["Remove: [kinds[B["kind"]]] for [B["binds"]]"] = B
	var/list/options = choices.Copy()
	if (length(R["border_wards"]) < JUSTICE_BORDER_WARDS)
		options["Add a border ward"] = null
	if (!justice_court_ward(faction, get_turf(src), 4))
		to_chat(src, SPAN_NOTICE("No repository of [faction] of provincial reach or more covers this place. A border ward works only where one covers the crossing."))
	var/pick = WWinput(src, "Border wards of [faction] (at most [JUSTICE_BORDER_WARDS]):", "Wards", "Cancel", options + "Cancel")
	if (!(pick in options) || civilization != faction || !justice_can_enact(faction, src, "criminal") || !magic_allowed())
		return
	if (pick != "Add a border ward")
		R["border_wards"] -= list(choices[pick])
		map.justice_border_count()
		log_game("COURT (ward): [key_name(src)] removed [faction]'s border ward ([pick]).")
		return
	var/list/named = list()
	for (var/kind in kinds)
		named[capitalize(kinds[kind])] = kind
	var/kind_pick = WWinput(src, "What does the border ward do?", "Wards", "Cancel", named + "Cancel")
	if (!(kind_pick in named))
		return
	var/binds = WWinput(src, "Whom does it bind?", "Wards", "Cancel", justice_magic_binds() + "Cancel")
	if (!(binds in justice_magic_binds()) || civilization != faction || !justice_can_enact(faction, src, "criminal") || !magic_allowed() || length(R["border_wards"]) >= JUSTICE_BORDER_WARDS)
		return
	R["border_wards"] += list(list("kind" = named[kind_pick], "binds" = binds))
	map.justice_border_count()
	to_chat(src, SPAN_NOTICE("The border ward will [lowertext(kind_pick)] for [binds]."))
	log_game("COURT (ward): [key_name(src)] set a border ward for [faction]: [named[kind_pick]] by [binds].")

// Faction Justice > Blessings and banes (a nation's lawmaker).
/mob/living/human/proc/justice_nation_effects_menu(nation)
	if (!magic_allowed() || !justice_court_nation(nation))
		return
	var/list/R = map.justice_record(nation)
	var/list/E = justice_magic_effects()
	var/list/choices = list()
	for (var/list/N in R["nation_effects"])
		choices["Remove: [E[N["effect"]][1]] on [N["target"]]"] = N
	var/list/options = choices.Copy()
	if (length(R["nation_effects"]) < JUSTICE_NATION_EFFECTS)
		options["Lay a blessing or bane"] = null
	var/national = FALSE
	for (var/obj/O in wards_at(get_turf(src)))
		if (O.magic_repo_tier == 5 && O.magic_repo_group == nation)
			national = TRUE
	if (!national)
		to_chat(src, SPAN_NOTICE("No national repository of [justice_court_name(nation)] covers this place. Blessings and banes work only where one does."))
	var/pick = WWinput(src, "Blessings and banes of [justice_court_name(nation)] (at most [JUSTICE_NATION_EFFECTS]; each costs the nation a little each minute for each person it touches):", "Wards", "Cancel", options + "Cancel")
	if (!(pick in options) || !justice_can_enact(nation, src, "criminal") || !magic_allowed())
		return
	if (pick != "Lay a blessing or bane")
		R["nation_effects"] -= list(choices[pick])
		log_game("COURT (ward): [key_name(src)] lifted [justice_court_name(nation)]'s [pick].")
		return
	var/list/named = list()
	for (var/effect in E)
		if (effect != "seal") // a seal is laid only by a sentence
			named["[capitalize(E[effect][1])] ([E[effect][2]])"] = effect
	var/effect_pick = WWinput(src, "Lay what?", "Wards", "Cancel", named + "Cancel")
	if (!(effect_pick in named))
		return
	var/target = WWinput(src, "On whom?", "Wards", "Cancel", justice_nation_targets() + "Cancel")
	if (!(target in justice_nation_targets()) || !justice_can_enact(nation, src, "criminal") || !magic_allowed() || length(R["nation_effects"]) >= JUSTICE_NATION_EFFECTS)
		return
	R["nation_effects"] += list(list("effect" = named[effect_pick], "target" = target))
	to_chat(src, SPAN_NOTICE("[capitalize(E[named[effect_pick]][1])] will lie on [target] where the nation's repositories reach."))
	log_game("COURT (ward): [key_name(src)] laid [named[effect_pick]] on [target] for [justice_court_name(nation)].")

// Hearing (faction_court_cases.dm): after a guilty criminal ruling.
/mob/living/human/proc/justice_magic_sentence_offer(court, list/C)
	if (!magic_allowed() || !justice_court_ward(court, get_turf(src)) || !justice_can_judge(court, src, "criminal"))
		return null
	var/list/E = justice_magic_effects()
	var/list/chosen = list()
	while (chosen.len < JUSTICE_WARD_EFFECTS_MAX)
		var/list/named = list()
		for (var/effect in justice_magic_banes())
			if (!(effect in chosen))
				named[capitalize(E[effect][1])] = effect
		var/pick = WWinput(src, chosen.len ? "Lay another bane on [C["name"]]?" : "Lay a bane on [C["name"]]? It works only within the reach of your repository.", "Ward", "None", named + (chosen.len ? "Done" : "None"))
		if (!(pick in named))
			break
		chosen += named[pick]
	if (!chosen.len)
		return null
	var/days = player_input(src, "For how many days (at most [JUSTICE_WARD_SENTENCE_DAYS])?", "Ward", 1, "num", null, TRUE)
	if (!isnum(days) || days < 1 || !justice_can_judge(court, src, "criminal"))
		return null
	return map.justice_ward_sentence(court, C["account"], C["name"], days, real_name, chosen)

// Admin > Courts: every warded law, border ward and nation effect, by name.
/proc/justice_magic_laws_listing()
	. = list()
	var/list/S = map.justice_state()
	for (var/court in S)
		var/list/R = map.justice_record(court)
		for (var/list/law in R["laws"])
			if (justice_magic_row_valid(law["ward"]))
				.["[justice_court_name(court)]: [law["text"]] ([law["ward"]["effect"]] [law["ward"]["action"]] by [law["ward"]["binds"]])"] = list("law", court, law)
		for (var/list/B in R["border_wards"])
			.["[justice_court_name(court)]: border ward ([B["kind"]] by [B["binds"]])"] = list("border_wards", court, B)
		for (var/list/N in R["nation_effects"])
			.["[justice_court_name(court)]: [N["effect"]] on [N["target"]]"] = list("nation_effects", court, N)

/proc/justice_magic_switch_off(list/entry)
	if (!islist(entry) || entry.len != 3)
		return
	var/list/row = entry[3]
	if (entry[1] == "law")
		row -= "ward"
		return
	var/list/R = map.justice_record(entry[2])
	if (islist(R[entry[1]]))
		R[entry[1]] -= list(row)
	map.justice_border_count()

#undef JUSTICE_WARD_SENTENCE_DAYS
#undef JUSTICE_WARD_HUNGER
#undef JUSTICE_WARD_FLOOR
#undef JUSTICE_WARD_STRIKE_BACK
#undef JUSTICE_WARD_EFFECTS_MAX
#undef JUSTICE_BORDER_WARDS
#undef JUSTICE_NATION_EFFECTS
#undef JUSTICE_EXIT_HOLDS
#undef JUSTICE_WARD_POOL_BANE
#undef JUSTICE_WARD_POOL_BLESSING
#undef JUSTICE_WARD_DULL
#undef JUSTICE_WARD_KEEN
#undef JUSTICE_WARD_PLENTY
