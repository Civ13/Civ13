// Station shift end (code/modules/station_shift/station_shift.dm) in a running
// world: alerts, the escape shuttle, the dock, the report and objectives.
/obj/map_metadata/shift_fixture/New()
	return

/proc/sh_person(name, x)
	var/datum/mind/M = new(name)
	M.name = name
	var/mob/living/L = new /mob/living(locate(x, 1, 1))
	L.name = name
	L.real_name = name
	L.ckey = "shprobe[ckey(name)]"
	M.current = L
	L.mind = M
	return M

/proc/sh_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "station_shift_result.txt")
		del(world)
		sleep(1)

/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	fps = 20
	turf = /turf

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Shift fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "station_shift_result.txt")
	del(world)
	sleep(1)
/world/New()
	OpenPort("none")
	generate_gameid()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	map = new /obj/map_metadata/shift_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	for (var/turf/T in world)
		T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)

	var/datum/crew_roster/R = crew_roster_start(station_crew_departments())
	var/datum/mind/captain = sh_person("Captain Vale", 1)
	var/datum/mind/cook = sh_person("Cook Abel", 2)
	var/datum/mind/tech = sh_person("Tech Brin", 3)
	var/datum/mind/medic = sh_person("Medic Cole", 4)
	R.join(captain, "command", TRUE)
	R.join(cook, "service", FALSE)
	R.join(tech, "engineering", FALSE)
	R.join(medic, "medical", FALSE)

	var/datum/station_shift/S = station_shift_start()
	sh_check(S.alert == "green" && S.shuttle == "idle", "a shift starts on green with the shuttle away")
	sh_check(S.ferry == "docked" && S.ferry_seconds() == 180, "a shift starts with the station shuttle docked for three minutes")
	deltimer(S.ferry_timer)
	sh_check(!S.ferry_departs() && S.ferry == "away" && S.ferry_seconds() == 120, "the station shuttle leaves and comes back in two minutes")
	sh_check(S.set_alert("blue", "Captain Vale") && S.alert == "blue" && !S.set_alert("blue") && !S.set_alert("purple"), "alert levels change once and only to known levels")

	sh_check(!S.call_shuttle("Captain Vale") && S.shuttle == "called" && S.arrive_at - world.time == 6000, "a called shuttle takes ten minutes")
	sh_check(S.ferry == "held" && !S.ferry_docks(), "calling the escape shuttle holds the station shuttle")
	sh_check(S.call_shuttle("Captain Vale"), "a shuttle on its way cannot be called again")
	sh_check(!S.recall_shuttle("Captain Vale") && S.shuttle == "idle", "a head can recall it early")
	sh_check(S.ferry == "away" && S.ferry_seconds() == 120, "a recall sends the station shuttle back on its trips")
	S.set_alert("red")
	S.call_shuttle("Captain Vale")
	sh_check(S.arrive_at - world.time == 3000, "on red alert it takes five minutes")
	S.called_at -= 10000
	S.arrive_at -= 2000
	sh_check(S.recall_shuttle("Captain Vale") && S.shuttle == "called", "a shuttle past half way cannot be recalled")
	deltimer(S.timer_id)
	S.shuttle = "idle"
	sh_check(S.central_command_call() && S.central_call && S.recall_shuttle("Captain Vale"), "Central Command's shuttle cannot be recalled")
	deltimer(S.timer_id)
	S.shuttle = "idle"
	S.vote_result("Keep working")
	sh_check(S.shuttle == "idle", "the crew voting to keep working calls nothing")
	S.vote_result("Call the shuttle")
	sh_check(S.shuttle == "called" && S.called_by == "crew vote", "the crew vote can call the shuttle")
	deltimer(S.timer_id)

	var/obj/structure/simple_door/key_door/anyone/singledoor/D = new(locate(3, 3, 1))
	D.escape_dock = TRUE
	D.escape_dock_register()
	sh_check(D.escape_dock_refuses(null) && !D.canOpen(captain.current), "dock doors stay shut until the shuttle docks")
	var/obj/structure/escape_dock/E = new(locate(5, 5, 1))
	E.width = 3
	E.height = 3
	sh_check(E.dock_turfs().len == 9, "the dock box covers its width and height")

	var/mob/living/human/shift_tester/on_board = new(locate(6, 6, 1))
	on_board.mind = cook
	cook.current = on_board
	var/mob/living/human/shift_tester/dead_aboard = new(locate(5, 5, 1))
	dead_aboard.mind = tech
	tech.current = dead_aboard
	dead_aboard.stat = DEAD
	var/mob/living/human/shift_tester/outside = new(locate(1, 8, 1))
	outside.mind = medic
	medic.current = outside

	human_mob_list |= list(on_board, dead_aboard, outside) // the tester skips New()
	var/datum/objective/escape/O = new
	O.owner = cook
	var/datum/objective/escape/O2 = new
	O2.owner = medic
	sh_check(D.escape_dock_refuses(on_board) && D.escape_dock_refuses(outside), "the hatches stay sealed for those inside and outside alike")
	// Everyone joined a while ago, except the newcomer who joined after the shuttle docked.
	for (var/datum/crew_member/CM in R.members)
		CM.joined_at -= 10000
	sh_check(S.shuttle_arrives() && S.shuttle == "docked" && !D.escape_dock_refuses(null), "the docked shuttle unlocks the dock doors")
	S.docked_at -= 5000
	var/datum/mind/newcomer = sh_person("Newcomer Fay", 6)
	R.join(newcomer, "service", FALSE)
	var/mob/living/human/shift_tester/fresh = new(locate(7, 7, 1))
	fresh.mind = newcomer
	newcomer.current = fresh
	human_mob_list |= fresh
	for (var/i in 1 to 50)
		if (!D.isSwitchingStates)
			break
		sleep(1)
	sh_check(!D.density && !D.isSwitchingStates, "the docked shuttle opens the dock doors")
	sh_check(S.shuttle_departs() && S.shuttle == "gone", "the shuttle leaves")
	for (var/i in 1 to 50)
		if (!D.isSwitchingStates)
			break
		sleep(1)
	sh_check(D.density && !D.isSwitchingStates, "the departing shuttle shuts the dock doors")
	sh_check((cook in S.escaped) && !(tech in S.escaped) && !(medic in S.escaped), "the living inside the dock escape, the dead and those outside do not")
	sh_check(!(newcomer in S.escaped), "a newcomer who joined after the shuttle docked does not leave with it")
	sh_check(station_crew_fate(cook, S) == "escaped" && station_crew_fate(medic, S) == "left behind" && station_crew_fate(tech, S) == "dead or gone", "each crew member's fate is told apart")
	sh_check(findtext(S.report, "Escaped: 1") && findtext(S.report, "Cook Abel") && findtext(S.report, "No antagonists"), "the report counts and names the crew")
	sh_check(O.check_completion() && !O2.check_completion(), "only those who got away complete the escape objective")
	sh_check(D.escape_dock_refuses(null), "once the shuttle has gone the dock shuts again")

	var/datum/antagonist/traitor/T = captain.add_antag_datum(/datum/antagonist/traitor)
	sh_check(T && istype(T.objectives[T.objectives.len], /datum/objective/escape), "with a shift running a traitor must escape")

	// Extended: no escape shuttle and no end; the station shuttle takes those aboard off the station.
	on_board.loc = locate(1, 6, 1) // the escapees are gone; clear the cabin
	fresh.loc = locate(2, 6, 1)
	var/datum/station_shift/X = station_shift_start(TRUE)
	sh_check(X.extended && X.shuttle == "idle" && X.ferry == "docked", "an extended shift starts with the station shuttle docked")
	sh_check(X.call_shuttle("Captain Vale") && X.recall_shuttle("Captain Vale") && X.shuttle == "idle", "on an extended shift nobody calls or recalls the shuttle")
	sh_check(!D.escape_dock_refuses(null), "the docked station shuttle opens its hatches")
	deltimer(X.ferry_timer)
	var/datum/mind/leaver = sh_person("Leaver Dane", 7)
	R.join(leaver, "service", FALSE)
	R.member(leaver).joined_at -= 10000
	var/mob/living/human/shift_tester/going = new(locate(6, 5, 1))
	going.mind = leaver
	leaver.current = going
	going.real_name = "Leaver Dane"
	var/mob/living/human/shift_tester/staying = new(locate(1, 7, 1))
	staying.mind = medic
	medic.current = staying
	X.docked_at -= 5000
	var/datum/mind/rider = sh_person("Rider Gil", 8)
	R.join(rider, "service", FALSE)
	var/mob/living/human/shift_tester/riding = new(locate(5, 6, 1))
	riding.mind = rider
	rider.current = riding
	human_mob_list |= list(going, staying, riding)
	sh_check(X.ferry_departs() == 1 && QDELETED(going) && !QDELETED(staying) && ("Leaver Dane" in X.departed), "those aboard leave the station, the rest stay")
	sh_check(!QDELETED(riding) && R.member(rider), "a newcomer who joined after it docked rides back in")
	sh_check(!R.member(leaver) && R.member(medic), "those who left are off the roster")
	sh_check(X.ferry == "away" && X.ferry_seconds() == 120 && D.escape_dock_refuses(null), "the station shuttle seals its hatches and comes back in two minutes")
	deltimer(X.ferry_timer)
	sh_check(X.ferry_docks() && X.ferry == "docked" && !X.report && !(ticker && ticker.finished), "it docks again and the shift goes on")
	deltimer(X.ferry_timer)

	// Extended hiring: the duty roster waits while someone aboard can hire.
	var/datum/mind/hopeful = sh_person("Hopeful Eve", 3)
	R.hire_only = TRUE
	var/datum/crew_member/HM = R.join(hopeful, "engineering", FALSE)
	sh_check(!R.auto_assign(HM) && !HM.post, "with a head aboard who can hire, nobody is handed a post")
	R.leave(captain)
	sh_check(R.auto_assign(HM) && HM.post, "with nobody aboard to hire, the duty roster gives the post")

	text2file("PASS: alerts, the shuttle, the dock and the report work", "station_shift_result.txt")
	del(world)

/mob/living/human/shift_tester/New()
	return

/mob/living/human/shift_tester/update_icons()
	return
