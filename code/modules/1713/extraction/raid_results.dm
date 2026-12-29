// Raid experience, skills that grow with use, and the results shown after a raid.
// The profile keeps "xp", a whole number, and "skills", which maps a character
// skill to how much raids have added to it, in tenths. Both survive death.

/// The most a skill can gain from raids, in tenths.
#define EXTRACTION_SKILL_MOST 500
#define EXTRACTION_XP_MOST 1000000

/// Returns the character skills that raids train, each with its name.
/proc/extraction_raid_skills()
	var/static/list/skills = list("pistol" = "Pistols", "rifle" = "Rifles", "machinegun" = "Machine guns", "medical" = "First aid", "strength" = "Strength", "dexterity" = "Dexterity")
	return skills

/// Returns the experience for one kill of each kind of target.
/proc/extraction_kill_xp()
	var/static/list/rewards = list("scavenger" = 20, "contractor" = 40, "raider" = 100, "boss" = 200)
	return rewards

/// Returns the experience needed to reach level: 0, 100, 300, 600, 1000 and so on.
/proc/extraction_level_xp(level)
	return 50 * level * (level - 1)

/// Returns the raid level of profile P.
/proc/extraction_raid_level(list/P)
	return round((1 + sqrt(1 + (P["xp"] || 0) / 12.5)) / 2)

/// Returns TRUE when profile P has no experience or skills recorded, or well formed ones.
/proc/extraction_progress_valid(list/P)
	var/xp = P["xp"]
	if (!isnull(xp) && (!isnum(xp) || xp < 0 || xp > EXTRACTION_XP_MOST || round(xp) != xp)) return FALSE
	var/list/skills = P["skills"]
	if (isnull(skills)) return TRUE
	if (!islist(skills)) return FALSE
	for (var/skill in skills)
		var/gained = skills[skill]
		if (!extraction_raid_skills()[skill] || !isnum(gained) || gained < 0 || gained > EXTRACTION_SKILL_MOST || round(gained) != gained) return FALSE
	return TRUE

/datum/extraction_session
	/// What has happened on the current raid: "started", "kills" by target, the containers "searched" and "skills" as they were at the start.
	var/tmp/list/raid_log
	/// What raid skills and the shooting range have added to this body, by skill.
	var/tmp/list/training

/mob/living/human
	/// The raid level printed on this raider's dog tags, 0 for anyone else.
	var/tmp/extraction_level = 0

/// Gives H the skills their account has earned, and starts the log of this raid.
/obj/map_metadata/extraction_survival/proc/start_raid_log(mob/living/human/H)
	var/datum/extraction_session/S = H.extraction_session
	var/list/P = S.profile
	LAZYINITLIST(S.training)
	S.raid_log = list("started" = world.time, "kills" = list(), "searched" = list(), "skills" = list())
	for (var/skill in extraction_raid_skills())
		var/bonus = (P["skills"]?[skill] || 0) / 10
		if (skill in list("pistol", "rifle", "machinegun")) bonus += extraction_room_level(P, "range") * 10
		var/list/stat = H.stats[skill]
		stat[1] += bonus - S.training[skill]
		stat[2] += bonus - S.training[skill]
		S.training[skill] = bonus
		S.raid_log["skills"][skill] = stat[1]
	H.extraction_level = extraction_raid_level(P)

/// Counts the container called id as searched on this raid.
/datum/extraction_session/proc/log_search(id)
	if (raid_log) raid_log["searched"]["[id]"] = TRUE

/// Counts a kill of target on this raid. Killing your own side earns nothing.
/datum/extraction_session/proc/log_kill(target, target_faction)
	if (raid_log && extraction_kill_standing(profile["raid_faction"], target, target_faction) >= 0) raid_log["kills"][target]++

/// Returns how many things found on this raid H carries and what they are worth, as "count" and "value".
/obj/map_metadata/extraction_survival/proc/raid_finds(mob/living/human/H)
	. = list("count" = 0, "value" = 0)
	var/list/pending = player_roots(H)
	var/position = 1
	while (position <= pending.len && position <= EXTRACTION_EQUIPMENT_NODES)
		var/obj/item/I = pending[position++]
		for (var/obj/item/child in I.contents) pending += child
		if (!I.extraction_found_in_raid) continue
		.["count"]++
		var/list/worth = extraction_goods_values()["[I.type]"]
		if (!worth) continue
		var/obj/item/stack/stack = I
		.["value"] += worth["value"] * (istype(stack) ? stack.amount : 1)

/// Adds what session S's raid earned to the account and shows the results. outcome says how it ended.
/obj/map_metadata/extraction_survival/proc/end_raid(datum/extraction_session/S, alive, outcome)
	var/list/log = S?.raid_log
	var/mob/living/human/H = S?.body
	if (!log || !H || !S.active() || S.profile["state"] != "home") return FALSE
	S.raid_log = null
	var/minutes = round((world.time - log["started"]) / 600)
	var/list/earned = list()
	for (var/target in log["kills"]) earned["[target == "boss" ? "Contractor leader" : capitalize(target)] killed, [log["kills"][target]]"] = log["kills"][target] * extraction_kill_xp()[target]
	var/searched = length(log["searched"])
	if (searched) earned["Containers searched, [searched]"] = min(searched, 20) * 5
	var/list/finds = alive ? raid_finds(H) : null
	if (alive)
		// Walking straight out again teaches nothing.
		if (minutes >= 5) earned["Came back alive after [minutes] minutes"] = 100 + min(minutes, 30) * 2
		if (finds["count"]) earned["Things found and brought home, [finds["count"]]"] = min(100, round(finds["value"] / 10))
	var/total = 0
	for (var/line in earned) total += earned[line]
	if (!alive) total = round(total / 2)
	var/before = extraction_raid_level(S.profile)
	var/list/candidate = S.copy_profile()
	candidate["xp"] = min(EXTRACTION_XP_MOST, (candidate["xp"] || 0) + total)
	var/list/learned = list()
	var/list/skills = islist(candidate["skills"]) ? candidate["skills"] : list()
	for (var/skill in extraction_raid_skills())
		var/gained = H.stats[skill][1] - log["skills"][skill]
		var/tenths = min(EXTRACTION_SKILL_MOST - (skills[skill] || 0), round(gained * 10))
		if (tenths <= 0) continue
		skills[skill] += tenths
		S.training[skill] += gained
		learned += "[extraction_raid_skills()[skill]] +[tenths / 10]"
	if (skills.len) candidate["skills"] = skills
	if ((total || learned.len) && !S.commit(candidate)) return FALSE
	var/list/lines = list("<h3>[outcome]</h3>[title], [minutes] minute\s.")
	for (var/line in earned) lines += "[line]: [earned[line]] XP"
	if (!alive && total) lines += "You keep half of it after a death."
	lines += "<b>Total: [total] XP</b>"
	if (learned.len) lines += "Skills: [jointext(learned, ", ")]"
	var/now = extraction_raid_level(S.profile)
	if (now > before) lines += "<b>You reached raid level [now].</b>"
	lines += extraction_progress_text(S.profile)
	show_raid_results(S, jointext(lines, "<br>"))
	present_post_raid_summary(S, alive, outcome, total, earned, learned, !!S.profile["scav_run"])
	return TRUE

/// Shows text to the player of session S, also when they are a ghost by now.
/obj/map_metadata/extraction_survival/proc/show_raid_results(datum/extraction_session/S, text)
	for (var/client/C in clients)
		if (C.ckey != S.owner || !C.mob) continue
		var/datum/browser/popup = new(C.mob, "extraction_results", "Raid results", 420, 420)
		popup.set_content(text)
		popup.open()

/// Returns text with the raid level of profile P and how far the next one is.
/proc/extraction_progress_text(list/P)
	var/level = extraction_raid_level(P)
	return "Raid level [level], [P["xp"] || 0] of [extraction_level_xp(level + 1)] XP for the next."

/// Shows H their raid level and what raids have taught them.
/obj/map_metadata/extraction_survival/proc/show_raid_record(mob/living/human/H)
	var/list/P = H.extraction_session.profile
	var/list/lines = list("<h3>Raid record</h3>[extraction_progress_text(P)]", "Raids started: [P["raid_sequence"]]", "<b>Skills learned on raids</b>")
	for (var/skill in extraction_raid_skills()) lines += "[extraction_raid_skills()[skill]]: +[(P["skills"]?[skill] || 0) / 10] of [EXTRACTION_SKILL_MOST / 10]"
	lines += "Skills grow as you use them on a raid, and you keep them when you die."
	show_raid_results(H.extraction_session, jointext(lines, "<br>"))

#undef EXTRACTION_SKILL_MOST
#undef EXTRACTION_XP_MOST
