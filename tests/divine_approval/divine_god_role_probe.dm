// Isolated native smoke test for the God role: players who play a god with no staff rights.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_god_role_probe.dm 300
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
/obj/map_metadata/god_role_probe/New()
	return
var/god_role_failures = 0
var/god_role_runtime_error = FALSE
/proc/god_role_check(condition, label)
	if (!condition)
		god_role_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	god_role_runtime_error = TRUE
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
		map = new /obj/map_metadata/god_role_probe
		Master.start_timer_loop()
		god_role_checks()
	catch(var/exception/e)
		god_role_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = god_role_failures, "runtime_error" = god_role_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/god_role_write_admins(text)
	fdel("SQL/admins.txt")
	text2file(text, "SQL/admins.txt")

/proc/god_role_checks()
	map.persistence = FALSE
	map.tribes = TRUE
	god_role_write_admins("staffgod;Host;[R_ADMIN | R_PERMISSIONS]|||\ngodplayer;God;0|||\nsecondgod;God;0|||")
	load_admins(TRUE)
	god_role_check(!isnull(admin_ranks["God"]) && admin_ranks["God"] == 0, "the God rank loads from config with no rights")
	god_role_check(divine_god_role_has("godplayer") && divine_god_role_has("secondgod"), "God-rank players join the God role")
	god_role_check(!admin_datums["godplayer"] && !admin_datums["secondgod"], "a God-rank player gets no admin datum")
	god_role_check(admin_datums["staffgod"] && !divine_god_role_has("staffgod"), "staff keep their admin datum and are not in the God role")
	god_role_check(!divine_god_role_has("nobody") && !divine_god_role_has(null), "anyone else is not in the God role")
	god_role_check(findtext(file2text("SQL/admins.txt"), "godplayer;God;0|||"), "tidying the admins file keeps the God rank")
	god_role_check(divine_identity_is_staff("godplayer") && divine_identity_is_staff("staffgod") && !divine_identity_is_staff("nobody"), "God-role players count as playing a god")
	god_role_check(!divine_client_allowed(null) && !divine_staff_client(null), "no client, no divine rights")

	// Staff give the God-role player a god; it shows in the Pray list.
	divine_identities = list("staffgod" = list("name" = "Sun Below", "title" = "The Deep"))
	divine_identities_save()
	pantheon_data = null
	god_role_check(divine_set_identity("godplayer", "Pale Moon", "The Watcher") && pantheon_god("Pale Moon"), "a God-role player can be given a new god")
	var/moon = divine_book_key("Pale Moon")
	god_role_check(pantheon_player(moon) == "godplayer", "the pantheon names the God-role player as its player")
	var/list/choices = divine_god_choices()
	god_role_check(choices["Pale Moon, The Watcher"] == "Pale Moon", "players can pray to a God-role player's god")
	god_role_check(divine_label_for(moon) == "Pale Moon, The Watcher", "the god's full name shows")
	// Handover to the second God-role player.
	god_role_check(pantheon_handover(moon, "secondgod", "staffgod") && pantheon_player(moon) == "secondgod" && !divine_identity_of("godplayer"), "staff can hand a god to another God-role player")
	god_role_check(!pantheon_handover(moon, "nobody", "staffgod"), "a god can't go to someone without staff or God rank")

	// Log lines for a God-role player hide keys and detail.
	var/list/row = list("god" = moon, "act" = "favoured", "at" = world.realtime, "region" = "gaia", "by" = "secondgod", "target" = "victimckey", "detail" = "victimckey asked", "cost" = 25)
	var/staff_line = divine_log_line(row)
	var/god_line = divine_log_line(row, FALSE)
	god_role_check(findtext(staff_line, "victimckey") && findtext(staff_line, "secondgod"), "staff log lines keep keys")
	god_role_check(!findtext(god_line, "victimckey") && !findtext(god_line, "secondgod") && findtext(god_line, "favoured") && findtext(god_line, "cost 25"), "God-role log lines drop keys and detail")

	// Their prayer line carries no key, karma or staff links.
	var/mob/living/human/H = new /mob/living/human(locate(5, 5, 1))
	H.real_name = "Mira"
	H.ckey = null
	var/text = divine_god_prayer_text(H, "Pale Moon, The Watcher", "reply", "help me")
	god_role_check(findtext(text, "Mira") && findtext(text, "divine_reply=") && findtext(text, "Answer") && !findtext(text, "_src_=holder") && !findtext(text, "adminplayeropts"), "a God-role prayer line has only the name and an Answer link")
	god_role_check(!findtext(divine_god_prayer_text(H, null, null, "hi"), "<a "), "no link when there is nothing to answer")
	god_role_check(istype(divine_god_links(), /datum/divine_god_links) && divine_god_links() == divine_god_links(), "one link datum, made on first use")

	// Taking the rank away ends the role and the god's place in the Pray list.
	god_role_write_admins("staffgod;Host;[R_ADMIN | R_PERMISSIONS]|||\ngodplayer;God;0|||")
	load_admins(TRUE)
	god_role_check(!divine_god_role_has("secondgod") && divine_god_role_has("godplayer"), "a reload drops players who lost the God rank")
	god_role_check(!divine_identity_is_staff("secondgod") && !pantheon_player(moon), "a god whose player lost the rank has no player")
	choices = divine_god_choices()
	god_role_check(!(("Pale Moon, The Watcher") in choices), "it leaves the Pray list")
	god_role_check(divine_god_role_remove("godplayer") && !divine_god_role_has("godplayer") && !divine_god_role_remove("godplayer"), "remove takes a player out once")
	god_role_check(divine_god_role_add("Some Body") && divine_god_role_has("somebody"), "add stores the ckey")
