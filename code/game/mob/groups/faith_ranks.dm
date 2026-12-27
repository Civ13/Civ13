// Ranks, leaving and excommunication in a faith (faith_registry.dm).
//
// One ladder in every faith: head, clergy, novice, member. The faith's
// tradition (Priests, Shamans, Monks, Clerics, Cultists) only names the ranks
// and picks the tradition perk. A rank lives on the character and travels
// with it; the registry keeps the head, a named successor, the roster of
// novices and clergy, rank titles, excommunication steps by account, the
// faith's record and interdicts, so every land knows them.
//
// Anyone can leave at any time. Every step here is religious and social only:
// it never touches the character's body, freedom or property, so no step can
// remove a player from the game.

#define FAITH_TITLE_MAX 32
#define FAITH_REASON_MAX 120
#define FAITH_LOG_MAX 60
#define FAITH_DAY (24 * 36000) // realtime deciseconds in a day
#define FAITH_HEAD_DEAD_DAYS 7
#define FAITH_HEAD_INACTIVE_DAYS 14
#define FAITH_REPEAT_DAYS 7
#define FAITH_CLERGY_PHILOSOPHY 1.5

/mob/living/human/var/faith_rank = null // saved: "member", "novice", "clergy" or "head"; null reads from the old flags

/proc/faith_ranks()
	return list("head", "clergy", "novice", "member")

/proc/faith_steps()
	return list("admonition", "minor", "major", "anathema")

// How long a step lasts in days; 0 lasts until it is lifted.
/proc/faith_step_days(step)
	switch (step)
		if ("admonition")
			return 14
		if ("minor")
			return 7
		if ("major")
			return 30
	return 0

/proc/faith_step_name(step)
	switch (step)
		if ("admonition")
			return "admonition"
		if ("minor")
			return "minor excommunication"
		if ("major")
			return "major excommunication"
		if ("anathema")
			return "anathema"
	return "nothing"

// ---------- the registry fields ----------

/proc/faith_text_ok(value, max_length)
	return istext(value) && length(value) && length(value) <= max_length

// Called by faith_clean(): copies the rank fields that are well formed.
/proc/faith_clean_ranks(list/F, list/clean)
	var/list/titles = F["titles"]
	if (islist(titles))
		var/list/T = list()
		for (var/rank in faith_ranks())
			if (istext(titles[rank]) && length(titles[rank]) && length(titles[rank]) <= FAITH_TITLE_MAX)
				T[rank] = titles[rank]
		if (T.len)
			clean["titles"] = T
	if (account_file_account_valid(F["successor"]))
		clean["successor"] = F["successor"]
		if (faith_text_ok(F["successor_name"], 64))
			clean["successor_name"] = F["successor_name"]
	for (var/key in list("head_died", "head_seen_at", "vacant_at"))
		if (isnum(F[key]) && F[key] > 0)
			clean[key] = F[key]
	var/list/ranks = F["ranks"]
	if (islist(ranks))
		var/list/R = list()
		for (var/account in ranks)
			var/list/row = ranks[account]
			if (account_file_account_valid(account) && islist(row) && (row["rank"] in list("clergy", "novice")) && faith_text_ok(row["name"], 64))
				R[account] = list("rank" = row["rank"], "name" = row["name"])
		if (R.len)
			clean["ranks"] = R
	var/list/votes = F["votes"]
	if (islist(votes))
		var/list/V = list()
		for (var/voter in votes)
			var/list/vote = votes[voter]
			if (account_file_account_valid(voter) && islist(vote) && account_file_account_valid(vote["for"]) && faith_text_ok(vote["name"], 64))
				V[voter] = list("for" = vote["for"], "name" = vote["name"])
		if (V.len)
			clean["votes"] = V
	var/list/steps = F["steps"]
	if (islist(steps))
		var/list/S = list()
		for (var/account in steps)
			var/list/step = steps[account]
			if (!account_file_account_valid(account) || !islist(step) || !(step["step"] in faith_steps()))
				continue
			var/list/row = list("step" = step["step"], "at" = isnum(step["at"]) ? step["at"] : world.realtime)
			row["until"] = isnum(step["until"]) ? step["until"] : 0
			for (var/field in list("reason", "by", "name"))
				if (faith_text_ok(step[field], field == "reason" ? FAITH_REASON_MAX : 64))
					row[field] = step[field]
			if (step["appealed"] == 1)
				row["appealed"] = 1
			if (step["asked"] == 1)
				row["asked"] = 1
			S[account] = row
		if (S.len)
			clean["steps"] = S
	var/list/pending = F["pending"]
	if (islist(pending))
		var/list/P = list()
		for (var/account in pending)
			var/list/row = pending[account]
			if (account_file_account_valid(account) && islist(row) && isnum(row["at"]) && islist(row["by"]))
				var/list/by = list()
				for (var/voter in row["by"])
					if (account_file_account_valid(voter))
						by |= voter
				if (by.len)
					P[account] = list("at" = row["at"], "by" = by, "reason" = faith_text_ok(row["reason"], FAITH_REASON_MAX) ? row["reason"] : "")
		if (P.len)
			clean["pending"] = P
	var/list/guard = F["guard"]
	if (islist(guard))
		var/list/G = list()
		for (var/key in guard)
			if (istext(key) && length(key) <= 160 && isnum(guard[key]) && world.realtime - guard[key] < FAITH_REPEAT_DAYS * FAITH_DAY)
				G[key] = guard[key]
		if (G.len)
			clean["guard"] = G
	var/list/interdicts = F["interdicts"]
	if (islist(interdicts))
		var/list/I = list()
		for (var/place in interdicts)
			if (istext(place) && length(place) <= 160 && isnum(interdicts[place]) && interdicts[place] > world.realtime)
				I[place] = interdicts[place]
		if (I.len)
			clean["interdicts"] = I
	var/list/record = F["log"]
	if (islist(record))
		var/list/L = list()
		for (var/list/entry in record)
			if (isnum(entry["at"]) && faith_text_ok(entry["text"], 300))
				L += list(list("at" = entry["at"], "text" = entry["text"]))
		if (L.len > FAITH_LOG_MAX)
			L.Cut(1, L.len - FAITH_LOG_MAX + 1)
		if (L.len)
			clean["log"] = L

// Changes a faith's record in place on the latest copy and saves it.
// change is called as call(change)(F, args...) and returns TRUE to save.
/proc/faith_change(name, change, ...)
	var/list/R = faith_registry(TRUE)
	var/list/F = R[name]
	if (!islist(F))
		F = faith_get(name) // an old row still waiting for a world load
		if (!islist(F))
			return FALSE
		R[name] = F
	var/list/arguments = list(F)
	if (args.len > 2)
		arguments += args.Copy(3)
	if (!call(change)(arglist(arguments)))
		return FALSE
	R[name] = faith_clean(F, name)
	faith_registry_save()
	return TRUE

/proc/faith_log(list/F, text)
	var/list/record = F["log"]
	if (!islist(record))
		record = list()
		F["log"] = record
	record += list(list("at" = world.realtime, "text" = copytext("[text]", 1, 301)))
	if (record.len > FAITH_LOG_MAX)
		record.Cut(1, record.len - FAITH_LOG_MAX + 1)

/proc/faith_log_change(list/F, text)
	faith_log(F, text)
	return TRUE

// ---------- titles and ranks ----------

/proc/faith_default_title(style, rank, gender)
	var/female = gender == FEMALE
	switch (rank)
		if ("head")
			switch (style)
				if ("Shamans")
					return female ? "Elder Shamaness" : "Elder Shaman"
				if ("Monks")
					return female ? "Abbess" : "Abbot"
				if ("Clerics")
					return "Prophet"
				if ("Cultists")
					return "Cult Leader"
			return female ? "High Priestess" : "High Priest"
		if ("clergy")
			switch (style)
				if ("Shamans")
					return female ? "Shamaness" : "Shaman"
				if ("Monks")
					return female ? "Sister" : "Brother"
				if ("Clerics")
					return "Cleric"
				if ("Cultists")
					return "Cultist"
			return female ? "Priestess" : "Priest"
		if ("novice")
			switch (style)
				if ("Shamans", "Cultists")
					return "Initiate"
				if ("Monks")
					return "Novice"
			return "Acolyte"
	return "" // members carry no title unless the head names one

/proc/faith_title(name, rank, gender)
	var/list/F = faith_get(name)
	if (F && islist(F["titles"]) && istext(F["titles"][rank]))
		return F["titles"][rank]
	return faith_default_title(F ? F["style"] : null, rank, gender)

/mob/living/human/proc/faith_rank_now()
	if (!istext(religion) || religion == "none")
		return null
	if (religious_leader)
		return "head"
	if (religious_clergy)
		return "clergy"
	if (faith_rank == "novice")
		return "novice"
	return "member"

/proc/faith_rank_order(rank)
	switch (rank)
		if ("head")
			return 4
		if ("clergy")
			return 3
		if ("novice")
			return 2
		if ("member")
			return 1
	return 0

// Sets the character's rank, title and the old flags that tradition perks read.
/mob/living/human/proc/faith_set_rank(rank)
	if (!istext(religion) || religion == "none")
		return FALSE
	var/style = faith_style(religion)
	if (!style)
		style = religion_style != "none" ? religion_style : "Priests"
	religion_style = style
	faith_rank = rank
	religious_leader = rank == "head"
	religious_clergy = (rank == "head" || rank == "clergy") ? style : FALSE
	religious_title = faith_title(religion, rank, gender)
	if (ckey)
		faith_change(religion, /proc/faith_roster_set, ckey, real_name, rank)
	faith_god_rank_changed(religion, rank) // faith_gods.dm (hidden)
	return TRUE

/proc/faith_roster_set(list/F, account, name, rank)
	var/list/ranks = F["ranks"]
	if (!islist(ranks))
		ranks = list()
		F["ranks"] = ranks
	if (rank == "clergy" || rank == "novice")
		ranks[account] = list("rank" = rank, "name" = name)
	else
		ranks -= account
	return TRUE

// Clears the character's membership. Never anything worse.
/mob/living/human/proc/faith_clear()
	religion = "none"
	religion_type = "none"
	religion_style = "none"
	religious_leader = FALSE
	religious_clergy = FALSE
	religious_title = ""
	faith_rank = null

// Leaves the faith: the head's place passes to the named successor, or the
// clergy choose a new head.
/mob/living/human/proc/faith_leave(why = "left the faith")
	var/name = religion
	if (!istext(name) || name == "none")
		return FALSE
	var/was_head = religious_leader
	faith_god_left(name, why) // faith_gods.dm (hidden)
	faith_clear()
	if (ckey)
		faith_change(name, /proc/faith_left, ckey, real_name, was_head, why)
	return TRUE

/proc/faith_left(list/F, account, name, was_head, why)
	var/list/ranks = F["ranks"]
	if (islist(ranks))
		ranks -= account
	var/list/votes = F["votes"]
	if (islist(votes))
		votes -= account
	faith_log(F, "[name] [why].")
	if (F["successor"] == account)
		F -= "successor"
		F -= "successor_name"
	if (was_head || F["head"] == account)
		faith_head_vacate(F)
	return TRUE

/proc/faith_head_vacate(list/F)
	F -= "head"
	F -= "head_name"
	F -= "head_died"
	if (account_file_account_valid(F["successor"]))
		F["head"] = F["successor"]
		F["head_name"] = F["successor_name"]
		faith_log(F, "[F["successor_name"]] succeeds as head.")
		F -= "successor"
		F -= "successor_name"
		F -= "vacant_at"
		F -= "votes"
		return
	F["vacant_at"] = world.realtime
	faith_log(F, "The head's place is empty; the clergy choose a new head.")

/proc/faith_head_is(list/F, mob/living/human/H)
	return F && H && H.ckey && F["head"] == H.ckey && (!istext(F["head_name"]) || F["head_name"] == H.real_name)

// The head's place is open: nobody holds it, dead for 7 days, or inactive for 14 days.
/proc/faith_head_open(list/F)
	if (!F)
		return FALSE
	if (!account_file_account_valid(F["head"]))
		return TRUE
	if (isnum(F["head_died"]) && world.realtime - F["head_died"] >= FAITH_HEAD_DEAD_DAYS * FAITH_DAY)
		return TRUE
	return isnum(F["head_seen_at"]) && world.realtime - F["head_seen_at"] >= FAITH_HEAD_INACTIVE_DAYS * FAITH_DAY

// ---------- keeping the character in step with the registry ----------

// The step in force on an account, or null. Steps that ran out are ignored.
/proc/faith_step_on(list/F, account)
	if (!F || !account || !islist(F["steps"]))
		return null
	var/list/step = F["steps"][account]
	if (!islist(step))
		return null
	if (step["until"] && step["until"] <= world.realtime)
		return null
	return step

// Whether an account may not join (or be converted into) a faith now.
/proc/faith_barred(name, mob/living/human/H)
	var/list/F = faith_get(name)
	var/list/step = faith_step_on(F, H && H.ckey)
	return step && (step["step"] == "major" || step["step"] == "anathema")

// Whether a member may take part in worship and rites now.
/mob/living/human/proc/faith_may_worship()
	if (!istext(religion) || religion == "none")
		return FALSE
	var/list/step = faith_step_on(faith_get(religion), ckey)
	return !step || step["step"] == "admonition"

// Brings the character in line with the registry: on login, on arrival and
// before the faith menu opens. Returns FALSE when they are no longer a member.
/mob/living/human/proc/faith_sync()
	if (!istext(religion) || religion == "none")
		return FALSE
	var/list/F = faith_get(religion)
	if (!F)
		return TRUE // a faith this land does not know: leave them as they are
	if (faith_head_open(F) && islist(F["votes"]) && length(F["votes"]))
		if (faith_change(religion, /proc/faith_vote_resolve))
			F = faith_get(religion)
	if (faith_barred(religion, src))
		var/list/step = faith_step_on(F, ckey)
		to_chat(src, SPAN_WARNING("You are no longer part of the [religion] faith: [faith_step_name(step["step"])]."))
		faith_god_left(religion, "was cast out") // faith_gods.dm (hidden)
		faith_clear()
		return FALSE
	if (!ckey)
		return TRUE // no account to match against the registry
	var/rank = faith_rank_now()
	if (faith_head_is(F, src))
		if (rank != "head")
			faith_set_rank("head")
			to_chat(src, "<big>You are now the head of the [religion] faith.</big>")
		if (stat != DEAD && (isnum(F["head_died"]) || !isnum(F["head_seen_at"]) || world.realtime - F["head_seen_at"] > FAITH_DAY))
			faith_change(religion, /proc/faith_head_alive)
	else if (rank == "head" && !account_file_account_valid(F["head"]))
		faith_change(religion, /proc/faith_claim_head, ckey, real_name) // an old save's head the registry never knew
	else if (rank == "head")
		faith_set_rank("clergy")
		to_chat(src, SPAN_WARNING("You are no longer the head of the [religion] faith."))
	else
		var/title = faith_title(religion, rank, gender)
		if (religious_title != title)
			religious_title = title
	return TRUE

/proc/faith_claim_head(list/F, account, name)
	F["head"] = account
	F["head_name"] = name
	F -= "vacant_at"
	F -= "votes"
	return TRUE

/proc/faith_head_alive(list/F)
	F -= "head_died"
	F["head_seen_at"] = world.realtime
	return TRUE

/proc/faith_charter_order(list/F, order_name, prior_name, region)
	if (!faith_text_ok(order_name, 48))
		return FALSE
	var/list/orders = islist(F["orders"]) ? F["orders"] : list()
	if (orders.len >= 12 || (order_name in orders))
		return FALSE
	orders[order_name] = list("prior" = copytext("[prior_name]", 1, 65), "region" = copytext("[region]", 1, 48))
	F["orders"] = orders
	faith_log(F, "Chartered the order [order_name] under [prior_name] ([region]).")
	return TRUE

/proc/faith_record_schism(list/F, parent_name)
	F["parent_faith"] = copytext("[parent_name]", 1, 65)
	F["schism_at"] = world.realtime
	faith_log(F, "Separated in schism from [parent_name].")
	return TRUE

// death.dm: the head's death starts the 7 days after which the clergy may
// choose a new head.
/proc/faith_note_death(mob/living/human/H)
	if (!H || !H.religious_leader || !H.ckey || !istext(H.religion) || H.religion == "none")
		return
	var/list/F = faith_get(H.religion)
	if (faith_head_is(F, H))
		faith_change(H.religion, /proc/faith_head_died)

/proc/faith_head_died(list/F)
	F["head_died"] = world.realtime
	return TRUE

// ---------- choosing a new head ----------

/proc/faith_cast_vote(list/F, voter, candidate, candidate_name)
	var/list/votes = F["votes"]
	if (!islist(votes))
		votes = list()
		F["votes"] = votes
	votes[voter] = list("for" = candidate, "name" = candidate_name)
	faith_vote_resolve(F)
	return TRUE

// A candidate wins with 3 votes, or with a clear lead once the place has
// stood open for a day.
/proc/faith_vote_resolve(list/F)
	if (!faith_head_open(F) || !islist(F["votes"]))
		return FALSE
	var/list/count = list()
	var/list/names = list()
	for (var/voter in F["votes"])
		var/list/vote = F["votes"][voter]
		count[vote["for"]] = (count[vote["for"]] || 0) + 1
		names[vote["for"]] = vote["name"]
	var/best = null
	var/best_n = 0
	var/tied = FALSE
	for (var/candidate in count)
		if (count[candidate] > best_n)
			best = candidate
			best_n = count[candidate]
			tied = FALSE
		else if (count[candidate] == best_n)
			tied = TRUE
	var/open_since = isnum(F["vacant_at"]) ? F["vacant_at"] : (isnum(F["head_died"]) ? F["head_died"] + FAITH_HEAD_DEAD_DAYS * FAITH_DAY : world.realtime)
	if (!best || (best_n < 3 && (tied || world.realtime - open_since < FAITH_DAY)))
		return FALSE
	F["head"] = best
	F["head_name"] = names[best]
	F -= "head_died"
	F -= "vacant_at"
	F -= "votes"
	faith_log(F, "The [faith_clergy_count(F) ? "clergy" : "faithful"] choose [names[best]] as head.")
	return TRUE

/proc/faith_rank_count(list/F, rank)
	. = 0
	if (!islist(F) || !islist(F["ranks"]))
		return
	for (var/account in F["ranks"])
		if (F["ranks"][account]["rank"] == rank)
			.++

// Electors cascade when a headless faith has no clergy left: clergy -> novices -> members.
/proc/faith_may_vote(list/F, mob/living/human/H)
	if (!islist(F) || !istype(H) || !H.ckey || !istext(H.religion) || H.religion == "none")
		return FALSE
	if (!faith_head_open(F) || !H.faith_may_worship())
		return FALSE
	var/rank = H.faith_rank_now()
	if (faith_clergy_count(F) > 0)
		return rank == "clergy"
	if (faith_rank_count(F, "novice") > 0)
		return rank == "novice"
	return rank == "member"

// ---------- excommunication ----------

/proc/faith_impose(list/F, account, name, step, reason, by_account, by_name)
	var/list/steps = F["steps"]
	if (!islist(steps))
		steps = list()
		F["steps"] = steps
	var/days = faith_step_days(step)
	steps[account] = list("step" = step, "at" = world.realtime, "until" = days ? world.realtime + days * FAITH_DAY : 0, "reason" = reason, "by" = by_name, "name" = name)
	var/list/guard = F["guard"]
	if (!islist(guard))
		guard = list()
		F["guard"] = guard
	guard["[by_account]|[account]|[step]"] = world.realtime
	if (step != "admonition" && islist(F["ranks"]))
		F["ranks"] -= account
	if (islist(F["pending"]))
		F["pending"] -= account
	faith_log(F, "[by_name] imposed [faith_step_name(step)] on [name]: [reason]")
	if ((step == "major" || step == "anathema") && F["head"] == account)
		faith_head_vacate(F)
	return TRUE

/proc/faith_lift(list/F, account, by_name)
	var/list/step = faith_step_on(F, account)
	if (!step)
		return FALSE
	F["steps"] -= account
	faith_log(F, "[by_name] lifted the [faith_step_name(step["step"])] on [step["name"]].")
	return TRUE

/proc/faith_appeal(list/F, account)
	var/list/step = faith_step_on(F, account)
	if (!step || step["appealed"])
		return FALSE
	step["appealed"] = 1
	faith_log(F, "[step["name"]] appealed the [faith_step_name(step["step"])] to the head.")
	return TRUE

// A second clergy agreeing to major excommunication (or a majority of the
// clergy, against the head). Returns TRUE once enough agree.
/proc/faith_propose(list/F, account, by_account, reason)
	var/list/pending = F["pending"]
	if (!islist(pending))
		pending = list()
		F["pending"] = pending
	var/list/row = pending[account]
	if (!islist(row) || world.realtime - row["at"] > FAITH_DAY)
		row = list("at" = world.realtime, "by" = list(), "reason" = reason)
		pending[account] = row
	var/list/by = row["by"]
	by |= by_account
	return TRUE

/proc/faith_agreed(list/F, account)
	if (!islist(F["pending"]) || !islist(F["pending"][account]))
		return 0
	var/list/row = F["pending"][account]
	return world.realtime - row["at"] > FAITH_DAY ? 0 : length(row["by"])

/proc/faith_clergy_count(list/F)
	. = 0
	if (!islist(F["ranks"]))
		return
	for (var/account in F["ranks"])
		if (F["ranks"][account]["rank"] == "clergy")
			.++

// Agreements major excommunication needs: 2 clergy, or a majority of the
// clergy (at least 2) when it is the head.
/proc/faith_needed(list/F, account)
	if (F["head"] == account)
		return max(2, round(faith_clergy_count(F) / 2) + 1)
	return 2

/proc/faith_interdict_place(turf/T)
	var/area/A = get_area(T)
	var/region = shard_group && shard_group.enabled ? shard_group.region : "here"
	return "[region]:[A ? A.name : "nowhere"]"

/proc/faith_interdicted(name, turf/T)
	var/list/F = faith_get(name)
	if (!F || !islist(F["interdicts"]))
		return FALSE
	var/until = F["interdicts"][faith_interdict_place(T)]
	return isnum(until) && until > world.realtime

/proc/faith_set_interdict(list/F, place, days, by_name)
	var/list/interdicts = F["interdicts"]
	if (!islist(interdicts))
		interdicts = list()
		F["interdicts"] = interdicts
	if (days <= 0)
		if (!(place in interdicts))
			return FALSE
		interdicts -= place
		faith_log(F, "[by_name] lifted the interdict on [place].")
		return TRUE
	interdicts[place] = world.realtime + days * FAITH_DAY
	faith_log(F, "[by_name] laid an interdict on [place] for [days] day\s.")
	return TRUE

/proc/faith_set_title(list/F, rank, title)
	var/list/titles = F["titles"]
	if (!islist(titles))
		titles = list()
		F["titles"] = titles
	if (istext(title) && length(title))
		titles[rank] = title
	else
		titles -= rank // the tradition's own title again
	return TRUE

/proc/faith_set_successor(list/F, account, name)
	if (account)
		F["successor"] = account
		F["successor_name"] = name
		faith_log(F, "The head names [name] as successor.")
	else
		F -= "successor"
		F -= "successor_name"
	return TRUE

// Anathema notices shown on the faith's altars and houses.
/proc/faith_anathema_names(name)
	. = list()
	var/list/F = faith_get(name)
	if (!F || !islist(F["steps"]))
		return
	for (var/account in F["steps"])
		var/list/step = faith_step_on(F, account)
		if (step && step["step"] == "anathema")
			. += step["name"]

#undef FAITH_CLERGY_PHILOSOPHY
#undef FAITH_REPEAT_DAYS
#undef FAITH_HEAD_DEAD_DAYS
#undef FAITH_HEAD_INACTIVE_DAYS
#undef FAITH_DAY
#undef FAITH_LOG_MAX
#undef FAITH_REASON_MAX
#undef FAITH_TITLE_MAX
