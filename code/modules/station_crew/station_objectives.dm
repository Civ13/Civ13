// The pool of objectives people working against the station are given: kill
// someone, steal something, or stop the reactor. Traitors (station_traitor)
// and the Wizard (station_wizard) both draw from it.

#define POOL_SABOTAGE_CHANCE 20 // while a reactor runs
#define POOL_KILL_CHANCE 50 // of the rest; otherwise steal

/// An objective from the station pool for role A, not yet given to it. Never one A holds already.
/proc/station_pool_objective(datum/antagonist/A)
	if (prob(POOL_SABOTAGE_CHANCE) && length(station_reactors_running()) && !(locate(/datum/objective/stop_reactor) in A.objectives))
		var/datum/objective/stop_reactor/S = new
		S.owner = A.owner
		return S
	if (prob(POOL_KILL_CHANCE))
		var/datum/objective/assassinate/K = new
		K.owner = A.owner
		if (K.find_target())
			return K
		qdel(K)
	var/datum/objective/steal/O = traitor_steal_objective(A) // station_traitor/traitor.dm
	O.owner = A.owner
	return O

/// The fission reactors making heat now.
/proc/station_reactors_running()
	. = list()
	for (var/obj/structure/reactor_core/R in processing_objects)
		if (R.power > 0 && !R.melted)
			. += R

// Done while no reactor runs: scrammed, drained, out of fuel or ruined.
/datum/objective/stop_reactor
	name = "stop the reactor"
	explanation_text = "Shut down the station's reactor and see that it is not running at the end of the round."

/datum/objective/stop_reactor/check()
	return !length(station_reactors_running())

#undef POOL_SABOTAGE_CHANCE
#undef POOL_KILL_CHANCE
