// Only the standalone journal probes use these fail-closed game boundaries.
// Native equipment and insurance probes compile the production implementations.
/datum/extraction_equipment_codec
	proc/validate(list/P)
		return FALSE
	proc/supported(path)
		return FALSE

/datum/extraction_insurance_returns
	var/list/profile
	proc/ready()
		return FALSE

/datum/extraction_npc_journal
	proc/ready()
		return FALSE

// The journal probes never use the pouch, tasks, roads or raid experience, so a
// profile that holds any of them is refused. mode_probe.dm covers the real ones.
/datum/journal_probe_map
	var/ID

var/datum/journal_probe_map/map

/datum/extraction_session
	var/tmp/came_from

/proc/extraction_pouch_valid(list/P)
	return isnull(P["pouch"])

/proc/extraction_pouch_unmark(list/P)
	return

/proc/extraction_tasks_valid(list/P)
	return isnull(P["tasks"]) && isnull(P["standing"])

/proc/extraction_travel_valid(list/P)
	return isnull(P["travel"])

/proc/extraction_progress_valid(list/P)
	return isnull(P["xp"]) && isnull(P["skills"])

/proc/extraction_left_alive(list/P, map_id)
	return
