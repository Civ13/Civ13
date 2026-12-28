// What each process costs, in percent of a tick. The run times that the scheduler keeps come from the
// game's clock, which stands still within a tick, so they read 0 for every run that doesn't sleep.

#define PROCESS_COST_WINDOW (1 MINUTE)

/// The runs of one process in one minute.
/datum/process_cost
	/// Which minute since the start this counts
	var/window = 0
	/// Runs, those that slept included
	var/runs = 0
	/// Percent of a tick used by all runs that didn't sleep
	var/total = 0
	/// Percent of a tick used by the dearest one
	var/highest = 0
	/// Runs that stopped at the tick budget with work left
	var/stopped_early = 0
	/// Runs that slept, whose cost is unknown
	var/slept = 0

/datum/process_cost/New(new_window)
	..()
	window = new_window

/// Percent of every tick that the process took in this minute, on average.
/datum/process_cost/proc/share()
	return round(total * world.tick_lag / max(processScheduler.cost_window_length(window), world.tick_lag), 0.001)

/// Percent of a tick that a run took, on average.
/datum/process_cost/proc/average()
	return runs > slept ? round(total / (runs - slept), 0.01) : 0

/process
	/// This minute's runs, and those of the minute before in which it ran
	var/tmp/datum/process_cost/cost_current
	var/tmp/datum/process_cost/cost_previous

/// Counts a run that used spent percent of a tick, null when it slept. result is what finished() returned.
/process/proc/note_cost(spent, result)
	var/window = round(world.time / PROCESS_COST_WINDOW)
	if (!cost_current || cost_current.window != window)
		cost_previous = cost_current
		cost_current = new /datum/process_cost(window)
	cost_current.runs++
	if (result == PROCESS_TICK_CHECK_RETURNED_EARLY)
		cost_current.stopped_early++
	if (isnull(spent))
		cost_current.slept++
		return
	cost_current.total += spent
	cost_current.highest = max(cost_current.highest, round(spent, 0.01))

/// Returns the count of the given minute, or null when the process didn't run in it.
/process/proc/cost_in(window)
	if (cost_current && cost_current.window == window)
		return cost_current
	return cost_previous && cost_previous.window == window ? cost_previous : null

/// Returns the process's cost in the last full minute as text for the process list.
/process/proc/cost_text()
	var/datum/process_cost/C = cost_in(processScheduler.cost_window())
	if (!C)
		return ""
	return "[C.share()]% of each tick | [C.runs] runs, [C.average()]% on average, [C.highest]% at most[C.slept ? ", [C.slept] slept" : ""]"

/// Returns the last full minute, or the first one while it runs.
/processScheduler/proc/cost_window()
	return max(0, round(world.time / PROCESS_COST_WINDOW) - 1)

/// Returns how much of the given minute has passed, in tenths of a second.
/processScheduler/proc/cost_window_length(window)
	return min(PROCESS_COST_WINDOW, world.time - window * PROCESS_COST_WINDOW)

#undef PROCESS_COST_WINDOW
