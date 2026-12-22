// Isolated native test for alliances and the council (playable gods expansion, step 6).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_alliances_probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/divine_alliances_probe/New()
	return
var/divine_alliances_failures = 0
var/divine_alliances_runtime_error = FALSE
/proc/divine_alliances_check(condition, label)
	if (!condition)
		divine_alliances_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	divine_alliances_runtime_error = TRUE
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
		GLOB.nanomanager = new
		map = new /obj/map_metadata/divine_alliances_probe
		Master.start_timer_loop()
		divine_alliances_checks()
	catch(var/exception/e)
		divine_alliances_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = divine_alliances_failures, "runtime_error" = divine_alliances_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/divine_alliances_fund(god, amount)
	var/list/L = divine_reserve_load(TRUE)
	L[god] = list("charge" = amount, "fed" = 0, "day" = pantheon_today())
	account_whole_file_save(divine_reserve_path(), json_encode(L))

// god takes up a faith founded by an ordinary player.
/proc/faith_probe_make(god, name, x)
	var/mob/living/human/head = new(locate(x, 2, 1))
	head.ckey = "head[x]"
	head.real_name = "Head [x]"
	approved_list |= head.ckey
	head.complete_religion_founding(name, null, "Shamans", "Sun", "#000000", "#FFFFFF")
	if (!islist(faith_god_rules_cache))
		faith_god_rules_cache = list()
	faith_god_rules_cache[god] = faith_god_clean(list("rules" = list()))
	faith_god_take_up(god, name)

/proc/divine_alliances_checks()
	map.persistence = TRUE
	map.tribes = TRUE
	fdel("SQL/admins.txt")
	text2file("moonplayer;God;0|||", "SQL/admins.txt")
	load_admins(TRUE)
	divine_identities = list("moonplayer" = list("name" = "Pale Moon", "title" = "A"), "sunplayer" = list("name" = "Red Sun", "title" = "B"), "seaplayer" = list("name" = "Deep Sea", "title" = "C"))
	divine_identities_save()
	pantheon_data = null
	divine_reserve_data = null
	divine_reserve_pending = null
	var/moon = divine_book_key("Pale Moon")
	var/sun = divine_book_key("Red Sun")
	var/sea = divine_book_key("Deep Sea")
	for (var/god in list(moon, sun, sea))
		pantheon_god(god, TRUE)
		pantheon_touch(god, "[god]")
		divine_alliances_fund(god, 100)

	// Pledges.
	divine_alliances_check(!divine_pledge_set(sun, moon, 80, "sunplayer") && divine_means_of(moon) == 100, "nothing is pledged without an alliance")
	pantheon_want_relation(moon, sun, "allied", "moonplayer")
	divine_alliances_check(!divine_allied(moon, sun), "asking is not enough")
	pantheon_want_relation(sun, moon, "allied", "sunplayer")
	divine_alliances_check(divine_allied(moon, sun) && divine_pledge_set(sun, moon, 9999, "sunplayer") && divine_pledge_left(sun, moon) == god_balance_num("pledge_max", 300), "allies may pledge, up to the limit")
	divine_alliances_check(divine_means_of(moon) == 200, "an ally's help counts, as far as its reserve goes ([divine_means_of(moon)])")
	divine_pledge_set(sun, moon, 40, "sunplayer")
	pantheon_data = null
	divine_alliances_check(divine_pledge_left(sun, moon) == 40, "a pledge survives a restart")
	divine_alliances_check(divine_spend_shared(moon, 60, "moonplayer", "test an act", null) && divine_reserve_of(moon) == 70 && divine_reserve_of(sun) == 70 && divine_pledge_left(sun, moon) == 10, "an act is paid half and half ([divine_reserve_of(moon)], [divine_reserve_of(sun)], [divine_pledge_left(sun, moon)])")
	divine_alliances_check(divine_spend_shared(moon, 60, "moonplayer", "test an act", null) && divine_reserve_of(moon) == 20 && divine_reserve_of(sun) == 60 && !divine_pledge_left(sun, moon), "then only what is left of the pledge")
	divine_alliances_check(!divine_spend_shared(moon, 60, "moonplayer", "test an act", null) && divine_reserve_of(moon) == 20, "and nothing it can't pay")

	// Joint trials.
	approved_list = list()
	approved_list_ready = TRUE
	faith_probe_make(moon, "Moonwatch", 2)
	faith_probe_make(sun, "Sunwatch", 5)
	divine_alliances_check(("Moonwatch" in faith_god_faiths(moon)) && ("Sunwatch" in faith_god_faiths(sun)), "each god has a faith")
	var/list/T = divine_trial_post(moon, "Moonwatch", "burial", 3, "Lay them to rest.", list("kind" = "points", "amount" = 10), 2, null, "moonplayer")
	divine_alliances_check(islist(T) && divine_joint_refusal(moon, sea, T["id"]) == "you are not allied", "only an ally is asked")
	divine_alliances_check(divine_joint_ask(moon, sun, T["id"], "moonplayer") && !divine_joint_ask(moon, sun, T["id"], "moonplayer"), "asked once")
	pantheon_data = null
	var/list/asks = divine_joint_asks(sun)
	divine_alliances_check(asks.len == 1, "the request survives a restart")
	var/list/theirs = asks.len ? divine_joint_answer(sun, asks[1]["id"], "Sunwatch", "sunplayer") : null
	pantheon_data = null
	var/list/mine = divine_trials_open(moon)
	theirs = divine_trials_open(sun)
	divine_alliances_check(theirs.len == 1 && theirs[1]["need"] == 3 && theirs[1]["joint"] == moon && mine[1]["joint"] == sun && !divine_joint_asks(sun).len, "both faiths have the trial")
	divine_alliances_check(findtext(divine_trial_joint_text(mine[1]), "Red Sun"), "and it names the other god")

	// Joining a holy war.
	divine_alliances_check(findtext(divine_war_join_refusal(sun, moon), "no holy war"), "no war to join")
	pantheon_want_relation(moon, sea, "rival", "moonplayer")
	var/list/W = divine_war_declare(sea, moon, 3, "seaplayer")
	divine_alliances_check(islist(W) && !divine_at_war(sun, sea), "an ally is not at war by itself")
	divine_alliances_check(divine_war_join(sun, moon, "sunplayer") && divine_at_war(sun, sea) && divine_at_war(sea, sun) && !divine_at_war(sun, moon), "it joins, against the enemy only")
	pantheon_data = null
	W = divine_war_of(sun)
	divine_alliances_check(islist(W) && divine_war_side(W, sun) == "b", "and is still in it after a restart")
	divine_war_count(sun, sea, 1)
	divine_war_count(sea, sun, 1)
	divine_war_count(sun, sea, 1)
	W = divine_war_of(moon)
	divine_alliances_check(divine_war_sites(W, "b") == 2 && divine_war_sites(W, "a") == 1, "sites count for the side")
	divine_alliances_check(findtext(god_window_war_text(sun, W), "against Deep Sea") && findtext(god_window_war_text(sun, W), "2 to 1"), "its window says so ([god_window_war_text(sun, W)])")
	divine_alliances_check(divine_war_leave(sun, "sunplayer") && !divine_war_of(sun) && !divine_war_leave(moon, "moonplayer"), "it may leave, the one declared on may not")
	divine_war_join(sun, moon, "sunplayer")
	var/before = divine_reserve_of(sun)
	divine_war_end(W["id"], null, "time")
	var/list/L = pantheon_load(TRUE)
	divine_alliances_check(L["wars"][1]["winner"] == moon && divine_reserve_of(sun) == before && !divine_war_last_end(sun) && pantheon_relation(sun, sea) != "feud", "only those who began the war win or pay")

	// The council.
	divine_alliances_check(!divine_council() && !divine_council_refusal(moon), "no council yet")
	divine_alliances_check(!divine_council_call(moon, "words", "  ", "moonplayer"), "words are needed for a decision in words")
	divine_alliances_check(islist(divine_council_call(moon, "ease", null, "moonplayer")) && divine_council_act_m() == 1, "called, and nothing holds yet")
	divine_alliances_check(divine_council_refusal(sun) == "a council is already open", "one at a time")
	divine_council_vote(sun, "no", "sunplayer")
	divine_council_vote(sun, "yes", "sunplayer")
	divine_alliances_check(!!divine_council_open(), "a vote can change while it is open")
	divine_council_vote(sea, "no", "seaplayer")
	pantheon_data = null
	var/list/C = divine_council()
	divine_alliances_check(C["result"] == "passed" && divine_council_act_m() == 0.8 && divine_council_feed_m() == 1, "all have answered: it passed, and holds")
	divine_alliances_check(findtext(divine_council_refusal(sun), "less than 7 days"), "one a week")
	L = pantheon_load(TRUE)
	C = L["council"]
	C["at"] -= 8 * 864000
	C["rule_until"] = world.realtime - 1000000
	pantheon_save()
	divine_alliances_check(divine_council_act_m() == 1, "it ends")
	divine_alliances_check(islist(divine_council_call(sea, "truce", null, "seaplayer")), "a week later another")
	L = pantheon_load(TRUE)
	C = L["council"]
	C["until"] = world.realtime - 1000000
	pantheon_save()
	C = divine_council()
	divine_alliances_check(C["result"] == "failed" && !divine_council_rule("truce"), "one vote alone decides nothing")
	C["result"] = "passed"
	C["rule_until"] = world.realtime + 864000
	for (var/god in list(sun, sea))
		L["gods"][god] -= "war_ended"
	pantheon_want_relation(sun, sea, "rival", "sunplayer")
	divine_alliances_check(findtext(divine_war_refusal(sun, sea), "truce"), "a truce stops new holy wars")
	var/list/enabled = god_balance("enabled")
	enabled["council"] = FALSE
	enabled["alliances"] = FALSE
	divine_alliances_check(!divine_war_refusal(sun, sea) && findtext(divine_council_refusal(sun), "switched off") && !divine_allied(moon, sun), "kill switches")
	enabled["council"] = TRUE
	enabled["alliances"] = TRUE
	map.persistence = FALSE
	map.tribes = FALSE
	divine_alliances_check(!divine_allied(moon, sun) && divine_council_refusal(sun), "persistent worlds only")
