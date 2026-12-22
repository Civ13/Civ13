// ============================================================
// What allied gods can do together (playable gods expansion, step 6). Hidden
// mechanic: keep it out of changelog lines, the wiki and the public Crafting
// Atlas.
// ------------------------------------------------------------
// Two gods are allied when both asked for it (pantheon_want_relation).
// - Pledge: a god sets aside up to "pledge_max" of its reserve for an ally. While
//   it lasts ("pledge_days"), the ally's domain acts, rites, dreams, omens and
//   prophecies are paid half from the pledge. Nothing moves until then, and the
//   god can take back what is left.
// - Joint trial: a god asks an ally to set one of its open trials for a faith of
//   its own too. If the ally agrees, both faiths have the same trial, and each
//   god rewards its own followers.
// - Holy war: a god may join a war its ally began or was declared on. Its
//   followers and the enemy's then count for the two sides (divine_holy_war.dm).
//   It may leave again.
// All of it ends with the alliance, except a war already joined. Everything goes
// in the divine log. Kill switch: "alliances" (config/god_balance.json).
// ============================================================

#define ALLIANCE_DAY 864000
#define JOINT_ASKS_MAX 10

/proc/divine_allied(a, b)
	return god_feature_enabled("alliances") && magic_access_applies() && pantheon_relation(a, b) == "allied" && pantheon_god_awake(a) && pantheon_god_awake(b)

/proc/divine_allies_of(god)
	. = list()
	god = divine_book_key(god)
	for (var/other in pantheon_all_gods())
		if (other != god && divine_allied(god, other))
			. += other

// ---- Pledges -------------------------------------------------------------------------

// god -> list("left", "until"), or null (pantheon_clean_god).
/proc/divine_pledges_clean(list/pledges)
	if (!islist(pledges))
		return null
	. = list()
	for (var/god in pledges)
		var/list/P = pledges[god]
		if (istext(god) && islist(P) && isnum(P["left"]) && P["left"] >= 1 && isnum(P["until"]) && P["until"] > world.realtime)
			.[god] = list("left" = round(P["left"]), "until" = P["until"])
	var/list/L = .
	return L.len ? L : null

// What giver still has set aside for god.
/proc/divine_pledge_left(giver, god)
	var/list/row = pantheon_god(giver, FALSE)
	var/list/pledges = row ? divine_pledges_clean(row["pledges"]) : null
	var/list/P = pledges ? pledges[divine_book_key(god)] : null
	return P ? P["left"] : 0

// Sets what giver has set aside for god; 0 takes it back. TRUE when written.
/proc/divine_pledge_set(giver, god, amount, actor)
	giver = divine_book_key(giver)
	god = divine_book_key(god)
	amount = clamp(round(amount), 0, god_balance_num("pledge_max", 300))
	if (amount && !divine_allied(giver, god))
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][giver]
	if (!islist(row))
		return FALSE
	var/list/pledges = divine_pledges_clean(row["pledges"]) || list()
	if (amount)
		pledges[god] = list("left" = amount, "until" = world.realtime + god_balance_num("pledge_days", 7) * ALLIANCE_DAY)
	else
		pledges -= god
	if (pledges.len)
		row["pledges"] = pledges
	else
		row -= "pledges"
	pantheon_save()
	divine_log_add(giver, actor, amount ? "pledged help" : "took back a pledge", god, 0, amount ? "up to [amount]" : null)
	if (amount)
		faith_god_tell(god, "[divine_label_for(giver)] will pay half of your acts, up to [amount].")
	return TRUE

// giver -> its part of a cost of amount for god: together half, no more than is pledged and held.
/proc/divine_pledged_parts(god, amount)
	. = list()
	var/wanted = round(amount / 2)
	for (var/ally in divine_allies_of(god))
		if (wanted < 1)
			return
		var/part = min(wanted, divine_pledge_left(ally, god), round(divine_reserve_of(ally)))
		if (part >= 1)
			.[ally] = part
			wanted -= part

// The largest cost god could meet now, its allies' pledges included.
/proc/divine_means_of(god)
	. = divine_reserve_of(god)
	var/pledged = 0
	for (var/ally in divine_allies_of(god))
		pledged += min(divine_pledge_left(ally, god), round(divine_reserve_of(ally)))
	. += min(., pledged) // an ally pays no more than half

// divine_reserve_spend (divine_favour.dm) for an act allies may help with.
/proc/divine_spend_shared(god, amount, actor, act, target)
	god = divine_book_key(god)
	var/list/parts = divine_pledged_parts(god, amount)
	var/own = amount
	for (var/ally in parts)
		own -= parts[ally]
	if (!divine_reserve_spend(god, own, actor, act, target))
		return FALSE
	if (!parts.len)
		return TRUE
	for (var/ally in parts)
		if (!divine_reserve_spend(ally, parts[ally], null, "helped an ally", god))
			continue
		var/list/L = pantheon_load(TRUE)
		var/list/row = L["gods"][ally]
		var/list/P = islist(row["pledges"]) ? row["pledges"][god] : null
		if (!islist(P))
			continue // taken back in another land just now
		P["left"] -= parts[ally]
		pantheon_save()
		faith_god_tell(ally, "You paid [parts[ally]] towards an act of [divine_label_for(god)]: [act].")
	return TRUE

// ---- Joint trials ------------------------------------------------------------------------

// Asks waiting for a god: list("id", "from", "trial", "until"), or null (pantheon_clean_god).
/proc/divine_joint_clean(list/asks)
	if (!islist(asks))
		return null
	. = list()
	for (var/list/A in asks)
		if (istext(A["id"]) && istext(A["from"]) && istext(A["trial"]) && isnum(A["until"]) && A["until"] > world.realtime && length(.) < JOINT_ASKS_MAX)
			. += list(list("id" = A["id"], "from" = A["from"], "trial" = A["trial"], "until" = A["until"]))
	var/list/L = .
	return L.len ? L : null

/proc/divine_joint_trial(from, id)
	for (var/list/T in divine_trials_open(from))
		if (T["id"] == id)
			return T
	return null

// The joint trials god is asked to set, whose trial is still open.
/proc/divine_joint_asks(god)
	. = list()
	var/list/row = pantheon_god(god, FALSE)
	for (var/list/A in (row ? divine_joint_clean(row["joint_asks"]) : null))
		if (divine_allied(A["from"], god) && divine_joint_trial(A["from"], A["trial"]))
			. += list(A)

// Why from can't ask ally to set trial id too, or null.
/proc/divine_joint_refusal(from, ally, id)
	if (!divine_allied(from, ally))
		return "you are not allied"
	var/list/T = divine_joint_trial(from, id)
	if (!T)
		return "that trial is closed"
	if (T["joint"])
		return "that is a joint trial already"
	if (T["kind"] == "pilgrimage" || T["kind"] == "house")
		return "a pilgrimage or a house belongs to one faith alone"
	for (var/list/A in divine_joint_asks(ally))
		if (A["trial"] == id)
			return "you have asked already"
	return null

/proc/divine_joint_ask(from, ally, id, actor)
	from = divine_book_key(from)
	ally = divine_book_key(ally)
	if (divine_joint_refusal(from, ally, id))
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][ally]
	var/list/asks = divine_joint_clean(row["joint_asks"]) || list()
	if (asks.len >= JOINT_ASKS_MAX)
		return FALSE
	asks += list(list("id" = "[rand(100000, 999999)]-[rand(1000, 9999)]", "from" = from, "trial" = id, "until" = world.realtime + god_balance_num("trial_days", 14) * ALLIANCE_DAY))
	row["joint_asks"] = asks
	pantheon_save()
	divine_log_add(from, actor, "asked for a joint trial", ally, 0, null)
	faith_god_tell(ally, "[divine_label_for(from)] asks you to set a trial together.")
	return TRUE

// ally answers ask id; faith is the one of its own that gets the trial, or null
// to refuse. Returns the new trial, TRUE for a refusal, or FALSE.
/proc/divine_joint_answer(ally, id, faith, actor)
	ally = divine_book_key(ally)
	var/list/ask = null
	for (var/list/A in divine_joint_asks(ally))
		if (A["id"] == id)
			ask = A
	if (!ask)
		return FALSE
	var/from = ask["from"]
	var/list/T = divine_joint_trial(from, ask["trial"])
	var/list/posted = null
	if (faith)
		if (T["joint"])
			return FALSE
		var/list/reward = T["reward"]
		posted = divine_trial_post(ally, faith, T["kind"], T["need"], T["story"], reward.Copy(), T["winners"], null, actor) // divine_trials.dm
		if (!posted)
			return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][ally]
	var/list/kept = list()
	for (var/list/A in divine_joint_clean(row["joint_asks"]))
		if (A["id"] != id)
			kept += list(A)
	if (kept.len)
		row["joint_asks"] = kept
	else
		row -= "joint_asks"
	if (posted)
		for (var/list/mine in row["trials"])
			if (mine["id"] == posted["id"])
				mine["joint"] = from
				mine["until"] = T["until"]
		var/list/theirs = L["gods"][from]
		for (var/list/first in theirs["trials"])
			if (first["id"] == T["id"])
				first["joint"] = ally
	pantheon_save()
	divine_log_add(ally, actor, posted ? "joined a trial" : "refused a joint trial", from, 0, posted ? "for [faith]" : null)
	faith_god_tell(from, "[divine_label_for(ally)] [posted ? "has set your trial for [faith] too" : "will not set your trial"].")
	return posted || TRUE

// ---- Joining a holy war ----------------------------------------------------------------------

// Why god can't join ally's war, or null.
/proc/divine_war_join_refusal(god, ally)
	god = divine_book_key(god)
	ally = divine_book_key(ally)
	if (!god_feature_enabled("holy_war"))
		return "holy wars are switched off in config/god_balance.json"
	if (!divine_allied(god, ally))
		return "you are not allied"
	if (divine_war_of(god))
		return "you are already at war"
	var/list/W = divine_war_of(ally)
	if (!W || (W["a"] != ally && W["b"] != ally))
		return "[divine_label_for(ally)] is in no holy war of its own"
	var/foe = W["a"] == ally ? W["b"] : W["a"]
	if (pantheon_relation(god, foe) == "allied")
		return "you are allied with [divine_label_for(foe)] too"
	return null

/proc/divine_war_join(god, ally, actor)
	god = divine_book_key(god)
	ally = divine_book_key(ally)
	if (divine_war_join_refusal(god, ally))
		return FALSE
	var/list/L = pantheon_load(TRUE)
	for (var/list/W in L["wars"])
		if (W["ended"] || (W["a"] != ally && W["b"] != ally))
			continue
		var/field = "with_[divine_war_side(W, ally)]"
		if (!islist(W[field]))
			W[field] = list()
		W[field] |= god
		pantheon_save()
		divine_log_add(god, actor, "joined a holy war", ally, 0, "against [divine_label_for(W["a"] == ally ? W["b"] : W["a"])]")
		divine_war_tell_gods(W, "[divine_label_for(god)] joins the war beside [divine_label_for(ally)].")
		return TRUE
	return FALSE

// Only a god who joined can leave; one who began it or was declared on yields.
/proc/divine_war_leave(god, actor)
	god = divine_book_key(god)
	var/list/L = pantheon_load(TRUE)
	for (var/list/W in L["wars"])
		if (W["ended"])
			continue
		for (var/field in list("with_a", "with_b"))
			var/list/allies = W[field]
			if (!islist(allies) || !(god in allies))
				continue
			allies -= god
			if (!allies.len)
				W -= field
			pantheon_save()
			divine_log_add(god, actor, "left a holy war", null, 0, null)
			divine_war_tell_gods(W, "[divine_label_for(god)] leaves the war.")
			return TRUE
	return FALSE

#undef ALLIANCE_DAY
#undef JOINT_ASKS_MAX
