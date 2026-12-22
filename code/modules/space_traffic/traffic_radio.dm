// The tower's set aboard a craft: the calls a control tower makes to her and
// the answers her pilot sends back. An aircraft reads them on her TRAFFIC
// page (aircraft_traffic.dm), a spacecraft and a pod on theirs
// (space_traffic_page.dm). The vars are in traffic_contacts.dm. Nothing here
// ticks or is saved.

// A tower's call: everyone aboard hears it, and it stays on the TRAFFIC page.
/// Delivers a call from console tower to the aircraft.
/obj/structure/proc/tower_hail(obj/structure/control_tower/tower, words)
	tower_call = "[capitalize(traffic_name(null))], [words]."
	tower_answer = null
	tower_from = WEAKREF(tower)
	tower_from_run = tower.tower_runs
	for (var/mob/living/M in traffic_hearers())
		to_chat(M, SPAN_NOTICE("<b>Tower:</b> [tower_call]"))

// A call stands while the console that made it has run without a break
// since. Once that console went dark it has forgotten the call and any
// answer, so her page drops them too.
/// Returns TRUE while the tower call on her page still stands, and clears one that does not.
/obj/structure/proc/traffic_call_stands()
	if (!tower_call)
		return FALSE
	var/obj/structure/control_tower/T = tower_from ? tower_from.resolve() : null
	if (T && !QDELETED(T) && T.on && T.tower_runs == tower_from_run)
		return TRUE
	tower_call = null
	tower_answer = null
	tower_from = null
	return FALSE

// The console whose call stands on her page, else any running one that has
// her on its picture.
/// Returns the control tower console her answers go to, or null.
/obj/structure/proc/traffic_tower()
	if (traffic_call_stands())
		return tower_from.resolve()
	for (var/obj/structure/control_tower/other in control_towers())
		if (!QDELETED(other) && other.tower_sees(src))
			return other
	return null

/// Returns the pilot's answers as id = words.
/proc/traffic_answers()
	var/static/list/answers
	if (!answers)
		answers = list("wilco" = "wilco", "unable" = "unable", "again" = "say again", "land" = "request landing", "dock" = "request docking", "depart" = "request departure")
	return answers

/// Sends the pilot's answer id to the tower. Returns a refusal text or null.
/obj/structure/proc/traffic_answer(id, mob/user)
	var/words = traffic_answers()[id]
	if (!words)
		return "The set has no such answer."
	if (!transponder())
		return "She has no transponder to raise a tower with."
	// Only a request opens a talk: the other answers are to a call that still
	// stands, and go to the console that made it.
	var/stands = traffic_call_stands()
	if (!(id in list("land", "dock", "depart")) && !stands)
		return "No tower call stands to answer."
	var/obj/structure/control_tower/T = traffic_tower()
	if (!T)
		return "No tower answers."
	if (stands && !(id in list("dock", "depart")))
		tower_answer = words
	T.tower_hear(src, words)
	for (var/mob/living/M in traffic_hearers())
		to_chat(M, SPAN_NOTICE("[M == user ? "You call" : "[user] calls"] the tower: \"[capitalize(words)].\""))
	return null

