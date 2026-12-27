// Burying the dead (clergy rebuild, PR 13). Burying a faction member brings
// back more of what they knew when the account's next character returns
// (death_legacy.dm). The grave marks the account's death legacy record:
// - Plain burial: a fellow faction member fills a grave over the body. The
//   record lasts 3 days instead of 1, and the return loses half as much.
// - Burial with rites: clergy of the dead's faith (or of the burier's, if the
//   dead had none) perform the burial rite at the filled grave. A quarter of
//   the loss, and this return does not count towards doubling.
// - Full funeral: the rite before at least 3 faction members, a mound or a
//   gravestone on the grave, and a feast held nearby within a day. No loss,
//   and no doubling.
// Fairness: the dead belonged to the faction for 3 days, the burier shares no
// account, computer or address with them, each death is marked once (a body
// dug up and buried again does not count twice), and deaths by the
// character's own hand keep nothing to mark. A desecrated body can never be
// buried (body_unburiable()) or revived (body_unrevivable()); a body offered
// at an altar (faith_offering.dm) can't be revived but is buried like any
// other. Round maps are unaffected.
// The record keeps its burial in one "rites" list (valid_death_legacy_record).
// An offered body's memorial is buried the same way (faith_memorial.dm).

#define BURIAL_FACTION_DAYS 3
#define BURIAL_DAY 864000
#define BURIAL_MOURNERS 3
#define BURIAL_MOURNER_RANGE 7
#define BURIAL_FEAST_RANGE 20
#define BURIAL_RITE_TIME 300

/mob/living/human
	var/burial_account = null         // saved: the account whose death legacy this body holds
	var/burial_faction_seen = null    // saved: the faction burial_faction_since counts for
	var/burial_faction_since = 0      // saved: world.realtime this character was first seen in that faction
	var/body_desecrated = FALSE       // saved: never revived or buried again (desecrate_dead.dm)

/obj/structure/religious/grave
	var/list/burial_marked = null     // accounts whose records this grave marked

// One place every revival path asks (resuscitation.dm, human.dm revive(),
// spirit_wait.dm). Staff can still revive.
/mob/living/human/proc/body_unrevivable()
	return body_desecrated || offered_to_god // faith_offering.dm

// Only burial asks this one (burial_refuses()): an offered body still goes into a grave.
/mob/living/human/proc/body_unburiable()
	return body_desecrated

// Called from handle_disease() each life tick beside handle_death_weakness(): a cheap text compare.
/mob/living/human/proc/burial_faction_tick()
	if (burial_faction_seen != civilization)
		burial_faction_seen = civilization
		burial_faction_since = world.realtime
	offering_tick() // faith_offering.dm

/proc/burial_hash(value)
	return istext(value) && length(value) ? copytext(md5("burial:[value]"), 1, 17) : null

// ---- On the death legacy record -----------------------------------------------------------

// death_legacy_note(): what a later burial needs to know about this death.
/proc/burial_note_death(mob/living/human/H, account, list/record)
	H.burial_account = account
	var/list/R = list("faction" = H.civilization || "none", "faith" = istext(H.religion) ? H.religion : "none", "since" = H.burial_faction_since || world.realtime, "level" = 0)
	if (H.client)
		R["c"] = burial_hash(H.client.computer_id)
		R["i"] = burial_hash(H.client.address)
	record["rites"] = R

// How many of the usual record hours this burial gives.
/proc/burial_level(list/record)
	var/list/R = islist(record) ? record["rites"] : null
	return islist(R) && isnum(R["level"]) && !R["desecrated"] ? clamp(R["level"], 0, 3) : 0

/proc/burial_record_hours(list/record, hours)
	return burial_level(record) ? hours * 3 : hours

// The share of the usual death legacy loss a burial level leaves.
/proc/burial_loss_share(level)
	return list(1, 0.5, 0.25, 0)[clamp(level, 0, 3) + 1]

/proc/burial_level_text(level)
	switch (level)
		if (1)
			return "buried"
		if (2)
			return "buried with rites"
		if (3)
			return "given a full funeral"
	return ""

/proc/burial_rites_clean(list/R)
	if (!islist(R))
		return null
	. = list("faction" = recruitment_text(R["faction"], 64) || "none", "faith" = recruitment_text(R["faith"], 64) || "none", "since" = isnum(R["since"]) ? clamp(R["since"], 0, 1e12) : 0, "level" = isnum(R["level"]) ? clamp(round(R["level"]), 0, 3) : 0)
	for (var/field in list("c", "i"))
		if (istext(R[field]) && length(R[field]) <= 32)
			.[field] = R[field]
	if (istext(R["grave"]) && length(R["grave"]) <= 32)
		.["grave"] = R["grave"]
	if (isnum(R["at"]))
		.["at"] = clamp(R["at"], 0, 1e12)
	if (isnum(R["mourners"]))
		.["mourners"] = clamp(round(R["mourners"]), 0, 100)
	if (istext(R["burier_faith"]) && length(R["burier_faith"]) <= 64)
		.["burier_faith"] = R["burier_faith"]
	if (R["desecrated"])
		.["desecrated"] = 1

/proc/burial_tell(account, text)
	if (!istext(account))
		return
	for (var/client/C in clients)
		if (C.owner_key() == account)
			to_chat(C, SPAN_NOTICE(text))

// ---- The grave -------------------------------------------------------------------------------

// The dead humans a grave holds, directly or in a coffin.
/obj/structure/religious/grave/proc/burial_bodies()
	. = list()
	for (var/mob/living/human/H in src)
		if (H.stat == DEAD)
			. += H
	for (var/obj/structure/closet/coffin/C in src)
		for (var/mob/living/human/H in C)
			if (H.stat == DEAD)
				. += H

// Before a grave is filled: the earth will not take a desecrated body.
/obj/structure/religious/grave/proc/burial_refuses()
	for (var/mob/living/human/H in storey_contents(loc, src))
		if (H.body_unburiable())
			return TRUE
	for (var/obj/structure/closet/coffin/C in storey_contents(loc, src))
		for (var/mob/living/human/H in C)
			if (H.body_unburiable())
				return TRUE
	return FALSE

// Why this burier's grave cannot mark this record, or null.
/proc/burial_refusal(mob/living/human/user, account, list/R)
	if (!istype(user) || !islist(R) || R["desecrated"])
		return "nothing"
	if (R["level"])
		return "already buried"
	if (!real_life_parity_world())
		if (R["faction"] == "none" || user.civilization != R["faction"])
			return "not of the faction"
		if (world.realtime - R["since"] < BURIAL_FACTION_DAYS * BURIAL_DAY)
			return "new to the faction"
	var/mine = user.client ? user.client.owner_key() : user.ckey
	if (!mine || owner_key_account(mine) == owner_key_account(account))
		return "same account"
	if (user.client && ((R["c"] && R["c"] == burial_hash(user.client.computer_id)) || (R["i"] && R["i"] == burial_hash(user.client.address))))
		return "same computer"
	return null

// Called from the grave's shovel work once it is filled (religious.dm).
/obj/structure/religious/grave/proc/burial_mark(mob/living/human/user)
	if (!death_legacy_enabled() || !istype(user))
		return 0
	. = 0
	for (var/mob/living/human/H in burial_bodies())
		var/account = H.burial_account
		var/list/record = death_legacy_record(account)
		var/list/R = record ? record["rites"] : null
		if (H.body_unrevivable() || burial_refusal(user, account, R))
			continue
		R["level"] = 1
		R["grave"] = "[x],[y],[z]"
		R["at"] = world.realtime
		R["burier_faith"] = istext(user.religion) ? user.religion : "none"
		if (!islist(burial_marked))
			burial_marked = list()
		burial_marked |= account
		.++
		to_chat(user, SPAN_NOTICE("You lay [H.real_name] to rest among their own."))
		burial_tell(account, "[H.real_name] has been buried by their faction. What they knew is kept for three days.")
		log_game("[key_name(user)] buried [H.real_name] ([account]) at ([x],[y],[z]).")
	. += memorial_mark(user) // faith_memorial.dm: an offered body's memorial

// The burial rite: clergy at a filled grave this burial marked.
/obj/structure/religious/grave/proc/burial_rite_records(mob/living/human/user)
	. = list()
	if (open || !islist(burial_marked) || !istype(user) || !(user.faith_rank_now() in list("clergy", "head")) || !user.faith_may_worship())
		return
	for (var/account in burial_marked)
		var/list/record = death_legacy_record(account)
		var/list/R = record ? record["rites"] : null
		if (!islist(R) || R["level"] != 1 || R["grave"] != "[x],[y],[z]")
			continue
		var/faith = R["faith"] != "none" ? R["faith"] : R["burier_faith"]
		if (faith && faith != "none" && faith == user.religion)
			. += account

/obj/structure/religious/grave/attack_hand(mob/living/human/user)
	if (!istype(user) || (!length(burial_rite_records(user)) && !length(memorial_rite_bodies(user)))) // faith_memorial.dm
		return ..()
	if (WWinput(user, "Perform the burial rite of [user.religion] over this grave?", "Burial rite", "No", list("Yes", "No")) != "Yes")
		return
	user.visible_message(SPAN_NOTICE("[user] begins the burial rite over \the [src]."), SPAN_NOTICE("You begin the burial rite."))
	if (!do_after(user, BURIAL_RITE_TIME, src))
		return
	burial_rite(user)

/obj/structure/religious/grave/proc/burial_rite(mob/living/human/user)
	. = 0
	for (var/account in burial_rite_records(user))
		var/list/record = death_legacy_record(account)
		var/list/R = record["rites"]
		var/mourners = 0
		var/list/seen_cid = list()
		var/list/seen_ip = list()
		for (var/mob/living/human/M in range(BURIAL_MOURNER_RANGE, src))
			if (M.stat != CONSCIOUS || M.civilization != R["faction"] || !M.client)
				continue
			if (user.religion_style == "Priests" && (M.faith_rank_now() in list("clergy", "head")))
				continue
			if (M.client.computer_id && (M.client.computer_id in seen_cid))
				continue
			if (M.client.address && (M.client.address in seen_ip))
				continue
			if (M.client.computer_id)
				seen_cid += M.client.computer_id
			if (M.client.address)
				seen_ip += M.client.address
			mourners++
		R["level"] = 2
		R["mourners"] = mourners
		R["burier_style"] = user.religion_style
		.++
		burial_tell(account, "Your last character was buried with the rites of [user.religion].")
		log_game("[key_name(user)] performed the burial rite for [account] at ([x],[y],[z]) before [mourners] mourner\s.")
	. += memorial_rite(user) // faith_memorial.dm
	if (.)
		visible_message(SPAN_NOTICE("[user] completes the burial rite over \the [src]."))
		divine_trial_note(user, "burial", ., src) // divine_trials.dm
		SEND_SIGNAL(divine_signal_bus_get(), COMSIG_BURIAL_RITE_DONE, user, src, .)

/obj/structure/religious/grave/proc/burial_marked_over()
	if (mound_raised)
		return TRUE
	for (var/obj/structure/religious/gravestone/S in range(1, src))
		return TRUE
	return FALSE

// Called when a feast is held (stone_age_rites.dm): it completes funerals nearby.
/proc/burial_feast(obj/structure/feast_mat/mat)
	if (!death_legacy_enabled() || !mat)
		return 0
	. = 0
	var/turf/here = get_turf(mat)
	for (var/account in death_legacies)
		var/list/record = death_legacy_record(account)
		var/list/R = record ? record["rites"] : null
		if (!islist(R) || R["level"] != 2 || !isnum(R["at"]) || world.realtime - R["at"] > BURIAL_DAY || !istext(R["grave"]))
			continue
		var/need_mourners = R["burier_style"] == "Priests" ? 2 : BURIAL_MOURNERS
		if (R["mourners"] < need_mourners)
			continue
		var/list/at = splittext(R["grave"], ",")
		if (at.len != 3)
			continue
		var/turf/T = locate(text2num(at[1]), text2num(at[2]), text2num(at[3]))
		if (!T || !here || T.z != here.z || get_dist(T, here) > BURIAL_FEAST_RANGE)
			continue
		var/obj/structure/religious/grave/G = locate() in T // any storey: graves are only dug in the ground
		if (!G || G.open || !G.burial_marked_over())
			continue
		R["level"] = 3
		.++
		burial_tell(account, "Your last character has been given a full funeral.")
		log_game("A feast at ([here.x],[here.y],[here.z]) completed the funeral of [account].")
	. += memorial_feast(here) // faith_memorial.dm

#undef BURIAL_FACTION_DAYS
#undef BURIAL_DAY
#undef BURIAL_MOURNERS
#undef BURIAL_MOURNER_RANGE
#undef BURIAL_FEAST_RANGE
#undef BURIAL_RITE_TIME
