// ============================================================
// Sanctity and redemption (clergy rebuild, PR 8).
// Hidden mechanic: keep it out of changelog lines, the wiki and the public
// Crafting Atlas.
// ------------------------------------------------------------
// Sanctity. Clergy rank is public; sanctity lets a clergy member act for the
// faith in ways that touch its god: conversion, admonition and minor
// excommunication, confessions, penance, petitions and reconciling penitents,
// and worship that feeds the temple. To be sanctified a clergy member leads or
// attends 3 worship sessions on 3 real days, keeps a 10-minute vigil at a
// faith altar, has Stain under 25, and is consecrated: by the faith's head, or
// by the god's Grant when the god chose that (Ledger > Requirements >
// Consecration). The head counts as sanctified while their Stain is under 25.
// Sanctity is kept by account in the faith registry (F["sanctified"]), so it
// travels and a head or god can grant it while the clergy member is away. It
// is lost at Stain 25 or on accepting a taboo threshold, and comes back by a
// new vigil and consecration once Stain is under 25 again.
//
// Redemption. The god picks penance, petition, both or neither (Set
// requirements > Redemption).
// - Penance: sanctified clergy hear a confession at a faith altar and, with
//   the stained member's consent, prescribe a path whose size follows the
//   Stain band: 1 act in 3 days (down to 0), 2 in 5 (down to 10), 3 in 7 with
//   a vigil (down to 30), or a vigil, a pilgrimage, restitution and a public
//   rite in 14 days (down to 50). Acts: attend worship, keep a vigil, make a
//   pilgrimage (worship or a vigil in another land), make restitution (give
//   something to the victim of the act that raised the Stain, a real player on
//   another account), hold a public rite (a worship session of 3 or more).
//   One path at a time, one started per real week; walking away costs
//   nothing. A finished path also ends a minor excommunication.
// - Petition: sanctified clergy petition the god at a faith altar with the
//   stained member present. The god always answers: a Grant removes 25 Stain
//   at the cost of a tenth of the temple's capacity (taboo_absolve), or the
//   god prescribes a penance. Stain 75 and over cannot be petitioned.
// - Penitent exclusion: a stained member may ask for minor excommunication as
//   public penance. Kept for its 7 days and closed by a reconciliation before
//   sanctified clergy, it sheds one Stain band to the penance floors, once per
//   band.
// Excommunication helps the church: members under a step stop counting
// towards strictness at once (god_might.dm), many badly stained members slow
// what feeds the temple (to x0.8), and casting a member out at a faith altar
// with 3 members present is a rite that feeds the temple and uplifts them;
// the cast-out keeper's ties to the temple are cut.
// ============================================================

#define FAITH_SANCT_WORSHIPS 2
#define FAITH_SANCT_STAIN 25
#define FAITH_VIGIL_STEPS 3                 // active 15s tending/dedication rite (replaces 10m AFK vigil)
#define FAITH_LAYING_HANDS_TIME 100         // 10s laying on of hands for ordination
#define FAITH_DAY_DS 864000
#define FAITH_PENANCE_WEEK 6048000
#define FAITH_PETITION_STAIN 25

/mob/living/human
	var/list/faith_sanct_days = null       // saved: day numbers this clergy member led or attended worship (sanctity); travels
	var/faith_sanct_vigil_at = 0           // saved: world.realtime of the vigil that counts towards sanctity; travels
	var/list/faith_penance = null          // saved: the open penance path; travels
	var/faith_penance_started = 0          // saved: world.realtime the last path was started; travels
	var/list/faith_penitent = null         // saved: list("faith", "band", "until") of a penitent exclusion; travels
	var/list/faith_penitent_used = null    // saved: Stain bands already shed as a penitent; travels
	var/tmp/faith_vigil_keeping = FALSE

// ---- Requirements and settings ------------------------------------------------------

// Added to faith_god_catalogue() (faith_gods.dm). "setting" rules are choices,
// never requirements: they weigh nothing and decide no association.
/proc/faith_sanct_catalogue()
	return list(
		"sanctified_clergy" = list("kind" = "Faith shape", "text" = "Every clergy member is sanctified", "weight" = 1, "scope" = "faith"),
		"consecration" = list("kind" = "Settings", "text" = "Clergy are consecrated by", "weight" = 0, "scope" = "setting", "choices" = list("the faith's head", "my Grant"), "one" = TRUE),
		"redemption" = list("kind" = "Settings", "text" = "The stained may be redeemed by", "weight" = 0, "scope" = "setting", "choices" = list("penance", "petition"), "many" = TRUE),
	)

/proc/faith_god_setting(name, id)
	var/god = faith_god_of(name)
	if (!god)
		return null
	var/list/rules = faith_god_rules_of(god)
	return (id in rules) ? rules[id] : null

/proc/faith_consecrated_by_god(name)
	var/list/values = faith_god_setting(name, "consecration")
	return islist(values) && ("my Grant" in values)

/proc/faith_redeems_by(name, way)
	var/list/values = faith_god_setting(name, "redemption")
	return islist(values) && (way in values)

// faith_god_missing() (faith_gods.dm): every clergy member on the roster is sanctified.
/proc/faith_clergy_all_sanctified(list/F)
	if (!islist(F["ranks"]))
		return TRUE
	for (var/account in F["ranks"])
		var/list/row = F["ranks"][account]
		if (islist(row) && row["rank"] == "clergy" && !(islist(F["sanctified"]) && islist(F["sanctified"][account])))
			return FALSE
	return TRUE

// ---- Registry fields -------------------------------------------------------------------

// Called from faith_clean_god() (faith_gods.dm).
/proc/faith_clean_sanctity(list/F, list/clean)
	if (islist(F["sanctified"]))
		var/list/S = list()
		for (var/account in F["sanctified"])
			var/list/row = F["sanctified"][account]
			if (account_file_account_valid(account) && islist(row) && faith_text_ok(row["name"], 64) && S.len < 100)
				S[account] = list("name" = row["name"], "at" = isnum(row["at"]) ? row["at"] : world.realtime, "by" = faith_text_ok(row["by"], 64) ? row["by"] : "")
		if (S.len)
			clean["sanctified"] = S
	if (islist(F["asks"]))
		var/list/A = list()
		for (var/account in F["asks"])
			var/list/row = F["asks"][account]
			if (!account_file_account_valid(account) || !islist(row) || !(row["kind"] in list("consecrate", "petition")) || !faith_text_ok(row["name"], 64) || A.len >= 40)
				continue
			if (!isnum(row["at"]) || world.realtime - row["at"] > 7 * FAITH_DAY_DS)
				continue
			var/list/kept = list("kind" = row["kind"], "name" = row["name"], "at" = row["at"])
			if (row["kind"] == "petition" && account_file_account_valid(row["by"]))
				kept["by"] = row["by"]
				kept["by_name"] = faith_text_ok(row["by_name"], 64) ? row["by_name"] : ""
			A[account] = kept
		if (A.len)
			clean["asks"] = A

/proc/faith_sanct_set(list/F, account, name, by)
	var/list/S = islist(F["sanctified"]) ? F["sanctified"] : list()
	if (name)
		S[account] = list("name" = name, "at" = world.realtime, "by" = by)
		faith_log(F, "[by] consecrated [name].")
	else if (S[account])
		var/list/row = S[account]
		S -= account
		faith_log(F, "[row["name"]] is no longer sanctified.")
	F["sanctified"] = S
	if (islist(F["asks"]) && islist(F["asks"][account]) && F["asks"][account]["kind"] == "consecrate")
		F["asks"] -= account
	return TRUE

/proc/faith_ask_set(list/F, account, list/row)
	var/list/A = islist(F["asks"]) ? F["asks"] : list()
	if (row)
		A[account] = row
	else
		A -= account
	F["asks"] = A
	return TRUE

// ---- Sanctity on the character -------------------------------------------------------

/mob/living/human/proc/faith_sanctified()
	var/rank = faith_rank_now()
	if (!(rank in list("clergy", "head")) || !faith_may_worship())
		return FALSE
	if (taboo_stain >= FAITH_SANCT_STAIN)
		faith_sanct_lose()
		return FALSE
	if (rank == "head")
		return TRUE
	var/list/F = faith_get(religion)
	return F && islist(F["sanctified"]) && islist(F["sanctified"][ckey])

// religions.dm: clergy of a faith with a god act for it only once sanctified.
/mob/living/human/proc/faith_sanct_blocks(silent = FALSE)
	if (faith_rank_now() != "clergy" || !faith_god_of(religion) || faith_sanctified())
		return FALSE
	if (!silent)
		to_chat(src, SPAN_WARNING("You are not yet fit to do that for the faith. Keep a vigil and seek consecration."))
	return TRUE

// Stain 25 or a taboo threshold (taboo_thresholds.dm) ends sanctity.
/mob/living/human/proc/faith_sanct_lose()
	faith_sanct_vigil_at = 0
	if (!istext(religion) || religion == "none")
		return
	var/list/F = faith_get(religion)
	if (F && islist(F["sanctified"]) && F["sanctified"][ckey])
		faith_change(religion, /proc/faith_sanct_set, ckey, null, null)
		to_chat(src, SPAN_WARNING("You no longer feel fit to stand for the faith before your god."))

// Called from faith_hold_worship (faith_worship.dm) for clergy who took part.
/mob/living/human/proc/faith_sanct_note_worship()
	if (!(faith_rank_now() in list("clergy", "head")))
		return
	if (!islist(faith_sanct_days))
		faith_sanct_days = list()
	faith_sanct_days |= round(world.realtime / FAITH_DAY_DS)
	while (faith_sanct_days.len > 10)
		faith_sanct_days.Cut(1, 2)

/mob/living/human/proc/faith_sanct_missing()
	. = list()
	var/worships = length(faith_sanct_days) + min(FAITH_SANCT_WORSHIPS - 1, round(faith_points_now() / 25)) // faith_houses.dm: every 25 points counts as one
	if (worships < FAITH_SANCT_WORSHIPS)
		. += "lead or attend [FAITH_SANCT_WORSHIPS] communal services or burial rites ([worships] so far)"
	if (!faith_sanct_vigil_at)
		. += "tend and dedicate one of the faith's altars"
	if (taboo_stain >= FAITH_SANCT_STAIN)
		. += "be free of the weight on your soul"

/mob/living/human/proc/faith_altar_beside()
	for (var/obj/structure/altar/A in orange(1, src))
		if (A.religion == religion && !storey_out_of_reach(src, A) && !faith_interdicted(religion, get_turf(A)))
			return A
	return null

// Active altar tending and dedication (replaces the old 10-minute AFK vigil).
/mob/living/human/proc/faith_keep_vigil()
	var/obj/structure/altar/A = faith_altar_beside()
	if (!A || !faith_may_worship())
		to_chat(src, SPAN_WARNING("Stand beside one of your faith's altars."))
		return FALSE
	if (faith_vigil_keeping)
		return FALSE
	faith_vigil_keeping = TRUE
	visible_message("[src] tends \the [A] in quiet dedication.", SPAN_NOTICE("You tend \the [A] and prepare the sanctuary."))
	var/kept = TRUE
	for (var/i in 1 to FAITH_VIGIL_STEPS)
		if (!do_after(src, 50, A) || QDELETED(A) || !client || !faith_may_worship())
			kept = FALSE
			break
	faith_vigil_keeping = FALSE
	if (!kept)
		to_chat(src, SPAN_NOTICE("You stop tending \the [A]."))
		return FALSE
	to_chat(src, SPAN_NOTICE("You finish tending \the [A]."))
	if (faith_rank_now() in list("clergy", "head"))
		faith_sanct_vigil_at = world.realtime
	faith_penance_act("vigil")
	if (world.time >= faith_vigil_feed_next)
		faith_vigil_feed_next = world.time + 6000 // 10-minute cooldown against vigil feed spam
		faith_temple_feed(religion, magic_era_power(5), "devotion")
	return TRUE

/mob/living/human/proc/faith_seek_consecration()
	var/list/missing = faith_sanct_missing()
	if (missing.len)
		to_chat(src, SPAN_WARNING("Before you can be consecrated you must [english_list(missing)]."))
		return FALSE
	var/by_god = faith_consecrated_by_god(religion)
	faith_change(religion, /proc/faith_ask_set, ckey, list("kind" = "consecrate", "name" = real_name, "at" = world.realtime))
	if (by_god)
		faith_god_tell(faith_god_of(religion), "[real_name], clergy of [religion], asks to be consecrated. Divine Patron > Faiths > Consecrations and petitions.")
		to_chat(src, SPAN_NOTICE("You ask to be consecrated and wait for an answer."))
	else
		to_chat(src, SPAN_NOTICE("You ask the head of the faith to consecrate you."))
	return TRUE

/mob/living/human/proc/faith_consecrate(mob/living/human/M)
	if (!M || M.religion != religion || M.faith_rank_now() != "clergy" || faith_consecrated_by_god(religion))
		return FALSE
	var/my_rank = faith_rank_now()
	var/witnessed = FALSE
	if (my_rank != "head")
		if (!faith_sanctified())
			return FALSE
		for (var/mob/living/human/C in range(3, M))
			if (C != src && C != M && C.religion == religion && C.stat == CONSCIOUS && C.faith_sanctified())
				witnessed = TRUE
				break
		if (!witnessed)
			to_chat(src, SPAN_WARNING("Ordination requires the head, or two sanctified clergy present."))
			return FALSE
	var/list/missing = M.faith_sanct_missing()
	if (missing.len)
		to_chat(src, SPAN_WARNING("[M.real_name] must first [english_list(missing)]."))
		return FALSE
	visible_message(SPAN_NOTICE("[src] lays hands on [M] in ordination."), SPAN_NOTICE("You lay hands on [M] to ordain them."))
	if (!do_after(src, FAITH_LAYING_HANDS_TIME, M) || QDELETED(M) || !within_reach(src, M, 2) || M.religion != religion)
		return FALSE
	faith_change(religion, /proc/faith_sanct_set, M.ckey, M.real_name, real_name)
	to_chat(src, SPAN_NOTICE("You consecrate [M.real_name]."))
	to_chat(M, SPAN_NOTICE("<big>[real_name] consecrates you to the [religion] faith.</big>"))
	return TRUE

// ---- Penance ---------------------------------------------------------------------------

/proc/faith_band_of(stain)
	if (stain >= 75)
		return 4
	if (stain >= 50)
		return 3
	if (stain >= 25)
		return 2
	return stain > 0 ? 1 : 0

/proc/faith_band_floor(band)
	return list(0, 10, 30, 50)[clamp(band, 1, 4)]

/proc/faith_band_days(band)
	return list(3, 5, 7, 14)[clamp(band, 1, 4)]

/proc/faith_penance_act_names()
	return list("worship" = "attend a worship session", "vigil" = "keep a vigil", "work" = "earn 10 faith points of work on a house of worship", "pilgrimage" = "make a pilgrimage to an altar of the faith in another land", "restitution" = "make restitution to the one you wronged", "public_rite" = "take part in a public rite of three or more")

/mob/living/human/proc/faith_penance_open()
	if (!islist(faith_penance))
		return null
	if (!isnum(faith_penance["until"]) || world.realtime > faith_penance["until"] || faith_penance["faith"] != religion)
		to_chat(src, SPAN_NOTICE("Your penance lapses."))
		faith_penance = null
		return null
	return faith_penance

// Marks an act of the open path done and completes the path when all are.
/mob/living/human/proc/faith_penance_act(act)
	var/list/P = faith_penance_open()
	if (!P || !islist(P["acts"]))
		return FALSE
	var/land = magic_region_here()
	if ((act in list("worship", "vigil")) && ("pilgrimage" in P["acts"]) && !P["acts"]["pilgrimage"] && land && land != P["land"])
		P["acts"]["pilgrimage"] = 1
	if ((act in P["acts"]) && !P["acts"][act])
		P["acts"][act] = 1
		to_chat(src, SPAN_NOTICE("You have done what was asked: [faith_penance_act_names()[act]]."))
	for (var/key in P["acts"])
		if (!P["acts"][key])
			return TRUE
	faith_penance = null
	var/removed = taboo_absolve(src, 100, P["floor"], "penance", P["by"]) // taboo_stain.dm
	to_chat(src, SPAN_NOTICE("<big>Your penance is complete.</big>"))
	var/list/step = faith_step_on(faith_get(religion), ckey)
	if (step && step["step"] == "minor")
		faith_change(religion, /proc/faith_lift, ckey, "a completed penance")
	log_game("[key_name(src)] completed a penance in [religion]: [removed] Stain removed.")
	return TRUE

// Prescribes a path for the stained member. by_name is the clergy member or the god.
/mob/living/human/proc/faith_prescribe(list/acts, by_account, by_name)
	var/band = faith_band_of(taboo_stain)
	if (!band)
		return FALSE
	var/list/A = list()
	for (var/act in acts)
		A[act] = 0
	faith_penance = list("faith" = religion, "acts" = A, "until" = world.realtime + faith_band_days(band) * FAITH_DAY_DS, "floor" = faith_band_floor(band), "by" = by_account, "by_name" = by_name, "land" = magic_region_here() || "here", "victim" = islist(taboo_stain_by) ? taboo_stain_by["ckey"] : null)
	faith_penance_started = world.realtime
	var/list/names = list()
	for (var/act in A)
		names += faith_penance_act_names()[act]
	to_chat(src, SPAN_NOTICE("<big>Your penance: [english_list(names)], within [faith_band_days(band)] days.</big>"))
	log_game("[key_name(src)] was set a penance in [religion] by [by_name]: [english_list(names)].")
	return TRUE

// The acts a path at this band asks for, picked by the confessor where there is a choice.
/mob/living/human/proc/faith_penance_pick(mob/living/human/M, band)
	if (band >= 4)
		return list("vigil", "pilgrimage", "restitution", "public_rite")
	var/list/names = faith_penance_act_names()
	var/list/pool = list("worship", "vigil", "public_rite", "work")
	if (magic_region_here())
		pool += "pilgrimage"
	if (islist(M.taboo_stain_by) && account_file_account_valid(M.taboo_stain_by["ckey"]) && M.taboo_stain_by["ckey"] != M.ckey)
		pool += "restitution"
	. = band == 3 ? list("vigil") : list()
	pool -= .
	while (length(.) < band && pool.len)
		var/list/menu = list()
		for (var/act in pool)
			menu[names[act]] = act
		var/pick = WWinput(src, "Penance for [M.real_name]: pick an act ([length(.) + 1] of [band]).", "Penance", menu[1], menu)
		var/act = menu[pick]
		if (!act)
			return null
		. += act
		pool -= act

/mob/living/human/proc/faith_stained_here()
	. = list()
	for (var/mob/living/human/M in range(2, src))
		if (M != src && M.religion == religion && M.client && M.taboo_stain > 0 && !storey_out_of_reach(src, M))
			.["[M.real_name]"] = M

/mob/living/human/proc/faith_hear_confession()
	if (!faith_sanctified() || !faith_altar_beside() || !faith_redeems_by(religion, "penance"))
		to_chat(src, SPAN_WARNING("You cannot hear a confession here."))
		return FALSE
	var/list/people = faith_stained_here()
	var/mob/living/human/M = faith_pick(people, "Whose confession do you hear?")
	if (!M)
		return FALSE
	if (M.faith_penance_open())
		to_chat(src, SPAN_WARNING("[M.real_name] already walks a penance."))
		return FALSE
	if (M.faith_penance_started && world.realtime - M.faith_penance_started < FAITH_PENANCE_WEEK)
		to_chat(src, SPAN_WARNING("[M.real_name] began a penance less than a week ago."))
		return FALSE
	if (WWinput(M, "[real_name] offers to hear your confession and set you a penance. Will you confess?", "Confession", "No", list("Yes", "No")) != "Yes")
		to_chat(src, "[M.real_name] does not confess.")
		return FALSE
	var/list/acts = faith_penance_pick(M, faith_band_of(M.taboo_stain))
	if (!acts || !M.client || !within_reach(src, M, 2))
		return FALSE
	return M.faith_prescribe(acts, ckey, real_name)

/mob/living/human/proc/faith_make_restitution()
	var/list/P = faith_penance_open()
	if (!P || !("restitution" in P["acts"]) || P["acts"]["restitution"])
		return FALSE
	var/obj/item/I = get_active_hand()
	if (!I)
		to_chat(src, SPAN_WARNING("Hold what you will give."))
		return FALSE
	for (var/mob/living/human/V in orange(1, src))
		if (storey_out_of_reach(src, V))
			continue
		if (V.client && V.ckey == P["victim"] && V.ckey != ckey)
			if (WWinput(V, "[real_name] offers you \the [I] in restitution. Accept it?", "Restitution", "Yes", list("Yes", "No")) != "Yes" || QDELETED(I) || get_active_hand() != I)
				return FALSE
			drop_from_inventory(I)
			if (!V.put_in_hands(I))
				I.forceMove(get_turf(V))
			faith_penance_act("restitution")
			return TRUE
	to_chat(src, SPAN_WARNING("The one you wronged must stand beside you."))
	return FALSE

// faith_worship.dm, for each attendee: worship and public rites count as acts.
/mob/living/human/proc/faith_penance_worship(count)
	faith_penance_act("worship")
	if (count >= 3)
		faith_penance_act("public_rite")

/proc/faith_penance_first(band)
	var/list/acts = list("worship", "vigil", "public_rite")
	return acts.Copy(1, clamp(band, 1, 3) + 1)

// faith_houses.dm faith_points_add(): points of work count towards a "work" act.
/mob/living/human/proc/faith_penance_work(amount)
	var/list/P = faith_penance_open()
	if (!P || !("work" in P["acts"]) || P["acts"]["work"])
		return
	P["work_done"] = (isnum(P["work_done"]) ? P["work_done"] : 0) + amount
	if (P["work_done"] >= 10)
		faith_penance_act("work")

// ---- Petition ----------------------------------------------------------------------------

/mob/living/human/proc/faith_petition_for()
	if (!faith_sanctified() || !faith_altar_beside() || !faith_redeems_by(religion, "petition"))
		to_chat(src, SPAN_WARNING("You cannot petition here."))
		return FALSE
	var/mob/living/human/M = faith_pick(faith_stained_here(), "For whom do you petition?")
	if (!M)
		return FALSE
	if (M.taboo_stain >= 75)
		to_chat(src, SPAN_WARNING("Too much weighs on [M.real_name] for a petition. Penance must come first."))
		return FALSE
	if (WWinput(M, "[real_name] will petition for you. Will you stand with them?", "Petition", "No", list("Yes", "No")) != "Yes")
		return FALSE
	faith_change(religion, /proc/faith_ask_set, M.ckey, list("kind" = "petition", "name" = M.real_name, "at" = world.realtime, "by" = ckey, "by_name" = real_name))
	faith_god_tell(faith_god_of(religion), "[real_name] petitions for [M.real_name] of [religion]. Divine Patron > Faiths > Consecrations and petitions.")
	to_chat(src, SPAN_NOTICE("You lay the petition before your god."))
	to_chat(M, SPAN_NOTICE("A petition is laid before the god for you."))
	return TRUE

// ---- Penitent exclusion -------------------------------------------------------------------

/mob/living/human/proc/faith_ask_penitence()
	var/band = faith_band_of(taboo_stain)
	if (!band || !faith_god_of(religion) || faith_rank_now() == "head")
		return FALSE
	if (islist(faith_penitent_used) && (band in faith_penitent_used))
		to_chat(src, SPAN_WARNING("You have already walked that road once."))
		return FALSE
	if (faith_step_on(faith_get(religion), ckey))
		return FALSE
	if (WWinput(src, "Ask to be set apart from the faith's worship and rites for 7 days as a public penitent?", "Penitence", "No", list("Yes", "No")) != "Yes")
		return FALSE
	faith_change(religion, /proc/faith_impose, ckey, real_name, "minor", "a penitent, by their own asking", ckey, real_name)
	faith_penitent = list("faith" = religion, "band" = band, "until" = world.realtime + 7 * FAITH_DAY_DS)
	if (faith_rank_now() != "member")
		faith_set_rank("member")
	to_chat(src, SPAN_NOTICE("You are set apart as a penitent for 7 days. Then seek reconciliation before the faith's clergy."))
	return TRUE

/mob/living/human/proc/faith_reconcile()
	if (!faith_sanctified() || !faith_altar_beside())
		to_chat(src, SPAN_WARNING("You cannot reconcile anyone here."))
		return FALSE
	var/list/people = list()
	for (var/mob/living/human/M in range(2, src))
		if (M != src && !storey_out_of_reach(src, M) && M.religion == religion && islist(M.faith_penitent) && M.faith_penitent["faith"] == religion && world.realtime >= M.faith_penitent["until"])
			people["[M.real_name]"] = M
	var/mob/living/human/M = faith_pick(people, "Whom do you reconcile?")
	if (!M)
		return FALSE
	var/band = M.faith_penitent["band"]
	M.faith_penitent = null
	if (!islist(M.faith_penitent_used))
		M.faith_penitent_used = list()
	M.faith_penitent_used |= band
	var/removed = taboo_absolve(M, 100, faith_band_floor(band), "penitence", ckey)
	visible_message("[src] welcomes [M] back into the [religion] faith.")
	log_game("[key_name(src)] reconciled [key_name(M)] in [religion]: [removed] Stain removed.")
	return TRUE

// ---- Excommunication's gains -------------------------------------------------------------

// faith_temples.dm: a faith with many badly stained members here feeds its temple more slowly.
/proc/faith_stain_feed_mult(name)
	var/total = 0
	var/stained = 0
	for (var/mob/living/human/H in faith_god_members(name))
		if (!H.faith_may_worship())
			continue
		total++
		if (H.taboo_stain >= 50)
			stained++
	return total ? 1 - 0.2 * stained / total : 1

// religions.dm faith_step(): casting out at an altar before 3 members is a rite.
/mob/living/human/proc/faith_cast_out_rite(mob/living/human/M, step)
	if (!(step in list("major", "anathema")))
		return
	var/obj/R = faith_temple_here(religion)
	if (R && islist(R.magic_repo_registrants))
		R.magic_repo_registrants -= M.magic_key() // a cast-out keeper's ties are cut
	if (!faith_altar_beside())
		return
	var/list/present = list()
	for (var/mob/living/human/H in range(7, src))
		if (H != M && H.religion == religion && H.stat == CONSCIOUS && H.faith_may_worship())
			present += H
	if (present.len < 3)
		return
	faith_temple_feed(religion, magic_era_power(20), "rite")
	for (var/mob/living/human/H in present)
		H.faith_uplift()

// ---- Travel (region_travel_faith.dm, the divine block) ---------------------------------------

/mob/living/human/proc/faith_sanct_travel()
	return faith_sanct_travel_clean(list("days" = faith_sanct_days, "vigil" = faith_sanct_vigil_at, "penance" = faith_penance, "penance_at" = faith_penance_started, "penitent" = faith_penitent, "penitent_used" = faith_penitent_used))

/proc/faith_sanct_travel_clean(list/S)
	. = list()
	if (!islist(S))
		return
	if (islist(S["days"]))
		var/list/days = list()
		for (var/day in S["days"])
			if (isnum(day) && day > 0 && days.len < 10)
				days |= round(day)
		if (days.len)
			.["days"] = days
	for (var/field in list("vigil", "penance_at"))
		if (isnum(S[field]) && S[field] > 0)
			.[field] = clamp(S[field], 0, 1e12)
	var/list/P = S["penance"]
	if (islist(P) && faith_text_ok(P["faith"], 64) && islist(P["acts"]) && isnum(P["until"]))
		var/list/acts = list()
		for (var/act in P["acts"])
			if (act in faith_penance_act_names())
				acts[act] = P["acts"][act] ? 1 : 0
		if (acts.len)
			var/list/kept = list("work_done" = isnum(P["work_done"]) ? clamp(P["work_done"], 0, 100) : 0, "faith" = P["faith"], "acts" = acts, "until" = clamp(P["until"], 0, 1e12), "floor" = isnum(P["floor"]) ? clamp(P["floor"], 0, 100) : 50, "by_name" = faith_text_ok(P["by_name"], 64) ? P["by_name"] : "", "land" = faith_text_ok(P["land"], 64) ? P["land"] : "here")
			if (account_file_account_valid(P["by"]))
				kept["by"] = P["by"]
			if (account_file_account_valid(P["victim"]))
				kept["victim"] = P["victim"]
			.["penance"] = kept
	var/list/N = S["penitent"]
	if (islist(N) && faith_text_ok(N["faith"], 64) && isnum(N["band"]) && isnum(N["until"]))
		.["penitent"] = list("faith" = N["faith"], "band" = clamp(round(N["band"]), 1, 4), "until" = clamp(N["until"], 0, 1e12))
	if (islist(S["penitent_used"]))
		var/list/used = list()
		for (var/band in S["penitent_used"])
			if (isnum(band) && band >= 1 && band <= 4)
				used |= round(band)
		if (used.len)
			.["penitent_used"] = used

/mob/living/human/proc/faith_sanct_restore(list/S)
	S = faith_sanct_travel_clean(S)
	faith_sanct_days = S["days"]
	faith_sanct_vigil_at = S["vigil"] ? S["vigil"] : 0
	faith_penance = S["penance"]
	faith_penance_started = S["penance_at"] ? S["penance_at"] : 0
	faith_penitent = S["penitent"]
	faith_penitent_used = S["penitent_used"]

// ---- Menus ---------------------------------------------------------------------------------

// Manage Faith (religions.dm): what this character may do here.
/mob/living/human/proc/faith_sanctity_options(rank)
	. = list()
	if (!faith_god_of(religion) && rank != "head")
		return
	if (rank == "clergy" && !faith_sanctified())
		. += list("Keep a vigil", "Seek consecration")
	if (rank == "head" && !faith_consecrated_by_god(religion))
		. += "Consecrate clergy"
	if (faith_sanctified() && faith_god_of(religion))
		if (faith_redeems_by(religion, "penance"))
			. += "Hear a confession"
		if (faith_redeems_by(religion, "petition"))
			. += "Petition for someone"
		. += "Reconcile a penitent"
	if (faith_penance_open())
		. += "My penance"
		if (("restitution" in faith_penance["acts"]) && !faith_penance["acts"]["restitution"])
			. += "Make restitution"
	if (taboo_stain > 0 && faith_god_of(religion) && rank != "head" && !faith_step_on(faith_get(religion), ckey))
		. += "Ask to be set apart as a penitent"

/mob/living/human/proc/faith_sanctity_choice(choice)
	switch (choice)
		if ("Keep a vigil")
			faith_keep_vigil()
		if ("Seek consecration")
			faith_seek_consecration()
		if ("Consecrate clergy")
			var/mob/living/human/M = faith_pick(faith_people_here(list("clergy")), "Whom do you consecrate?")
			if (M)
				faith_consecrate(M)
		if ("Hear a confession")
			faith_hear_confession()
		if ("Petition for someone")
			faith_petition_for()
		if ("Reconcile a penitent")
			faith_reconcile()
		if ("My penance")
			var/list/P = faith_penance_open()
			if (P)
				var/list/lines = list()
				for (var/act in P["acts"])
					lines += "[faith_penance_act_names()[act]][P["acts"][act] ? " (done)" : ""]"
				to_chat(src, SPAN_NOTICE("Your penance, set by [P["by_name"]]: [english_list(lines)]. [round((P["until"] - world.realtime) / 36000)] hours remain."))
		if ("Make restitution")
			faith_make_restitution()
		if ("Ask to be set apart as a penitent")
			faith_ask_penitence()
		else
			return FALSE
	return TRUE

// Divine Patron > Faiths > Consecrations and petitions.
/client/proc/faith_god_asks(claim)
	var/list/menu = list()
	for (var/name in faith_god_faiths(claim))
		var/list/F = faith_get(name)
		if (!F || F["god"] != claim || !islist(F["asks"]))
			continue
		for (var/account in F["asks"])
			var/list/row = F["asks"][account]
			if (row["kind"] == "consecrate" && faith_consecrated_by_god(name))
				menu["Consecrate [row["name"]] ([name])"] = list(name, account, "consecrate")
			else if (row["kind"] == "petition")
				menu["Petition for [row["name"]] by [row["by_name"]] ([name])"] = list(name, account, "petition")
	if (!menu.len)
		to_chat(src, SPAN_NOTICE("No one asks anything of you."))
		return
	var/pick = player_input(src, "Who asks?", "Consecrations and petitions", null, "anything", menu, TRUE)
	var/list/ask = menu[pick]
	if (!ask || divine_claim_of(src) != claim)
		return
	var/name = ask[1]
	var/account = ask[2]
	var/list/F = faith_get(name)
	var/list/row = F && islist(F["asks"]) ? F["asks"][account] : null
	if (!row)
		return
	var/list/answers = ask[3] == "consecrate" ? list("Grant", "Refuse") : list("Grant", "Answer with a penance", "Refuse")
	var/answer = player_input(src, "[pick]?", "Consecrations and petitions", null, "anything", answers, TRUE)
	if (!answer || divine_claim_of(src) != claim)
		return
	if (answer == "Refuse")
		faith_change(name, /proc/faith_ask_set, account, null)
		to_chat(src, SPAN_NOTICE("Refused."))
		return
	if (ask[3] == "consecrate")
		faith_change(name, /proc/faith_sanct_set, account, row["name"], divine_label_for(claim))
		for (var/mob/living/human/H in human_mob_list)
			if (H.ckey == account && H.religion == name)
				to_chat(H, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("<big>Your god consecrates you.</big>")))
		to_chat(src, SPAN_NOTICE("Consecrated."))
		return
	var/mob/living/human/M = null
	for (var/mob/living/human/H in human_mob_list)
		if (H.ckey == account && H.religion == name && H.client)
			M = H
	if (!M)
		to_chat(src, SPAN_WARNING("[row["name"]] is not here to receive it."))
		return
	faith_change(name, /proc/faith_ask_set, account, null)
	if (answer == "Answer with a penance")
		var/band = faith_band_of(M.taboo_stain)
		var/list/acts = band >= 4 ? list("vigil", "pilgrimage", "restitution", "public_rite") : faith_penance_first(band)
		M.faith_prescribe(acts, null, divine_label_for(claim))
		to_chat(src, SPAN_NOTICE("You set [M.real_name] a penance."))
		return
	var/obj/R = faith_temple_here(name) // faith_temples.dm: the temple bears the cost
	var/removed = R ? taboo_absolve(M, FAITH_PETITION_STAIN, null, "petition", row["by"], R) : 0
	if (!removed)
		to_chat(src, SPAN_WARNING("The faith's temple here cannot bear it."))
		return
	to_chat(M, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("<big>The petition is granted. Something lifts from you.</big>")))
	to_chat(src, SPAN_NOTICE("Granted: [removed] Stain lifted from [M.real_name]."))

#undef FAITH_SANCT_WORSHIPS
#undef FAITH_SANCT_STAIN
#undef FAITH_VIGIL_STEPS
#undef FAITH_LAYING_HANDS_TIME
#undef FAITH_DAY_DS
#undef FAITH_PENANCE_WEEK
#undef FAITH_PETITION_STAIN
