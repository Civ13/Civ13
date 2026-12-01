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
		Master.start_timer_loop()
		calories_checks()
	catch(var/exception/e)
		calories_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = calories_failures, "runtime_error" = calories_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/calories_body(turf/T)
	var/mob/living/human/H = new(T)
	H.diet_ensure()
	H.bowels = 0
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
	calories_check(kept == 30 && H.calories == 6000 + 120 && abs(H.bowels - 5) < 0.01, "below the set point a unit of food is absorbed whole: 120 kcal and the usual waste")
	H.calories = CALORIE_LEAN - 1
	H.bowels = 0
	H.digest_food(30)
	calories_check(abs(H.bowels - 2.5) < 0.01, "a lean body wastes half as much")
	H.calories = CALORIE_MAX
	H.bowels = 0
	kept = H.digest_food(30)
	calories_check(kept == 0 && H.calories == CALORIE_MAX && abs(H.bowels - 15) < 0.01, "a full store keeps nothing and passes it three times as fast")
	H.calories = (CALORIE_SET_POINT + CALORIE_MAX) / 2
	calories_check(abs(H.calorie_absorb_share() - (1 - (1 - CALORIE_MIN_ABSORB) / 2)) < 0.001, "absorption falls steadily above the set point")

	// Equilibrium for food groups and the kidneys.
	var/mob/living/human/P = calories_body(T)
	P.diet_reserves["protein"] = DIET_PLENTY
	P.diet_store_group("protein", 100)
	calories_check(P.diet_reserves["protein"] == DIET_PLENTY, "protein already at plenty is not stored")
	calories_check(abs(P.bladder - 100 * KIDNEY_PROTEIN_LOAD) < 0.01 && abs(P.water - (300 - 100 * KIDNEY_PROTEIN_LOAD)) < 0.01, "the kidneys spend water and fill the bladder filtering excess protein")
	calories_check(P.bowels > 0, "excess food groups pass to the bowels")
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
