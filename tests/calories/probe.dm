// Native probe for the calorie store, stomach, malnourishment, waste and toilet grace
// (code/modules/diet/calories.dm, docs/calories.md). Never opens a port.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/calories/probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/calories_probe/New()
	return
var/calories_failures = 0
var/calories_runtime_error = FALSE
/proc/calories_check(condition, label)
	if (!condition)
		calories_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	calories_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/calories_probe
		start_timers()
		calories_checks()
		body_button_checks()
	catch(var/exception/e)
		calories_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = calories_failures, "runtime_error" = calories_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/calories_body(turf/T)
	var/mob/living/human/H = new(T)
	H.diet_ensure()
	H.bowels = 0
	H.bowel_pending = 0
	H.bladder = 0
	H.water = 300
	return H

/proc/calories_checks()
	map.persistence = FALSE
	var/turf/T = locate(5, 5, 1)

	var/mob/living/human/H = calories_body(T)
	calories_check(H.calories == CALORIE_START && H.malnourishment == 0, "a new body starts with [CALORIE_START] kcal and no malnourishment")

	// Burning and absorbing.
	H.burn_food(10)
	calories_check(H.calories == CALORIE_START - 10 * KCAL_PER_FOOD_POINT, "burning food points spends four kcal each")
	H.calories = 5
	H.burn_calories(100)
	calories_check(H.calories == 0, "the store never goes below empty")
	H.calories = 6000
	var/kept = H.digest_food(30)
	calories_check(kept == 30 && H.calories == 6000 + 120 && H.bowels == 0 && abs(H.bowel_pending - 5) < 0.01, "below the set point a unit of food is absorbed whole: 120 kcal and queued waste without immediate bowel fill")
	H.calories = CALORIE_LEAN - 1
	H.bowels = 0
	H.bowel_pending = 0
	H.digest_food(30)
	calories_check(H.bowels == 0 && abs(H.bowel_pending - 2.5) < 0.01, "a lean body queues half as much waste")
	H.calories = CALORIE_MAX
	H.bowels = 0
	H.bowel_pending = 0
	kept = H.digest_food(30)
	calories_check(kept == 0 && H.calories == CALORIE_MAX && H.bowels == 0 && abs(H.bowel_pending - 15) < 0.01, "a full store keeps nothing and queues it three times as fast")
	// Gradual digestion into bowels over time.
	H.tick_bowel_digestion()
	calories_check(abs(H.bowels - BOWEL_DIGEST_RATE) < 0.001 && abs(H.bowel_pending - (15 - BOWEL_DIGEST_RATE)) < 0.001, "awake digestion moves pending waste into the bowels gradually")
	H.stat = UNCONSCIOUS
	var/before_sleep_bowels = H.bowels
	H.tick_bowel_digestion()
	calories_check(abs((H.bowels - before_sleep_bowels) - BOWEL_DIGEST_RATE * STOMACH_ASLEEP_SHARE) < 0.0001, "asleep digestion moves pending waste at the slower sleep rate")
	H.stat = CONSCIOUS
	for (var/i in 1 to 200)
		H.tick_bowel_digestion()
	calories_check(H.bowel_pending == 0 && abs(H.bowels - 15) < 0.01, "all queued waste eventually reaches the bowels")
	H.calories = (CALORIE_SET_POINT + CALORIE_MAX) / 2
	calories_check(abs(H.calorie_absorb_share() - (1 - (1 - CALORIE_MIN_ABSORB) / 2)) < 0.001, "absorption falls steadily above the set point")

	// Equilibrium for food groups and the kidneys.
	var/mob/living/human/P = calories_body(T)
	P.diet_reserves["protein"] = DIET_PLENTY
	P.diet_store_group("protein", 100)
	calories_check(P.diet_reserves["protein"] == DIET_PLENTY, "protein already at plenty is not stored")
	calories_check(abs(P.bladder - 100 * KIDNEY_PROTEIN_LOAD) < 0.01 && abs(P.water - (300 - 100 * KIDNEY_PROTEIN_LOAD)) < 0.01, "the kidneys spend water and fill the bladder filtering excess protein")
	calories_check(P.bowels == 0 && P.bowel_pending > 0, "excess food groups queue waste for the bowels instead of filling them immediately")
	P.bladder = 0
	P.diet_reserves["fat"] = DIET_PLENTY
	P.diet_store_group("fat", 100)
	calories_check(P.bladder == 0, "excess fat passes without kidney load")
	P.diet_reserves["carbohydrate"] = 10
	P.diet_store_group("carbohydrate", 20)
	calories_check(P.diet_reserves["carbohydrate"] == 30, "a group below plenty stores what is eaten")
	P.water = 0
	P.kidney_filter(10)
	calories_check(P.water == 0 && P.bladder == 10, "kidney load never drives water below empty")

	// Hunger should lead players to replenish calories, not fill a healthy stomach.
	var/mob/living/human/notice = calories_body(T)
	notice.nutrition = 0
	notice.calories = CALORIE_LEAN
	notice.handle_starvation()
	calories_check(!notice.next_hunger_notice && !notice.next_calorie_notice, "an empty stomach with sufficient calories does not warn")
	notice.nutrition = notice.max_nutrition
	notice.calories = CALORIE_LEAN - 1
	notice.handle_starvation()
	calories_check(notice.next_hunger_notice > world.time && !notice.next_calorie_notice, "lean calorie reserves warn even with a full stomach")
	notice.next_hunger_notice = world.time + 1 MINUTE
	var/notice_cooldown = notice.next_hunger_notice
	notice.handle_starvation()
	calories_check(notice.next_hunger_notice == notice_cooldown, "the hunger reminder does not repeat before its cooldown")
	notice.calories = CALORIE_LOW - 1
	notice.handle_starvation()
	calories_check(notice.next_calorie_notice > world.time && notice.next_hunger_notice == notice_cooldown, "the hunger cooldown does not delay the critical calorie warning")

	// Hunger is harmless; starvation is an empty store.
	var/mob/living/human/S = calories_body(T)
	S.nutrition = 0
	S.calories = 500
	S.setToxLoss(0)
	for (var/i in 1 to 60)
		S.handle_starvation()
	calories_check(S.getToxLoss() == 0, "an empty stomach with calories left does no damage")
	S.calories = 0
	for (var/i in 1 to 60)
		S.handle_starvation()
	calories_check(S.getToxLoss() > 2 && S.getToxLoss() < 4, "an empty store does about 3 toxin damage a minute")
	calories_check(S.food_slowdown() >= 2.5, "starving slows walking")
	S.calories = CALORIE_HEALTHY
	S.nutrition = 0
	calories_check(S.food_slowdown() == 0, "an empty stomach alone never slows walking")
	S.nutrition = S.max_nutrition + 1
	calories_check(S.is_stuffed() && S.food_slowdown() == 0.5, "a stuffed stomach slows walking a little")
	calories_check(S.stomach_capacity() == S.max_nutrition * STOMACH_STUFFED_SHARE, "the stomach can be stuffed to 150%")

	// Malnourishment.
	var/mob/living/human/M = calories_body(T)
	M.calories = CALORIE_LEAN - 1
	for (var/i in 1 to 60 * 30)
		M.handle_malnourishment()
	calories_check(M.malnourishment >= MALNOURISH_MILD && M.malnourish_recovery_factor() == 0.75, "half an hour lean leaves the body malnourished and slow to recover")
	M.calories = CALORIE_HEALTHY + 1000
	for (var/group in diet_groups)
		M.diet_reserves[group] = DIET_PLENTY
	var/before = M.malnourishment
	for (var/i in 1 to 600)
		M.handle_malnourishment()
	calories_check(M.malnourishment < before && M.malnourishment > 0, "a healthy store and a balanced diet recover malnourishment gradually")
	M.malnourishment = MALNOURISH_SEVERE
	calories_check(M.malnourish_stamina_factor() == 0.75 && M.food_slowdown() == 0.75, "severe malnourishment lowers stamina and slows walking")

	// Poor diet and low energy warn independently.
	var/mob/living/human/N = calories_body(T)
	N.calories = CALORIE_HEALTHY + 1000
	N.nutrition = 0
	for (var/group in diet_groups)
		N.diet_reserves[group] = 0
	N.malnourishment = MALNOURISH_MILD - 0.01
	N.handle_malnourishment()
	N.handle_starvation()
	calories_check(N.malnourish_told == MALNOURISH_MILD && !N.next_hunger_notice && !N.next_calorie_notice, "a poor diet with ample calories warns about malnourishment, not hunger")

	// Toilet grace.
	var/mob/living/human/W = calories_body(T)
	W.bladder = 300
	for (var/i in 1 to 600)
		W.excrement_stage_tick("bladder", W.bladder, 100, 250, 400)
	calories_check(W.bladder == 300, "warnings never raise the bladder")
	calories_check(W.excrement_stage_of("bladder") == 2 && W.excrement_stage_of("bowels") == 0, "bladder and bowel stages read for Body Status")
	W.bowels = 560
	W.excrement_stage_tick("bowels", W.bowels, 250, 400, 450)
	calories_check(W.bowels < 560, "past 550 an accident is certain")

	// Body Status data.
	var/list/data = H.body_status_data()
	calories_check(islist(data) && data["calories_max"] == CALORIE_MAX && length(data["groups"]) == 4 && islist(data["bladder"]), "Body Status data lists calories, the four groups and the bladder")
	H.note_meal("bread", 10, "Nutrients: mostly carbohydrate.")
	H.note_meal("bread", 10, "Nutrients: mostly carbohydrate.")
	data = H.body_status_data()
	calories_check(length(data["meals"]) == 1 && data["meals"][1]["kcal"] == 80, "bites of one food count as one meal")

	// Mead, sugar, and comfort drinks (GAP-04 & GAP-08).
	var/mob/living/human/mead_body = calories_body(T)
	mead_body.water = 0
	mead_body.nutrition = 0
	mead_body.calories = 6000
	map.nomads = TRUE
	mead_body.set_need(NEED_DRINK, 250)
	mead_body.ingested.add_reagent("mead", 5)
	for (var/i in 1 to 200)
		if (mead_body.ingested.total_volume <= 0)
			break
		mead_body.ingested.metabolize()
	calories_check(mead_body.water > 0 && abs(mead_body.nutrition - 20) < 0.01 && abs(mead_body.calories - 6080) < 0.01, "mead hydrates via ..() and feeds nutrition and calories")
	calories_check(mead_body.get_need(NEED_DRINK) == NEED_VALUE_MAX && mead_body.chem_effects[CE_ALCOHOL] > 0, "mead satisfies drink need and registers alcohol effect")
	map.nomads = FALSE

	var/mob/living/human/sugar_body = calories_body(T)
	sugar_body.nutrition = 0
	sugar_body.calories = 6000
	sugar_body.diet_reserves["carbohydrate"] = 0
	sugar_body.ingested.add_reagent("sugar", 5)
	for (var/i in 1 to 200)
		if (sugar_body.ingested.total_volume <= 0)
			break
		sugar_body.ingested.metabolize()
	calories_check(abs(sugar_body.nutrition - 10) < 0.01 && abs(sugar_body.calories - 6040) < 0.01 && abs(sugar_body.diet_reserves["carbohydrate"] - 10) < 0.01, "sugar metabolizes into nutrition, calories and carbohydrate reserve")

	var/mob/living/human/tea_body = calories_body(T)
	tea_body.stat = CONSCIOUS
	tea_body.mood = 50
	tea_body.mood_leisure_next = null
	tea_body.ingested.add_reagent("tea", 1)
	for (var/i in 1 to 50)
		if (tea_body.ingested.total_volume <= 0)
			break
		tea_body.ingested.metabolize()
	calories_check(tea_body.mood == 52, "tea gives a +2 soothing leisure lift")
	tea_body.mood = 50
	tea_body.mood_leisure_next = null
	tea_body.ingested.add_reagent("icetea", 1)
	for (var/i in 1 to 50)
		if (tea_body.ingested.total_volume <= 0)
			break
		tea_body.ingested.metabolize()
	calories_check(tea_body.mood == 52, "iced tea inherits tea's +2 leisure lift")
	tea_body.mood = 50
	tea_body.mood_leisure_next = null
	tea_body.ingested.add_reagent("hot_coco", 1)
	for (var/i in 1 to 50)
		if (tea_body.ingested.total_volume <= 0)
			break
		tea_body.ingested.metabolize()
	calories_check(tea_body.mood == 53, "hot chocolate gives a +3 leisure lift")

/proc/body_button_message(datum/agent_character/reader, text)
	for (var/list/entry in reader.messages)
		if (findtext(entry["text"], text))
			return TRUE
	return FALSE

// A headless player uses Body Status's typed screen actions, then the real verbs.
/proc/body_button_checks()
	var/turf/site = locate(9, 9, 1)
	var/mob/living/human/H = new(site)
	var/datum/agent_character/reader = new
	reader.body = H
	agent_characters[H] = reader
	usr = H
	var/datum/nanoui/tgui/body_status/ui = new(H, H, "body_status", "body_status.tmpl", "Body Status", _state = body_status_state)
	H.bladder = 200
	H.bowels = 210
	H.w_uniform = new /obj/item/clothing/under(H)
	H.next_emote["normal"] = world.time
	calories_check(ui.agent_topic(list("pee" = 1)), "the owner presses Pee")
	sleep(2)
	var/obj/effect/decal/cleanable/urine/puddle = locate() in site
	calories_check(H.bladder < 200 && H.bowels == 210 && puddle && !H.w_uniform.piss_overlay, "Pee uses the intentional floor action while dressed")
	ui.agent_topic(list("poop" = 1))
	sleep(2)
	calories_check(H.bowels == 210 && body_button_message(reader, "Wait a moment"), "a second press respects the shared emote cooldown and explains the delay")
	H.next_emote["normal"] = world.time
	var/bladder_after = H.bladder
	ui.agent_topic(list("poop" = 1))
	sleep(2)
	var/obj/item/weapon/reagent_containers/food/snacks/poo/dropping = locate() in site
	calories_check(H.bowels < 210 && H.bladder == bladder_after && dropping && !H.w_uniform.shit_overlay, "Poop uses the intentional floor action while dressed")
	H.bladder = 0
	H.bowels = 0
	for (var/action in list("pee", "poop"))
		H.next_emote["normal"] = world.time
		reader.messages = list()
		ui.agent_topic(list((action) = 1))
		sleep(2)
		calories_check(!H.bladder && !H.bowels && body_button_message(reader, action == "pee" ? "don't have to piss" : "don't have to shit"), "[action] with no urge preserves levels and gives the verb's feedback")
	H.bladder = 200
	H.bowels = 210
	H.stat = UNCONSCIOUS
	calories_check(!ui.agent_topic(list("pee" = 1)) && ui.state && ui.status == STATUS_UPDATE, "an unconscious owner can read but cannot act")
	H.stat = CONSCIOUS
	H.handcuffed = new /obj/item/weapon/handcuffs(H)
	calories_check(!ui.agent_topic(list("poop" = 1)) && ui.state && ui.status == STATUS_UPDATE, "a restrained owner can read but cannot act")
	H.handcuffed = null
	H.next_emote["normal"] = world.time
	H.verbs -= /mob/living/human/verb/pee
	reader.messages = list()
	ui.agent_topic(list("pee" = 1))
	sleep(2)
	calories_check(body_button_message(reader, "unavailable") && H.bladder == 200 && H.bowels == 210, "removing the player verb prevents the action and gives feedback")
	agent_characters -= H
