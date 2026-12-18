// Needs and focus (needs_focus.dm) on a synthetic 6x4x1 world.
/obj/map_metadata/needs_focus_fixture
	has_hunger = TRUE

/obj/map_metadata/needs_focus_fixture/New()
	return
/proc/needs_check(condition, message)
	if(!condition)
		text2file("FAIL: [message]", "needs_focus_result.txt")
		del(world)
		sleep(1)
/world
	hub = ""
	hub_password = ""
	maxx = 6
	maxy = 4
	maxz = 1
	fps = 20
	turf = /turf
/world/Topic(T, addr, master, key)
	return "Needs focus fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "needs_focus_result.txt")
	del(world)
	sleep(1)
/world/New()
	generate_gameid()
	if(config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	makeDatumRefLists()
	map = new /obj/map_metadata/needs_focus_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	var/area/caribbean/nomads/semiarid/base = locate(/area/caribbean/nomads/semiarid)
	if(!base) base = new /area/caribbean/nomads/semiarid
	for(var/turf/T in world)
		ChangeArea(T, base)
		T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)

	var/mob/living/human/H = new(locate(2,2,1))
	H.setStat("crafting", 100)
	needs_check(H.needs_active(), "needs run on a hunger-enabled map for an ordinary human")
	needs_check(personality_needs().len == 9, "nine needs are defined ([personality_needs().len])")
	needs_check(H.need_weight(NEED_PRAY) == NEED_WEIGHT_5, "praying is weight 5 ([H.need_weight(NEED_PRAY)])")
	needs_check(H.need_weight(NEED_SOCIAL) in list(NEED_WEIGHT_1, NEED_WEIGHT_2, NEED_WEIGHT_5, NEED_WEIGHT_10), "a trait-set need's weight is one of DF's tiers")

	// Fresh: every need satisfied, neutral focus, normal skill.
	needs_check(H.get_need(NEED_PRAY) == NEED_VALUE_MAX, "a fresh need starts at 400 ([H.get_need(NEED_PRAY)])")
	needs_check(H.need_focus() == FOCUS_NEUTRAL, "a character with nothing unmet is neutral ([H.need_focus()])")
	needs_check(H.focus_skill_multiplier() == 1, "neutral focus does not change the skill ([H.focus_skill_multiplier()])")
	var/base_str = H.getStatCoeff("strength")
	needs_check(abs(base_str - 1) < 0.001, "neutral focus leaves a stat coefficient at 1 ([base_str])")

	// One need below zero gives a high met over unmet ratio.
	H.set_need(NEED_PRAY, -7200)
	needs_check(H.need_focus() == FOCUS_VERY_FOCUSED, "a small unmet value against the rest is Very focused ([H.need_focus()])")
	needs_check(H.focus_skill_multiplier() > 1 && H.focus_skill_multiplier() <= 1 + FOCUS_SKILL_SWING, "high focus boosts skill by up to 50% ([H.focus_skill_multiplier()])")

	// Every need at the floor: badly distracted, half the stat coefficient.
	for(var/id in personality_needs())
		H.set_need(id, NEED_DISTRACTED_THRESHOLD)
	needs_check(H.need_focus() == 0, "all needs at the floor is zero focus ([H.need_focus()])")
	needs_check(H.focus_skill_multiplier() == 1 - FOCUS_SKILL_SWING, "badly distracted halves the skill ([H.focus_skill_multiplier()])")
	var/weak_str = H.getStatCoeff("strength")
	needs_check(abs(weak_str - 0.5) < 0.001, "badly distracted halves a stat coefficient ([weak_str])")
	for(var/id in personality_needs())
		H.set_need(id, NEED_VALUE_MAX)
	for(var/id in personality_needs())
		H.set_need(id, NEED_VALUE_MAX)
	H.set_need(NEED_SOCIAL, -1000)
	// With some met value left, the ratio can push focus above neutral.
	var/boost = H.focus_skill_multiplier()
	needs_check(boost > 1 && boost <= 1.5, "focus raises the multiplier above neutral ([boost])")

	// Satisfying a need refreshes it to 400, whatever it was.
	H.satisfy_need(NEED_PRAY)
	needs_check(H.get_need(NEED_PRAY) == NEED_VALUE_MAX, "satisfying refreshes the need to 400 ([H.get_need(NEED_PRAY)])")

	// DF's focus words follow the table.
	needs_check(focus_words(150) == "very focused", "150% is very focused")
	needs_check(focus_words(139) == "quite focused", "139 is quite focused")
	needs_check(focus_words(119) == "focused", "119 is focused")
	needs_check(focus_words(100) == "untroubled", "100 is untroubled")
	needs_check(focus_words(99) == "distracted", "99 is distracted")
	needs_check(focus_words(60) == "badly distracted", "60 is badly distracted")

	// Need value words, across the range 400 down to -1000.
	needs_check(need_value_word(400) == "Unfettered", "400 is Unfettered")
	needs_check(need_value_word(250) == "Level-headed", "250 is Level-headed")
	needs_check(need_value_word(150) == "Untroubled", "150 is Untroubled")
	needs_check(need_value_word(0) == "Not distracted", "0 is Not distracted")
	needs_check(need_value_word(-100) == "Unfocused", "-100 is Unfocused")
	needs_check(need_value_word(-500) == "Distracted", "-500 is Distracted")
	needs_check(need_value_word(-1000) == "Badly distracted", "-1000 is Badly distracted")

	// Magic is not scaled by focus; other stats are.
	H.setStat("magic", 30)
	for(var/id in personality_needs())
		H.set_need(id, NEED_DISTRACTED_THRESHOLD)
	needs_check(abs(H.getStat("magic") - 30) < 0.001, "magic ignores focus ([H.getStat("magic")])")
	H.setStat("strength", 100)
	needs_check(H.getStat("strength") < 50, "a non-magic stat follows floor focus ([H.getStat("strength")])")
	for(var/id in personality_needs())
		H.set_need(id, NEED_VALUE_MAX)

	// A second downward crossing warns again once the need has recovered.
	H.set_need(NEED_LEARN, 150)
	H.announce_need_shortfall(NEED_LEARN, 150, 50)
	needs_check(NEED_LEARN in H.needs_told, "falling unmet is noted ([H.needs_told])")
	H.announce_need_shortfall(NEED_LEARN, 50, 200)
	needs_check(!(NEED_LEARN in H.needs_told), "recovering rearms the warning ([H.needs_told])")

	// A heavier weight drains faster.
	for(var/id in personality_needs())
		H.set_need(id, NEED_VALUE_MAX)
	H.needs = list()
	var/before_learn = H.get_need(NEED_LEARN)
	H.handle_needs()
	var/learn_drop = before_learn - H.get_need(NEED_LEARN)
	needs_check(learn_drop > 0, "an unmet need drifts down with time ([learn_drop])")
	needs_check(abs(H.need_drain_per_minute(NEED_PRAY) / H.need_weight(NEED_PRAY) - H.need_drain_per_minute(NEED_LEARN) / H.need_weight(NEED_LEARN)) < 0.01, "drain follows the need weight (pray [H.need_drain_per_minute(NEED_PRAY)] w[H.need_weight(NEED_PRAY)], learn [H.need_drain_per_minute(NEED_LEARN)] w[H.need_weight(NEED_LEARN)])")

	// Meeting needs through the hooks.
	for(var/id in personality_needs())
		H.set_need(id, 0)
	H.need_note_learning()
	needs_check(H.get_need(NEED_LEARN) == NEED_VALUE_MAX, "learning meets the learning need")
	H.set_need(NEED_CRAFT, 0)
	H.need_note_crafting()
	needs_check(H.get_need(NEED_CRAFT) == NEED_VALUE_MAX && H.get_need(NEED_CREATE) == NEED_VALUE_MAX, "crafting meets craft and create")
	H.set_need(NEED_MARTIAL, 0)
	H.need_note_skill_gain("swords")
	needs_check(H.get_need(NEED_MARTIAL) == NEED_VALUE_MAX, "a fighting skill meets martial practice")
	H.set_need(NEED_DRINK, 0)
	H.need_note_drink()
	needs_check(H.get_need(NEED_DRINK) == NEED_VALUE_MAX, "a drink meets the drink need")
	H.set_need(NEED_SOCIAL, 0)
	H.need_note_company()
	needs_check(H.get_need(NEED_SOCIAL) == NEED_VALUE_MAX, "company meets the social need")
	H.set_need(NEED_EAT_WELL, 0)
	H.need_note_meal()
	needs_check(H.get_need(NEED_EAT_WELL) == NEED_VALUE_MAX, "a good meal meets the good-meal need")
	H.set_need(NEED_PRAY, 0)
	H.need_note_prayer()
	needs_check(H.get_need(NEED_PRAY) == NEED_VALUE_MAX, "prayer meets the prayer need")
	H.set_need(NEED_TAKE_IT_EASY, 0)
	H.need_note_rest()
	needs_check(H.get_need(NEED_TAKE_IT_EASY) == NEED_VALUE_MAX, "rest meets the rest need")

	// Unmet needs move where mood settles.
	for(var/id in personality_needs())
		H.set_need(id, 0)
	H.needs[NEED_PRAY] = -500
	var/list/parts = list()
	H.collect_mood_rest_parts(parts)
	needs_check(isnum(parts["having unmet needs"]) && parts["having unmet needs"] < 0, "unmet needs lower the resting level ([parts["having unmet needs"]])")
	for(var/id in personality_needs())
		H.set_need(id, NEED_VALUE_MAX)
	parts = list()
	H.collect_mood_rest_parts(parts)
	needs_check(isnull(parts["having unmet needs"]), "a focused character has no penalty")

	// Status lines and the personal display reading.
	var/list/lines = H.needs_status_lines()
	needs_check(findtext(lines.Join("\n"), "Focus:"), "the status lines show focus ([lines.Join("|")])")
	needs_check(findtext(lines.Join("\n"), "communing with a deity") || findtext(lines.Join("\n"), "communing with a deity"), "the status lines list a need")
	var/list/reading = H.mfd_needs()
	needs_check(reading["focus"] == FOCUS_NEUTRAL && reading["focus_word"] == "untroubled", "the MFD needs reading carries focus ([reading["focus"]] [reading["focus_word"]])")

	// Save round trip.
	var/list/record = list()
	H.set_need(NEED_PRAY, 123)
	H.needs_save_entry(record)
	needs_check(islist(record["needs"]) && record["needs"][NEED_PRAY] == 123, "needs save into a record ([record["needs"]])")
	var/mob/living/human/other = new(locate(3,3,1))
	other.needs_load_entry(record)
	needs_check(other.get_need(NEED_PRAY) == 123, "needs load back ([other.get_need(NEED_PRAY)])")

	// Outside the needs mode nothing changes: no satisfaction, no need list.
	var/mob/living/human/D = new(locate(4,2,1))
	D.droid = TRUE
	needs_check(!D.needs_active() && D.need_focus() == FOCUS_NEUTRAL && D.focus_skill_multiplier() == 1, "a droid has no needs and no focus multiplier")
	needs_check(!D.satisfy_need(NEED_PRAY) && isnull(D.needs), "an inactive body is not satisfied and gets no need list")
	needs_check(!D.satisfy_need(NEED_SOCIAL), "an inactive body is not satisfied")
	D.droid = FALSE
	needs_check(D.satisfy_need(NEED_PRAY) && D.get_need(NEED_PRAY) == NEED_VALUE_MAX, "the same body, active again, can be satisfied")

	text2file("PASS: needs and focus follow their rules", "needs_focus_result.txt")
	del(world)
