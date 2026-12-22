// Isolated native smoke test for holy wars, defiler marks and the restore rite (staff gods plan PR 6).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_war_probe.dm 300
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
/obj/map_metadata/divine_war_probe/New()
	return
var/divine_war_failures = 0
var/divine_war_runtime_error = FALSE
/proc/divine_war_check(condition, label)
	if (!condition)
		divine_war_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	divine_war_runtime_error = TRUE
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
		map = new /obj/map_metadata/divine_war_probe
		Master.start_timer_loop()
		divine_war_checks()
	catch(var/exception/e)
		divine_war_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = divine_war_failures, "runtime_error" = divine_war_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/divine_war_checks()
	map.persistence = TRUE
	map.tribes = TRUE
	new /datum/admins("Host", R_ADMIN, "sunplayer")
	new /datum/admins("Host", R_ADMIN, "moonplayer")
	divine_identities = list("sunplayer" = list("name" = "Sun Below", "title" = "The Deep"), "moonplayer" = list("name" = "Moon Above", "title" = "The High"))
	divine_identities_save()
	pantheon_data = null
	var/sun = divine_book_key("Sun Below")
	var/moon = divine_book_key("Moon Above")
	pantheon_god(sun)
	pantheon_god(moon)
	pantheon_touch(sun, "sunplayer")
	pantheon_touch(moon, "moonplayer")
	approved_list = list("p1", "p2", "p3", "p4", "p5")
	approved_list_ready = TRUE
	fdel(divine_reserve_path())
	divine_reserve_data = null
	divine_reserve_pending = null
	divine_reserve_feed(moon, 1000)
	var/mob/living/human/sh = new(locate(1, 1, 1))
	sh.ckey = "p4"
	sh.real_name = "Sun Head"
	sh.complete_religion_founding("Sun Faith", null, "Shamans", "Sun", "#000000", "#FFFFFF")
	var/mob/living/human/mh = new(locate(1, 2, 1))
	mh.ckey = "p5"
	mh.real_name = "Moon Head"
	mh.complete_religion_founding("Moon Faith", null, "Shamans", "Moon", "#000000", "#FFFFFF")
	faith_god_rules_cache = list()
	faith_god_rules_cache[sun] = faith_god_clean(list("rules" = list()))
	faith_god_rules_cache[moon] = faith_god_clean(list("rules" = list()))
	faith_god_take_up(sun, "Sun Faith")
	faith_god_take_up(moon, "Moon Faith")
	divine_war_check(faith_god_of("Sun Faith") == sun && faith_god_of("Moon Faith") == moon, "each god holds its faith")
	var/mob/living/human/A = new(locate(4, 4, 1))
	A.ckey = "p1"
	A.real_name = "Ash"
	A.religion = "Sun Faith"
	var/mob/living/human/B = new(locate(5, 4, 1))
	B.ckey = "p2"
	B.real_name = "Bo"
	B.religion = "Moon Faith"
	var/mob/living/human/C = new(locate(6, 4, 1))
	C.ckey = "p3"
	C.real_name = "Cy"
	// Declaring.
	divine_war_check(god_feature_enabled("holy_war") && god_balance_num("war_days", 0) == 7 && god_balance_num("war_pause_days", 0) == 14, "balance file: 7 days, 14 days' pause")
	divine_war_check(findtext(divine_war_refusal(sun, moon), "rival"), "rival status first")
	pantheon_want_relation(sun, moon, "rival", "sunplayer")
	divine_war_check(pantheon_relation(sun, moon) == "rival" && !divine_war_refusal(sun, moon), "rivals may go to war")
	var/list/W = divine_war_declare(sun, moon, 30, "sunplayer")
	divine_war_check(islist(W) && divine_at_war(sun, moon) && divine_at_war(moon, sun) && abs(W["until"] - W["since"] - 7 * 864000) < 1000, "a war is declared, at most 7 days")
	divine_war_check(divine_war_refusal(moon, sun) == "one of you is already at war", "one war at a time")
	// Altars broken in war: excused and counted; the ruin stays.
	var/obj/structure/altar/stone/ma = new(locate(8, 8, 1))
	ma.religion = "Moon Faith"
	divine_war_check(ma.divine_altar_broken(A) && !A.divine_marked_by(moon), "breaking an enemy altar in war is excused, with no mark")
	var/obj/structure/altar_ruin/R = locate() in locate(8, 8, 1)
	divine_war_check(R && R.ruin_religion == "Moon Faith" && R.ruin_type == "[ma.type]", "a ruin is left")
	divine_war_check(divine_war_of(sun)["taken_a"] == 1, "the site counts as taken")
	pantheon_data = null
	divine_war_check(divine_at_war(sun, moon) && divine_war_of(sun)["taken_a"] == 1, "a war and its count survive a restart")
	divine_war_check(divine_war_draw(sun, moon, 100) && !divine_war_draw(sun, null, 100), "a draw from the enemy is excused")
	// Restore rite.
	var/obj/item/stack/material/gold/G = new(locate(8, 7, 1))
	B.put_in_hands(G)
	divine_war_check(!A.divine_restore(R), "only the ruin's own faith can restore it")
	divine_war_check(B.divine_restore_finish(R, G, text2path(R.ruin_type)) && QDELETED(R) && QDELETED(G), "the rite restores the altar and takes the offering")
	var/obj/structure/altar/stone/back = locate() in locate(8, 8, 1)
	divine_war_check(back && back.religion == "Moon Faith", "the altar of the faith stands again")
	divine_war_check(divine_war_of(sun)["taken_a"] == 0, "a restored site is taken back")
	ma = back
	ma.divine_altar_broken(A)
	// Champions' challenge.
	A.divine_challenge_with = B
	B.divine_challenge_with = A
	A.divine_challenge_until = world.time + 100
	B.divine_challenge_until = world.time + 100
	divine_war_check(A.divine_in_challenge() && B.divine_in_challenge() && !C.divine_in_challenge(), "a challenge pairs the two Champions")
	A.divine_challenge_until = world.time - 1
	divine_war_check(!A.divine_in_challenge(), "a challenge runs out")
	divine_war_check(findtext(divine_challenge_refusal(A, B), "Champion"), "only Champions challenge")
	// The war ends by time: the god with more sites taken wins.
	var/sun_before = divine_reserve_of(sun)
	var/moon_before = divine_reserve_of(moon)
	var/list/L = pantheon_load(TRUE)
	for (var/list/X in L["wars"])
		X["until"] = world.realtime - 1
	pantheon_save()
	divine_war_check(!divine_war_of(sun) && !divine_at_war(sun, moon), "the war ends when its time is up")
	divine_war_check(divine_war_might_bonus(sun) == 1 && divine_war_might_bonus(moon) == 0, "the winner gets +1 might score")
	divine_war_check(divine_reserve_of(sun) - sun_before > 0 && moon_before - divine_reserve_of(moon) == round(moon_before * 0.1), "10% of the loser's reserve goes to the winner")
	divine_war_check(pantheon_relation(sun, moon) == "feud", "both go to feud")
	pantheon_data = null
	pantheon_want_relation(sun, moon, "rival", "sunplayer")
	divine_war_check(divine_war_might_bonus(sun) == 1 && divine_war_last_end(moon) > 0, "the bonus and the pause survive a restart")
	divine_war_check(divine_war_refusal(sun, moon) != null, "no new war during the pause")
	// Defiler marks outside war.
	var/obj/structure/altar/stone/sa = new(locate(10, 8, 1))
	sa.religion = "Sun Faith"
	divine_war_check(!sa.divine_altar_broken(C) && C.divine_marked_by(sun), "outside war, breaking an altar marks the defiler")
	divine_war_check(!sa.divine_altar_broken(A) && !A.divine_marked_by(sun), "never for the faith's own")
	divine_war_check(findtext(C.divine_marks_examine(A), "defiled"), "members sense the mark")
	divine_war_check(!C.divine_marks_examine(B), "others do not")
	divine_war_check(divine_favour_refusal(sun, C, -1, "sunplayer") == null, "the god may disfavour its defiler")
