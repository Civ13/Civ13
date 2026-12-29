// ============================================================
// Alarms on the task board (crew rounds)
// ------------------------------------------------------------
// An alarm puts its own job on a department's task board (department_console.dm)
// and takes it off again when the fault is over. Each alarm names its task by a
// key ("air:Engine Room"), so one fault never fills the board: a task that is
// still to do stays as it is, and one that somebody marked done too soon is
// written anew when the alarm sounds again.
//
// Air alarms (compartments/air_alarms.dm), the molten salt reactor
// (reactor_molten_salt.dm) and power surges (station_events.dm) use it. Outside
// a crew round it does nothing.
// ============================================================

/// Puts text on the task board of the department that speaks on channel, for the alarm by. Returns the task, or null when there is no such board or no room on it.
/proc/crew_alarm_task(channel, key, text, by)
	var/datum/department/D = crew_department_named(channel)
	if (!D)
		return null
	for (var/list/task in D.tasks)
		if (task["alarm"] == key && !task["done"])
			return task
	crew_alarm_over(channel, key)
	var/datum/crew_roster/R = crew_roster()
	. = R.add_task(D, text, by)
	if (!.)
		R.clear_done_tasks(D)
		. = R.add_task(D, text, by)
	if (.)
		var/list/added = .
		added["alarm"] = key
		crew_assistants_tick()

/// Takes the task of a fault that is over off the board of the department that speaks on channel. Returns how many it took.
/proc/crew_alarm_over(channel, key)
	. = 0
	var/datum/department/D = crew_department_named(channel)
	if (!D)
		return
	for (var/list/task in D.tasks.Copy())
		if (task["alarm"] == key)
			D.tasks -= list(task)
			.++
