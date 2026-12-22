// Isolated native test for the god's window (playable gods expansion, step 2).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/god_window_probe.dm 300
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
/obj/map_metadata/god_window_probe/New()
	return
var/god_window_failures = 0
var/god_window_runtime_error = FALSE
/proc/god_window_check(condition, label)
	if (!condition)
		god_window_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	god_window_runtime_error = TRUE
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
		map = new /obj/map_metadata/god_window_probe
		Master.start_timer_loop()
		god_window_checks()
	catch(var/exception/e)
		god_window_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = god_window_failures, "runtime_error" = god_window_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// Every button in the sections as "action:value", with "!" in front when disabled.
/proc/god_window_buttons(list/sections)
	. = list()
	for (var/list/S in sections)
		var/list/found = list()
		found += S["buttons"]
		for (var/list/I in S["items"])
			found += I["buttons"]
		for (var/list/R in S["rows"])
			found += R["buttons"]
		for (var/list/B in found)
			. += "[B["disabled"] ? "!" : ""][B["action"]]:[B["id"]]"

/proc/god_window_checks()
	map.persistence = TRUE
	map.tribes = TRUE
	fdel("SQL/admins.txt")
	text2file("staffgod;Host;[R_ADMIN | R_PERMISSIONS]|||\ngodplayer;God;0|||", "SQL/admins.txt")
	load_admins(TRUE)
	divine_identities = list("staffgod" = list("name" = "Sun Below", "title" = "The Deep"), "godplayer" = list("name" = "Pale Moon", "title" = "The Watcher"))
	divine_identities_save()
	pantheon_data = null
	var/moon = divine_book_key("Pale Moon")
	var/sun = divine_book_key("Sun Below")
	pantheon_god(moon)
	pantheon_god(sun)
	pantheon_touch(moon, "godplayer")
	pantheon_touch(sun, "staffgod")
	divine_reserve_data = null
	divine_reserve_pending = null

	var/datum/god_window/W = new
	// Without a claim there is nothing to do but take one up.
	var/list/S = W.sections(null, "godplayer")
	var/list/B = god_window_buttons(S)
	god_window_check(("tool:Speak as a god" in B) && !("tab:acts" in B) && !("tab:staff" in B), "without a god, only Speak as a god")
	god_window_check(findtext(json_encode(S), "Pale Moon, The Watcher"), "and who the player is")

	// Every tab draws, and offers only declared actions and listed tools.
	var/list/declared = W.ui_actions("main")
	var/list/seen_tools = list()
	for (var/id in god_window_tabs(moon, FALSE))
		W.tab = id
		S = W.sections(moon, "godplayer")
		B = god_window_buttons(S)
		for (var/line in B)
			var/list/half = splittext(replacetext(line, "!", ""), ":")
			if (!(half[1] in declared))
				god_window_check(FALSE, "[id] sends the undeclared action [half[1]]")
			if (half[1] == "tool")
				seen_tools += half[2]
		god_window_check(W.tab == id && ("tab:[id]" in B), "the [id] tab draws")
		god_window_check(!findtext(json_encode(S), "staffgod"), "the [id] tab names no staff key")
	for (var/tool in list("Set my divine name", "Tend repositories", "List the stained", "Heteromorph forms", "Offerings of the self"))
		god_window_check(!(tool in seen_tools), "a God-role player isn't offered [tool]")
	W.tab = "staff"
	W.sections(moon, "godplayer")
	god_window_check(W.tab == "today", "a God-role player can't stay on the staff tab")
	W.staff = TRUE
	W.tab = "staff"
	god_window_check("tool:Tend repositories" in god_window_buttons(W.sections(moon, "staffgod")), "staff get their tools")
	W.staff = FALSE

	// Followers.
	var/mob/living/human/H = new /mob/living/human(locate(5, 5, 1))
	H.real_name = "Mira"
	H.name = "Mira"
	H.persistence_owner_ckey = "miraplayer"
	H.divine_patron = "Pale Moon"
	human_mob_list |= H
	W.tab = "followers"
	S = W.sections(moon, "godplayer")
	B = god_window_buttons(S)
	god_window_check(findtext(json_encode(S), "Mira") && ("favour:\ref[H]" in B) && ("teach:\ref[H]" in B), "a follower is listed with what the god can do")
	god_window_check(!("answer:\ref[H]" in B), "no Speak button for someone who is away")
	god_window_check(!findtext(json_encode(S), "no player"), "a God-role player sees no key")
	god_window_check(!findtext(json_encode(S), "miraplayer"), "nor any account in the buttons")
	god_window_check(!length(god_window_followers(sun)), "another god's window doesn't list them")

	// Prayers heard.
	for (var/i in 1 to 12)
		god_window_prayer_heard("Pale Moon", H, "prayer &#39;[i]&#39;")
	var/list/heard = god_window_prayers[moon]
	god_window_check(heard.len == 10, "the last ten prayers are kept")
	W.tab = "prayers"
	S = W.sections(moon, "godplayer")
	var/text = json_encode(S)
	god_window_check(findtext(text, "'12'") && !findtext(text, "'2'") && ("answer:\ref[H]" in god_window_buttons(S)), "newest kept, as plain text, with an Answer button")
	god_window_check(findtext(text, "'12'") < findtext(text, "'11'"), "newest first")
	H.divine_patron = null
	god_window_check("invite:\ref[H]" in god_window_buttons(W.sections(moon, "godplayer")), "someone who follows no god can be invited")
	H.divine_patron = "Sun Below"
	B = god_window_buttons(W.sections(moon, "godplayer"))
	god_window_check(!("invite:\ref[H]" in B) && !("answer:\ref[H]" in B), "another god's follower can be neither")
	qdel(H)
	god_window_check(findtext(json_encode(W.sections(moon, "godplayer")), "Mira"), "a prayer outlives the one who prayed")

	// Acts and their prices.
	W.tab = "acts"
	god_window_check(findtext(json_encode(W.sections(moon, "godplayer")), "Choose your domains first"), "no domains, no acts")
	pantheon_set(moon, "domains", list("night", "healing"), "godplayer")
	S = W.sections(moon, "godplayer")
	text = json_encode(S)
	god_window_check(("!act:night" in god_window_buttons(S)) && findtext(text, "Not now: your reserve holds less than"), "an act the reserve can't pay is off, and says why")
	var/list/L = divine_reserve_load()
	L[moon] = list("charge" = 500, "fed" = 0, "day" = pantheon_today())
	account_whole_file_save(divine_reserve_path(), json_encode(L))
	S = W.sections(moon, "godplayer")
	god_window_check(("act:night" in god_window_buttons(S)) && ("act:healing" in god_window_buttons(S)) && ("rite:cure" in god_window_buttons(S)), "with a full reserve they are on")
	for (var/act in divine_acts())
		if (!length(divine_act_about(act)))
			god_window_check(FALSE, "[act] says what it does")

	// Other gods.
	W.tab = "gods"
	B = god_window_buttons(W.sections(moon, "godplayer"))
	god_window_check(("stand_allied:[sun]" in B) && ("!stand_neutral:[sun]" in B), "standing with another god, the current one off")
	pantheon_want_relation(sun, moon, "allied", "staffgod")
	god_window_check(findtext(json_encode(W.sections(moon, "godplayer")), "Asks to be allied with you"), "an ask shows")
	god_window_check(pantheon_want_relation(moon, sun, "allied", "godplayer") == "allied" && !god_window_asks(sun, moon), "and is gone once agreed")

	// Closed to anyone else.
	god_window_check(W.ui_act("tab", list("value" = "acts"), null, null) == TRUE && W.tab == "gods", "a press by nobody does nothing")
	qdel(W)
