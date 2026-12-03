// Isolated native smoke test for a god's might (clergy rebuild PR 7).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/god_ledger_probe.dm 300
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
/obj/map_metadata/god_ledger_probe/New()
	return
var/god_ledger_failures = 0
var/god_ledger_runtime_error = FALSE
/proc/god_ledger_check(condition, label)
	if (!condition)
		god_ledger_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	god_ledger_runtime_error = TRUE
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
		map = new /obj/map_metadata/god_ledger_probe
		Master.start_timer_loop()
		god_ledger_checks()
	catch(var/exception/e)
		god_ledger_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = god_ledger_failures, "runtime_error" = god_ledger_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/god_ledger_rows(count, faith, list/kept)
	. = list()
	for (var/i in 1 to count)
		.["acct[i]"] = list("c" = "c[i]", "i" = "i[i]", "faith" = faith, "worship" = 2, "kept" = (i % 2) ? kept.Copy() : list(), "draws" = i == 1 ? 3 : 0)

/proc/god_ledger_checks()
	map.persistence = FALSE
	map.tribes = TRUE
	var/god = divine_book_key("Sun Below")
	var/other = divine_book_key("Moon Above")
	var/mob/living/human/H = new(locate(5, 5, 1))
	H.ckey = "ledgerhead"
	H.complete_religion_founding("Ledger Faith", null, "Priests", "Sun", "#000000", "#FFFFFF")
	H.divine_patron = "Sun Below"
	H.taboo_stain = 30
	faith_god_rules_cache = list()
	faith_god_rules_cache[god] = faith_god_clean(list("rules" = list("no_taboo" = list(), "worship_weekly" = list("twice"), "stolen_power" = list("Encouraged"), "redemption" = list("penance")), "commandments" = list("Keep the fire."), "published" = world.realtime - 864000 * 5, "since" = list("no_taboo" = world.realtime - 864000 * 5, "worship_weekly" = world.realtime - 864000, "stolen_power" = world.realtime - 864000 * 5)))
	god_ledger_check(faith_god_take_up(god, "Ledger Faith"), "the god takes up the faith")
	var/today = god_might_today()
	var/list/history = list()
	for (var/d in 0 to 9)
		history["[today - 13 + d]"] = list("might" = 1.1 + d * 0.02, "own" = 1.1 + d * 0.015, "followers" = 4 + d, "seized" = d * 0.002, "lost" = 0, "kept" = list("no_taboo" = 0.5), "faiths" = list("Ledger Faith" = 3 + round(d / 2)), "rivals" = list("[other]" = d * 0.002))
	var/list/mine = list("regions" = list("here" = list("at" = world.realtime, "followers" = god_ledger_rows(12, "Ledger Faith", list("no_taboo", "worship_weekly", "stolen_power")))))
	mine["history"] = history
	mine["seized"] = list("[other]" = list("x" = 0.02, "at" = world.realtime))
	var/list/theirs = list("regions" = list("here" = list("at" = world.realtime, "followers" = god_ledger_rows(20, null, list()))))
	god_might_data = list()
	god_might_data[god] = mine
	god_might_data[other] = theirs
	god_might_read_at = world.realtime
	god_might_cache = list()
	var/datum/god_ledger/L = new(null, god)
	var/list/all = list()
	for (var/tab in list("overview", "requirements", "faiths", "houses", "stolen", "redemption"))
		L.tab = tab
		if (tab == "requirements")
			L.whatif = "cover_head"
			L.draft["cover_head"] = list()
		var/list/D = L.data()
		all[tab] = D
		god_ledger_check(islist(D[tab]), "the [tab] tab has its data")
	var/list/O = all["overview"]["overview"]
	god_ledger_check(O["might"] > 1 && O["parts"].len >= 3 && O["history"].len == 10, "overview: might, parts and 10 days of history")
	var/list/R = all["requirements"]["requirements"]
	god_ledger_check(R["changed"] && R["whatif"] && R["whatif"]["id"] == "cover_head" && islist(R["whatif"]["pros"]), "requirements: a draft change and its what-if")
	var/found = FALSE
	for (var/list/rule in R["rules"])
		if (rule["id"] == "no_taboo" && rule["published"] && rule["compliance"] == 0.5)
			found = TRUE
	god_ledger_check(found, "requirements: compliance is the share who kept it")
	god_ledger_check(all["faiths"]["faiths"]["faiths"].len == 1 && all["faiths"]["faiths"]["history"]["series"]["Ledger Faith"], "faiths: each faith and its members over time")
	god_ledger_check(all["stolen"]["stolen"]["stance"] == "Encouraged" && all["stolen"]["stolen"]["draws_made"] == 3 && all["stolen"]["stolen"]["rivals"].len == 1, "stolen power: stance, draws and rivals")
	god_ledger_check(all["redemption"]["redemption"]["bands"][3] == 1, "redemption: followers by Stain band")
	god_ledger_check(!findtext(json_encode(all), "acct1") && !findtext(json_encode(all), "ledgerhead"), "no follower account appears in the ledger")
	god_might_data[god]["history"] = null
	god_ledger_snapshot_all(god_might_data)
	god_ledger_check(islist(god_might_data[god]["history"]["[today]"]) && god_might_data[god]["history"]["[today]"]["faiths"]["Ledger Faith"] == 12, "a day's snapshot is taken")
	god_might_data[god]["history"]["[today - 20]"] = list("might" = 1)
	god_might_prune(god_might_data)
	god_ledger_check(!god_might_data[god]["history"]["[today - 20]"], "history keeps 14 days")
	god_ledger_check(findtext(god_ledger_page(), "@@DATA@@"), "the page has its data slot")
	text2file(god_ledger_json(all), "ledger_sample.json")
