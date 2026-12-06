// ============================================================
// Drawing from other repositories (clergy rebuild, PR 11).
// Hidden mechanic: keep it out of changelog lines, the wiki and the public
// Crafting Atlas.
// ------------------------------------------------------------
// A follower who keeps a repository may drain one they do not keep into it
// (Ready a tie > Draw from the repository here): beside it, their own worn,
// carried or within 3 tiles, a minute of work that anyone watching can
// interrupt. Each draw moves up to 5% of the target's charge, 1 to 1, up to the
// free room in the drawer's repository; a drawer draws at most 3 times a day on
// one repository and no repository loses more than a quarter of its charge to
// draws in a day. The target's keepers feel something pull at it.
//
// Stolen charge is marked: a repository keeps, per god it came from, how much
// of its charge was drawn (magic_repo_stolen, carried by item travel and the
// move rite). It is spent only on acts the drawer's god allows for stolen
// power, and then before honest charge; otherwise only honest charge pays.
// ward_spendable(repo, kind) and ward_spend(repo, amount, kind, by) do this for
// the kinds "wards", "invocations", "blessings", "laws" and "upkeep". Any other
// loss (ward_drain) takes honest and stolen charge alike.
//
// The god's stance (Ledger > Requirements > Stolen power):
//   Forbidden (default)  drawing from another god is the taboo act
//                        "rob_repository" and breaks the rule; never spent.
//   Tolerated            not taboo; spent on the kinds of act the god ticks.
//   Encouraged           each draw is devotion (a day's draw keeps the rule,
//                        faith points); spent on everything.
//   Targeted             as Encouraged against the gods it names, as
//                        Forbidden against the rest; spent if from them.
// Drawing from a repository of one's own god is always taboo. Encouraged and
// Targeted weigh 2 towards strictness, kept by followers who drew that week.
//
// Seized might: a draw by an active follower of god A from god B under any
// stance but Forbidden moves 2% of B's might bonus (above 1.0x) to A, scaled by
// how much of the full 5% it took. A holds at most +0.5x in all; B never loses
// more than half its own bonus. After a day with no draws from B, a third of
// what A holds from B goes back each day. Kept per pair of gods in the shared
// might file (god_might.dm) as L[A]["seized"][B] = list("x", "at").
// ============================================================

#define REPO_DRAW_SHARE 0.05
#define REPO_DRAW_TIME 600
#define REPO_DRAW_EACH 3
#define REPO_DRAW_DAY_LOSS 0.25
#define REPO_DRAW_REACH 3
#define REPO_DRAW_POINTS 2
#define REPO_SEIZE_SHARE 0.02
#define REPO_SEIZE_HOLD 0.5
#define REPO_SEIZE_LOSS 0.5
#define REPO_THEFT_DAY 864000

/obj/var/list/magic_repo_stolen = null // saved: source god -> charge in it that was drawn from that god

// ---- The god's stance ---------------------------------------------------------------

/proc/repo_theft_stances()
	return list("Forbidden", "Tolerated", "Encouraged", "Targeted")

/proc/repo_theft_kinds()
	return list("wards", "invocations", "blessings", "laws", "upkeep")

// Every god this world knows of, for "Targeted".
/proc/repo_theft_gods()
	. = list()
	for (var/key in divine_patron_claims)
		if (istext(key))
			. |= key
	for (var/god in faith_god_rules_load())
		. |= god
	if (islist(god_might_data))
		for (var/god in god_might_data)
			. |= god

// Added to faith_god_catalogue() (faith_gods.dm).
/proc/repo_theft_catalogue()
	return list(
		"stolen_power" = list("kind" = "Stolen power", "text" = "Drawing from other gods' repositories is", "weight" = 0, "scope" = "follower", "choices" = repo_theft_stances(), "one" = TRUE),
		"stolen_uses" = list("kind" = "Stolen power", "text" = "Stolen charge may be spent on", "weight" = 0, "scope" = "setting", "choices" = repo_theft_kinds(), "many" = TRUE),
		"stolen_targets" = list("kind" = "Stolen power", "text" = "Plunder is encouraged against", "weight" = 0, "scope" = "setting", "choices" = repo_theft_gods(), "many" = TRUE),
	)

// god_rule_weight (god_might.dm): Encouraged and Targeted are a moderate rule.
/proc/repo_theft_weight(list/values)
	return islist(values) && values.len && (values[1] in list("Encouraged", "Targeted")) ? 2 : 0

/proc/repo_theft_rules(god)
	return istext(god) ? faith_god_rules_of(god) : list()

/proc/repo_theft_stance(god)
	var/list/rules = repo_theft_rules(god)
	var/list/values = rules["stolen_power"]
	return islist(values) && values.len && (values[1] in repo_theft_stances()) ? values[1] : "Forbidden"

// Whether god encourages drawing from victim (Encouraged, or Targeted at victim).
/proc/repo_theft_encouraged(god, victim)
	var/stance = repo_theft_stance(god)
	if (stance == "Encouraged")
		return TRUE
	if (stance == "Targeted")
		var/list/targets = repo_theft_rules(god)["stolen_targets"]
		return islist(targets) && (victim in targets)
	return FALSE

// Whether drawing from victim's repository is taboo for a follower of god.
/proc/repo_theft_taboo(god, victim)
	if (!istext(victim) || victim == god)
		return TRUE
	var/stance = repo_theft_stance(god)
	return stance == "Forbidden" || (stance == "Targeted" && !repo_theft_encouraged(god, victim))

// Whether god lets charge stolen from source pay for an act of kind.
/proc/repo_theft_may_spend(god, source, kind)
	if (!istext(god) || !istext(source) || source == god)
		return FALSE
	switch (repo_theft_stance(god))
		if ("Tolerated")
			var/list/uses = repo_theft_rules(god)["stolen_uses"]
			return istext(kind) && islist(uses) && (kind in uses)
		if ("Encouraged")
			return TRUE
		if ("Targeted")
			return repo_theft_encouraged(god, source)
	return FALSE

// god_kept (god_might.dm): an encouraging god's rule is kept by drawing that week.
/mob/living/human/proc/repo_theft_kept(list/values)
	if (repo_theft_weight(values))
		return faith_days_sum("draws") > 0
	return !faith_broke_within("stolen_power")

// ---- The stolen record --------------------------------------------------------------

/obj/proc/magic_repo_stolen_total()
	. = 0
	if (!islist(magic_repo_stolen))
		return
	for (var/god in magic_repo_stolen)
		if (isnum(magic_repo_stolen[god]))
			. += magic_repo_stolen[god]

// Keeps the record well formed and no larger than the charge.
/obj/proc/magic_repo_stolen_fit()
	if (!islist(magic_repo_stolen))
		return
	var/list/clean = list()
	for (var/god in magic_repo_stolen)
		var/amount = magic_repo_stolen[god]
		if (istext(god) && isnum(amount) && amount > 0 && clean.len < 20)
			clean[god] = amount
	magic_repo_stolen = clean.len ? clean : null
	var/total = magic_repo_stolen_total()
	if (total > magic_repo_charge && total > 0)
		var/scale = max(0, magic_repo_charge) / total
		for (var/god in magic_repo_stolen)
			magic_repo_stolen[god] = round(magic_repo_stolen[god] * scale, 0.01)
		magic_repo_stolen_fit_zero()

/obj/proc/magic_repo_stolen_fit_zero()
	for (var/god in magic_repo_stolen.Copy())
		if (magic_repo_stolen[god] <= 0)
			magic_repo_stolen -= god
	if (!magic_repo_stolen.len)
		magic_repo_stolen = null

// ward_drain (repository.dm): a loss takes honest and stolen charge alike.
/obj/proc/magic_repo_stolen_scale(before)
	if (!islist(magic_repo_stolen) || !isnum(before) || before <= 0)
		return
	var/scale = clamp(magic_repo_charge / before, 0, 1)
	for (var/god in magic_repo_stolen)
		if (isnum(magic_repo_stolen[god]))
			magic_repo_stolen[god] = round(magic_repo_stolen[god] * scale, 0.01)
	magic_repo_stolen_fit()

// Stolen charge this repository's god lets pay for kind, by source god.
/obj/proc/magic_repo_stolen_usable(kind)
	. = list()
	magic_repo_stolen_fit()
	if (!islist(magic_repo_stolen))
		return
	for (var/source in magic_repo_stolen)
		if (repo_theft_may_spend(magic_repo_deity, source, kind))
			.[source] = magic_repo_stolen[source]

// What an act of kind may spend from repo.
/proc/ward_spendable(obj/repo, kind)
	var/charge = ward_charge(repo)
	if (!charge)
		return 0
	var/honest = max(0, charge - repo.magic_repo_stolen_total())
	var/list/usable = repo.magic_repo_stolen_usable(kind)
	for (var/source in usable)
		honest += usable[source]
	return min(charge, honest)

// Spends amount on an act of kind: allowed stolen charge first, then honest.
// Returns FALSE without spending when there is not enough.
/proc/ward_spend(obj/repo, amount, kind, by = null)
	if (!istype(repo) || !isnum(amount) || amount <= 0)
		return FALSE
	if (ward_spendable(repo, kind) < amount)
		return FALSE
	var/list/record = islist(repo.magic_repo_stolen) ? repo.magic_repo_stolen.Copy() : null
	var/left = amount
	var/list/usable = repo.magic_repo_stolen_usable(kind)
	for (var/source in usable)
		if (left <= 0)
			break
		var/take = min(left, usable[source])
		record[source] -= take
		left -= take
	ward_drain(repo, amount, by)
	repo.magic_repo_stolen = record
	repo.magic_repo_stolen_fit()
	return TRUE

// ---- Drawing --------------------------------------------------------------------------

// A finished repository beside this character that they do not keep.
/mob/living/human/proc/magic_draw_target()
	for (var/obj/O in range(1, src))
		if (O.magic_repo_finished() && !O.magic_repo_is_keeper(src) && O.Adjacent(src))
			return O
	return null

// The drawer's own repository of their god: worn, carried or within 3 tiles.
/mob/living/human/proc/magic_draw_vessel(obj/except = null)
	var/god = divine_book_key(divine_patron)
	for (var/obj/O in magic_repos_kept())
		if (O == except || O.magic_repo_dormant() || O.magic_repo_deity != god || O.magic_repo_charge >= O.magic_repo_capacity)
			continue
		if (O in GetAllContents(4))
			return O
		var/turf/T = get_turf(O)
		if (T && T.z == z && get_dist(T, get_turf(src)) <= REPO_DRAW_REACH)
			return O
	return null

// Ready a tie (repository.dm): the menu line.
/mob/living/human/proc/magic_draw_options()
	. = list()
	if (magic_has_grant() && magic_draw_target())
		. += "Draw from the repository here"

/mob/living/human/proc/magic_draw_choice(pick)
	if (pick != "Draw from the repository here")
		return FALSE
	magic_draw_from(magic_draw_target())
	return TRUE

// How much a draw on T may take now for this drawer, or a reason it cannot.
/mob/living/human/proc/magic_draw_room(obj/T, obj/D)
	if (!istype(T) || QDELETED(T) || !T.magic_repo_finished() || T.magic_repo_dormant() || T.magic_repo_is_keeper(src))
		return "Nothing answers here."
	if (!istype(D))
		return "You need a repository of your own close by, with room in it."
	T.magic_repo_roll_day()
	var/key = magic_key()
	if ((T.magic_repo_today["draw:[key]"] || 0) >= REPO_DRAW_EACH)
		return "It will give you nothing more today."
	var/charge = ward_charge(T)
	var/lost = T.magic_repo_today["drawn"] || 0
	var/day_room = (charge + lost) * REPO_DRAW_DAY_LOSS - lost
	var/amount = round(min(charge * REPO_DRAW_SHARE, D.magic_repo_capacity - D.magic_repo_charge, day_room), 1)
	if (amount < 1)
		return "There is nothing more to draw from it today."
	return amount

/mob/living/human/proc/magic_draw_from(obj/T)
	if (!istype(T) || stat != CONSCIOUS || incapacitated() || !magic_has_grant() || faith_god_dormant())
		return FALSE
	var/obj/D = magic_draw_vessel(T)
	var/room = magic_draw_room(T, D)
	if (istext(room))
		to_chat(src, SPAN_WARNING(room))
		return FALSE
	visible_message(SPAN_NOTICE("[src] lays a hand on \the [T] and works at something."), SPAN_NOTICE("You set to pulling what \the [T] holds into \the [D]..."))
	if (!do_after(src, REPO_DRAW_TIME, T))
		return FALSE
	D = magic_draw_vessel(T)
	room = magic_draw_room(T, D)
	if (istext(room) || !T.Adjacent(src))
		to_chat(src, SPAN_WARNING(istext(room) ? room : "You lost hold of it."))
		return FALSE
	return magic_draw_apply(T, D, room)

// The draw itself, once the work is done.
/mob/living/human/proc/magic_draw_apply(obj/T, obj/D, amount)
	var/god = divine_book_key(divine_patron)
	var/victim = T.magic_repo_deity
	var/full = ward_charge(T) * REPO_DRAW_SHARE
	T.magic_repo_roll_day()
	var/key = magic_key()
	T.magic_repo_today["draw:[key]"] = (T.magic_repo_today["draw:[key]"] || 0) + 1
	T.magic_repo_today["drawn"] = (T.magic_repo_today["drawn"] || 0) + amount
	ward_drain(T, amount, src)
	D.magic_repo_charge = min(D.magic_repo_capacity, D.magic_repo_charge + amount)
	if (istext(victim))
		if (!islist(D.magic_repo_stolen))
			D.magic_repo_stolen = list()
		D.magic_repo_stolen[victim] = (D.magic_repo_stolen[victim] || 0) + amount
		D.magic_repo_stolen_fit()
	D.magic_repo_tick() // repository_tiers.dm
	for (var/client/C in clients)
		var/mob/living/human/K = C.mob
		if (istype(K) && K != src && K.magic_allowed() && T.magic_repo_is_keeper(K))
			to_chat(K, CHAT_TYPED(CHAT_PRAYER, SPAN_WARNING("Something is pulling at \the [T].")))
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("What you took from \the [T] settles into \the [D].")))
	var/list/D_day = faith_day()
	D_day["draws"] = (D_day["draws"] || 0) + 1
	var/at_war = divine_war_draw(god, victim, amount) // divine_holy_war.dm: excused, and feeds the reserve
	if (!at_war && T.magic_repo_temple && istext(victim) && victim != god)
		divine_mark(victim, god_balance_num("defiler_mark_days", 14)) // divine_avatar.dm: a temple robbed
	if (at_war)
		faith_points_add(REPO_DRAW_POINTS, "a draw in a holy war") // faith_houses.dm
	else if (repo_theft_taboo(god, victim))
		faith_break("stolen_power")
		taboo_record_act(src, "rob_repository", null, "repo:[T.magic_repo_id]") // taboo_core.dm
	else if (repo_theft_encouraged(god, victim))
		faith_points_add(REPO_DRAW_POINTS, "a draw for the god") // faith_houses.dm
	if (repo_theft_stance(god) != "Forbidden" && victim != god && full > 0 && god_might_active() && !divine_is_own_god())
		god_might_seize(god, victim, min(1, amount / full))
	log_game("[key_name(src)] drew [amount] charge from repository [T.magic_repo_id] of [victim] into [D.magic_repo_id] of [god].")
	return amount

// ---- Seized might ----------------------------------------------------------------------

// What a seized entry is worth now, after its fading.
/proc/god_seized_now(list/E)
	if (!islist(E) || !isnum(E["x"]) || !isnum(E["at"]))
		return 0
	var/quiet = round((world.realtime - E["at"]) / REPO_THEFT_DAY)
	return quiet >= 1 ? E["x"] * ((2 / 3) ** quiet) : E["x"]

// What god holds from others in all, and what it has lost to them, from L.
/proc/god_seized_totals(god, list/L)
	. = list("held" = 0, "lost" = 0)
	if (!islist(L))
		return
	var/list/G = L[god]
	if (islist(G) && islist(G["seized"]))
		for (var/victim in G["seized"])
			.["held"] += god_seized_now(G["seized"][victim])
	for (var/other in L)
		var/list/O = L[other]
		if (other != god && islist(O) && islist(O["seized"]))
			.["lost"] += god_seized_now(O["seized"][god])

// god_might_of (god_might.dm): applies seized might to the god's row.
/proc/god_might_seized_apply(god, list/row)
	var/own = row["might"]
	var/list/T = god_seized_totals(god, god_might_data)
	var/lost = min(T["lost"], max(0, own - 1) * REPO_SEIZE_LOSS)
	var/held = min(T["held"], REPO_SEIZE_HOLD)
	row["own"] = own
	row["seized"] = round(held, 0.01)
	row["lost"] = round(lost, 0.01)
	row["might"] = round(max(1, own - lost + held), 0.01)

// A draw by a follower of god from victim's repository.
/proc/god_might_seize(god, victim, fraction)
	if (!istext(god) || !istext(victim) || god == victim || !isnum(fraction) || fraction <= 0)
		return 0
	var/list/V = god_might_of(victim)
	var/bonus = max(0, (isnum(V["own"]) ? V["own"] : V["might"]) - 1)
	var/gain = REPO_SEIZE_SHARE * bonus * min(1, fraction)
	if (gain <= 0)
		return 0
	var/list/L = god_might_read()
	if (!islist(L))
		return 0
	var/list/T = god_seized_totals(god, L)
	var/list/VT = god_seized_totals(victim, L)
	gain = min(gain, REPO_SEIZE_HOLD - T["held"], bonus * REPO_SEIZE_LOSS - VT["lost"])
	if (gain <= 0)
		return 0
	if (!islist(L[god]))
		L[god] = list()
	var/list/G = L[god]
	if (!islist(G["seized"]))
		G["seized"] = list()
	G["seized"][victim] = list("x" = round(god_seized_now(G["seized"][victim]) + gain, 0.0001), "at" = world.realtime)
	god_might_prune(L)
	god_might_data = L
	god_might_cache = list()
	account_whole_file_save(god_might_path(), json_encode(L))
	return gain

// god_might_prune (god_might.dm): drops faded seizures; TRUE while any remain.
/proc/god_seized_prune(list/G)
	if (!islist(G["seized"]))
		return FALSE
	for (var/victim in G["seized"].Copy())
		if (!istext(victim) || god_seized_now(G["seized"][victim]) < 0.001)
			G["seized"] -= victim
	if (!length(G["seized"]))
		G -= "seized"
		return FALSE
	return TRUE

// Divine Patron > Faiths line.
/proc/god_seized_line(god)
	var/list/M = god_might_of(god)
	var/list/parts = list()
	if (M["seized"])
		parts += "might seized +[M["seized"]]x"
	if (M["lost"])
		parts += "might lost -[M["lost"]]x"
	return parts.len ? jointext(parts, ", ") : null

#undef REPO_DRAW_SHARE
#undef REPO_DRAW_TIME
#undef REPO_DRAW_EACH
#undef REPO_DRAW_DAY_LOSS
#undef REPO_DRAW_REACH
#undef REPO_DRAW_POINTS
#undef REPO_SEIZE_SHARE
#undef REPO_SEIZE_HOLD
#undef REPO_SEIZE_LOSS
#undef REPO_THEFT_DAY
