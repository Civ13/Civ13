// Isolated native smoke test for the pantheon (staff gods plan PR 1).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/pantheon_probe.dm 300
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
/obj/map_metadata/pantheon_probe/New()
	return
var/pantheon_failures = 0
var/pantheon_runtime_error = FALSE
/proc/pantheon_check(condition, label)
	if (!condition)
		pantheon_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	pantheon_runtime_error = TRUE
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
		map = new /obj/map_metadata/pantheon_probe
		Master.start_timer_loop()
		pantheon_checks()
	catch(var/exception/e)
		pantheon_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = pantheon_failures, "runtime_error" = pantheon_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/pantheon_age(god, days)
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][divine_book_key(god)]
	row["last_played"] = world.realtime - days * 864000
	pantheon_save()

/proc/pantheon_checks()
	map.persistence = FALSE
	map.tribes = TRUE
	new /datum/admins("Host", R_ADMIN | R_PERMISSIONS, "sunplayer")
	new /datum/admins("Host", R_ADMIN, "moonplayer")
	new /datum/admins("Host", R_ADMIN, "spareadmin")
	divine_identities = list("sunplayer" = list("name" = "Sun Below", "title" = "The Deep"), "moonplayer" = list("name" = "Pale Moon", "title" = null))
	divine_identities_save()
	pantheon_data = null
	var/sun = divine_book_key("Sun Below")
	var/moon = divine_book_key("Pale Moon")
	// Existing divine names become pantheon records.
	var/list/gods = pantheon_all_gods()
	pantheon_check((sun in gods) && (moon in gods), "every divine name has a pantheon record")
	var/list/row = pantheon_god(sun, FALSE)
	pantheon_check(row && row["name"] == "Sun Below" && row["ethos"] == "balanced" && row["player"] == "sunplayer", "a new record starts balanced, played by its staff member")
	pantheon_check(pantheon_status(sun) == "active" && pantheon_god_awake(sun), "a new god is active")
	// Domains: fixed list, at most 3, no repeats.
	pantheon_set(sun, "domains", list("sea", "storms", "sea", "bogus", "night", "fire"), "sunplayer")
	row = pantheon_god(sun, FALSE)
	pantheon_check(row["domains"] ~= list("sea", "storms", "night"), "domains keep at most 3 from the fixed list")
	pantheon_check(!pantheon_set(sun, "ethos", "chaotic", "sunplayer") && pantheon_set(sun, "ethos", "malign", "sunplayer"), "ethos only from the fixed list")
	pantheon_check(!pantheon_set(sun, "colour", "<b>red</b>", "sunplayer") && pantheon_set(sun, "colour", "azure", "sunplayer"), "colour only from the fixed list")
	pantheon_check(pantheon_label_suffix(sun) == " (sea, storms, night)", "domains follow the name in the Pray list")
	var/list/choices = divine_god_choices()
	pantheon_check(choices["Sun Below, The Deep (sea, storms, night)"] == "Sun Below", "the Pray list shows domains")
	// The file survives a reload.
	pantheon_data = null
	row = pantheon_god(sun, FALSE)
	pantheon_check(row && row["ethos"] == "malign" && row["colour"] == "azure", "the pantheon is saved")
	// Sleep after 30 days unplayed; acting wakes it.
	pantheon_age(sun, 31)
	pantheon_check(pantheon_god_asleep(sun) && !pantheon_god_awake(sun), "30 days unplayed puts a god to sleep")
	pantheon_touch(sun, "sunplayer")
	pantheon_check(pantheon_status(sun) == "active", "acting as the god wakes it")
	var/woke = FALSE
	for (var/list/entry in divine_log_entries(sun, 5))
		if (entry["act"] == "woke")
			woke = TRUE
	pantheon_check(woke, "waking is logged")
	// A follower dreams of a silent god once a day.
	var/mob/living/human/H = new(locate(5, 5, 1))
	H.divine_patron = "Sun Below"
	pantheon_age(sun, 31)
	pantheon_check(!H.pantheon_silence_told, "nobody told yet")
	// Relations.
	pantheon_check(pantheon_relation(sun, moon) == "neutral", "gods start neutral")
	pantheon_check(pantheon_want_relation(sun, moon, "rival", "sunplayer") == "rival" && pantheon_relation(moon, sun) == "rival", "rival needs only one god")
	pantheon_check(pantheon_want_relation(sun, moon, "allied", "sunplayer") == "rival", "allied waits for the other god")
	pantheon_check(pantheon_want_relation(moon, sun, "allied", "moonplayer") == "allied", "allied when both ask")
	pantheon_check(pantheon_want_relation(moon, sun, "neutral", "moonplayer") == "neutral", "either god may step back to neutral")
	pantheon_set_feud(sun, moon, world.realtime + 864000, "sunplayer")
	pantheon_check(pantheon_want_relation(moon, sun, "neutral", "moonplayer") == "feud", "a holy war's feud cannot be stepped out of")
	var/list/L = pantheon_load(TRUE)
	var/list/rels = L["relations"]
	var/list/feud = rels[pantheon_pair(sun, moon)]
	feud["until"] = world.realtime - 10
	pantheon_save()
	pantheon_check(pantheon_relation(sun, moon) == "rival", "an ended feud leaves the gods rivals")
	// One staff member per god; handover keeps the god.
	pantheon_check(pantheon_player(moon) == "moonplayer", "the player is the staff member with its name")
	pantheon_check(!pantheon_handover(moon, "sunplayer", "moonplayer"), "a staff member who plays another god cannot take it")
	pantheon_check(pantheon_handover(moon, "spareadmin", "moonplayer") && pantheon_player(moon) == "spareadmin" && !divine_identity_of("moonplayer"), "a handover moves the god to its new player")
	row = pantheon_god(moon, FALSE)
	pantheon_check(row["player"] == "spareadmin", "the record notes the new player")
	// Fallen gods: out of the Pray list, faiths fall away, gifts sleep.
	H.complete_religion_founding("Probe Faith", null, "Shamans", "Sun", "#000000", "#FFFFFF")
	faith_change("Probe Faith", /proc/faith_god_set, sun, "taken up")
	pantheon_check(faith_god_of("Probe Faith") == sun && !H.faith_god_dormant(), "the faith has its god")
	pantheon_check(pantheon_fall(sun, "sunplayer") && pantheon_god_fallen(sun), "a god can fall")
	choices = divine_god_choices()
	pantheon_check(!("Sun Below" in choices.Copy()) && choices.len == 1, "a fallen god leaves the Pray list")
	pantheon_check(H.faith_god_dormant(), "a fallen god's gifts sleep")
	pantheon_check("its god has fallen silent" in faith_god_missing("Probe Faith", sun), "a fallen god's faith starts its grace")
	pantheon_check(!pantheon_touch(sun, "sunplayer"), "a fallen god cannot be woken by acting")
	pantheon_check(pantheon_restore(sun, "sunplayer") && pantheon_status(sun) == "active" && !H.faith_god_dormant(), "a fallen god can be restored")
	// Public lines never name players.
	var/text = jointext(pantheon_public_lines(), " ")
	pantheon_check(findtext(text, "Sun Below") && !findtext(text, "sunplayer") && !findtext(text, "spareadmin"), "the public list never names who plays a god")
	// The divine log is capped.
	god_balance_cache = list("log_max" = 50)
	for (var/i in 1 to 60)
		divine_log_add(sun, "sunplayer", "test", null, 0, "row [i]")
	pantheon_check(divine_log_load(TRUE).len == 50, "the divine log keeps at most log_max rows")
	var/list/newest = divine_log_entries(null, 1)
	pantheon_check(newest.len == 1 && newest[1]["detail"] == "row 60", "the log reads newest first")
	pantheon_check(!god_feature_enabled("favour"), "a feature missing from the balance file is off")
	god_balance_cache = null
	pantheon_check(god_feature_enabled("favour") && god_balance_num("sleep_days", 0) == 30, "the shipped balance file switches features on")
