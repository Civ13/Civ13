// Headless probe of the saved football teams. Test-only: team_probe.py appends
// it to a temporary copy of civ13.dme with maps/special/football.dmm.
var/global/datum/football_team_probe/football_team_probe = new

/datum/football_team_probe
	var/list/checks = list()
	var/list/failures = list()

/datum/football_team_probe/New()
	if (!all_species || !all_species.len)
		makeDatumRefLists()
	if (!config)
		load_configuration()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	spawn(10)
		drive()

/// Records check name, passed when there are no problems.
/datum/football_team_probe/proc/report(name, list/problems, details)
	if (problems.len)
		failures += "[name]: [jointext(problems, "; ")]"
	else
		checks += list(list("check" = name, "details" = details))
	world.log << "[problems.len ? "FAIL" : "PASS"] [name] [jointext(problems, "; ")] [json_encode(details)]"

/// The teams as text: names and kits.
/datum/football_team_probe/proc/written(obj/map_metadata/football/MF)
	var/list/lines = list()
	for (var/key in MF.teams)
		var/list/team = MF.teams[key]
		var/line = "[key]: [team[1]]"
		for (var/kit in list("main uniform", "secondary uniform", "goalkeeper uniform"))
			var/list/colors = team[kit]
			for (var/part in colors)
				line += ", [kit] [part] [colors[part]]"
		lines += line
	return jointext(lines, "\n")

/datum/football_team_probe/proc/drive()
	while (!istype(map, /obj/map_metadata/football))
		sleep(5)
	sleep(50)
	var/obj/map_metadata/football/MF = map
	try
		run_checks(MF)
	catch (var/exception/e)
		failures += "[e.name] at [e.file]:[e.line]"
	fdel("result.json")
	text2file(json_encode(list("passed" = !failures.len, "failure" = jointext(failures, "; "), "checks" = checks)), "result.json")
	del(world)

/datum/football_team_probe/proc/run_checks(obj/map_metadata/football/MF)
	var/list/own_teams = MF.teams.Copy()
	var/list/problems = list()
	fdel("SQL/sports_teams.txt")

	// A player hands in three kits, the server restarts, and another player does the same.
	for (var/name in list("Probe Rovers", "Second Probe & Sons"))
		var/obj/item/clothing/under/football/custom/kit = new(null)
		var/list/T = list(name, 0)
		for (var/part in list("main", "secondary", "goalkeeper"))
			kit.shirt_color = "#1[part == "main" ? 1 : 2]3456"
			T["[part] uniform"] = kit.kit_colors()
		qdel(kit)
		MF.teams[name] = T
		var/before = written(MF)
		MF.save_teams()
		MF.teams = own_teams.Copy()
		MF.load_teams()
		if (written(MF) != before)
			problems += "after [name] the teams were [before] and came back as [written(MF)]"
	if (MF.teams.len != own_teams.len + 2)
		problems += "[MF.teams.len] teams"
	report("new team", problems, written(MF))

	problems = list()
	for (var/name in list("Unga Utd.", "unga utd.", "Probe Rovers"))
		if (!MF.team_name_taken(name))
			problems += "[name] can be taken again"
	if (MF.team_name_taken("Third Probe"))
		problems += "a free name is refused"
	report("taken names", problems, null)

	// What the old code left behind: every team but the newest without its name and kits.
	problems = list()
	fdel("SQL/sports_teams.txt")
	text2file("|||======", "SQL/sports_teams.txt")
	text2file("|||======", "SQL/sports_teams.txt")
	text2file("Newest|||shorts_color=0&shirt_color=%23123456===shirt_color=%23234567===shirt_color=%23345678", "SQL/sports_teams.txt")
	MF.teams = own_teams.Copy()
	MF.load_teams()
	for (var/name in own_teams + "Newest")
		var/list/team = MF.teams[name]
		if (!team || team[1] != name || !team["main uniform"]["shirt_color"] || team["main uniform"]["shorts_color"] == "0")
			problems += "[name] is missing or has no kit"
	if (MF.teams.len != own_teams.len + 1)
		problems += "[MF.teams.len] teams"
	report("damaged file", problems, written(MF))

	problems = list()
	var/kept = file2text("SQL/sports_teams.txt")
	var/obj/map_metadata/football/campaign/C = new(null)
	C.load_teams()
	C.save_teams()
	if (!C.teams || C.teams.len != 2 || !C.teams[C.team1] || !C.teams[C.team2])
		problems += "the campaign has the teams [json_encode(C.teams)]"
	if (file2text("SQL/sports_teams.txt") != kept)
		problems += "the campaign changed the saved teams"
	report("campaign", problems, written(C))
