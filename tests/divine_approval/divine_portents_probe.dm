// Isolated native test for dreams, omens and prophecies (playable gods expansion, step 3).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_portents_probe.dm 300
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
/obj/map_metadata/divine_portents_probe/New()
	return
var/divine_portents_failures = 0
var/divine_portents_runtime_error = FALSE
/proc/divine_portents_check(condition, label)
	if (!condition)
		divine_portents_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	divine_portents_runtime_error = TRUE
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
		map = new /obj/map_metadata/divine_portents_probe
		Master.start_timer_loop()
		divine_portents_checks()
	catch(var/exception/e)
		divine_portents_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = divine_portents_failures, "runtime_error" = divine_portents_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/divine_portents_fund(god, amount)
	var/list/L = divine_reserve_load(TRUE)
	L[god] = list("charge" = amount, "fed" = 0, "day" = pantheon_today())
	account_whole_file_save(divine_reserve_path(), json_encode(L))

/proc/divine_portents_checks()
	map.persistence = TRUE
	map.tribes = TRUE
	fdel("SQL/admins.txt")
	text2file("godplayer;God;0|||", "SQL/admins.txt")
	load_admins(TRUE)
	divine_identities = list("godplayer" = list("name" = "Pale Moon", "title" = "The Watcher"))
	divine_identities_save()
	pantheon_data = null
	var/moon = divine_book_key("Pale Moon")
	pantheon_god(moon)
	pantheon_touch(moon, "godplayer")
	divine_reserve_data = null
	divine_reserve_pending = null
	approved_list = list("mira", "oren")
	approved_list_ready = TRUE
	divine_portents_check(magic_key_allowed("mira"), "the probe's followers are verified")
	divine_portents_check(findtext(divine_portent_refusal(moon, "dream"), "your reserve holds less"), "an empty reserve sends nothing")
	divine_portents_fund(moon, 500)

	// A dream to a follower in this land.
	var/mob/living/human/H = new /mob/living/human(locate(5, 5, 1))
	H.real_name = "Mira"
	H.persistence_owner_ckey = "mira"
	H.divine_patron = "Pale Moon"
	human_mob_list |= H
	divine_portents_check("mira|Mira" in god_flock_of(moon), "a follower here can be reached")
	var/before = divine_reserve_of(moon)
	divine_portents_check(divine_dream_send(moon, "mira|Mira", "Look under the old oak.", "godplayer") && divine_dreams_waiting(moon).len == 1, "a dream is sent")
	divine_portents_check(before - divine_reserve_of(moon) == divine_portent_cost("dream") && pantheon_daily_count(moon, "dream") == 1, "paid from the reserve and counted")
	divine_portents_check(!divine_dream_send(moon, "nobody|Nobody", "Hello.", "godplayer"), "not to someone who doesn't follow the god")
	divine_portents_check(divine_dream_refusal(moon, "godplayer|Self", "godplayer") != null, "nor to the god's own character")
	divine_portents_check(!divine_dream_send(moon, "mira|Mira", "   ", "godplayer"), "nor an empty one")
	divine_dream_send(moon, "mira|Mira", "Second.", "godplayer")
	divine_dream_send(moon, "mira|Mira", "Third.", "godplayer")
	divine_portents_check(!divine_dream_send(moon, "mira|Mira", "Fourth.", "godplayer"), "three at most wait for one person")
	pantheon_data = null
	divine_portents_check(divine_dreams_waiting(moon).len == 3, "dreams survive a restart")
	H.real_name = "Someone Else"
	divine_portents_check(!H.divine_dream(), "another character of the account doesn't dream them")
	H.real_name = "Mira"
	H.divine_patron = null
	divine_portents_check(!H.divine_dream() && divine_dreams_waiting(moon).len == 3, "nor someone who has left the god")
	H.divine_patron = "Pale Moon"
	H.divine_rested()
	divine_portents_check(!divine_dreams_waiting(moon).len, "waking from a sleep delivers them all")
	divine_portents_check(!H.divine_dream(), "once")

	// A follower who is away: known from the flock in the shared record.
	var/list/L = pantheon_load(TRUE)
	L["gods"][moon]["flock"] = list("oren|Oren" = world.realtime - 864000, "gone|Gone" = world.realtime - 40 * 864000)
	pantheon_save()
	pantheon_data = null
	divine_portents_check(("oren|Oren" in god_flock_of(moon)) && !("gone|Gone" in god_flock_of(moon)), "followers seen in the last month can be reached from any land")
	divine_portents_check(divine_dream_send(moon, "oren|Oren", "Come home.", "godplayer"), "a dream waits for someone away")
	L = pantheon_load(TRUE)
	L["gods"][moon]["dreams"][1]["until"] = world.realtime - 20000
	pantheon_save()
	divine_portents_check(!divine_dreams_waiting(moon).len, "a dream never dreamt fades")

	// Omens.
	divine_portents_check(divine_omens().len == 6, "six signs")
	divine_portents_check(isnull(divine_omen_show(moon, "nonsense", "godplayer")), "only a known sign")
	before = divine_reserve_of(moon)
	divine_portents_check(divine_omen_show(moon, "red", "godplayer") == 0 && before - divine_reserve_of(moon) == divine_portent_cost("omen"), "a sign is shown and paid for")
	divine_portents_check(isnull(divine_omen_show(moon, "gold", "godplayer")), "once a day")
	L = pantheon_load(TRUE)
	L["gods"][moon]["daily"] -= "omen"
	pantheon_save()
	divine_portents_check(findtext(divine_portent_refusal(moon, "omen"), "another sign"), "and not right after another over the same land")

	// Prophecies.
	var/list/P = divine_prophecy_speak(moon, "The river will take the bridge.", 90, "godplayer")
	divine_portents_check(islist(P) && round((P["until"] - world.realtime) / 864000, 1) == 30, "a prophecy is written down, a month ahead at most")
	divine_portents_check(length(H.divine_prophecy_lines()) == 1 && findtext(H.divine_prophecy_lines()[1], "is to come to pass by"), "a follower can read it at an altar ([H.divine_prophecy_lines()[1]])")
	H.divine_patron = null
	divine_portents_check(!length(H.divine_prophecy_lines()), "others can't")
	H.divine_patron = "Pale Moon"
	pantheon_data = null
	divine_portents_check(divine_prophecies_open(moon).len == 1, "it survives a restart")
	divine_portents_check(divine_prophecy_fulfil(moon, P["id"], "godplayer") && !divine_prophecy_fulfil(moon, P["id"], "godplayer"), "the god declares it fulfilled, once")
	divine_portents_check(findtext(H.divine_prophecy_lines()[1], "came to pass on"), "and it reads so")
	L = pantheon_load(TRUE)
	L["gods"][moon]["prophecies"] += list(list("id" = "late", "text" = "Snow in summer.", "until" = world.realtime - 20000))
	pantheon_save()
	divine_portents_check(!divine_prophecy_fulfil(moon, "late", "godplayer") && findtext(H.divine_prophecy_lines()[1], "did not come to pass"), "after its day it can't be declared")
	divine_portents_check(length(divine_log_entries(moon, 40)) >= 7, "every act is in the divine log")

	// Off switches and other worlds.
	var/list/enabled = god_balance("enabled")
	for (var/pair in list("dream" = "dreams", "omen" = "omens", "prophecy" = "prophecies"))
		var/feature = pair == "dream" ? "dreams" : (pair == "omen" ? "omens" : "prophecies")
		enabled[feature] = FALSE
		divine_portents_check(findtext(divine_portent_refusal(moon, pair), "switched off"), "[feature] have a kill switch")
		enabled[feature] = TRUE
	map.persistence = FALSE
	map.tribes = FALSE
	divine_portents_check(findtext(divine_portent_refusal(moon, "dream"), "persistent worlds"), "persistent worlds only")
