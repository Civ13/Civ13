/process/chemistry
	var/list/active_holders
	var/list/chemical_reactions
	var/list/chemical_reagents

/process/chemistry/setup()
	name = "chemistry"
	schedule_interval = 1 SECOND
	active_holders = list()
	chemical_reactions = chemical_reactions_list
	chemical_reagents = chemical_reagents_list
	fires_at_gamestates = list(GAME_STATE_PLAYING, GAME_STATE_FINISHED)
	priority = PROCESS_PRIORITY_HIGH
	processes.chemistry = src

/// Restart transfers existing chemistry work; setup would discard live holders.
/process/chemistry/copyStateFrom(var/process/chemistry/target)
	..()
	// BEGIN replacement chemistry
	active_holders = target.active_holders
	chemical_reactions = target.chemical_reactions
	chemical_reagents = target.chemical_reagents
	current_list = target.current_list
	target.active_holders = null
	target.current_list = null
	// END replacement chemistry

/process/chemistry/fire()

	for (current in current_list)
		var/datum/reagents/holder = current
		if (!isDeleted(holder))
			if (!holder.process_reactions())
				active_holders -= holder
		else
			catchBadType(holder)
			active_holders -= holder
		PROCESS_LIST_CHECK
		PROCESS_TICK_CHECK

/process/chemistry/reset_current_list()
	PROCESS_USE_FASTEST_LIST(active_holders)

/process/chemistry/statProcess(client/C)
	..(C)
	C.add_stat("[active_holders.len] reagent holder\s")

/process/chemistry/htmlProcess()
	return ..() + "[active_holders.len] reagent holders"

/// Runs reactions for holder once immediately and adds it to the active holders if it needs more processing.
/process/chemistry/proc/mark_for_update(var/datum/reagents/holder)
	if (holder in active_holders)
		return

	//Process once, right away. If we still need to continue then add to the active_holders list and continue later
	if (holder.process_reactions())
		active_holders += holder
