// Crew round departments, posts and the duty roster (code/modules/crew_round)
// in a running world, with the Station Crew departments.
/obj/map_metadata/crew_fixture/New()
	return

/proc/crew_person(name, x)
	var/datum/mind/M = new(name)
	M.name = name
	var/mob/living/L = new /mob/living(locate(x, 1, 1))
	L.name = name
	L.real_name = name
	L.ckey = "crewprobe[ckey(name)]"
	M.current = L
	L.mind = M
	return M

/proc/crew_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "crew_result.txt")
		del(world)
		sleep(1)

/world
	hub = ""
	hub_password = ""
	maxx = 4
	maxy = 4
	maxz = 1
	fps = 20
	turf = /turf

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Crew fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "crew_result.txt")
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
	map = new /obj/map_metadata/crew_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	var/area/caribbean/nomads/semiarid/base = locate(/area/caribbean/nomads/semiarid)
	if (!base)
		base = new /area/caribbean/nomads/semiarid
	for (var/turf/T in world)
		ChangeArea(T, base)
		T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)

	var/datum/crew_roster/R = crew_roster_start(station_crew_departments())
	crew_check(R == crew_roster() && R.departments.len == 7 && R.department("security"), "a crew roster starts with the Station Crew departments")
	var/list/chain = R.authority_chain(R.department("security"))
	crew_check(chain.len == 3 && chain[1] == R.department("security") && chain[2] == R.department("service") && chain[3] == R.department("command"), "Security's chain runs Head of Security, Head of Personnel, Captain")
	var/datum/mind/captain = crew_person("Captain Kirk", 1)
	var/datum/mind/hop = crew_person("Ian", 2)
	var/datum/mind/hos = crew_person("Beepsky", 3)
	var/datum/mind/officer = crew_person("Officer", 4)
	var/datum/mind/newcomer = crew_person("Newcomer", 1)
	var/datum/mind/drifter = crew_person("Drifter", 2)
	R.join(captain, "command", TRUE)
	R.join(hop, "service", TRUE)
	var/datum/crew_member/head = R.join(hos, "security", TRUE)
	var/datum/crew_member/O = R.join(officer, "security", FALSE, list("security:Detective"))
	crew_check(head.post == "Head of Security" && hos.assigned_role == "Head of Security", "a head joins with the head's post")
	crew_check(O && !O.post && officer.assigned_role == "Security", "a crew member joins waiting for a post")
	crew_check(R.can_assign(hos, O) && !R.can_assign(hop, O) && !R.can_assign(captain, O) && !R.can_assign(officer, O), "only the present head hands out posts")
	crew_check(!R.can_assign(captain, head), "nobody hands a head a post")
	crew_check(!R.assign(O, "Chef", hos) && !O.post, "a post from another department is refused")
	crew_check(R.assign(O, "Warden", hos) && O.post == "Warden" && officer.assigned_role == "Warden" && O.assigned_by == "Beepsky", "the head gives a post")
	hos.current.stat = DEAD
	crew_check(R.deciding_member(R.department("security"))?.mind == hop && R.can_assign(hop, O) && !R.can_assign(hos, O), "the Head of Personnel stands in for an absent head")
	hop.current.stat = DEAD
	crew_check(R.can_assign(captain, O), "the Captain stands in when the Head of Personnel is absent too")
	crew_check(R.unassign(O, captain) && !O.post && officer.assigned_role == "Security", "a post can be taken away")
	crew_check(R.transfer(O, "medical", captain) && O.department == R.department("medical") && !O.post && officer.assigned_role == "Medical", "a member can be moved to another department")

	// The duty roster.
	var/datum/crew_member/N = R.join(newcomer, "security", FALSE, list("service:Clown", "security:Detective", "security:Janitor", "junk"))
	crew_check(R.grace_check(N) && N.grace_warned, "a member still waiting after the grace time is reported")
	crew_check(R.auto_assign(N) && N.post == "Detective" && N.assigned_by == "the duty roster", "the duty roster gives a waiting member their first choice")
	var/datum/crew_member/second_choice = R.join(crew_person("Second", 3), "security", FALSE, list("security:Detective", "security:Warden"))
	crew_check(R.auto_assign(second_choice) && second_choice.post == "Warden", "a wish somebody aboard already holds gives way to the next one ([second_choice.post])")
	var/datum/crew_member/only_choice = R.join(crew_person("Only", 3), "security", FALSE, list("security:Detective"))
	crew_check(R.auto_assign(only_choice) && only_choice.post == "Detective", "a single wish is granted even when somebody holds it")
	var/datum/crew_member/moved = R.join(crew_person("Moved", 3), "security", FALSE, list("medical:Chemist", "security:Warden"))
	R.transfer(moved, "medical", captain)
	crew_check(R.auto_assign(moved) && moved.post == "Chemist", "wishes for the new department count after a move")
	var/datum/crew_member/D = R.join(drifter, "supply")
	crew_check(R.auto_assign(D) && D.post == "Cargo Technician", "without a choice the duty roster gives the first post")
	var/datum/crew_member/next = R.join(crew_person("Next", 2), "supply")
	crew_check(R.auto_assign(next) && next.post == "Salvage Technician", "the next one without a choice gets a post nobody holds")

	// Wishes in the player's settings.
	var/datum/preferences/P = new /datum/preferences(null)
	P.client_ckey = "wishprobe"
	crew_check(isnull(P.crew_posts), "a new player has no wishes")
	crew_check(P.setup_crew_post("service:Cook", null) && P.setup_crew_post("service:Bartender", null) && P.setup_crew_post("security:Warden", null), "posts of this round can be wished for")
	crew_check(!P.setup_crew_post("service:Chef", null) && !P.setup_crew_post("nowhere:Cook", null) && !P.setup_crew_post("Cook", null) && !P.setup_crew_post(null, null) && P.crew_posts.len == 3, "nothing else can")
	var/list/service = crew_wished_posts(P.crew_posts, R.department("service"))
	crew_check(json_encode(service) == json_encode(list("Cook", "Bartender")), "wishes keep their order in each department ([json_encode(service)])")
	var/list/shown = P.crew_posts_setup_data()
	var/list/rows = shown["departments"]
	var/list/places = list()
	for (var/list/row in rows)
		for (var/list/post in row["posts"])
			if (post["place"])
				places += "[post["value"]]=[post["place"]]"
	crew_check(rows.len == 7 && json_encode(places) == json_encode(list("service:Bartender=2", "service:Cook=1", "security:Warden=1")), "the setup window numbers them ([json_encode(places)])")
	var/datum/preferences/loaded = new /datum/preferences(null)
	loaded.client_ckey = "wishprobe"
	loaded.load_preferences(list("wishprobe;crew_posts={[jointext(P.crew_posts, "|")]}", ""))
	crew_check(json_encode(loaded.crew_posts) == json_encode(P.crew_posts), "they load as they were saved ([json_encode(loaded.crew_posts)])")
	var/datum/mind/undecided = crew_person("Undecided", 2)
	var/datum/crew_member/U = R.join(undecided, "service", FALSE, P.crew_posts)
	crew_check(P.setup_crew_post("service:Cook", undecided.current) && json_encode(U.wished_posts()) == json_encode(list("Bartender")), "someone waiting for a post can change their mind")
	crew_check(json_encode(crew_wished_posts(P.crew_posts, R.department("service"))) == json_encode(list("Bartender")), "pressing a wish again takes it off")
	crew_check(!R.auto_assign(D) && !R.grace_check(D), "a member with a post is left alone")

	// The task board.
	var/datum/department/S = R.department("security")
	crew_check(R.add_task(S, "Patrol the arrivals dock", "Beepsky") && S.tasks.len == 1, "a head adds a task")
	crew_check(!R.add_task(S, "   ", "Beepsky"), "an empty task is refused")
	for (var/i in 2 to 12)
		R.add_task(S, "Task [i]", "Beepsky")
	crew_check(S.tasks.len == 12 && !R.add_task(S, "One too many", "Beepsky"), "the task board holds twelve tasks")
	crew_check(R.finish_task(S, 1, "Newcomer") && !R.finish_task(S, 1, "Newcomer") && !R.finish_task(S, 99, "Newcomer"), "a task is marked done once")
	R.clear_done_tasks(S)
	crew_check(S.tasks.len == 11, "clearing removes done tasks")

	// Alarms write their own tasks (alarm_tasks.dm).
	crew_check(!crew_alarm_task("Nobody", "air:Dock", "Find the leak", "Air alarm"), "an alarm for a department that is not aboard posts nothing")
	var/list/leak = crew_alarm_task("Security", "air:Dock", "Find the leak", "Air alarm")
	crew_check(leak && S.tasks.len == 12 && leak["by"] == "Air alarm", "an alarm posts its task")
	crew_check(crew_alarm_task("Security", "air:Dock", "Find the leak", "Air alarm") && S.tasks.len == 12, "the same alarm posts one task")
	crew_check(!crew_alarm_task("Security", "air:Brig", "Find the leak", "Air alarm"), "a board full of open tasks has no room for another")
	R.finish_task(S, 12, "Newcomer")
	leak = crew_alarm_task("Security", "air:Dock", "Find the leak", "Air alarm")
	crew_check(S.tasks.len == 12 && !leak["done"], "a task marked done too soon is written anew")
	R.finish_task(S, 1, "Newcomer")
	crew_check(crew_alarm_task("Security", "air:Brig", "Find the leak", "Air alarm") && S.tasks.len == 12, "done tasks make room for an alarm")
	crew_check(crew_alarm_over("Security", "air:Dock") == 1 && !crew_alarm_over("Security", "air:Dock") && S.tasks.len == 11, "the task goes when the fault is over")

	// The manifest and leaving.
	var/manifest = R.manifest_html()
	crew_check(findtext(manifest, "Captain Kirk") && findtext(manifest, "Detective") && findtext(manifest, "(absent)") && findtext(manifest, "Nobody."), "the crew manifest lists departments, posts and absent crew")
	crew_check(R.leave(drifter) && !R.member(drifter) && !R.leave(drifter), "a member can leave the roster")
	var/datum/crew_roster/second = crew_roster_start(station_crew_departments())
	crew_check(QDELETED(R) && crew_roster() == second && !second.members.len, "starting a new roster replaces the old one")

	text2file("PASS: departments, posts, stand-ins, the duty roster, the task board and the manifest all work", "crew_result.txt")
	del(world)
