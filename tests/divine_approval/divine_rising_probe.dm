// Isolated native test for rising to godhood (playable gods expansion, step 7).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_rising_probe.dm 300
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
/obj/map_metadata/divine_rising_probe/New()
	return
var/divine_rising_failures = 0
var/divine_rising_runtime_error = FALSE
/proc/divine_rising_check(condition, label)
	if (!condition)
		divine_rising_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	divine_rising_runtime_error = TRUE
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
		map = new /obj/map_metadata/divine_rising_probe
		Master.start_timer_loop()
		divine_rising_checks()
	catch(var/exception/e)
		divine_rising_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = divine_rising_failures, "runtime_error" = divine_rising_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/divine_rising_fund(god, amount)
	var/list/L = divine_reserve_load(TRUE)
	L[god] = list("charge" = amount, "fed" = 0, "day" = pantheon_today())
	account_whole_file_save(divine_reserve_path(), json_encode(L))

/proc/divine_rising_checks()
	map.persistence = TRUE
	map.tribes = TRUE
	fdel("SQL/admins.txt")
	text2file("moonplayer;God;0|||", "SQL/admins.txt")
	load_admins(TRUE)
	divine_identities = list("moonplayer" = list("name" = "Pale Moon", "title" = "A"))
	divine_identities_save()
	pantheon_data = null
	divine_reserve_data = null
	divine_reserve_pending = null
	approved_list = list("mira")
	approved_list_ready = TRUE
	var/moon = divine_book_key("Pale Moon")
	pantheon_god(moon)
	pantheon_touch(moon, "moonplayer")
	divine_rising_fund(moon, 1000)
	var/mob/living/human/H = new /mob/living/human(locate(5, 5, 1))
	H.real_name = "Mira"
	H.persistence_owner_ckey = "mira"
	H.divine_patron = "Pale Moon"
	human_mob_list |= H
	divine_rising_check(divine_rising_refusal(moon) == "you have no Champion", "only a Champion")
	divine_rising_check(divine_champion_set(moon, H, "moonplayer") && findtext(divine_rising_refusal(moon), "0 of 10 trials, 0 of 30 days"), "a new Champion has it all to do ([divine_rising_refusal(moon)])")
	divine_rising_note(moon, H)
	divine_rising_note(moon, H)
	pantheon_data = null
	divine_rising_check(divine_champion_of(moon)["trials"] == 1, "one trial a day counts, and is kept")
	var/list/L = pantheon_load(TRUE)
	L["gods"][moon]["champion"]["trials"] = 10
	pantheon_save()
	divine_rising_check(!divine_rising_call(moon, "moonplayer"), "trials alone are not enough")
	L = pantheon_load(TRUE)
	L["gods"][moon]["champion"]["since"] = world.realtime - 31 * 864000
	pantheon_save()
	divine_rising_check(!divine_rising_refusal(moon) && !divine_rising_answer_waits(H), "ready, and not yet called")
	divine_rising_check(divine_rising_call(moon, "moonplayer") && !divine_rising_call(moon, "moonplayer") && divine_rising_answer_waits(H), "called once, and the Champion can answer")
	divine_rising_check(!divine_rising_approve(moon, "staff"), "nothing to approve before the answer")
	divine_rising_check(!H.divine_rising_answer("Pale Moon", "sea") && !H.divine_rising_answer("Small Tide", "nonsense"), "not another god's name, nor a domain there isn't")
	divine_rising_check(H.divine_rising_answer("Small Tide", "sea") && !divine_rising_answer_waits(H), "answered")
	pantheon_data = null
	var/list/R = divine_rising_of(moon)
	divine_rising_check(islist(R) && R["god"] == "Small Tide" && !divine_god_role_has("mira"), "it waits for staff through a restart, and gives nothing yet")
	divine_rising_check(divine_rising_drop(moon, "staff", TRUE) && !divine_rising_of(moon) && islist(divine_champion_of(moon)), "refused: still Champion")
	divine_rising_call(moon, "moonplayer")
	H.divine_rising_answer("Small Tide", "sea")
	var/before = divine_reserve_of(moon)
	divine_rising_check(divine_rising_approve(moon, "staff") && before - divine_reserve_of(moon) == 500, "approved, at the patron's cost")
	pantheon_data = null
	divine_identities = null
	var/tide = divine_book_key("Small Tide")
	divine_rising_check(divine_minor_patron(tide) == moon && pantheon_player(tide) == "mira" && pantheon_status(tide) == "active", "a minor god stands, played by the Champion's player")
	divine_rising_check(divine_god_role_has("mira") && !admin_datums["mira"], "who plays as a god with no staff rights")
	divine_rising_check(!divine_champion_of(moon) && !H.divine_champion_god(), "and is no longer Champion")
	divine_rising_check(divine_allied(moon, tide), "the two are allied")
	divine_rising_check(divine_reserve_capacity(tide) == 400, "a small reserve")
	L = pantheon_load(TRUE)
	L["gods"][tide] -= "domains_at"
	pantheon_set(tide, "domains", list("sea", "war"), "mira")
	pantheon_data = null
	divine_rising_check(length(pantheon_god(tide, FALSE)["domains"]) == 1, "one domain")
	divine_rising_check(findtext(divine_rising_refusal(tide), "can't raise another"), "it raises no gods of its own")
	divine_rising_check(findtext(jointext(pantheon_public_lines(), " "), "a minor god under Pale Moon"), "altars tell of it")
	divine_rising_check(!!divine_person_refusal(H, "mira"), "its power can't touch its own character")
	pantheon_fall(tide, "staff")
	divine_rising_check(!divine_god_role_has("mira"), "retiring it takes the role away")
	pantheon_restore(tide, "staff")
	divine_rising_check(!!divine_god_role_has("mira"), "restoring gives it back")
	var/list/enabled = god_balance("enabled")
	enabled["rising"] = FALSE
	divine_rising_check(!divine_god_role_has("mira") && findtext(divine_rising_refusal(moon), "switched off"), "a kill switch")
	enabled["rising"] = TRUE
	map.persistence = FALSE
	map.tribes = FALSE
	divine_rising_check(findtext(divine_rising_refusal(moon), "persistent worlds"), "persistent worlds only")

/proc/divine_rising_answer_waits(mob/living/human/H)
	H.divine_champion_refresh_verbs()
	return (/mob/living/human/proc/divine_rising_answer_verb in H.verbs)
