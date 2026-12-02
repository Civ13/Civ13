// Isolated native smoke test for a god's might (clergy rebuild PR 7).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/god_might_probe.dm 300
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
/obj/map_metadata/god_might_probe/New()
	return
var/god_might_failures = 0
var/god_might_runtime_error = FALSE
/proc/god_might_check(condition, label)
	if (!condition)
		god_might_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	god_might_runtime_error = TRUE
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
		map = new /obj/map_metadata/god_might_probe
		Master.start_timer_loop()
		god_might_checks()
	catch(var/exception/e)
		god_might_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = god_might_failures, "runtime_error" = god_might_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/god_might_fake_followers(count, list/kept = null, faith = null, worship = 0)
	. = list()
	for (var/i in 1 to count)
		.["acct[i]"] = list("c" = "c[i]", "i" = "i[i]", "faith" = faith, "worship" = worship, "kept" = kept ? kept.Copy() : list())

/proc/god_might_checks()
	map.persistence = FALSE
	map.tribes = TRUE
	var/god = divine_book_key("Sun Below")
	// No worshippers: 1x.
	god_might_data = list()
	god_might_read_at = world.realtime
	god_might_cache = list()
	god_might_check(magic_god_might(god) == 1, "a god with no worshippers has no might")
	// 4 followers: 1.25x; duplicates by computer count once.
	var/list/F = god_might_fake_followers(4)
	F["alt"] = list("c" = "c1", "i" = "other", "faith" = null, "worship" = 0, "kept" = list())
	god_might_data = list("[god]" = list("regions" = list("here" = list("at" = world.realtime, "followers" = F))))
	god_might_cache = list()
	var/list/M = god_might_of(god)
	god_might_check(M["followers"] == 4 && M["might"] == 1.25, "4 followers give 1.25x and an alt on the same computer is not counted ([M["might"]])")
	// A stale region entry is ignored.
	god_might_data = list("[god]" = list("regions" = list("old" = list("at" = world.realtime - 864001, "followers" = god_might_fake_followers(10)))))
	god_might_cache = list()
	god_might_check(magic_god_might(god) == 1, "entries over a day old are ignored")
	// 13 followers, many martyrs: the cap.
	god_might_data = list("[god]" = list("regions" = list("here" = list("at" = world.realtime, "followers" = god_might_fake_followers(40))), "martyrs" = list("m1" = world.realtime)))
	god_might_cache = list()
	M = god_might_of(god)
	god_might_check(M["base"] == 1.75, "might is capped at 1.75x")
	// Strictness counts kept rules after the grace.
	faith_god_rules_cache = list()
	faith_god_rules_cache[god] = faith_god_clean(list("rules" = list("no_taboo" = list(), "cover_head" = list()), "published" = world.realtime - 864000 * 4, "since" = list("no_taboo" = world.realtime - 864000 * 4, "cover_head" = world.realtime)))
	var/list/half = god_might_fake_followers(2, list("no_taboo", "cover_head"))
	var/list/other = god_might_fake_followers(4, list())
	for (var/key in other)
		half["x[key]"] = other[key]
		half["x[key]"]["c"] = "x[key]"
		half["x[key]"]["i"] = "x[key]"
	god_might_check(abs(god_strictness(god, half) - 1) < 0.01, "a heavy rule kept by a third counts 1, a rule still in its grace counts 0 ([god_strictness(god, half)])")
	// Since: a tightened rule starts again; an unchanged one keeps its start.
	var/list/row = list("rules" = list("worship_weekly" = list("once"), "no_taboo" = list()), "since" = list("worship_weekly" = 100, "no_taboo" = 100), "published" = 100)
	var/list/since = god_rules_since(row, list("worship_weekly" = list("twice"), "no_taboo" = list()))
	god_might_check(since["no_taboo"] == 100 && since["worship_weekly"] > 100, "tightening restarts the grace, an unchanged rule keeps its start")
	since = god_rules_since(row, list("worship_weekly" = list("once")))
	god_might_check(since["worship_weekly"] == 100, "loosening keeps counting at once")
	god_might_check(god_rule_weight("worship_weekly", list("twice")) == 2 && god_rule_weight("worship_weekly", list("once")) == 1, "worship weight follows how often")
	// Conduct on the character.
	var/mob/living/human/H = new(locate(5, 5, 1))
	H.ckey = "mightfollower"
	H.complete_religion_founding("Might Faith", null, "Shamans", "Sun", "#000000", "#FFFFFF")
	H.divine_patron = "Sun Below"
	faith_god_rules_cache[god] = faith_god_clean(list("rules" = list("no_harm_member" = list(), "worship_weekly" = list("twice"))))
	var/mob/living/human/V = new(locate(6, 5, 1))
	V.religion = "Might Faith"
	god_conduct_hit(V, H)
	god_might_check(H.faith_broke_within("no_harm_member"), "hurting a fellow member breaks the rule")
	var/list/catalogue = faith_god_catalogue()
	god_might_check(!H.god_kept("worship_weekly", list("twice"), catalogue["worship_weekly"]), "no worship this week breaks the weekly rule")
	H.faith_note_worship()
	H.faith_note_worship()
	god_might_check(H.god_kept("worship_weekly", list("twice"), catalogue["worship_weekly"]), "two sessions keep it")
	var/list/D = H.region_travel_divine()
	god_might_check(islist(D["faith_days"]) && D["faith_days"]["[god_might_today()]"]["worship"] == 2, "the days travel")
	god_might_check(!god_might_days_clean(list("bogus" = list())), "bad days are dropped")
	// Might scales what a god feeds into a repository.
	god_might_data = list("[god]" = list("regions" = list("here" = list("at" = world.realtime, "followers" = god_might_fake_followers(4)))))
	god_might_cache = list()
	var/obj/item/R = new /obj/item/weapon/branch(locate(8, 8, 1))
	R.magic_repo_id = "1-300001"
	R.magic_repo_tier = 1
	R.magic_repo_skill = 100
	R.magic_repo_deity = god
	R.magic_repo_keepers = list("mightfollower")
	magic_repo_index[R.magic_repo_id] = R
	R.magic_repo_tick()
	var/added = ward_refill(R, 8, "rite")
	god_might_check(added == 10, "a 1.25x god feeds 10 for 8 ([added])")
	god_might_check(ward_refill(R, 8, "vigil") == 8, "sources that are not a god's gift are not scaled")
