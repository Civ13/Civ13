// What makes one survivor of an Outbreak world different from the next: the
// work they did before, their traits, the skills this mode adds, how they are
// holding up (condition.dm) and what they have read (skill_books.dm). It hangs
// on the human and is written down with them (survivors.dm).

/mob/living/human
	/// This person's side of an Outbreak world, or null on every other map.
	var/tmp/datum/outbreak_survivor/survivor = null

/datum/outbreak_survivor
	should_save = FALSE
	/// Name in outbreak_occupations().
	var/occupation = "Out of work"
	/// Names in outbreak_traits() -> TRUE.
	var/list/traits = list()
	/// Skill of this mode -> how good they are, on the scale of the game's own skills: 100 is untrained, 250 the best.
	var/list/skills = list()
	/// How fast skills grow for what they did before, skill -> level they started with.
	var/list/head_start = list()
	/// Book key -> share read, 1 when done.
	var/list/books = list()
	/// Television lessons and tapes seen.
	var/list/watched = list()
	/// How many of the dead they have put down.
	var/kills = 0
	/// 0 to 100 each: how bad it is.
	var/panic = 0
	var/stress = 0
	var/boredom = 0
	var/tired = 0
	var/sore = 0
	/// How wet and cold they have been lately, 0 to 100. At 100 they catch a cold.
	var/chill = 0
	/// ground_minute() of the last cigarette, for smokers.
	var/smoked_at = 0
	/// What they carry against what they can carry; over 1 is a heavy load.
	var/tmp/load = 0
	/// How much slower all of it makes them.
	var/tmp/drag = 0
	var/tmp/next_load = 0
	var/tmp/next_trait = 0
	var/tmp/next_warning = 0
	/// How many of the dead they see now.
	var/tmp/seen_dead = 0
	/// world.time they last walked.
	var/tmp/walked_at = 0
	var/tmp/turf/stood_on = null
	/// Whether this sleep has had its dream.
	var/tmp/dreamt = FALSE

/// Returns TRUE when they have trait name.
/datum/outbreak_survivor/proc/has(name)
	return !!traits[name]

/// Returns this survivor as a list, for the person's record.
/datum/outbreak_survivor/proc/record()
	return list(
		"occupation" = occupation,
		"traits" = traits.Copy(),
		"skills" = skills.Copy(),
		"start" = head_start.Copy(),
		"books" = books.Copy(),
		"watched" = watched.Copy(),
		"kills" = kills,
		"panic" = round(panic), "stress" = round(stress, 0.1), "boredom" = round(boredom, 0.1),
		"tired" = round(tired, 0.1), "sore" = round(sore, 0.1), "chill" = round(chill, 0.1),
		"smoked" = smoked_at)

/// Takes what record() wrote. Whatever is missing or unknown stays as it is.
/datum/outbreak_survivor/proc/read(list/record)
	if (!islist(record))
		return
	if (record["occupation"] in outbreak_occupations())
		occupation = record["occupation"]
	for (var/name in record["traits"])
		if (name in outbreak_traits())
			traits[name] = TRUE
	for (var/skill in record["skills"])
		if (skill in outbreak_skills())
			skills[skill] = clamp(record["skills"][skill], 100, 250)
	if (islist(record["start"]))
		head_start = record["start"]
	if (islist(record["books"]))
		books = record["books"]
	if (islist(record["watched"]))
		watched = record["watched"]
	kills = record["kills"] || 0
	for (var/name in list("panic", "stress", "boredom", "tired", "sore", "chill"))
		vars[name] = clamp(record[name] || 0, 0, 100)
	smoked_at = record["smoked"] || 0

// ---------------------------------------------------------------- skills

/// Returns every skill a survivor's sheet shows: id -> list(name, group, TRUE when the skill is this mode's own).
/proc/outbreak_skills()
	var/static/list/skills = list(
		"strength" = list("Strength", "Body"),
		"stamina" = list("Fitness", "Body"),
		"dexterity" = list("Dexterity", "Body"),
		"swimming" = list("Swimming", "Body"),
		"sneaking" = list("Quiet movement", "Body", TRUE),
		"swords" = list("Hand weapons", "Fighting"),
		"unarmed" = list("Bare hands", "Fighting"),
		"throwing" = list("Throwing", "Fighting"),
		"upkeep" = list("Weapon care", "Fighting", TRUE),
		"pistol" = list("Pistols", "Shooting"),
		"rifle" = list("Rifles", "Shooting"),
		"machinegun" = list("Automatic guns", "Shooting"),
		"bows" = list("Bows", "Shooting"),
		"crafting" = list("Making things", "Trades"),
		"carpentry" = list("Carpentry", "Trades", TRUE),
		"mechanics" = list("Mechanics", "Trades", TRUE),
		"electrical" = list("Electrical work", "Trades", TRUE),
		"tailoring" = list("Tailoring", "Trades", TRUE),
		"medical" = list("First aid", "Survival"),
		"farming" = list("Farming", "Survival"),
		"hunting" = list("Hunting and tracking", "Survival"))
	return skills

/// Points of a skill for one level: ten levels between 100 and 250.
#define OUTBREAK_LEVEL 15

/// Returns the level, 0 to 10, of this person in skill. 0 without a survivor.
/mob/living/human/proc/outbreak_level(skill)
	if (!survivor)
		return 0
	var/list/entry = outbreak_skills()[skill]
	if (!entry)
		return 0
	var/value
	if (length(entry) >= 3)
		value = survivor.skills[skill] || 100
	else
		var/list/pair = stats[skill]
		value = islist(pair) ? pair[1] : 100
	return clamp(round((value - 100) / OUTBREAK_LEVEL + 0.01), 0, 10)

/// Raises skill by levels, or lowers it.
/mob/living/human/proc/outbreak_raise(skill, levels)
	var/list/entry = outbreak_skills()[skill]
	if (!entry || !survivor)
		return
	if (length(entry) >= 3)
		survivor.skills[skill] = clamp((survivor.skills[skill] || 100) + levels * OUTBREAK_LEVEL, 100, 250)
	else if (islist(stats[skill]))
		var/value = clamp(stats[skill][1] + levels * OUTBREAK_LEVEL, 40, 250)
		stats[skill] = list(value, value)

/// Lets this person get better at one of this mode's own skills by doing it. amount 1 is a small job.
/mob/living/human/proc/outbreak_practise(skill, amount = 1)
	if (!survivor || stat == DEAD)
		return
	var/before = outbreak_level(skill)
	var/value = survivor.skills[skill] || 100
	// The better they are, the less a small job teaches.
	value += amount * 0.5 * outbreak_learning(skill) * (1 - 0.7 * (value - 100) / 150)
	survivor.skills[skill] = min(value, 250)
	if (outbreak_level(skill) > before)
		to_chat(src, SPAN_NOTICE("You are getting better at this: [lowertext(outbreak_skills()[skill][1])] [outbreak_level(skill)]."))

/// Returns how fast this person learns skill: what they did before, books, traits. 1 without a survivor.
/mob/living/human/proc/outbreak_learning(skill)
	if (!survivor)
		return 1
	var/list/entry = outbreak_skills()[skill]
	if (!entry)
		return 1
	. = 1 + 0.25 * min(3, survivor.head_start[skill])
	. *= outbreak_book_help(skill)
	if (survivor.has("Crafty") && entry[2] == "Trades")
		. *= 1.3
	if (survivor.has("Gentle") && (entry[2] in list("Fighting", "Shooting")))
		. *= 0.75

/// Returns what panic, tiredness and sore muscles leave of a skill of the game: 1 is all of it.
/mob/living/human/proc/outbreak_skill_share(statname)
	if (!survivor)
		return 1
	. = 1 - 0.3 * max(0, survivor.tired - 50) / 50
	switch (statname)
		if ("rifle", "pistol", "machinegun", "bows")
			. *= 1 - 0.5 * survivor.panic / 100
			. *= outbreak_aim_share()
		if ("strength")
			. *= 1 - 0.35 * survivor.sore / 100
			if (survivor.has("Thin"))
				. *= 0.85
		if ("dexterity", "swords", "crafting", "medical")
			. *= 1 - 0.25 * survivor.panic / 100

/// Returns what the weather and what they wear on their face leave of someone's aim.
/mob/living/human/proc/outbreak_aim_share()
	. = 1
	if (wear_mask && (wear_mask.body_parts_covered & EYES))
		. *= 0.85
	else if (head && (head.body_parts_covered & EYES))
		. *= 0.9
	var/turf/T = get_turf(src)
	var/area/A = T?.loc
	if (A && A.location == AREA_OUTSIDE && A.weather == WEATHER_WET)
		. *= 0.88

/// Returns the wear of an item in the hands of a survivor, who takes care of it.
/obj/item/proc/outbreak_wear(amount)
	var/mob/living/human/H = loc
	if (amount <= 0 || !istype(H) || !H.survivor || (H.l_hand != src && H.r_hand != src))
		return amount
	H.outbreak_practise("upkeep", 0.3)
	return amount * (1 - 0.06 * H.outbreak_level("upkeep"))

/// Returns TRUE when the host lets nobody hurt others and M is another survivor.
/proc/outbreak_truce(mob/living/human/by, mob/living/human/M)
	if (by == M || !istype(by) || !istype(M) || !by.survivor || !M.survivor || outbreak().settings.fighting != "no" || outbreak().at_war(by, M))
		return FALSE
	to_chat(by, SPAN_WARNING("People do not hurt each other in this county."))
	return TRUE

// ---------------------------------------------------------------- traits that come and go

/// Lets how they live change who they are. Called now and then.
/mob/living/human/proc/outbreak_change_traits()
	var/datum/outbreak_survivor/S = survivor
	if (S.has("Cowardly") && S.kills >= 60)
		outbreak_lose_trait("Cowardly", "You have seen worse than this now. You are no longer cowardly.")
	if (!S.has("Used to death") && S.kills >= 250)
		S.traits["Used to death"] = TRUE
		to_chat(src, SPAN_NOTICE("The bodies no longer get to you."))
	if (S.has("Fear of blood") && S.kills >= 150)
		outbreak_lose_trait("Fear of blood", "You have got used to blood.")
	if (S.has("Weak") && outbreak_level("strength") >= 1)
		outbreak_lose_trait("Weak", "Hard work has made you stronger. You are no longer weak.")
	if (S.has("Out of shape") && outbreak_level("stamina") >= 1)
		outbreak_lose_trait("Out of shape", "You are no longer out of shape.")
	if (S.has("Clumsy") && outbreak_level("sneaking") >= 4)
		outbreak_lose_trait("Clumsy", "You have learned to watch your feet. You are no longer clumsy.")
	if (S.has("Smoker") && ground_minute() - S.smoked_at > 20 * GROUND_DAY_MINUTES)
		outbreak_lose_trait("Smoker", "You no longer think about cigarettes.")
	if (!S.has("Heavy") && !S.has("Thin"))
		return
	if (S.has("Heavy") && calories < CALORIE_HEALTHY)
		outbreak_lose_trait("Heavy", "You have lost a good deal of weight. You are no longer heavy.")
	if (S.has("Thin") && calories > CALORIE_HEALTHY)
		outbreak_lose_trait("Thin", "You have some flesh on your bones again. You are no longer thin.")

/// Takes trait name away and says so.
/mob/living/human/proc/outbreak_lose_trait(name, text)
	survivor.traits -= name
	to_chat(src, SPAN_NOTICE(text))


#undef OUTBREAK_LEVEL
