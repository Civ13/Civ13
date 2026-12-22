// Station threats: what works against the crew this shift (Station Crew).
//
// A few minutes into a shift the map draws one threat from the
// /datum/station_threat kinds the crew aboard is large enough for. When a
// threat cannot start after all (nobody wants to play it, no way aboard) the
// draw goes on without it, and an empty station is tried again later.
//
// A new threat is a subtype: set weight and min_crew and write begin().
// Threats played by people from outside the station ask for them with
// station_outsiders_ask() and give each a body with station_outsider_body().

#define STATION_OFFER_SECONDS 30
#define STATION_OFFER_ROUNDS 3

/datum/station_threat
	var/name = "Threat"
	// How often this threat is drawn against the others that could run.
	var/weight = 0
	// The smallest crew aboard it runs against.
	var/min_crew = 0

/// TRUE when this threat can run against crew people on this map.
/datum/station_threat/proc/can_run(crew)
	return weight > 0 && crew >= min_crew

/// Starts the threat. Returns TRUE once it is under way. May sleep while players answer an offer.
/datum/station_threat/proc/begin(crew)
	return FALSE

/// The line admins and the log get when this threat starts.
/datum/station_threat/proc/admin_note()
	return "Station Crew: this shift's threat is [name]."

// The usual threat: crew members secretly paid to work against the station.
/datum/station_threat/traitors
	name = "traitors"
	weight = 7
	min_crew = 4

/datum/station_threat/traitors/begin(crew)
	var/list/made = traitor_pick(traitor_count_for(crew), TRUE) // traitor.dm
	return made.len > 0

/// Draws one threat kind the crew is large enough for, by weight, skipping the types in tried. Null when none is left.
/proc/station_threat_draw(crew, list/tried = null)
	var/list/choices = list()
	for (var/path in subtypesof(/datum/station_threat))
		if (path in tried)
			continue
		var/datum/station_threat/T = new path
		if (T.can_run(crew))
			choices[T] = T.weight
	return choices.len ? pickweight(choices) : null

/// Returns how many crew members are aboard and alive with a player.
/proc/station_crew_aboard()
	. = 0
	var/datum/crew_roster/R = crew_roster()
	for (var/datum/crew_member/M in R?.members)
		if (crew_member_present(M))
			.++

// ---------------------------------------------------------------- outsiders

/datum/client_preference/antagonist_roles
	description = "Antagonist roles (Station Crew)"
	key = "ANTAG_ROLES"
	enabled_description = "Can be picked"
	disabled_description = "Never picked"

/// TRUE when M's player allows antagonist roles. Someone without a client (a probe or an agent character) does too.
/proc/antagonist_roles_wanted(mob/M)
	if (!M)
		return FALSE
	return !M.client || M.client.is_preference_enabled(/datum/client_preference/antagonist_roles)

/// Players who could play someone from outside the station: ghosts and the lobby first, then crew whose post is not a head's or security's.
/proc/station_outsider_candidates()
	var/list/waiting = list()
	for (var/mob/M in observer_mob_list + new_player_mob_list)
		if (M.client && antagonist_roles_wanted(M) && !M.mind?.is_antagonist())
			waiting += M
	var/list/crew = list()
	var/datum/crew_roster/R = crew_roster()
	for (var/datum/crew_member/C in R?.members)
		if (!C.head && crew_member_present(C) && traitor_candidate(C.mind) && antagonist_roles_wanted(C.mind.current))
			crew += C.mind.current
	return shuffle(waiting) + shuffle(crew)

// One offer of a role: who was asked and who said yes.
/datum/station_role_offer
	var/title = "Role"
	var/question = ""
	var/list/asked = list()
	var/list/accepted = list()
	var/closed = FALSE

/// Asks M in a window without holding up the caller. Someone who is not connected says no.
/datum/station_role_offer/proc/ask(mob/M)
	set waitfor = FALSE
	asked[M] = "asked"
	var/connected = !!M.client
	var/answer = "No"
	if (connected || agent_character_for(M))
		answer = player_alert(M, question, title, list("Yes", "No"))
	if (QDELETED(M) || !(M in asked))
		return
	if (connected && !M.client) // left while the window was up: BYOND answers a window nobody sees with its first button
		answer = "No"
	asked[M] = answer
	if (answer != "Yes")
		return
	if (closed)
		to_chat(M, SPAN_NOTICE("That role has been filled."))
		return
	accepted |= M

/// Returns TRUE when M, who said yes, can still take the role: they did not leave, die or become a ghost since.
/datum/station_role_offer/proc/still_there(mob/M)
	return (M.client || agent_character_for(M)) && !(ishuman(M) && M.stat == DEAD)

/// How many of those asked have not answered yet.
/datum/station_role_offer/proc/waiting()
	. = 0
	for (var/mob/M in asked)
		if (asked[M] == "asked" && M.client)
			.++

/// Offers a role to players one group at a time until wanted people have said yes or nobody is left. Returns who accepted. Sleeps.
/proc/station_outsiders_ask(wanted, title, question)
	var/datum/station_role_offer/O = new
	O.title = title
	O.question = question
	var/list/pool = station_outsider_candidates()
	for (var/turn in 1 to STATION_OFFER_ROUNDS)
		var/need = wanted - O.accepted.len
		if (need <= 0 || !pool.len)
			break
		var/list/group = pool.Copy(1, min(pool.len, need) + 1)
		pool -= group
		for (var/mob/M in group)
			O.ask(M)
		for (var/second in 1 to STATION_OFFER_SECONDS)
			if (O.accepted.len >= wanted || !O.waiting())
				break
			sleep(1 SECOND)
	O.closed = TRUE
	. = list()
	for (var/mob/M in O.accepted)
		if (length(.) < wanted && !QDELETED(M) && O.still_there(M))
			. += M

/// Gives M's player a new body at T for a role from outside the station. A crew member gives up their post, as if they had left on the shuttle. Returns the body.
/proc/station_outsider_body(mob/M, turf/T)
	if (!istype(T) || QDELETED(M))
		return null
	var/player = M.key
	if (ishuman(M))
		var/datum/crew_roster/R = crew_roster()
		if (M.mind)
			R?.leave(M.mind)
		var/mob/new_player/lobby = null
		if (M.client)
			lobby = new /mob/new_player()
			lobby.key = player
		station_leave_round(M) // station_shift.dm
		M = lobby
	var/mob/living/human/H = new /mob/living/human(T)
	if (M?.client?.prefs)
		M.client.prefs.copy_to(H)
	H.name = H.species.get_random_english_name(H.gender)
	H.real_name = H.name
	if (player)
		H.key = player
	if (!H.mind)
		H.mind_initialize()
	H.mind.name = H.real_name
	// Outsiders speak the crew's language, which a lobby job would have given them.
	H.add_language("English", FALSE)
	for (var/datum/language/english/E in H.languages)
		H.default_language = E
	if (istype(M, /mob/new_player) || isobserver(M))
		qdel(M)
	return H

#undef STATION_OFFER_SECONDS
#undef STATION_OFFER_ROUNDS
