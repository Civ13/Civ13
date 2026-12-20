// Antagonist teams: members who share objectives (boarding crews, cults).
// Teams live in their own repository until deleted, so the round-end report
// lists a team even after its last member is gone.

/// Returns the repository of every antagonist team this round, by team_id.
/proc/antagonist_team_repository()
	return repository("antagonist_teams", /datum/repository/antagonist_teams)

/datum/repository/antagonist_teams
	id_field = "team_id"

/datum/repository/antagonist_teams/make_backend()
	return new /datum/cache_backend/memory

/datum/team
	var/name = "team"
	var/team_id = null
	var/member_name = "member"
	var/list/datum/mind/members = list()
	// Shared objectives: every member answers for these.
	var/list/datum/objective/objectives = list()
	var/show_roundend_report = TRUE

/datum/team/New(starting_members)
	..()
	var/static/made = 0
	made++
	team_id = "team-[made]"
	antagonist_team_repository().add(src)
	if (islist(starting_members))
		for (var/datum/mind/M in starting_members)
			add_member(M)
	else if (istype(starting_members, /datum/mind))
		add_member(starting_members)

/datum/team/Destroy()
	antagonist_team_repository().remove(src)
	for (var/datum/antagonist/A in antagonist_roles())
		if (A.team == src)
			A.team = null
	members.Cut()
	objectives.Cut()
	return ..()

/datum/team/proc/add_member(datum/mind/M)
	if (istype(M))
		members |= M

/datum/team/proc/remove_member(datum/mind/M)
	members -= M

/datum/team/proc/is_solo()
	return members.len == 1

/// Adds a shared objective and tells every member.
/datum/team/proc/add_objective(datum/objective/O, quiet = FALSE)
	if (!istype(O) || (O in objectives))
		return null
	objectives += O
	O.team = src
	for (var/datum/mind/M in members)
		for (var/datum/antagonist/A in M.antag_datums)
			if (A.team == src)
				A.update_notes()
		if (!quiet && M.current)
			to_chat(M.current, SPAN_DANGER("New [name] objective: [O.explanation_text]"))
	return O

/// TRUE when every shared objective is complete (or there are none).
/datum/team/proc/succeeded()
	for (var/datum/objective/O in objectives)
		if (!O.check_completion())
			return FALSE
	return TRUE

/// The team's block in the round-end report.
/datum/team/proc/roundend_report()
	if (!show_roundend_report)
		return null
	var/list/report = list("<big><b>[name]</b></big>", "The [member_name]s were:")
	for (var/datum/mind/M in members)
		report += antagonist_player_line(M)
	if (objectives.len)
		var/n = 0
		for (var/datum/objective/O in objectives)
			n++
			report += "<b>Team objective [n]:</b> [O.explanation_text] [O.check_completion() ? "<span class='notice'>Done.</span>" : "<span class='warning'>Failed.</span>"]"
		report += succeeded() ? "<span class='notice'><b>The [name] succeeded.</b></span>" : "<span class='warning'><b>The [name] failed.</b></span>"
	return report.Join("<br>")
