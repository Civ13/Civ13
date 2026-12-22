// Isolated native smoke test for avatars and defiler marks (staff gods plan PR 4).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_avatar_probe.dm 300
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
/obj/map_metadata/divine_avatar_probe/New()
	return
var/divine_avatar_failures = 0
var/divine_avatar_runtime_error = FALSE
/proc/divine_avatar_check(condition, label)
	if (!condition)
		divine_avatar_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	divine_avatar_runtime_error = TRUE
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
		map = new /obj/map_metadata/divine_avatar_probe
		Master.start_timer_loop()
		divine_avatar_checks()
	catch(var/exception/e)
		divine_avatar_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = divine_avatar_failures, "runtime_error" = divine_avatar_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/divine_avatar_checks()
	map.persistence = TRUE
	map.tribes = TRUE
	new /datum/admins("Host", R_ADMIN, "sunplayer")
	divine_identities = list("sunplayer" = list("name" = "Sun Below", "title" = "The Deep"))
	divine_identities_save()
	pantheon_data = null
	var/sun = divine_book_key("Sun Below")
	pantheon_god(sun)
	pantheon_touch(sun, "sunplayer")
	approved_list = list("p1", "p2")
	approved_list_ready = TRUE
	fdel(divine_reserve_path())
	divine_reserve_data = null
	divine_reserve_pending = null
	divine_reserve_feed(sun, 1000)
	divine_avatar_check(god_balance_num("avatar_cost", 0) == 300 && god_balance_num("avatar_hours", 0) == 1 && god_feature_enabled("avatar"), "balance file: 300 for an hour")
	var/turf/T = locate(6, 6, 1)
	divine_avatar_check(!divine_holy_ground(sun, T), "bare ground is not holy")
	divine_avatar_check(divine_avatar_refusal(sun, T) == "you must stand on holy ground of one of your faiths", "an avatar needs holy ground")
	var/mob/living/human/head = new(locate(2, 2, 1))
	head.ckey = "p2"
	head.real_name = "Ida Vale"
	head.complete_religion_founding("Sun Faith", null, "Shamans", "Sun", "#000000", "#FFFFFF")
	var/obj/structure/altar/stone/A = new(locate(8, 6, 1))
	A.religion = "Sun Faith"
	faith_god_rules_cache = list()
	faith_god_rules_cache[sun] = faith_god_clean(list("rules" = list()))
	faith_god_take_up(sun, "Sun Faith")
	sleep(15) // a new altar is hidden from range() for a second
	divine_avatar_check(faith_god_of("Sun Faith") == sun, "the god holds the faith ([faith_god_of("Sun Faith")])")
	divine_avatar_check(divine_holy_ground(sun, T) == A, "ground near the faith's altar is holy")
	divine_avatar_check(!divine_holy_ground(sun, locate(1, 1, 1)), "ground far from it is not")
	divine_avatar_check(divine_avatar_refusal(sun, T) == null, "the god may take an avatar here")
	map.persistence = FALSE
	divine_avatar_check(divine_avatar_refusal(sun, T) != null, "persistent worlds only")
	map.persistence = TRUE
	// Made without a player (the probe has no clients).
	var/mob/living/human/V = divine_avatar_make(sun, T, null, 600)
	divine_avatar_check(istype(V) && V.divine_avatar_god == sun && (V in divine_avatars) && V.real_name == divine_label_for(sun), "an avatar is made, named for the god ([V.real_name])")
	divine_avatar_check(divine_avatar_of(sun) == V && divine_avatar_refusal(sun, T) == "your avatar already walks", "one avatar at a time")
	// Its touch, and its place outside the affairs of mortals (divine_avatar_touch.dm).
	var/mob/living/human/M = new(locate(7, 6, 1))
	M.ckey = "p1"
	M.real_name = "Mira"
	human_mob_list |= M
	divine_avatar_check(divine_touch_cost(sun, "bless") == round(divine_favour_cost(sun, 1, 1) * 0.5) && divine_touch_cost(sun, "heal") == round(magic_era_cost(30)), "a blessing by touch costs half")
	divine_avatar_check(V.divine_touch_refusal(M, "heal", "sunplayer") == "they are neither bleeding nor in pain", "nothing to heal")
	M.adjustHalLoss(20)
	M.shock_stage = 10
	var/held = divine_reserve_of(sun)
	divine_avatar_check(V.divine_touch(M, "heal", "sunplayer") && !M.getHalLoss() && !M.shock_stage, "a touch eases pain")
	divine_avatar_check(held - divine_reserve_of(sun) == divine_touch_cost(sun, "heal") && pantheon_daily_count(sun, "touch") == 1, "paid from the reserve and counted")
	held = divine_reserve_of(sun)
	divine_avatar_check(V.divine_touch(M, "bless", "sunplayer") && M.divine_favour_tier(1) == 1, "a touch blesses with the lowest favour")
	divine_avatar_check(held - divine_reserve_of(sun) == divine_touch_cost(sun, "bless") && pantheon_daily_count(sun, "touch") == 2, "at half the price")
	divine_avatar_check(!V.divine_touch(M, "bless", "sunplayer"), "never twice")
	M.divine_favour = null
	divine_avatar_check(V.divine_touch_refusal(M, "bless", "p1") == "that is your own character", "never the player's own character")
	M.forceMove(locate(11, 11, 1))
	divine_avatar_check(V.divine_touch_refusal(M, "bless", "sunplayer") == "they are out of reach", "only within reach")
	M.forceMove(locate(7, 6, 1))
	var/list/switches = god_balance("enabled")
	switches["avatar_touch"] = FALSE
	divine_avatar_check(findtext(V.divine_touch_refusal(M, "bless", "sunplayer"), "switched off") && divine_avatar_act_m(sun) == 1, "a kill switch")
	switches["avatar_touch"] = TRUE
	var/walking = divine_act_cost(sun, "sun")
	divine_avatar_check(walking == round(magic_era_cost(120) * 0.5), "domain acts cost half while the avatar walks ([walking])")
	divine_avatar_check(length(V.faction_enrollment_block("Anyone")) && isnull(faction_house_key(V)), "an avatar joins no faction and has no house")
	divine_avatar_check(divine_avatar_voteless(V) && !divine_avatar_voteless(M), "nor a vote")
	divine_avatar_check(isnull(M.faction_barred), "mortals are not barred")
	qdel(M)
	divine_avatar_check(!V.divine_avatar_end("time"), "it does not end before its time")
	divine_avatar_check(!V.magic_allowed(), "an avatar takes no part in magic or repositories")
	var/obj/item/weapon/branch/stick = new(T)
	V.put_in_hands(stick)
	divine_avatar_check(stick.loc == V, "the avatar holds a stick")
	divine_avatar_check(V.divine_avatar_end("left") && QDELETED(V) && stick.loc == T, "ending drops what it held and removes the body")
	divine_avatar_check(!divine_avatar_of(sun), "no avatar walks now")
	divine_avatar_check(divine_act_cost(sun, "sun") == round(magic_era_cost(120)), "and domain acts cost their full price again")
	// Slain.
	var/mob/living/human/K = new(locate(5, 6, 1))
	K.ckey = "p1"
	K.real_name = "Kai"
	V = divine_avatar_make(sun, T, null, 600)
	V.last_harmed = K
	var/before = divine_reserve_of(sun)
	V.death()
	divine_avatar_check(QDELETED(V), "a slain avatar vanishes")
	divine_avatar_check(before - divine_reserve_of(sun) == 300, "the god pays 300 again")
	divine_avatar_check(divine_avatar_barred_until(sun) > world.realtime + 23 * 36000, "and takes no avatar for a day")
	divine_avatar_check(findtext(divine_avatar_refusal(sun, T), "slain"), "the bar refuses a new avatar")
	divine_avatar_check(K.divine_marked_by(sun), "the slayer carries the god's mark")
	divine_avatar_check(divine_favour_refusal(sun, K, -1, "sunplayer") == null, "the god may curse its marked")
	var/list/carried = divine_marks_clean(K.divine_marks)
	divine_avatar_check(islist(carried) && carried[sun] > world.realtime, "marks travel between regions")
	K.divine_marks[sun] = world.realtime - 1
	divine_avatar_check(!K.divine_marked_by(sun) && !K.divine_marks, "a mark fades with time")
	divine_avatar_check(!divine_marks_clean(list(sun = world.realtime - 5)), "a faded mark does not travel")
	// Saves send avatars home.
	divine_avatar_bar(sun, 0)
	V = divine_avatar_make(sun, T, null, 600)
	practice_rooms_close_for_save()
	divine_avatar_check(QDELETED(V) && !divine_avatar_of(sun), "a save sends every avatar home")
	pantheon_daily_use(sun, "avatar", 1)
	divine_avatar_check(divine_avatar_refusal(sun, T) == "you have walked in a body once today already", "once a day")
	// Weather and sickness rites (divine_rites.dm).
	divine_avatar_check(god_feature_enabled("rites") && divine_rite_cost("rain") == round(magic_era_cost(100)) && god_balance_num("rite_daily", 0) == 3, "balance file: rites on, rain 100, 3 a day")
	divine_avatar_check(!length(divine_rite_altars(sun)), "an altar that is no temple or holy site is no place for rites")
	LAZYADD(faith_site_markers, A) // stands in for a holy site of the faith
	var/list/altars = divine_rite_altars(sun)
	divine_avatar_check(altars.len == 1 && altars[altars[1]] == A, "the god's rite places are its faiths' holy sites")
	divine_avatar_check(!length(divine_rite_altars(divine_book_key("Moon Above"))), "another god has none here")
	weather_systems_clear()
	var/reserve = divine_reserve_of(sun)
	divine_avatar_check(divine_rite_sky(sun, "rain", A, "sunplayer") && weather_systems.len == 1, "rain is called over the holy site")
	divine_avatar_check(reserve - divine_reserve_of(sun) == divine_rite_cost("rain"), "and paid from the reserve")
	var/datum/weather_system/S = weather_systems[1]
	divine_avatar_check(S.kind == WEATHER_SYSTEM_STORM && !S.severe, "a plain storm")
	divine_avatar_check(!divine_rite_sky(sun, "clear", locate(1, 1, 1), "sunplayer"), "no rite over a place that is not the god's")
	divine_avatar_check(divine_rite_sky(sun, "clear", A, "sunplayer"), "the sky is cleared")
	K.disease = TRUE
	K.disease_type = "flu"
	divine_avatar_check(isnull(divine_rite_sickness_refusal(sun, K, "cure", "sunplayer")), "a sick person may be healed")
	divine_avatar_check(divine_rite_sickness(sun, K, "cure", "sunplayer") && !K.disease && K.disease_type == "none", "the sickness is lifted")
	divine_avatar_check(findtext(divine_rite_refusal(sun, "rain"), "3 rites"), "three rites a day")
	pantheon_load(TRUE)["gods"][sun]["daily"] = list()
	divine_avatar_check(findtext(divine_rite_sickness_refusal(sun, K, "sicken", "sunplayer"), "curse"), "a god may sicken only those it may curse")
	K.divine_mark(sun, 1)
	divine_avatar_check(divine_rite_sickness(sun, K, "sicken", "sunplayer") && K.disease && K.disease_type == "flu", "the marked may be sickened, with a flu")
	divine_avatar_check(findtext(divine_rite_sickness_refusal(sun, K, "sicken", "sunplayer"), "already ill"), "never twice")
	// The avatar's chosen look (divine_avatar_look.dm).
	divine_avatar_check(!divine_look_of(sun), "no look until one is chosen")
	var/hair = hair_styles_list.len >= 2 ? hair_styles_list[2] : null
	divine_avatar_check(hair && divine_look_set(sun, "body", "female", "sunplayer") && divine_look_set(sun, "hair", hair, "sunplayer") && divine_look_set(sun, "eyes", "gold", "sunplayer") && divine_look_set(sun, "skin", "olive", "sunplayer"), "a god chooses body, hair, eyes and skin")
	divine_avatar_check(!divine_look_set(sun, "hair", "No Such Hair", "sunplayer") && !divine_look_set(sun, "eyes", "plaid", "sunplayer"), "unknown styles and colours are refused")
	pantheon_data = null
	var/list/look = divine_look_of(sun)
	divine_avatar_check(islist(look) && look["body"] == "female" && look["hair"] == hair && look["eyes"] == "gold", "the look is saved in the pantheon record")
	divine_avatar_bar(sun, 0)
	V = divine_avatar_make(sun, T, null, 600)
	divine_avatar_check(V.gender == FEMALE && V.h_style == hair && V.s_tone == -40 && V.r_eyes == 225, "the avatar takes the chosen look")
	V.divine_avatar_end("time")
	divine_avatar_check(divine_look_set(sun, "eyes", null, "sunplayer") && !divine_look_of(sun)["eyes"], "a field can be cleared")
