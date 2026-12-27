// ============================================================
// Holy wars, defiler marks and the restore rite (staff-played gods plan,
// PR 6). Hidden mechanic: keep it out of changelog lines, the wiki and the
// public Crafting Atlas.
// ------------------------------------------------------------
// Declaring: a god at rival with another may declare a holy war on it for 1
// to GOD_BALANCE "war_days" (7) real days. A god is in at most one war at a
// time, and waits "war_pause_days" (14) after each before another.
//
// During the war, breaking an altar or holy site of the enemy's faiths and
// drawing from the enemy's repositories are excused under the god's own taboo
// stance (no taboo act, no stolen-power taboo), and a draw also feeds the
// god's reserve. Every altar of one side broken by the other counts as a site
// taken; restoring one (below) takes the count back. A relic of the enemy held
// by a side's followers counts too (divine_relics.dm). Members of a faith
// whose altar falls in a war get a defender alert. Champions may call a
// witnessed challenge (one other living person within 7 tiles) at a holy site
// of either god: a death in it costs no death legacy loss for either side.
//
// Ending: when the war's time is up, the god with more sites taken wins: +1
// might score for "war_bonus_days" (30) and "war_spoils" (10%) of the loser's
// reserve. A tie has no winner. Either way both gods go to feud for 30 days.
// A god may also yield, and the other wins.
//
// Allies: a god allied with either side may join it (divine_alliances.dm). Its
// followers count for that side and the enemy's for the other; only the two gods
// who began the war win, pay, yield or go to feud.
//
// Defiler marks: outside war, whoever breaks an altar or holy site of a god's
// faith (not their own), or draws from a temple of a god whose stance does not
// allow it, carries that god's mark for "defiler_mark_days" (14). Members of
// the god's faiths sense it on examine; the god may disfavour them.
//
// Restore rite: a broken faith altar leaves its ruin. Any member of that faith
// can restore it with a 60-second rite and an offering worth at least
// "restore_offering" (10) in hand (the same values as Offer to the god).
// ============================================================

#define DIVINE_WAR_DAY 864000
#define DIVINE_RESTORE_TIME 600

// ---- Wars in the shared pantheon file --------------------------------------------------------

// The wars as read from the shared file, or null (pantheon_load).
/proc/divine_wars_clean(list/wars)
	if (!islist(wars))
		return null
	. = list()
	for (var/list/W in wars)
		if (!istext(W["id"]) || !istext(W["a"]) || !istext(W["b"]) || !isnum(W["until"]))
			continue
		var/list/clean = list("id" = W["id"], "a" = W["a"], "b" = W["b"], "until" = W["until"])
		for (var/field in list("since", "ended"))
			if (isnum(W[field]))
				clean[field] = W[field]
		for (var/field in list("taken_a", "taken_b"))
			clean[field] = isnum(W[field]) ? max(0, W[field]) : 0
		for (var/field in list("with_a", "with_b"))
			if (!islist(W[field]))
				continue
			var/list/allies = list()
			for (var/god in W[field])
				if (istext(god))
					allies |= god
			if (allies.len)
				clean[field] = allies
		for (var/field in list("by", "winner"))
			if (istext(W[field]))
				clean[field] = W[field]
		. += list(clean)
	var/list/L = .
	return L.len ? L : null

// "a" or "b": the side of war W god fights on, its allies included, or null.
/proc/divine_war_side(list/W, god)
	if (!islist(W) || !god)
		return null
	for (var/side in list("a", "b"))
		if (W[side] == god || (islist(W["with_[side]"]) && (god in W["with_[side]"])))
			return side
	return null

// Every god on one side of W, the one who began or was declared on first.
/proc/divine_war_gods(list/W, side)
	. = list(W[side])
	if (islist(W["with_[side]"]))
		. |= W["with_[side]"]

// The open war god is in (resolving one whose time is up), or null.
/proc/divine_war_of(god)
	god = divine_book_key(god)
	var/list/L = pantheon_load()
	if (!god || !islist(L["wars"]))
		return null
	for (var/list/W in L["wars"])
		if (W["ended"] || !divine_war_side(W, god))
			continue
		if (W["until"] <= world.realtime)
			divine_war_end(W["id"], null, "time")
			return null
		return W
	return null

// Whether a and b are at holy war with each other now.
/proc/divine_at_war(a, b)
	a = divine_book_key(a)
	b = divine_book_key(b)
	if (!a || !b || a == b)
		return FALSE
	var/list/W = divine_war_of(a)
	var/theirs = W ? divine_war_side(W, b) : null
	return theirs && theirs != divine_war_side(W, a)

/proc/divine_war_last_end(god)
	var/list/row = pantheon_god(god, FALSE)
	return row && isnum(row["war_ended"]) ? row["war_ended"] : 0

// Why god can't declare on foe now, or null.
/proc/divine_war_refusal(god, foe)
	god = divine_book_key(god)
	foe = divine_book_key(foe)
	if (!god_feature_enabled("holy_war"))
		return "holy wars are switched off in config/god_balance.json"
	if (!foe || foe == god || !pantheon_god(foe, FALSE))
		return "there is no such god"
	if (!pantheon_god_awake(god) || pantheon_god_fallen(foe))
		return "both gods must stand"
	if (pantheon_relation(god, foe) != "rival")
		return "you must be at rival with [divine_label_for(foe)] first"
	if (divine_war_of(god) || divine_war_of(foe))
		return "one of you is already at war"
	if (divine_council_rule("truce")) // divine_council.dm
		return "the council of the gods has called a truce"
	var/pause = god_balance_num("war_pause_days", 14) * DIVINE_WAR_DAY
	if (world.realtime - divine_war_last_end(god) < pause || world.realtime - divine_war_last_end(foe) < pause)
		return "one of you fought a war less than [god_balance_num("war_pause_days", 14)] days ago"
	return null

/proc/divine_war_declare(god, foe, days, actor)
	god = divine_book_key(god)
	foe = divine_book_key(foe)
	if (divine_war_refusal(god, foe))
		return null
	days = clamp(round(days), 1, god_balance_num("war_days", 7))
	var/list/L = pantheon_load(TRUE)
	var/list/wars = islist(L["wars"]) ? L["wars"] : list()
	while (wars.len >= 50)
		wars.Cut(1, 2)
	var/list/W = list("id" = "[world.realtime]-[rand(1000, 9999)]", "a" = god, "b" = foe, "since" = world.realtime, "until" = world.realtime + days * DIVINE_WAR_DAY, "taken_a" = 0, "taken_b" = 0, "by" = actor)
	wars += list(W)
	L["wars"] = wars
	pantheon_save()
	divine_log_add(god, actor, "declared a holy war", foe, 0, "[days] day\s")
	divine_log_add(foe, actor, "was declared on", god, 0, "a holy war of [days] day\s")
	divine_war_tell_gods(W, "[divine_label_for(god)] has declared a holy war on [divine_label_for(foe)] for [days] day\s.")
	return W

/proc/divine_war_tell_gods(list/W, text)
	for (var/god in divine_war_gods(W, "a") + divine_war_gods(W, "b"))
		for (var/client/C in divine_staff_for(god))
			to_chat(C, SPAN_WARNING("<b>Holy war:</b> [text]"))

// Removes an allied god from an active war (e.g. when that god falls).
/proc/divine_war_drop_ally(id, god)
	god = divine_book_key(god)
	if (!id || !god)
		return FALSE
	var/list/L = pantheon_load(TRUE)
	for (var/list/W in L["wars"])
		if (W["id"] != id || W["ended"])
			continue
		var/changed = FALSE
		for (var/field in list("with_a", "with_b"))
			if (islist(W[field]) && (god in W[field]))
				W[field] -= god
				if (!length(W[field]))
					W -= field
				changed = TRUE
		if (changed)
			pantheon_save()
		return changed
	return FALSE

// Counts a site taken by taker's side (or given back, amount -1).
/proc/divine_war_count(taker, victim, amount = 1)
	taker = divine_book_key(taker)
	if (!divine_at_war(taker, victim))
		return FALSE
	var/list/L = pantheon_load(TRUE)
	for (var/list/W in L["wars"])
		if (!W["ended"] && divine_war_side(W, taker))
			var/field = "taken_[divine_war_side(W, taker)]"
			W[field] = max(0, W[field] + amount)
			pantheon_save()
			return TRUE
	return FALSE

// Ends war id. yielder (a god) loses; otherwise the count decides.
/proc/divine_war_end(id, yielder, why, actor = null)
	var/list/L = pantheon_load(TRUE)
	var/list/W = null
	for (var/list/X in L["wars"])
		if (X["id"] == id && !X["ended"])
			W = X
			break
	if (!W)
		return FALSE
	W["ended"] = world.realtime
	var/score_a = divine_war_sites(W, "a") // divine_relics.dm
	var/score_b = divine_war_sites(W, "b")
	var/winner = null
	if (yielder)
		winner = divine_book_key(yielder) == W["a"] ? W["b"] : W["a"]
	else if (score_a != score_b)
		winner = score_a > score_b ? W["a"] : W["b"]
	W["winner"] = winner
	for (var/god in list(W["a"], W["b"]))
		var/list/row = L["gods"][god]
		if (islist(row))
			row["war_ended"] = world.realtime
			if (god == winner)
				row["war_bonus_until"] = world.realtime + god_balance_num("war_bonus_days", 30) * DIVINE_WAR_DAY
	pantheon_save()
	pantheon_set_feud(W["a"], W["b"], world.realtime + 30 * DIVINE_WAR_DAY, actor)
	var/loser = winner ? (winner == W["a"] ? W["b"] : W["a"]) : null
	var/spoils = winner ? divine_reserve_move(loser, winner, god_balance_num("war_spoils", 0.1), actor) : 0
	var/text = winner ? "[divine_label_for(winner)] wins the holy war ([score_a] to [score_b] sites and relics; [spoils] from the loser's reserve)." : "The holy war ends with no winner ([score_a] to [score_b] sites and relics)."
	divine_log_add(W["a"], actor, "holy war ended", W["b"], spoils, "[why]: [text]")
	divine_log_add(W["b"], actor, "holy war ended", W["a"], spoils, "[why]: [text]")
	divine_war_tell_gods(W, text)
	return TRUE

// god_might.dm: +1 might score while a won war's bonus lasts.
/proc/divine_war_might_bonus(god)
	var/list/row = pantheon_god(god, FALSE)
	return row && isnum(row["war_bonus_until"]) && row["war_bonus_until"] > world.realtime ? 1 : 0

// ---- Altars broken: war count, defender alert, defiler marks, ruins ---------------------------------

// faith_altar_broken (faith_temples.dm). TRUE when the act is excused by a holy war.
/obj/structure/altar/proc/divine_altar_broken(mob/living/human/user)
	var/god = (istext(religion) && religion != "none") ? faith_god_of(religion) : null
	var/turf/T = get_turf(src)
	if (god && T)
		var/obj/structure/altar_ruin/R = new(T)
		R.ruin_of(src)
	if (!god || !istype(user) || user.religion == religion)
		return FALSE
	var/their = istext(user.religion) && user.religion != "none" ? faith_god_of(user.religion) : null
	if (their && divine_at_war(their, god))
		divine_war_count(their, god, 1)
		for (var/mob/living/human/M in human_mob_list)
			if (!QDELETED(M) && M.client && M.religion == religion && M.stat != DEAD)
				to_chat(M, SPAN_DANGER("<i>You feel an altar of [religion] fall to the enemy[T ? " near [T.x], [T.y]" : ""].</i>"))
		return TRUE
	user.divine_mark(god, god_balance_num("defiler_mark_days", 14)) // divine_avatar.dm
	return FALSE

// repository_theft.dm: a draw from victim's repository by a follower of god.
/proc/divine_war_draw(god, victim, amount)
	if (!divine_at_war(god, victim))
		return FALSE
	divine_reserve_feed(god, amount * god_balance_num("reserve_share", 0.2))
	return TRUE

// Close examine (divine_favour_examine): members of a god's faith sense its mark.
/mob/living/human/proc/divine_marks_examine(mob/living/human/viewer)
	if (!istype(viewer) || viewer == src || !islist(divine_marks) || !istext(viewer.religion) || viewer.religion == "none")
		return ""
	var/god = faith_god_of(viewer.religion)
	if (!god || !divine_marked_by(god))
		return ""
	return "<br><i>You sense that [src] has defiled [divine_label_for(god)].</i>"

// ---- Ruins and the restore rite ---------------------------------------------------------------

/obj/structure/altar_ruin
	name = "broken altar"
	desc = "The broken stones of an altar."
	icon = 'icons/obj/blast_quarry.dmi'
	icon_state = "rubble"
	anchored = TRUE
	density = FALSE
	var/ruin_religion = null // saved: the faith whose altar this was
	var/ruin_type = null     // saved: the altar's type, as text
	var/ruin_kind = null     // saved: a holy site marker's kind

/obj/structure/altar_ruin/proc/ruin_of(obj/structure/altar/A)
	ruin_religion = A.religion
	ruin_type = "[A.type]"
	var/obj/structure/altar/holy_site/marker/M = A
	if (istype(M))
		ruin_kind = M.marker_kind
	name = "broken altar of [A.religion]"

/obj/structure/altar_ruin/verb/restore_the_altar()
	set name = "Restore the altar"
	set category = null
	set src in view(1)
	var/mob/living/human/H = usr
	if (istype(H) && H.stat == CONSCIOUS && Adjacent(H))
		H.divine_restore(src)

/mob/living/human/proc/divine_restore(obj/structure/altar_ruin/R)
	if (!istext(R.ruin_religion) || religion != R.ruin_religion || !faith_may_worship())
		to_chat(src, SPAN_NOTICE("Only one of the faith of [R.ruin_religion] can restore it."))
		return FALSE
	var/obj/item/gift = get_active_hand()
	var/value = gift ? divine_offering_value(gift) : 0
	var/need = god_balance_num("restore_offering", 10)
	if (value < need)
		to_chat(src, SPAN_WARNING("Hold an offering worth enough to give back to the altar."))
		return FALSE
	var/path = text2path(R.ruin_type)
	if (!ispath(path, /obj/structure/altar))
		return FALSE
	visible_message(SPAN_NOTICE("[src] kneels among the broken stones and begins the rite of restoring."))
	if (!do_after(src, DIVINE_RESTORE_TIME, R) || QDELETED(R) || QDELETED(gift) || gift != get_active_hand() || !R.Adjacent(src))
		return FALSE
	return divine_restore_finish(R, gift, path)

// The end of the restore rite: the offering is taken and the altar stands again.
/mob/living/human/proc/divine_restore_finish(obj/structure/altar_ruin/R, obj/item/gift, path)
	var/turf/T = get_turf(R)
	qdel(gift)
	var/obj/structure/altar/A = new path(T)
	A.religion = R.ruin_religion
	var/obj/structure/altar/holy_site/marker/M = A
	if (istype(M) && R.ruin_kind)
		M.marker_kind = R.ruin_kind
	qdel(R)
	visible_message(SPAN_NOTICE("[src] completes the rite. The altar of [religion] stands again."))
	log_game("[key_name(src)] restored an altar of [religion] at [T.x],[T.y],[T.z].")
	var/god = faith_god_of(religion)
	if (god)
		var/list/W = divine_war_of(god)
		if (W)
			divine_war_count(divine_war_side(W, god) == "a" ? W["b"] : W["a"], god, -1) // the site is taken back
	return TRUE

// ---- Champion challenges ----------------------------------------------------------------------

/mob/living/human
	var/tmp/mob/living/human/divine_challenge_with = null
	var/tmp/divine_challenge_until = 0

/mob/living/human/proc/divine_in_challenge()
	var/mob/living/human/O = divine_challenge_with
	return istype(O) && !QDELETED(O) && divine_challenge_until > world.time && O.divine_challenge_with == src

// Why the Champion H can't challenge foe now, or null.
/proc/divine_challenge_refusal(mob/living/human/H, mob/living/human/foe)
	var/god = istype(H) ? H.divine_champion_god() : null
	if (!god)
		return "you are no god's Champion"
	var/other = istype(foe) ? foe.divine_champion_god() : null
	if (!other || !divine_at_war(god, other))
		return "they must be the Champion of a god you are at holy war with"
	if (get_dist(H, foe) > 7 || H.z != foe.z || storey_blocks(H, foe) || foe.stat != CONSCIOUS || H.stat != CONSCIOUS)
		return "they must stand near you"
	if (!divine_holy_ground(god, get_turf(H)) && !divine_holy_ground(other, get_turf(H)))
		return "you must stand on holy ground of either god"
	var/witnesses = 0
	for (var/mob/living/human/W in range(7, H))
		if (W != H && W != foe && W.stat != DEAD && W.client)
			witnesses++
	if (!witnesses)
		return "someone else must be there to witness it"
	return null

/mob/living/human/proc/divine_call_challenge()
	set name = "Call a challenge"
	set desc = "As Champion in a holy war, challenge the enemy's Champion to a witnessed fight."
	var/list/choices = list()
	for (var/mob/living/human/M in range(7, src))
		if (M != src && M.divine_champion_god())
			choices += M
	var/mob/living/human/foe = choices.len ? choices[1] : null
	var/why = divine_challenge_refusal(src, foe)
	if (why)
		to_chat(src, SPAN_WARNING("You can't: [why]."))
		return
	if (player_alert(foe, "[real_name], Champion of [divine_label_for(divine_champion_god())], challenges you before witnesses. A death in it costs neither of you your legacy.", "A challenge", list("Accept", "Refuse")) != "Accept")
		to_chat(src, SPAN_NOTICE("[foe.real_name] refuses."))
		return
	if (divine_challenge_refusal(src, foe))
		return
	divine_challenge_with = foe
	foe.divine_challenge_with = src
	divine_challenge_until = world.time + 18000
	foe.divine_challenge_until = divine_challenge_until
	visible_message(SPAN_DANGER("<b>[real_name]</b> and <b>[foe.real_name]</b>, Champions of their gods, face each other in a witnessed challenge!"))
	divine_log_add(divine_champion_god(), null, "Champion challenge", foe.magic_key(), 0, "[real_name] against [foe.real_name]")

// divine_champion_refresh_verbs (divine_trials.dm) adds this with Echo your god.
/mob/living/human/proc/divine_challenge_refresh_verbs(champion)
	if (champion)
		verbs |= /mob/living/human/proc/divine_call_challenge
	else
		verbs -= /mob/living/human/proc/divine_call_challenge

#undef DIVINE_WAR_DAY
#undef DIVINE_RESTORE_TIME
