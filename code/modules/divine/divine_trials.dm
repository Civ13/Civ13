// ============================================================
// Trials, promotion and Champions (staff-played gods plan, PR 5).
// Hidden mechanic: keep it out of changelog lines, the wiki and the public
// Crafting Atlas.
// ------------------------------------------------------------
// Trials: a god posts a trial to one of its faiths, with a short story and one
// checkable objective from a fixed list. Members of that faith make progress
// on every open trial of their faith as they play; nobody signs up:
//   offer       offer a total value at the faith's altars (Offer to the god)
//   worship     take part in worship sessions (those that uplift you)
//   pilgrimage  take part in worship at one named altar of the faith
//   burial      perform the burial rite over the dead
//   house       the faith holds a house of worship of a grade (checked when
//               a member reads the trials at an altar)
//   judged      a deed or commandment the god judges itself
// The first members to finish, up to the trial's winners (default 3), get its
// reward: faith points (past the daily cap), a favour tier paid from the
// reserve when it is earned, or one rank step (member to novice to clergy).
// At most GOD_BALANCE "trials_open" (3) open per faith; a trial closes after
// "trial_days" (14) or when its winners are found. Trials and progress live in
// the shared pantheon file, so they count in every region, by player account.
//
// Promotion: a god may set any member of its faiths to member, novice or
// clergy directly. The head stays with the faith's own succession. The faith
// log and the divine log show it.
//
// Champion: one per god, named from its followers or the members of its
// faiths (verified, persistent worlds). Members of the god's faiths see the
// title on examine. The Champion may echo the god's latest words (Speak to the
// faithful) to everyone in their land, once per message, and calls challenges
// in holy wars (PR 6).
// ============================================================

#define DIVINE_TRIAL_DAY 864000
#define DIVINE_TRIAL_STORY_MAX 300
#define DIVINE_TRIAL_ECHO_FRESH 36000 // an hour: older words can't be echoed

var/global/list/divine_voice_last = null // god -> list("msg", "at", "echoed" = list(account)); null until a god speaks

/proc/divine_trial_kinds()
	return list("offer", "worship", "pilgrimage", "burial", "house", "judged")

/proc/divine_trial_kind_text(list/T)
	switch (T["kind"])
		if ("offer")
			return "offer gifts worth [T["need"]] at the altars of [T["faith"]]"
		if ("worship")
			return "take part in [T["need"]] worship session\s"
		if ("pilgrimage")
			return "worship at the altar [T["place"]] ([T["need"]] time\s)"
		if ("burial")
			return "perform the burial rite [T["need"]] time\s"
		if ("house")
			return "raise a house of worship to [faith_house_grade_name(T["need"])]"
		if ("judged")
			return "a deed your god will judge"
	return "an unknown trial"

// ", set together with <god>" for a joint trial (divine_alliances.dm), else nothing.
/proc/divine_trial_joint_text(list/T)
	return T["joint"] ? ", set together with [divine_label_for(T["joint"])]" : ""

/proc/divine_trial_reward_text(list/T)
	var/list/R = T["reward"]
	if (!islist(R))
		return "nothing"
	switch (R["kind"])
		if ("points")
			return "[R["amount"]] faith points"
		if ("favour")
			return lowertext(divine_favour_name(R["amount"], 1))
		if ("rank")
			return "a step up in rank"
	return "nothing"

// ---- Loading ---------------------------------------------------------------------------------

// The trials of one god as read from the shared file, or null (pantheon_clean_god).
/proc/divine_trials_clean(list/trials)
	if (!islist(trials))
		return null
	. = list()
	for (var/list/T in trials)
		if (!istext(T["id"]) || !istext(T["faith"]) || !(T["kind"] in divine_trial_kinds()) || !isnum(T["need"]) || !isnum(T["until"]))
			continue
		var/list/clean = list("id" = T["id"], "faith" = T["faith"], "kind" = T["kind"], "need" = T["need"], "until" = T["until"],
			"story" = istext(T["story"]) ? copytext(T["story"], 1, DIVINE_TRIAL_STORY_MAX + 1) : "",
			"winners" = isnum(T["winners"]) ? clamp(round(T["winners"]), 1, 10) : 1,
			"posted" = isnum(T["posted"]) ? T["posted"] : T["until"])
		var/list/reward = T["reward"]
		clean["reward"] = islist(reward) && (reward["kind"] in list("points", "favour", "rank")) ? list("kind" = reward["kind"], "amount" = isnum(reward["amount"]) ? reward["amount"] : 0) : list("kind" = "none")
		for (var/field in list("place", "by", "joint")) // joint: the ally god who set it too (divine_alliances.dm)
			if (istext(T[field]))
				clean[field] = T[field]
		if (T["closed"])
			clean["closed"] = TRUE
		var/list/progress = list()
		if (islist(T["progress"]))
			for (var/account in T["progress"])
				if (istext(account) && isnum(T["progress"][account]))
					progress[account] = T["progress"][account]
		clean["progress"] = progress
		var/list/done = list()
		if (islist(T["done"]))
			for (var/account in T["done"])
				if (istext(account))
					done |= account
		clean["done"] = done
		. += list(clean)
	var/list/L = .
	return L.len ? L : null

/proc/divine_champion_clean(list/row)
	if (!islist(row) || !istext(row["account"]) || !istext(row["name"]))
		return null
	. = list("account" = row["account"], "name" = row["name"], "since" = isnum(row["since"]) ? row["since"] : world.realtime)
	for (var/field in list("trials", "counted")) // divine_rising.dm
		if (isnum(row[field]))
			.[field] = row[field]

// ---- Reading -----------------------------------------------------------------------------

// The open trials of god (optionally of one faith). Closed ones are skipped.
/proc/divine_trials_open(god, faith = null)
	. = list()
	var/list/row = pantheon_god(god, FALSE)
	if (!row || !islist(row["trials"]))
		return
	for (var/list/T in row["trials"])
		if (divine_trial_is_open(T) && (!faith || T["faith"] == faith))
			. += list(T)

/proc/divine_trial_is_open(list/T)
	if (!islist(T) || T["closed"] || !isnum(T["until"]) || T["until"] <= world.realtime)
		return FALSE
	var/list/done = T["done"]
	return !islist(done) || done.len < T["winners"]

// ---- Posting --------------------------------------------------------------------------------

// Posts a trial. Returns the trial, or null with the reason in .
/proc/divine_trial_post(god, faith, kind, need, story, list/reward, winners, place, actor)
	god = divine_book_key(god)
	if (!god || !pantheon_god_awake(god))
		return null
	if (!god_feature_enabled("trials") || !(kind in divine_trial_kinds()) || !(faith in faith_god_faiths(god)))
		return null
	if (divine_trials_open(god, faith).len >= god_balance_num("trials_open", 3))
		return null
	if (!islist(reward) || !(reward["kind"] in list("points", "favour", "rank", "none")))
		return null
	need = kind == "house" ? clamp(round(need), 0, 4) : clamp(round(need), 1, 10000)
	winners = clamp(round(winners), 1, 10)
	story = copytext(trim(story), 1, DIVINE_TRIAL_STORY_MAX + 1)
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][god]
	var/list/trials = islist(row["trials"]) ? row["trials"] : list()
	// Keep the record short: drop closed trials older than 30 days.
	for (var/list/old in trials.Copy())
		if (!divine_trial_is_open(old) && world.realtime - old["until"] > 30 * DIVINE_TRIAL_DAY)
			trials -= list(old)
	var/list/T = list("id" = "[world.realtime]-[rand(1000, 9999)]", "faith" = faith, "kind" = kind, "need" = need, "story" = story,
		"reward" = reward, "winners" = winners, "place" = place, "posted" = world.realtime,
		"until" = world.realtime + god_balance_num("trial_days", 14) * DIVINE_TRIAL_DAY, "progress" = list(), "done" = list(), "by" = actor)
	trials += list(T)
	row["trials"] = trials
	pantheon_save()
	divine_log_add(god, actor, "posted a trial", faith, 0, "[divine_trial_kind_text(T)] for [divine_trial_reward_text(T)]")
	return T

/proc/divine_trial_close(god, id, actor)
	god = divine_book_key(god)
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][god]
	if (!islist(row) || !islist(row["trials"]))
		return FALSE
	for (var/list/T in row["trials"])
		if (T["id"] == id && !T["closed"])
			T["closed"] = TRUE
			pantheon_save()
			divine_log_add(god, actor, "closed a trial", T["faith"], 0, divine_trial_kind_text(T))
			return TRUE
	return FALSE

// ---- Progress -------------------------------------------------------------------------------

// Hooks call this: H did amount of kind (at where). Returns trials finished.
/proc/divine_trial_note(mob/living/human/H, kind, amount = 1, atom/where = null)
	. = 0
	if (!istype(H) || !H.ckey || !istext(H.religion) || H.religion == "none" || !magic_access_applies() || !H.magic_allowed())
		return
	var/god = faith_god_of(H.religion)
	if (!god)
		return
	var/list/mine = list()
	for (var/list/T in divine_trials_open(god, H.religion))
		if (T["kind"] == kind && (kind != "pilgrimage" || T["place"] == divine_trial_place(where)))
			mine += T["id"]
	if (!mine.len)
		return
	var/account = H.magic_key()
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][god]
	var/list/finished = list()
	for (var/list/T in row["trials"])
		if (!(T["id"] in mine) || !divine_trial_is_open(T))
			continue
		var/list/done = T["done"]
		if (account in done)
			continue
		var/list/progress = T["progress"]
		var/now = kind == "house" ? amount : (progress[account] || 0) + amount
		progress[account] = now
		if (now >= T["need"])
			done += account
			finished += list(T)
	pantheon_save()
	for (var/list/T in finished)
		divine_trial_reward(god, H, T)
		.++

// The god judges that H fulfilled trial id (any kind; "judged" needs it).
/proc/divine_trial_judge(god, id, mob/living/human/H, actor)
	god = divine_book_key(god)
	if (!istype(H) || !H.ckey || !(H.religion in faith_god_faiths(god)) || !H.magic_allowed())
		return FALSE
	var/account = H.magic_key()
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][god]
	if (!islist(row) || !islist(row["trials"]))
		return FALSE
	for (var/list/T in row["trials"])
		if (T["id"] != id || !divine_trial_is_open(T) || T["faith"] != H.religion)
			continue
		var/list/done = T["done"]
		if (account in done)
			return FALSE
		done += account
		var/list/progress = T["progress"]
		progress[account] = T["need"]
		pantheon_save()
		divine_log_add(god, actor, "judged a trial fulfilled", account, 0, H.real_name)
		divine_trial_reward(god, H, T)
		return TRUE
	return FALSE

// "land:x,y,z" of an altar, for pilgrimages.
/proc/divine_trial_place(atom/A)
	var/turf/T = get_turf(A)
	return T ? "[faith_house_land()]:[T.x],[T.y],[T.z]" : null

// Pays the reward. Favour is paid from the reserve now; if it can't be laid,
// the god is told and the trial still counts as done.
/proc/divine_trial_reward(god, mob/living/human/H, list/T)
	var/list/R = T["reward"]
	var/what = divine_trial_reward_text(T)
	var/paid = TRUE
	switch (R && R["kind"])
		if ("points")
			paid = H.faith_points_add(R["amount"], "completing a trial", null, TRUE) > 0
		if ("favour")
			paid = divine_favour_lay(god, H, R["amount"], 1, "trial")
		if ("rank")
			var/rank = H.faith_rank_now()
			var/next = rank == "member" ? "novice" : (rank == "novice" ? "clergy" : null)
			paid = next ? H.faith_set_rank(next) : FALSE
	divine_rising_note(god, H) // divine_rising.dm
	to_chat(H, SPAN_NOTICE("<i>You feel that your god is pleased with you. A trial is fulfilled.</i>"))
	divine_log_add(god, null, "trial fulfilled", H.magic_key(), 0, "[H.real_name]: [divine_trial_kind_text(T)]; reward [what][paid ? "" : " (could not be given)"]")
	for (var/who in divine_staff_for(god))
		var/client/C = directory[who]
		if (C)
			to_chat(C, SPAN_NOTICE("[H.real_name] fulfilled your trial ([divine_trial_kind_text(T)]); reward [what][paid ? "" : " could not be given"]."))
	return paid

// ---- What members see ----------------------------------------------------------------------

/obj/structure/altar/verb/trials_of_the_god()
	set name = "Trials of the god"
	set category = null
	set src in view(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H))
		return
	H.divine_trials_read(src)

/mob/living/human/proc/divine_trials_read(obj/structure/altar/A)
	var/god = (istext(A.religion) && A.religion != "none") ? faith_god_of(A.religion) : null
	if (!god || A.religion != religion || !magic_access_applies() || !magic_allowed())
		to_chat(src, SPAN_NOTICE("You find no sign here of what your god asks."))
		return FALSE
	var/list/open = divine_trials_open(god, religion)
	if (!open.len)
		to_chat(src, SPAN_NOTICE("Your god asks nothing more of you for now."))
		return FALSE
	var/house = faith_house_grade(religion)
	if (house >= 0)
		divine_trial_note(src, "house", house, A) // a house trial is checked here
	open = divine_trials_open(god, religion)
	var/account = magic_key()
	var/text = "<b>What [divine_label_for(god)] asks of the faithful of [religion]:</b>"
	if (!open.len)
		text += "<br>Nothing more for now."
	for (var/list/T in open)
		var/list/progress = T["progress"]
		var/mine = islist(progress) ? (progress[account] || 0) : 0
		var/count = (T["kind"] == "judged" || T["kind"] == "house") ? "" : "you: [mine] of [T["need"]]; "
		text += "<br>- [T["story"] ? "<i>[html_encode(T["story"])]</i> " : ""]([divine_trial_kind_text(T)][divine_trial_joint_text(T)]; [count]reward: [divine_trial_reward_text(T)])"
	to_chat(src, text)
	return TRUE

// ---- Promotion -------------------------------------------------------------------------------

// The god sets H's rank in one of its faiths. Returns TRUE when done.
/proc/divine_promote(god, mob/living/human/H, rank, actor)
	god = divine_book_key(god)
	if (!istype(H) || !(rank in list("member", "novice", "clergy")) || !pantheon_god_awake(god))
		return FALSE
	if (!istext(H.religion) || !(H.religion in faith_god_faiths(god)) || H.faith_rank_now() == "head")
		return FALSE
	var/was = H.faith_rank_now()
	if (was == rank || !H.faith_set_rank(rank))
		return FALSE
	faith_change(H.religion, /proc/faith_log_change, "[divine_label_for(god)] set [H.real_name] from [was] to [rank]")
	divine_log_add(god, actor, faith_rank_order(rank) > faith_rank_order(was) ? "raised" : "lowered", H.magic_key(), 0, "[H.real_name] in [H.religion]: [was] to [rank]")
	to_chat(H, SPAN_NOTICE("<i>You feel your god's hand on you: you are now [rank == "member" ? "a member" : "of the [rank]"] of [H.religion].</i>"))
	return TRUE

// ---- Champion ----------------------------------------------------------------------------------

/proc/divine_champion_of(god)
	var/list/row = pantheon_god(god, FALSE)
	return row && islist(row["champion"]) ? row["champion"] : null

// Why H can't be god's Champion, or null.
/proc/divine_champion_refusal(god, mob/living/human/H)
	if (!istype(H) || H.stat == DEAD)
		return "they are not alive"
	if (!magic_access_applies())
		return "Champions are named only on persistent worlds"
	if (!pantheon_god_awake(god))
		return "your god is [pantheon_status(god)]"
	var/key = H.magic_key()
	if (!key || !magic_key_allowed(key))
		return "they are not Discord-verified"
	if (divine_identity_is_staff(key) || admin_datums[key] || H.divine_avatar_god)
		return "they are staff or a god's own body"
	if (divine_book_key(H.divine_patron) != god && !(H.religion in faith_god_faiths(god)))
		return "they neither follow you nor belong to one of your faiths"
	return null

/proc/divine_champion_set(god, mob/living/human/H, actor)
	god = divine_book_key(god)
	if (H && divine_champion_refusal(god, H))
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][god]
	if (!islist(row))
		return FALSE
	var/list/old = row["champion"]
	row -= "rising" // a call was for the old Champion
	if (H)
		row["champion"] = list("account" = H.magic_key(), "name" = H.real_name, "since" = world.realtime)
	else
		row -= "champion"
	pantheon_save()
	divine_log_add(god, actor, H ? "named a Champion" : "set aside its Champion", H ? H.magic_key() : (islist(old) ? old["account"] : null), 0, H ? H.real_name : (islist(old) ? old["name"] : ""))
	if (H)
		to_chat(H, SPAN_NOTICE("<big><i>You feel [divine_label_for(god)] choose you. You are its Champion.</i></big>"))
		H.divine_champion_refresh_verbs()
	if (islist(old))
		for (var/mob/living/human/M in human_mob_list)
			if (!QDELETED(M) && M.magic_key() == old["account"])
				M.divine_champion_refresh_verbs()
	return TRUE

// The god H is Champion of, or null.
/mob/living/human/proc/divine_champion_god()
	var/key = magic_key()
	if (!key)
		return null
	var/list/L = pantheon_load()
	for (var/god in L["gods"])
		var/list/C = divine_champion_of(god)
		if (C && C["account"] == key && C["name"] == real_name && !pantheon_god_fallen(god))
			return god
	return null

// Close examine (divine_favour_examine): the title, for members of the god's faiths.
/mob/living/human/proc/divine_champion_examine(mob/living/human/viewer)
	if (!istype(viewer) || viewer == src || !magic_access_applies())
		return ""
	var/god = divine_champion_god()
	if (!god || !(viewer.religion in faith_god_faiths(god)))
		return ""
	return "<br><i>[src] is the Champion of [divine_label_for(god)].</i>"

// divine_voice_deliver (divine_voice.dm): remembers the god's latest words.
/proc/divine_voice_remember(god, msg)
	if (!islist(divine_voice_last))
		divine_voice_last = list()
	divine_voice_last[divine_book_key(god)] = list("msg" = msg, "at" = world.time, "echoed" = list())

// divine_refresh_verbs (covenant.dm): only the Champion sees Echo your god.
/mob/living/human/proc/divine_champion_refresh_verbs()
	var/champion = magic_access_applies() && divine_champion_god()
	if (champion)
		verbs |= /mob/living/human/proc/divine_champion_echo
	else
		verbs -= /mob/living/human/proc/divine_champion_echo
	var/list/rising = champion ? divine_rising_of(champion) : null
	if (rising && !rising["god"] && rising["account"] == magic_key())
		verbs |= /mob/living/human/proc/divine_rising_answer_verb // admin/verbs/divine_rising.dm
	else
		verbs -= /mob/living/human/proc/divine_rising_answer_verb
	divine_challenge_refresh_verbs(champion) // divine_holy_war.dm

/mob/living/human/proc/divine_champion_echo()
	set name = "Echo your god"
	set category = "IC"
	set desc = "As Champion, proclaim your god's latest words to everyone in this land."
	var/god = divine_champion_god()
	if (!god)
		to_chat(src, SPAN_WARNING("You carry no god's words."))
		return
	divine_champion_proclaim(god)

/mob/living/human/proc/divine_champion_proclaim(god)
	if (stat != CONSCIOUS || !islist(divine_voice_last))
		return FALSE
	var/list/last = divine_voice_last[god]
	if (!islist(last) || world.time - last["at"] > DIVINE_TRIAL_ECHO_FRESH || ("champion" in last["echoed"]))
		to_chat(src, SPAN_NOTICE("Your god has given you no new words to carry."))
		return FALSE
	last["echoed"] += "champion"
	var/label = divine_label_for(god)
	var/colour = pantheon_colour_hex(god)
	for (var/mob/living/human/M in human_mob_list)
		if (!QDELETED(M) && M.client && M.stat != DEAD)
			to_chat(M, "<span style='color:[colour]'><b>[real_name]</b>, Champion of [label], proclaims: <i>[last["msg"]]</i></span>")
	log_game("[key_name(src)] echoed the words of [god] as its Champion.")
	divine_log_add(god, null, "Champion echoed", magic_key(), 0, last["msg"])
	return TRUE

#undef DIVINE_TRIAL_DAY
#undef DIVINE_TRIAL_STORY_MAX
#undef DIVINE_TRIAL_ECHO_FRESH
