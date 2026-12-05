// Isolated native smoke test for the divine voice (staff gods plan PR 2).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_voice_probe.dm 300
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
/obj/map_metadata/divine_voice_probe/New()
	return
var/divine_voice_failures = 0
var/divine_voice_runtime_error = FALSE
/proc/divine_voice_check(condition, label)
	if (!condition)
		divine_voice_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	divine_voice_runtime_error = TRUE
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
		map = new /obj/map_metadata/divine_voice_probe
		Master.start_timer_loop()
		divine_voice_checks()
	catch(var/exception/e)
		divine_voice_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = divine_voice_failures, "runtime_error" = divine_voice_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/divine_voice_checks()
	map.persistence = FALSE
	map.tribes = TRUE
	new /datum/admins("Host", R_ADMIN, "sunplayer")
	divine_identities = list("sunplayer" = list("name" = "Sun Below", "title" = "The Deep"))
	divine_identities_save()
	pantheon_data = null
	var/sun = divine_book_key("Sun Below")
	pantheon_god(sun)
	// Daily cap, counted in the shared file.
	divine_voice_check(pantheon_daily_count(sun, "voice") == 0, "no voice used yet")
	divine_voice_check(pantheon_daily_use(sun, "voice", 2) && pantheon_daily_use(sun, "voice", 2), "uses under the cap count")
	divine_voice_check(!pantheon_daily_use(sun, "voice", 2) && pantheon_daily_count(sun, "voice") == 2, "the cap refuses a third use")
	pantheon_data = null
	divine_voice_check(pantheon_daily_count(sun, "voice") == 2, "the count is saved")
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][sun]
	row["daily"]["voice"]["day"] = pantheon_today() - 1
	pantheon_save()
	divine_voice_check(pantheon_daily_count(sun, "voice") == 0 && pantheon_daily_use(sun, "voice", 2), "a new day starts the count again")
	// Colour.
	divine_voice_check(pantheon_colour_hex(sun) == "#d4a017", "gold when no colour is set")
	pantheon_set(sun, "colour", "azure", "sunplayer")
	divine_voice_check(pantheon_colour_hex(sun) == "#3b7dd8", "the god's own colour")
	// Envelopes from other regions.
	divine_voice_check(divine_voice_envelope(list("rank" = "divine-voice:sun below")) && divine_voice_envelope(list("rank" = "divine-pantheon")), "voice and pantheon envelopes are recognised")
	divine_voice_check(!divine_voice_envelope(list("rank" = "Admin")) && !divine_voice_envelope(list("rank" = "x divine-voice:sun below")) && !divine_voice_envelope(list()), "ordinary admin chat is not")
	divine_voice_check(divine_voice_receive(list("rank" = "divine-voice:sun below", "message" = "Hear me"), "north") == 0, "a known god's voice is delivered (nobody here to hear it)")
	divine_voice_check(divine_voice_receive(list("rank" = "divine-voice:nobody", "message" = "Hear me"), "north") == FALSE, "an unknown god's voice is dropped")
	divine_voice_check(!divine_voice_outbound("Sun Below", "sunplayer", "hi", "divine-pantheon"), "nothing is queued without linked regions")
	// Name matching.
	divine_voice_check(divine_text_names("Praise be to Sun Below!", sun), "the name as words is found")
	divine_voice_check(!divine_text_names("the sun belowdecks", sun), "a name inside a longer word is not")
	divine_voice_check(divine_text_names("sun below, hear me", sun) && !divine_text_names("hello", sun), "start of text and absence")
	// Alerts: off by default; followers only; rate limited.
	var/mob/living/human/H = new(locate(5, 5, 1))
	H.ckey = "speaker1"
	H.real_name = "Ida"
	divine_alert_gods = null
	divine_voice_check(!divine_alert_list().len, "name alerts are off by default")
	pantheon_set(sun, "alerts", "followers", "sunplayer")
	divine_voice_check(divine_alert_list()[sun] == "followers", "a god can turn alerts on")
	divine_alert_next = null
	H.divine_name_heard("Sun Below take me")
	divine_voice_check(!divine_alert_next || !divine_alert_next["[sun]|speaker1"], "followers-only alerts skip non-followers")
	H.divine_patron = "Sun Below"
	H.divine_name_heard("Sun Below take me")
	var/first = divine_alert_next ? divine_alert_next["[sun]|speaker1"] : 0
	divine_voice_check(first > world.time, "a follower saying the name raises an alert")
	H.divine_name_heard("Sun Below again")
	divine_voice_check(divine_alert_next["[sun]|speaker1"] == first, "a second alert within a minute is held back")
	pantheon_set(sun, "alerts", "off", "sunplayer")
	divine_voice_check(!divine_alert_list().len, "alerts can be turned off")
	divine_voice_check(!pantheon_set(sun, "alerts", "loud", "sunplayer"), "only known alert modes")
	// Pantheon membership: staff with a god.
	divine_voice_check(!divine_pantheon_members().len, "no staff online here")
	divine_voice_check(god_balance_num("voice_daily", 0) == 6 && god_feature_enabled("voice"), "the balance file sets 6 voices a day")
