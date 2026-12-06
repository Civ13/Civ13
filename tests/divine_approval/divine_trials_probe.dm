// Isolated native smoke test for trials, promotion and Champions (staff gods plan PR 5).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_trials_probe.dm 300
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
/obj/map_metadata/divine_trials_probe/New()
	return
var/divine_trials_failures = 0
var/divine_trials_runtime_error = FALSE
/proc/divine_trials_check(condition, label)
	if (!condition)
		divine_trials_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	divine_trials_runtime_error = TRUE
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
		map = new /obj/map_metadata/divine_trials_probe
		Master.start_timer_loop()
		divine_trials_checks()
	catch(var/exception/e)
		divine_trials_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = divine_trials_failures, "runtime_error" = divine_trials_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/divine_trials_checks()
	map.persistence = TRUE
	map.tribes = TRUE
	new /datum/admins("Host", R_ADMIN, "sunplayer")
	divine_identities = list("sunplayer" = list("name" = "Sun Below", "title" = "The Deep"))
	divine_identities_save()
	pantheon_data = null
	var/sun = divine_book_key("Sun Below")
	pantheon_god(sun)
	pantheon_touch(sun, "sunplayer")
	approved_list = list("p1", "p2", "p3", "p4")
	approved_list_ready = TRUE
	fdel(divine_reserve_path())
	divine_reserve_data = null
	divine_reserve_pending = null
	divine_reserve_feed(sun, 1000)
	var/mob/living/human/head = new(locate(2, 2, 1))
	head.ckey = "p4"
	head.real_name = "Ida Vale"
	head.complete_religion_founding("Sun Faith", null, "Shamans", "Sun", "#000000", "#FFFFFF")
	faith_god_rules_cache = list()
	faith_god_rules_cache[sun] = faith_god_clean(list("rules" = list()))
	faith_god_take_up(sun, "Sun Faith")
	divine_trials_check(("Sun Faith" in faith_god_faiths(sun)) && god_feature_enabled("trials") && god_balance_num("trials_open", 0) == 3, "the god holds the faith; trials on, 3 open")
	var/mob/living/human/A = new(locate(4, 4, 1))
	A.ckey = "p1"
	A.real_name = "Ash"
	A.religion = "Sun Faith"
	A.faith_set_rank("member")
	var/mob/living/human/B = new(locate(5, 4, 1))
	B.ckey = "p2"
	B.real_name = "Bo"
	B.religion = "Sun Faith"
	B.faith_set_rank("member")
	var/mob/living/human/U = new(locate(6, 4, 1))
	U.ckey = "unverified"
	U.religion = "Sun Faith"
	// Posting.
	var/list/T1 = divine_trial_post(sun, "Sun Faith", "offer", 10, "Bring gold.", list("kind" = "points", "amount" = 30), 1, null, "sunplayer")
	divine_trials_check(islist(T1) && divine_trials_open(sun, "Sun Faith").len == 1, "a trial is posted")
	divine_trials_check(!divine_trial_post(sun, "Moon Faith", "offer", 10, "", list("kind" = "none"), 1, null, "sunplayer"), "only to the god's own faiths")
	var/list/T2 = divine_trial_post(sun, "Sun Faith", "worship", 2, "", list("kind" = "rank"), 2, null, "sunplayer")
	var/obj/structure/altar/stone/alt = new(locate(8, 8, 1))
	alt.religion = "Sun Faith"
	var/list/T3 = divine_trial_post(sun, "Sun Faith", "pilgrimage", 1, "", list("kind" = "favour", "amount" = 1), 1, divine_trial_place(alt), "sunplayer")
	divine_trials_check(islist(T2) && islist(T3) && !divine_trial_post(sun, "Sun Faith", "judged", 1, "", list("kind" = "none"), 1, null, "sunplayer"), "no fourth open trial for a faith")
	// Offer trial: points past the daily cap.
	divine_trials_check(!divine_trial_note(U, "offer", 50, alt), "unverified members make no progress")
	divine_trials_check(!divine_trial_note(A, "offer", 6, alt), "progress counts")
	var/before = A.faith_points_now()
	divine_trials_check(divine_trial_note(A, "offer", 5, alt) == 1 && A.faith_points_now() - before == 30, "a fulfilled trial pays its points past the daily cap ([A.faith_points_now() - before])")
	divine_trials_check(!divine_trial_note(B, "offer", 50, alt), "a trial with all its winners is closed")
	// Worship trial: rank step.
	divine_trials_check(!divine_trial_note(A, "worship", 1, alt) && divine_trial_note(A, "worship", 1, alt) == 1 && A.faith_rank_now() == "novice", "worship trial: a step up in rank")
	// Pilgrimage: only at the named altar.
	var/obj/structure/altar/stone/other = new(locate(1, 8, 1))
	other.religion = "Sun Faith"
	divine_trials_check(!divine_trial_note(B, "pilgrimage", 1, other), "a pilgrimage elsewhere does not count")
	before = divine_reserve_of(sun)
	divine_trials_check(divine_trial_note(B, "pilgrimage", 1, alt) == 1 && B.divine_favour_tier(1) == 1 && divine_reserve_of(sun) < before, "a pilgrimage at the altar earns favour, paid from the reserve")
	// Judged and closing.
	divine_trials_check(divine_trial_close(sun, T2["id"], "sunplayer") && divine_trials_open(sun, "Sun Faith").len == 0, "a trial can be closed")
	var/list/T4 = divine_trial_post(sun, "Sun Faith", "judged", 1, "Keep the fast.", list("kind" = "none"), 2, null, "sunplayer")
	divine_trials_check(divine_trial_judge(sun, T4["id"], B, "sunplayer") && !divine_trial_judge(sun, T4["id"], B, "sunplayer"), "a god judges a deed done, once")
	divine_trials_check(!divine_trial_judge(sun, T4["id"], U, "sunplayer"), "never for the unverified")
	// Promotion.
	divine_trials_check(divine_promote(sun, A, "clergy", "sunplayer") && A.faith_rank_now() == "clergy", "the god raises a member to clergy")
	divine_trials_check(divine_promote(sun, A, "member", "sunplayer") && A.faith_rank_now() == "member", "and lowers them again")
	divine_trials_check(!divine_promote(sun, head, "member", "sunplayer") && head.faith_rank_now() == "head", "the head keeps the faith's succession")
	// Champion.
	divine_trials_check(divine_champion_refusal(sun, U) == "they are not Discord-verified", "a Champion must be verified")
	divine_trials_check(divine_champion_set(sun, A, "sunplayer") && A.divine_champion_god() == sun && !B.divine_champion_god(), "the god names a Champion")
	divine_trials_check(/mob/living/human/proc/divine_champion_echo in A.verbs, "only the Champion gets Echo your god")
	divine_trials_check(!(/mob/living/human/proc/divine_champion_echo in B.verbs), "others do not")
	divine_trials_check(findtext(A.divine_champion_examine(B), "Champion"), "members see the title on examine")
	divine_trials_check(!A.divine_champion_proclaim(sun), "nothing to echo before the god speaks")
	divine_voice_deliver(sun, "Rise!")
	divine_trials_check(A.divine_champion_proclaim(sun) && !A.divine_champion_proclaim(sun), "the Champion echoes the god's words once")
	divine_trials_check(divine_champion_set(sun, B, "sunplayer") && !A.divine_champion_god() && B.divine_champion_god() == sun && !(/mob/living/human/proc/divine_champion_echo in A.verbs), "one Champion per god")
	divine_trials_check(divine_champion_set(sun, null, "sunplayer") && !B.divine_champion_god(), "the Champion can be set aside")
