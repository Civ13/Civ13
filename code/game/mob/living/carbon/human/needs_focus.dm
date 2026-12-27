// Needs and focus (docs/needs-focus.md), after Dwarf Fortress's personality
// needs and Pocket Stronghold 13's port of them.
//
// Mood (human_needs.dm) is how a character feels right now, lifted by treats
// and settled by living conditions. Focus is a second, independent axis: a
// character has a small set of needs, each weighted 1, 2, 5 or 10 by their
// traits. A satisfied need sits at NEED_VALUE_MAX (400); neglected needs fall
// towards NEED_DISTRACTED_THRESHOLD, faster the heavier they are weighed, and
// are refreshed by doing what the need asks for.
//
// Focus is the ratio of met need value over unmet need value, 100% being
// neutral. Focus tops out at 140%, so a focused character works at up to 20%
// better effective skill and a distracted one at up to 50% worse, on every
// stat lookup, so focus changes what they make and how well they fight. Focus is independent of mood: a
// happy character can be unfocused and a miserable one focused. Low focus
// also weighs on the resting level of mood, as one more living condition.
//
// Needs run where the map has hunger and thirst (mood_needs_mode), and never
// for droids or animalistic forms: werewolf, gorilla and the rest reuse the
// human type (human_life.dm).

/// A kind of need: its id, its weight, what it reads as, and the ways it is met.
/datum/personality_need
	var/id
	var/weight = NEED_WEIGHT_1
	/// The trait whose presence sets a different weight, if any.
	var/trait = null
	var/trait_weight = NEED_WEIGHT_1
	/// Traits that raise this need's weight to NEED_WEIGHT_10.
	var/list/heavy_traits = null
	/// Traits that lower this need's weight to NEED_WEIGHT_1.
	var/list/light_traits = null
	/// What the character goes without, for the warning when the need falls unmet.
	var/title = "need"
	/// What a satisfied need reads as, in the status lines.
	var/met_word = "unfettered"
	/// The ways this need is met, for the warning when it falls unmet.
	var/met_how = ""

/// Every need a character can have, by id.
/proc/personality_needs()
	var/static/list/datum/personality_need/needs
	if(isnull(needs))
		needs = list()
		// id, weight, trait, weight with that trait, heavy traits, light traits, title, met word, how it is met
		var/list/specs = list(
			list(NEED_PRAY, NEED_WEIGHT_2, "Devout", NEED_WEIGHT_5, null, null, "reflection or prayer", "reflecting or praying", "Take a quiet moment at an altar or shrine, turn a prayer wheel, attend a service, or pray (IC tab)"),
			list(NEED_SOCIAL, NEED_WEIGHT_2, "Extroverted", NEED_WEIGHT_5, null, list("Introverted"), "company", "spending time with others", "Talk with someone beside you, play cards or football, or share a drink at a table"),
			list(NEED_DRINK, NEED_WEIGHT_2, "Glutton", NEED_WEIGHT_5, null, null, "a drink", "drinking", "Drink alcohol, with company at a table if you can"),
			list(NEED_CRAFT, NEED_WEIGHT_2, "Tinkerer", NEED_WEIGHT_5, null, null, "crafting", "practicing a craft", "Craft something"),
			list(NEED_LEARN, NEED_WEIGHT_2, "Bookworm", NEED_WEIGHT_5, null, null, "learning", "learning something", "Read a written book or improve a skill"),
			list(NEED_MARTIAL, NEED_WEIGHT_2, null, NEED_WEIGHT_2, list("Hardened Fighter"), null, "martial practice", "practicing a martial art", "Train or fight"),
			list(NEED_EAT_WELL, NEED_WEIGHT_2, "Glutton", NEED_WEIGHT_5, null, null, "a good meal", "eating a good meal", "Eat a meal that lifts your mood, at a table if you can"),
			list(NEED_CREATE, NEED_WEIGHT_2, "Tinkerer", NEED_WEIGHT_5, null, null, "creating", "doing something creative", "Make something with your hands"),
			list(NEED_TAKE_IT_EASY, NEED_WEIGHT_2, "Wanderer", NEED_WEIGHT_5, list("ADHD"), null, "rest", "taking it easy", "Lie down and sleep in a bed"))
		for(var/list/spec in specs)
			var/datum/personality_need/N = new
			N.id = spec[1]
			N.weight = spec[2]
			N.trait = spec[3]
			N.trait_weight = spec[4]
			N.heavy_traits = spec[5]
			N.light_traits = spec[6]
			N.title = spec[7]
			N.met_word = spec[8]
			N.met_how = spec[9]
			needs[N.id] = N
	return needs

/// The need definition for id, or null.
/proc/personality_need(id)
	var/list/datum/personality_need/needs = personality_needs()
	return needs[id]

/mob/living/human
	// The need values, id -> 0 to NEED_VALUE_MAX, or null before the first look.
	var/list/needs = null
	// Needed ids already announced as unmet this run; transient.
	var/tmp/list/needs_told = list()
	// Focus as a whole percent, cached while the needs are unchanged.
	var/tmp/needs_focus_cache = null

/mob/living/human/persistence_runtime_var(key)
	return key == "needs_told" || key == "needs_focus_cache" || ..()

/// TRUE when this human is in their own body and the map runs survival needs.
/mob/living/human/proc/needs_active()
	if (droid || werewolf || gorillaman || orc || goblin || ant || lizard || wolfman || crab)
		return FALSE
	return mood_needs_mode()

/// The weight a character's traits give a need: 1, 2, 5 or 10.
/mob/living/human/proc/need_weight(id)
	var/datum/personality_need/N = personality_need(id)
	if(!N)
		return NEED_WEIGHT_1
	for (var/heavy in N.heavy_traits)
		if (find_trait(heavy))
			return NEED_WEIGHT_10
	for (var/light in N.light_traits)
		if (find_trait(light))
			return NEED_WEIGHT_1
	if (N.trait && find_trait(N.trait))
		return N.trait_weight
	return N.weight

/// A character's value for need id, or the starting value when they have none yet.
/mob/living/human/proc/get_need(id)
	var/value = islist(needs) ? needs[id] : null
	if(!isnum(value))
		return NEED_VALUE_MAX
	return value

/// Sets need id, clamped to the floor and NEED_VALUE_MAX.
/mob/living/human/proc/set_need(id, value)
	if(!islist(needs))
		needs = list()
	needs[id] = clamp(value, NEED_DISTRACTED_THRESHOLD, NEED_VALUE_MAX)
	needs_focus_cache = null

/// Satisfies need id: refreshes it to NEED_VALUE_MAX, whatever it was. A need
/// that had fallen well below halfway also gives a first good thought.
/mob/living/human/proc/satisfy_need(id)
	if(stat == DEAD || !needs_active() || !personality_need(id))
		return FALSE
	var/old = get_need(id)
	set_need(id, NEED_VALUE_MAX)
	if(old < NEED_SATISFIED_RELIEF)
		adjust_mood(1, "meeting a need")
	return TRUE

/// How far a need falls per minute: the weight-1 span over its weight, from
/// the top to the floor.
/mob/living/human/proc/need_drain_per_minute(id)
	var/weight = need_weight(id)
	var/span = max(NEED_DRAIN_WEIGHT_1_MINUTES / max(weight, 1), 1)
	return (NEED_VALUE_MAX - NEED_DISTRACTED_THRESHOLD) / span

/// Called every life tick: drifts every need down for living characters. The
/// mob process runs Life() once a second, so each call charges
/// NEED_LIFE_TICK_MINUTES.
/mob/living/human/proc/handle_needs()
	if(stat == DEAD || !needs_active())
		return
	if(!islist(needs))
		needs = list()
		for(var/need_id in personality_needs())
			needs[need_id] = NEED_VALUE_MAX
	for(var/need_id in personality_needs())
		var/value = get_need(need_id)
		if(value <= NEED_DISTRACTED_THRESHOLD)
			continue
		var/before = value
		value = max(NEED_DISTRACTED_THRESHOLD, value - need_drain_per_minute(need_id) * NEED_LIFE_TICK_MINUTES)
		set_need(need_id, value)
		announce_need_shortfall(need_id, before, value)

// A need that has just fallen unmet is announced once, so the chat is not
// filled while it stays unmet. A need that is met again rearms its warning,
// with or without a player in the body; only a player is ever told.
/mob/living/human/proc/announce_need_shortfall(id, before, after)
	if(after >= NEED_UNMET_FROM)
		needs_told -= id
		return
	if(!client || before < NEED_UNMET_FROM || (id in needs_told))
		return
	var/datum/personality_need/N = personality_need(id)
	needs_told += id
	to_chat(src, SPAN_WARNING("You have gone too long without [N.title]. [N.met_how]."))

/// The ratio of met over unmet need value, 100 being neutral. With nothing
/// unmet yet the ratio has no denominator and the character is neutral; once
/// an unmet need exists a small shortfall reads as Very focused (140%).
/mob/living/human/proc/need_focus()
	if(!needs_active())
		return FOCUS_NEUTRAL
	var/met = 0
	var/unmet = 0
	for(var/need_id in personality_needs())
		var/value = get_need(need_id)
		if(value >= 0)
			met += value
		else
			unmet += -value
	if(unmet <= 0)
		return FOCUS_NEUTRAL
	return clamp(round(met / unmet * FOCUS_NEUTRAL), 0, FOCUS_VERY_FOCUSED)

/// DF's word for a focus percentage.
/proc/focus_words(focus)
	switch(focus)
		if(FOCUS_VERY_FOCUSED to INFINITY)
			return "very focused"
		if(FOCUS_QUITE_FOCUSED to FOCUS_VERY_FOCUSED - 1)
			return "quite focused"
		if(FOCUS_FOCUSED to FOCUS_QUITE_FOCUSED - 1)
			return "focused"
		if(FOCUS_NEUTRAL to FOCUS_FOCUSED - 1)
			return "untroubled"
		if(FOCUS_DISTRACTED to FOCUS_NEUTRAL - 1)
			return "distracted"
	return "badly distracted"

/// The multiplier focus gives effective skill: +20% very focused (focus stops
/// at FOCUS_VERY_FOCUSED), down to -50% badly distracted, 1.0 at neutral. 1 for a non-human or off the
/// needs mode. Cached while the needs are unchanged.
/mob/living/human/proc/focus_skill_multiplier()
	if(!needs_active())
		return 1
	if(isnum(needs_focus_cache))
		return needs_focus_cache
	var/focus = need_focus()
	needs_focus_cache = clamp(1 + (focus - FOCUS_NEUTRAL) / FOCUS_NEUTRAL * FOCUS_SKILL_SWING, 1 - FOCUS_SKILL_SWING, 1 + FOCUS_SKILL_SWING)
	return needs_focus_cache

/// The skill multiplier for any living mob: a human's focus, or 1.
/proc/focus_skill_multiplier_for(mob/living/M)
	if(!istype(M, /mob/living/human))
		return 1
	var/mob/living/human/H = M
	return H.focus_skill_multiplier()

// need_value_word thresholds: a need runs from NEED_VALUE_MAX 400 down to the
// floor NEED_DISTRACTED_THRESHOLD -1000.
#define NEED_WORD_LEVEL_HEADED 200
#define NEED_WORD_UNSETTLED 100
#define NEED_WORD_UNFOCUSED -250
#define NEED_WORD_DISTRACTED -600

/// A need's status word, by its value.
/proc/need_value_word(value)
	if(value >= NEED_VALUE_MAX - 100)
		return "Unfettered"
	if(value >= NEED_WORD_LEVEL_HEADED)
		return "Level-headed"
	if(value >= NEED_WORD_UNSETTLED)
		return "Untroubled"
	if(value >= 0)
		return "Not distracted"
	if(value >= NEED_WORD_UNFOCUSED)
		return "Unfocused"
	if(value >= NEED_WORD_DISTRACTED)
		return "Distracted"
	return "Badly distracted"

#undef NEED_WORD_LEVEL_HEADED
#undef NEED_WORD_UNSETTLED
#undef NEED_WORD_UNFOCUSED
#undef NEED_WORD_DISTRACTED

/// A character's needs and focus, as readable lines for print_mood().
/mob/living/human/proc/needs_status_lines()
	var/list/lines = list()
	if(!needs_active())
		return lines
	lines += "<b>Focus:</b> [need_focus()]% ([focus_words(need_focus())])"
	for(var/need_id in personality_needs())
		var/datum/personality_need/N = personality_need(need_id)
		lines += "&nbsp;&nbsp;[capitalize(N.met_word)]: [need_value_word(get_need(need_id))] (weight [need_weight(need_id)])"
	return lines

/// Needs that are not yet satisfied, in need order.
/mob/living/human/proc/unmet_needs()
	var/list/datum/personality_need/result = list()
	for(var/need_id in personality_needs())
		if(get_need(need_id) < NEED_UNMET_FROM)
			result += personality_need(need_id)
	return result

// ---- meeting needs ---------------------------------------------------------------

/// Studying, reading or making something teaches: meets the learning need.
/mob/living/human/proc/need_note_learning()
	satisfy_need(NEED_LEARN)

/// Crafting, building or making something meets the craft and create needs.
/mob/living/human/proc/need_note_crafting()
	satisfy_need(NEED_CRAFT)
	satisfy_need(NEED_CREATE)

/// A skill gain meets learning, and martial practice for a fighting skill.
/mob/living/human/proc/need_note_skill_gain(statname)
	satisfy_need(NEED_LEARN)
	if(statname in list("strength", "dexterity", "swords", "rifle", "pistol", "bows", "machinegun", "throwing", "unarmed", "swimming"))
		satisfy_need(NEED_MARTIAL)

/// A meal that lifts the mood meets the good-meal need.
/mob/living/human/proc/need_note_meal()
	satisfy_need(NEED_EAT_WELL)

/// A prayer or reflection meets the prayer need (full by default, partial amount for private prayer or a wheel).
/mob/living/human/proc/need_note_prayer(amount = NEED_VALUE_MAX)
	if (amount >= NEED_VALUE_MAX)
		satisfy_need(NEED_PRAY)
		return
	if (stat == DEAD || !needs_active() || amount <= 0)
		return
	var/old = get_need(NEED_PRAY)
	set_need(NEED_PRAY, min(NEED_VALUE_MAX, old + amount))
	if (old < NEED_SATISFIED_RELIEF && get_need(NEED_PRAY) >= NEED_SATISFIED_RELIEF)
		adjust_mood(1, "meeting a need")

/// An alcoholic drink meets the drink need.
/mob/living/human/proc/need_note_drink()
	satisfy_need(NEED_DRINK)

/// Company meets the social need.
/mob/living/human/proc/need_note_company()
	satisfy_need(NEED_SOCIAL)

/// Resting in a bed meets the need to take it easy.
/mob/living/human/proc/need_note_rest()
	satisfy_need(NEED_TAKE_IT_EASY)

// ---- saving ----------------------------------------------------------------------
// The needs map is a plain list of id -> number, so the persistence save writes
// it with the body and region travel carries it. The cache and the told list
// are process state (persistence_runtime_var) and are rebuilt here.

/// Adds the needs to a character save record before it is written.
/mob/living/human/proc/needs_save_entry(list/record)
	if (!islist(record) || !islist(needs))
		return
	var/list/saved = list()
	for (var/need_id in needs)
		if (isnum(needs[need_id]))
			saved[need_id] = needs[need_id]
	if (saved.len)
		record["needs"] = saved

/// Restores needs from a character save record.
/mob/living/human/proc/needs_load_entry(list/record)
	if (!islist(record))
		return
	var/list/saved = record["needs"]
	if (!islist(saved))
		return
	needs = list()
	for (var/need_id in saved)
		if (isnum(saved[need_id]))
			needs[need_id] = clamp(saved[need_id], NEED_DISTRACTED_THRESHOLD, NEED_VALUE_MAX)
	needs_focus_cache = null

/mob/living/human/after_load()
	..()
	needs_focus_cache = null
	needs_told = list()
