// Isolated native smoke test for a god's might (clergy rebuild PR 7).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/repo_theft_probe.dm 300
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
/obj/map_metadata/repo_theft_probe/New()
	return
var/repo_theft_failures = 0
var/repo_theft_runtime_error = FALSE
/proc/repo_theft_check(condition, label)
	if (!condition)
		repo_theft_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	repo_theft_runtime_error = TRUE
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
		map = new /obj/map_metadata/repo_theft_probe
		Master.start_timer_loop()
		repo_theft_checks()
	catch(var/exception/e)
		repo_theft_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = repo_theft_failures, "runtime_error" = repo_theft_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/repo_theft_repo(id, god, charge, capacity, keeper, x)
	var/obj/item/R = new /obj/item/weapon/branch(locate(x, 5, 1))
	R.magic_repo_id = id
	R.magic_repo_tier = 1
	R.magic_repo_skill = 100
	R.magic_repo_deity = god
	R.magic_repo_keepers = list(keeper)
	magic_repo_index[id] = R
	R.magic_repo_tick()
	R.magic_repo_capacity = capacity
	R.magic_repo_charge = charge
	return R

/proc/repo_theft_followers(count)
	. = list()
	for (var/i in 1 to count)
		.["acct[i]"] = list("c" = "c[i]", "i" = "i[i]", "faith" = null, "worship" = 0, "kept" = list())

/proc/repo_theft_checks()
	map.persistence = FALSE
	map.tribes = TRUE
	var/god = divine_book_key("Sun Below")
	var/other = divine_book_key("Moon Above")
	god_might_data = list()
	god_might_read_at = world.realtime
	god_might_cache = list()
	var/list/catalogue = faith_god_catalogue()
	repo_theft_check(catalogue["stolen_power"] && catalogue["stolen_uses"] && catalogue["stolen_targets"], "the god's catalogue offers the stolen power stance")
	repo_theft_check(god_rule_weight("stolen_power", list("Encouraged")) == 2 && god_rule_weight("stolen_power", list("Targeted")) == 2 && god_rule_weight("stolen_power", list("Forbidden")) == 0 && god_rule_weight("stolen_power", list("Tolerated")) == 0, "Encouraged and Targeted weigh 2, the others nothing")

	// Stances.
	faith_god_rules_cache = list()
	repo_theft_check(repo_theft_stance(god) == "Forbidden" && repo_theft_taboo(god, other) && !repo_theft_may_spend(god, other, "laws"), "Forbidden is the default: taboo, never spent")
	faith_god_rules_cache[god] = faith_god_clean(list("rules" = list("stolen_power" = list("Tolerated"), "stolen_uses" = list("laws", "upkeep"))))
	repo_theft_check(!repo_theft_taboo(god, other) && repo_theft_taboo(god, god) && repo_theft_may_spend(god, other, "laws") && !repo_theft_may_spend(god, other, "wards") && !repo_theft_encouraged(god, other), "Tolerated: not taboo, spent on the ticked kinds; one's own god is always taboo")
	faith_god_rules_cache[god] = faith_god_clean(list("rules" = list("stolen_power" = list("Encouraged"))))
	repo_theft_check(repo_theft_encouraged(god, other) && repo_theft_may_spend(god, other, "wards") && !repo_theft_may_spend(god, god, "wards"), "Encouraged: spent on everything")
	faith_god_rules_cache[god] = list("rules" = list("stolen_power" = list("Targeted"), "stolen_targets" = list(other)), "commandments" = list())
	repo_theft_check(repo_theft_encouraged(god, other) && !repo_theft_taboo(god, other) && repo_theft_taboo(god, "a third god") && repo_theft_may_spend(god, other, "laws") && !repo_theft_may_spend(god, "a third god", "laws"), "Targeted: encouraged against the named, forbidden against the rest")

	// Spending.
	faith_god_rules_cache = list()
	var/obj/item/R = repo_theft_repo("1-400001", god, 100, 500, "thiefkeeper", 2)
	R.magic_repo_stolen = list("[other]" = 40)
	repo_theft_check(ward_spendable(R, "laws") == 60 && !ward_spend(R, 70, "laws") && R.magic_repo_charge == 100, "forbidden stolen charge cannot pay ([ward_spendable(R, "laws")])")
	repo_theft_check(ward_spend(R, 50, "laws") && R.magic_repo_charge == 50 && R.magic_repo_stolen[other] == 40, "honest charge pays and the stolen stays ([json_encode(R.magic_repo_stolen)])")
	faith_god_rules_cache[god] = faith_god_clean(list("rules" = list("stolen_power" = list("Tolerated"), "stolen_uses" = list("laws"))))
	repo_theft_check(ward_spendable(R, "laws") == 50 && ward_spendable(R, "wards") == 10, "allowed stolen charge counts for its kinds only")
	repo_theft_check(ward_spend(R, 30, "laws") && R.magic_repo_charge == 20 && R.magic_repo_stolen[other] == 10, "allowed stolen charge is spent first ([json_encode(R.magic_repo_stolen)])")
	ward_drain(R, 10)
	repo_theft_check(R.magic_repo_charge == 10 && R.magic_repo_stolen[other] == 5, "a loss takes stolen and honest charge alike ([json_encode(R.magic_repo_stolen)])")
	R.magic_repo_stolen = list("[other]" = 50, "x" = "bad")
	R.magic_repo_stolen_fit()
	repo_theft_check(R.magic_repo_stolen.len == 1 && R.magic_repo_stolen[other] == 10, "the record is cleaned and never exceeds the charge")

	// A draw.
	faith_god_rules_cache = list()
	var/mob/living/human/H = new(locate(5, 5, 1))
	H.ckey = "thiefkeeper"
	H.divine_patron = "Sun Below"
	var/obj/item/D = repo_theft_repo("1-400002", god, 0, 1000, H.magic_key(), 4)
	var/obj/item/T = repo_theft_repo("1-400003", other, 1000, 2000, "victimkeeper", 6)
	var/room = H.magic_draw_room(T, D)
	repo_theft_check(room == 50, "a draw takes 5% of the charge ([room])")
	repo_theft_check(H.magic_draw_apply(T, D, room) == 50 && T.magic_repo_charge == 950 && D.magic_repo_charge == 50 && D.magic_repo_stolen[other] == 50, "the charge moves 1 to 1 and is marked stolen")
	repo_theft_check(H.faith_broke_within("stolen_power"), "under Forbidden the draw breaks the rule")
	world.log << "taboo act recorded at [H.taboo_last_act_at]"
	repo_theft_check(H.faith_days_sum("draws") == 1 && islist(god_might_days_clean(H.faith_days)["[god_might_today()]"]) && god_might_days_clean(H.faith_days)["[god_might_today()]"]["draws"] == 1, "draws are counted by day and travel")
	T.magic_repo_today["draw:[H.magic_key()]"] = 3
	repo_theft_check(istext(H.magic_draw_room(T, D)), "three draws a day per drawer")
	T.magic_repo_today["draw:[H.magic_key()]"] = 0
	T.magic_repo_today["drawn"] = 400
	repo_theft_check(istext(H.magic_draw_room(T, D)), "no repository loses more than a quarter of its charge a day")
	repo_theft_check(istext(H.magic_draw_room(D, D)), "one's own repository is not drawn from")

	// Seized might.
	god_might_data = list("[other]" = list("regions" = list("here" = list("at" = world.realtime, "followers" = repo_theft_followers(40)))))
	account_whole_file_save(god_might_path(), json_encode(god_might_data))
	god_might_cache = list()
	god_might_read_at = world.realtime
	var/gain = god_might_seize(god, other, 1)
	repo_theft_check(abs(gain - 0.015) < 0.0001, "a full draw seizes 2% of the victim's bonus ([gain])")
	god_might_cache = list()
	god_might_read_at = world.realtime
	var/list/A = god_might_of(god)
	var/list/B = god_might_of(other)
	repo_theft_check(A["seized"] > 0 && A["might"] > 1 && B["lost"] > 0 && B["might"] < B["own"], "the thief's god gains what the victim's loses ([json_encode(A)] [json_encode(B)])")
	repo_theft_check(findtext(god_seized_line(god), "might seized") && findtext(god_seized_line(other), "might lost"), "both gods see the shift")
	god_might_data[god]["seized"][other] = list("x" = 0.9, "at" = world.realtime - 864000 * 2 - 10)
	god_might_cache = list()
	repo_theft_check(abs(god_seized_now(god_might_data[god]["seized"][other]) - 0.4) < 0.001, "two quiet days fade it to four ninths")
	A = god_might_of(god)
	B = god_might_of(other)
	repo_theft_check(abs(A["seized"] - 0.4) < 0.001 && abs(B["lost"] - 0.375) < 0.006, "the victim never loses more than half its own bonus ([A["seized"]] [B["lost"]])")
	god_might_data[god]["seized"][other] = list("x" = 0.8, "at" = world.realtime)
	god_might_cache = list()
	repo_theft_check(god_might_of(god)["seized"] == 0.5, "a god holds at most +0.5x")
	var/list/L = list("[god]" = list("seized" = list("[other]" = list("x" = 0.1, "at" = world.realtime))), "gone" = list("seized" = list("[other]" = list("x" = 0.0001, "at" = world.realtime))))
	god_might_prune(L)
	repo_theft_check(L[god] && !L["gone"], "a god holding seized might stays in the file; a faded seizure is dropped")
