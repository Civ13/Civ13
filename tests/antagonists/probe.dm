// Antagonist roles, teams and objectives (code/modules/antagonists) in a
// running world.
/obj/map_metadata/antagonist_fixture/New()
	return

// Counts body-bound effects so the probe can see them move with the mind.
/datum/antagonist/probe_fixture
	name = "Probe Agent"
	roundend_category = "probe agents"
	admin_addable = FALSE
	var/applied = 0
	var/removed = 0
	var/mob/living/last_body = null

/datum/antagonist/probe_fixture/apply_innate_effects(mob/living/body)
	applied++
	last_body = body

/datum/antagonist/probe_fixture/remove_innate_effects(mob/living/body)
	removed++

/datum/antagonist/probe_fixture/incompatible_probe
	name = "Probe Rival"
	incompatible = list(/datum/antagonist/probe_fixture)

/proc/probe_person(name, x)
	var/datum/mind/M = new(name)
	M.name = name
	var/mob/living/L = new /mob/living(locate(x, 1, 1))
	L.name = name
	L.real_name = name
	M.current = L
	L.mind = M
	ticker.minds += M
	return M

/proc/antagonist_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "antagonist_result.txt")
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
	return "Antagonist fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "antagonist_result.txt")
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
	map = new /obj/map_metadata/antagonist_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	var/area/caribbean/nomads/semiarid/base = locate(/area/caribbean/nomads/semiarid)
	if (!base)
		base = new /area/caribbean/nomads/semiarid
	for (var/turf/T in world)
		ChangeArea(T, base)
		T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)

	if (!ticker)
		ticker = new /datum/controller/gameticker
	var/datum/mind/agent = probe_person("Agent", 1)
	var/datum/mind/victim = probe_person("Victim", 2)
	var/datum/mind/ally = probe_person("Ally", 3)

	// Giving a role.
	var/datum/antagonist/probe_fixture/role = agent.add_antag_datum(/datum/antagonist/probe_fixture)
	antagonist_check(istype(role) && role.owner == agent && (role in agent.antag_datums), "a mind takes a role")
	antagonist_check(antagonist_repository().get(role.antag_id) == role && (role in antagonist_roles()), "a new role is listed in the antagonist repository")
	antagonist_check(agent.special_role == "Probe Agent" && agent.is_antagonist() && agent.has_antag_datum(/datum/antagonist), "the mind reports its role")
	antagonist_check(role.applied == 1 && role.last_body == agent.current, "gaining a role applies its effects to the body")
	antagonist_check(isnull(agent.add_antag_datum(/datum/antagonist/probe_fixture)) && LAZYLEN(agent.antag_datums) == 1, "the same role cannot be held twice")
	antagonist_check(isnull(agent.add_antag_datum(/datum/antagonist/probe_fixture/incompatible_probe)) && LAZYLEN(agent.antag_datums) == 1, "an incompatible role is refused")

	// Objectives.
	var/datum/objective/assassinate/kill = new
	kill.target = victim
	kill.update_explanation_text()
	role.add_objective(kill, TRUE)
	antagonist_check(kill.owner == agent && kill.antagonist == role && findtext(kill.explanation_text, "Victim"), "an objective joins its role and names its target")
	antagonist_check(agent.notes[role.notes_title()] && findtext(jointext(agent.notes[role.notes_title()], " "), "Kill Victim"), "objectives are written into the character notes")
	var/datum/objective/protect/guard = new
	guard.target = ally
	guard.update_explanation_text()
	role.add_objective(guard, TRUE)
	antagonist_check(!kill.check_completion() && guard.check_completion() && !role.succeeded(), "a living target fails assassinate and passes protect")
	victim.current.stat = DEAD
	antagonist_check(kill.check_completion() && role.succeeded(), "a dead target completes assassinate")
	var/datum/objective/steal/loot = new
	loot.set_item(/obj/item/weapon/hammer, "the hammer")
	role.add_objective(loot, TRUE)
	antagonist_check(!loot.check_completion(), "steal fails while the item is elsewhere")
	var/obj/item/weapon/storage/box/box = new(agent.current)
	new /obj/item/weapon/hammer(box)
	antagonist_check(loot.check_completion(), "steal finds the item inside something carried")
	var/datum/objective/target_pick = new /datum/objective/assassinate
	target_pick.owner = agent
	var/datum/mind/picked = target_pick.find_target()
	antagonist_check(picked != agent && picked != victim, "a random target is never the owner or someone dead")
	qdel(target_pick)

	// Admin forcing.
	var/datum/objective/custom/note = new("Hold the bridge.")
	role.add_objective(note, TRUE)
	antagonist_check(!note.check_completion(), "a custom objective starts not done")
	note.admin_forced = TRUE
	note.completed = TRUE
	antagonist_check(note.check_completion(), "an admin can mark an objective done")
	guard.admin_forced = TRUE
	guard.completed = FALSE
	antagonist_check(!guard.check_completion(), "an admin can mark an objective not done")

	// Teams.
	var/datum/team/crew = new(null)
	crew.name = "Probe Crew"
	var/datum/antagonist/custom/mate = ally.add_antag_datum(/datum/antagonist/custom, crew)
	antagonist_check(mate && mate.team == crew && (ally in crew.members) && antagonist_team_repository().get(crew.team_id) == crew, "a role joins its team")
	var/datum/objective/survive/live = new
	crew.add_objective(live, TRUE)
	antagonist_check((live in mate.all_objectives()) && live.check_completion(), "team objectives belong to every member")
	ally.current.stat = DEAD
	antagonist_check(!live.check_completion() && !crew.succeeded(), "a dead member fails survive")

	// A new body.
	var/mob/living/old_body = agent.current
	var/mob/living/new_body = new /mob/living(locate(4, 1, 1))
	agent.transfer_to(new_body)
	antagonist_check(role.removed == 1 && role.applied == 2 && role.last_body == new_body, "a role follows its mind into a new body")

	// The round-end report.
	var/report = antagonist_roundend_report()
	antagonist_check(report && findtext(report, "Probe Agent") && findtext(report, "Probe Crew") && findtext(report, "Hold the bridge."), "the round-end report names roles, teams and objectives")
	antagonist_check(findtext(report, "The Probe Crew failed."), "the report says a team failed")

	// Removing roles.
	var/id = role.antag_id
	antagonist_check(agent.remove_antag_datum(/datum/antagonist/probe_fixture), "a role can be removed")
	antagonist_check(isnull(antagonist_repository().get(id)) && !agent.is_antagonist() && isnull(agent.special_role), "a removed role leaves the repository and the mind")
	antagonist_check(!agent.notes[role.notes_title()], "a removed role clears its notes")
	ally.remove_all_antag_datums()
	antagonist_check(!(ally in crew.members) && !ally.is_antagonist(), "remove_all_antag_datums clears every role and the team")
	qdel(crew)
	antagonist_check(!antagonist_roles().len && !antagonist_team_repository().all().len && isnull(antagonist_roundend_report()), "with nobody left the report is empty")
	qdel(old_body)

	text2file("PASS: roles, objectives, teams, body moves, admin forcing and the round-end report all work", "antagonist_result.txt")
	del(world)
