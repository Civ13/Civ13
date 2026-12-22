// ============================================================
// Boarding Operatives (Station Crew antagonists)
// ------------------------------------------------------------
// Three to five raiders come to blow up the station. They start aboard a boat
// built for them out in open space (raider_boat.dm) with their kit in her
// lockers (raider_kit.dm), latch on wherever they like, cut their way in and
// clamp a scuttling charge to the reactor (scuttling_charge.dm). It is armed
// with the arming key the Captain guards (arming_key.dm), or slowly without
// it. Then they have to get back to the boat and away.
//
// The crew get no warning but a bare contact on the traffic console, until the
// charge is armed. The shift ends when the charge goes off; if it never does,
// it ends as any shift does (station_shift.dm).
//
// The rules follow /tg/station's nuclear operatives, with a key in place of
// the disk and a reactor in place of the bomb.
// ============================================================

#define OPERATIVE_LEAST 2 // fewer than this and nobody comes
#define OPERATIVE_USUAL 3
#define OPERATIVE_MOST 5
#define OPERATIVE_CREW 9 // the smallest crew they come against
#define OPERATIVE_CREW_PER_EXTRA 5 // one more raider for this many crew above that

// Nine crew leaves two at the posts for every raider, even when all three raiders are taken from among them.
/datum/station_threat/operatives
	name = "boarding operatives"
	weight = 2
	min_crew = OPERATIVE_CREW

/datum/station_threat/operatives/can_run(crew)
	return ..() && !operative_team() && operatives_refusal() == null

/datum/station_threat/operatives/begin(crew)
	if (operatives_refusal() || !raider_boat_places(station_event_z()).len)
		return FALSE
	var/list/people = station_outsiders_ask(operative_count_for(crew), "Boarding Operatives", "Raiders are about to board the station and blow up its reactor. Do you want to be one of them? You start aboard their boat as someone new, and give up your post if you have one.")
	return !!operatives_start(people)

/// Returns how many raiders come against crew people.
/proc/operative_count_for(crew)
	return clamp(OPERATIVE_USUAL + round((crew - OPERATIVE_CREW) / OPERATIVE_CREW_PER_EXTRA), OPERATIVE_USUAL, OPERATIVE_MOST)

/// Returns why raiders cannot come now, or null.
/proc/operatives_refusal()
	var/datum/station_shift/S = station_shift()
	if (!S || !istype(map) || !map.arming_keys())
		return "Boarding operatives need a Station Crew shift."
	if (S.over || S.shuttle != "idle")
		return "The shift is ending."
	return null

/// Returns this round's raiders, or null.
/proc/operative_team()
	for (var/datum/team/operatives/T in antagonist_team_repository().all())
		return T
	return null

/// Makes raiders of people (players who agreed): their boat, bodies, kit and roles. Returns the team, or null with nothing made and nobody moved.
/proc/operatives_start(list/people)
	var/list/able = list()
	for (var/mob/M in people)
		if (!QDELETED(M))
			able += M
	var/why = operatives_refusal()
	var/datum/raider_boat/B = null
	if (able.len < OPERATIVE_LEAST)
		why = "Too few people wanted to be raiders."
	else if (!why)
		B = raider_boat_launch(station_event_z())
		if (!B)
			why = "The raiders found nowhere to board."
	if (!B)
		for (var/mob/M in able)
			to_chat(M, SPAN_NOTICE("[why] You stay as you are."))
		return null
	var/datum/team/operatives/T = new
	T.find_reactor(station_event_z())
	var/list/berths = shuffle(B.berths())
	var/turn = 0
	for (var/mob/M in able)
		turn++
		var/mob/living/human/H = station_outsider_body(M, berths[(turn - 1) % berths.len + 1])
		if (H)
			T.recruit(H)
	T.acquaint()
	return T

// ---------------------------------------------------------------- the team

/datum/team/operatives
	name = "boarding operatives"
	member_name = "raider"
	var/scuttled = FALSE // their charge went off
	var/tmp/turf/reactor_site = null // where the reactor stood when they set out
	var/reactor_storey = 0

/datum/team/operatives/New(starting_members)
	..()
	add_objective(new /datum/objective/scuttle_station, TRUE)
	add_objective(new /datum/objective/raiders_away, TRUE)

/datum/team/operatives/persistence_runtime_var(key)
	return key == "reactor_site" || ..(key)

/// Notes where the reactor stands on level z.
/datum/team/operatives/proc/find_reactor(z)
	var/obj/structure/reactor_core/R = scuttling_reactor(z)
	reactor_site = get_turf(R)
	reactor_storey = R ? storey_of(R) : 0

/// Dresses H as a raider and gives them the role (A, or a new one). Returns it, or null.
/datum/team/operatives/proc/recruit(mob/living/human/H, datum/antagonist/operative/A = null)
	raider_dress(H)
	if (!A)
		A = new
	var/leader = !members.len
	A.leader = leader
	if (!H.mind.add_antag_datum(A, src))
		return null
	log_game("Boarding Operatives: [key_name(H)] is a raider[leader ? " and leads them" : ""].")
	return A

/// Raiders wear no badge: each knows the others by name, helmets on or off.
/datum/team/operatives/proc/acquaint()
	var/list/bodies = list()
	for (var/datum/mind/M in members)
		if (ishuman(M.current))
			bodies += M.current
	recognition_acquaint(bodies) // recognition_badges.dm

// The raid is won when the station is lost, whoever gets away.
/datum/team/operatives/succeeded()
	for (var/datum/objective/scuttle_station/O in objectives)
		return O.check_completion()
	return ..()

/datum/objective/scuttle_station
	name = "scuttle the station"
	explanation_text = "Blow up the station's reactor with the scuttling charge."
	admin_addable = FALSE

/datum/objective/scuttle_station/check()
	var/datum/team/operatives/T = team
	return istype(T) && T.scuttled

/datum/objective/raiders_away
	name = "get away"
	explanation_text = "Get away: every raider still alive is aboard the boat, cast off, when the shift ends."
	admin_addable = FALSE

/datum/objective/raiders_away/check()
	var/datum/station_shift/S = station_shift()
	var/away = 0
	for (var/datum/mind/M in get_owners())
		if (!objective_mind_alive(M))
			continue
		if (!S || !(M in S.boat_escaped))
			return FALSE
		away++
	return away > 0

// ---------------------------------------------------------------- the role

/datum/antagonist/operative
	name = "Boarding Operative"
	roundend_category = "boarding operatives"
	show_in_roundend = FALSE // the team's block in the report names every raider
	hud_label = "O"
	incompatible = list(/datum/antagonist/operative, /datum/antagonist/traitor)
	var/leader = FALSE

/datum/antagonist/operative/on_gain()
	antag_memory = jointext(briefing(), "<br>")
	..()

/// Returns what a raider has to do, one step a line.
/datum/antagonist/operative/proc/briefing()
	return list(
		"The boat: put on the pressure suit, helmet, tank and magnetic boots from your locker, and the armour on your uniform. Take your weapon.",
		"The way in: use the flight console and pick a room. When the boat has latched on, open the hatch on that side and cut or blow up the hull wall behind it.",
		"The charge: drag the scuttling charge to the reactor and use an empty hand on it to clamp it down beside the core.",
		"The key: the arming key starts its countdown of four and a half minutes. [arming_key_whereabouts()] The key also stops it, so keep it from the crew.",
		"Without the key: take the charge's cover off with a crowbar and use cable on it. That takes much longer, and the countdown is nine minutes.",
		"Getting away: be back aboard before it goes off, and cast off from the flight console.",
		"Radio: start a message with ; to talk to the other raiders. Your headset also hears the crew's common channel.")

/datum/antagonist/operative/greet()
	var/mob/living/L = owner.current
	to_chat(L, SPAN_DANGER("<big>You are a boarding operative[leader ? " and lead the raiders" : ""].</big>"))
	to_chat(L, SPAN_DANGER("You have come to blow up this station. The crew do not know you are here, but their traffic console shows the boat once she is near."))
	for (var/line in briefing())
		to_chat(L, SPAN_NOTICE(line))
	to_chat(L, SPAN_NOTICE("Your notes keep all of this."))

/datum/antagonist/operative/admin_panel_data()
	var/datum/raider_boat/B = raider_boat()
	return "[leader ? "Leads the raiders. " : ""][B ? B.status() : "The boat is gone."]"

// An admin's raider starts aboard the boat like the others, as someone new; a boat is built when there is none.
/datum/antagonist/operative/admin_add(datum/mind/new_owner, mob/admin)
	var/mob/M = new_owner?.current
	var/why = operatives_refusal()
	if (!why && (!M || new_owner.is_antagonist()))
		why = "[new_owner?.name || "Nobody"] cannot be a [name] now."
	if (!why && !raider_boat() && !raider_boat_launch(station_event_z()))
		why = "The raiders found nowhere to board."
	if (why)
		to_chat(admin, SPAN_WARNING(why))
		return FALSE
	var/datum/team/operatives/T = operative_team()
	if (!T)
		T = new
		T.find_reactor(station_event_z())
	var/list/berths = raider_boat().berths()
	var/who = key_name_admin(M)
	var/mob/living/human/H = station_outsider_body(M, berths.len ? pick(berths) : raider_boat().cabin())
	if (!H || !T.recruit(H, src))
		to_chat(admin, SPAN_WARNING("[who] could not be made a [name]."))
		return FALSE
	T.acquaint()
	message_admins("[key_name_admin(admin)] made [who] a [name].")
	log_admin("[key_name(admin)] made [key_name(H)] a [name].")
	return TRUE

#undef OPERATIVE_LEAST
#undef OPERATIVE_USUAL
#undef OPERATIVE_MOST
#undef OPERATIVE_CREW
#undef OPERATIVE_CREW_PER_EXTRA
