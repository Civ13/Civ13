// Process

/// A recurring background job run by the [/processScheduler], such as mobs, weather or the ticker.
///
/// Make a subtype, set its name and schedule interval in setup(), and do the work in fire(). Long loops should yield so one job cannot hold the tick. Running instances are listed on the global `processes`.
/process
	parent_type = /datum
	/**
	 * State vars
	 */
	/// Main controller ref
	var/tmp/processScheduler/main

	/// TRUE if process is not running or queued
	var/tmp/idle = TRUE

	/// TRUE if process is queued
	var/tmp/queued = FALSE

	/// TRUE if process is running
	var/tmp/running = FALSE

	/// TRUE if process is blocked up
	var/tmp/hung = FALSE

	/// TRUE if process was killed
	var/tmp/killed = FALSE

	/// Status text var
	var/tmp/status

	/// Previous status text var
	var/tmp/previousStatus

	/// TRUE if process is disabled
	var/tmp/disabled = FALSE

	/**
	 * Config vars
	 */
	// Process name
	var/name
	
	/// If TRUE, the scheduler will not add this process automatically
	var/is_subsystem_member = FALSE

	/// Process schedule interval
	/// This controls how often the process would run under ideal conditions.
	/// If the process scheduler sees that the process has finished, it will wait until
	/// this amount of time has elapsed from the start of the previous run to start the
	/// process running again.
	var/tmp/schedule_interval = PROCESS_DEFAULT_SCHEDULE_INTERVAL // run every 50 ticks

	/// hang_warning_time - this is the time (in 1/10 seconds) after which the server will begin to show "maybe hung" in the context window
	var/tmp/hang_warning_time = PROCESS_DEFAULT_HANG_WARNING_TIME

	/// hang_alert_time - After this much time(in 1/10 seconds), the server will send an admin debug message saying the process may be hung
	var/tmp/hang_alert_time = PROCESS_DEFAULT_HANG_ALERT_TIME

	/// hang_restart_time - After this much time(in 1/10 seconds), the server will automatically kill and restart the process.
	var/tmp/hang_restart_time = PROCESS_DEFAULT_HANG_RESTART_TIME

	/**
	 * recordkeeping vars
	 */

	/// Records the time (1/10s timeoftick) at which the process last began running
	var/tmp/run_start = 0

	/// Records the time (1/10s timeoftick) at which fire_as_member() was last called
	/// Used to enforce schedule_interval when the process is run as a member
	var/tmp/last_fire_as_member = 0

	/// Records the number of times this process has been killed and restarted
	var/tmp/times_killed = 0

	// Tick count
	var/tmp/ticks = 0

	var/tmp/last_task = ""

	/// last object in a loop we iterated through
	var/tmp/current = null

	/// Counts the number of times an exception has occurred; gets reset after 10
	var/tmp/list/exceptions = list()

	/// Number of deciseconds to delay before starting the process
	var/start_delay = 0

	/// are we paused (admin-initiated only)
	var/paused = FALSE

	/// are our non-vital processes paused (admin-initiated only)
	/// currently only implemented for the obj process
	var/paused_nonvital = 0

	/// when can we call process()
	var/list/fires_at_gamestates = list(GAME_STATE_PREGAME, GAME_STATE_SETTING_UP, GAME_STATE_PLAYING, GAME_STATE_FINISHED)

	// lebenProcessScheduler stuff

	/// at what tick usage did we start our more recent run
	var/run_time_tick_usage = -1
	/// how long are we allowed to run? set in the scheduler whenever this is -1, not New(), since it relies on other processes
	var/run_time_tick_usage_allowance = -1
	/// the higher priority, the more CPU we're expected to use
	var/priority = PROCESS_PRIORITY_MEDIUM
	/// recorded list of objects we need to go through - never set for processes with priority IRRELEVANT
	var/list/current_list = null
	/// move up our priority if we fail to run too many times
	var/run_failures = 0
	/// Lazy expiry replaces one sleeping callback per admission denial.
	var/tmp/runtime_history_reset_at = 0
	/// do we ignore tick_usage checks and run no matter what
	var/always_runs = FALSE
	/// The last run stopped at the tick budget with entries left. The scheduler
	/// continues it on its next pass instead of waiting out schedule_interval:
	/// waiting capped the mob process at one tick's worth of Life() calls per
	/// second, so with many humans each one lived at a fraction of normal speed
	/// while the server sat idle.
	var/tmp/resume_pending = FALSE

/process/New(var/processScheduler/scheduler)
	..()
	main = scheduler
	previousStatus = "idle"
	idle()
	name = "process"
	schedule_interval = 50
	run_start = 0
	last_fire_as_member = 0
	ticks = 0
	last_task = 0
	current = null

/// Returns TRUE when this process may run in the current game state.
/process/proc/may_fire()
	return fires_at_gamestates.len == 4 || (ticker && fires_at_gamestates.Find(ticker.current_state))

/// Called when a run begins: resets history, notes the start time and sets the running state.
/process/proc/started()
	// A newly admitted run must not lose its history to an old denial.
	runtime_history_reset_at = 0
	// Initialize run_start so we can detect hung processes.
	run_start = TimeOfGame

	running()

	main.processStarted(src)

	onStart()

/// Called when a run ends: counts the tick, sets idle and reports to the scheduler. fire_result is what fire returned.
/process/proc/finished(fire_result = null)
	ticks++
	idle()
	main.processFinished(src)
	onFinish()
	// Exhausted snapshots completed even if the final entry hit the budget.
	if (fire_result == PROCESS_TICK_CHECK_RETURNED_EARLY && !length(current_list))
		fire_result = null
	// Budgeted runs retain only nonempty snapshots for the scheduler to resume.
	resume_pending = TRUE
	if (fire_result != PROCESS_TICK_CHECK_RETURNED_EARLY)
		// Assign null instead of cutting a possibly aliased VERY_HIGH list.
		current = null
		current_list = null
		resume_pending = FALSE
	return fire_result

/// Does this process's work for one run. Overridden by each process.
/process/proc/fire()
	return

/// Called by a parent subsystem instead of the scheduler.
/// Initializes the tick budget so PROCESS_TICK_CHECK works correctly inside fire().
/// Respects the member's schedule_interval to prevent excessive firing.
/process/proc/fire_as_member()
	if (disabled || paused)
		return
	if (!may_fire())
		return
	if (isnull(current_list))
		reset_current_list()
	last_fire_as_member = world.time
	run_time_tick_usage = world.tick_usage
	if (run_time_tick_usage_allowance == -1)
		run_time_tick_usage_allowance = 10 // safe default: 10% budget per member
	started()
	. = fire()
	. = finished(.)

/// Hook called once to set the process up. Does nothing by default.
/process/proc/setup()
	return

/// Runs one pass: starts, fires unless paused, and finishes. Returns the result of finishing.
/process/proc/process()
	. = TRUE
	started()
	var/fired = !paused
	var/began = world.time
	var/usage = world.tick_usage
	if (fired)
		. = fire()
	// A run that slept shared its ticks with others, so its own part can't be told.
	var/spent = world.time == began ? world.tick_usage - usage : null
	. = finished(.)
	if (fired)
		note_cost(spent, .)
	return .

/// Sets the state to running.
/process/proc/running()
	idle = FALSE
	queued = FALSE
	running = TRUE
	hung = FALSE
	setStatus(PROCESS_STATUS_RUNNING)

/// Sets the state to idle.
/process/proc/idle()
	queued = FALSE
	running = FALSE
	idle = TRUE
	hung = FALSE
	setStatus(PROCESS_STATUS_IDLE)

/// Sets the state to queued.
/process/proc/queued()
	idle = FALSE
	running = FALSE
	queued = TRUE
	hung = FALSE
	setStatus(PROCESS_STATUS_QUEUED)

/// Marks this process as hung.
/process/proc/hung()
	hung = TRUE
	setStatus(PROCESS_STATUS_HUNG)

/// Logs and reports a hung process.
/process/proc/handleHung()
	var/datum/lastObj = current
	var/lastObjType = "null"
	if (istype(lastObj))
		lastObjType = lastObj.type

	var/msg = "PROCESS SCHEDULER: [name] process hung at tick #[ticks]. Process was unresponsive for [(TimeOfGame - run_start) / 10] seconds and was restarted. Last task: [last_task]. Last Object Type: [lastObjType]"
	log_debug(msg)
	message_admins(msg)

	main.restartProcess(name)

/// Kills this process, reporting it to admins, and lets subtypes clean up.
/process/proc/kill()
	if (!killed)
		var/msg = "PROCESS SCHEDULER: [name] process was killed at tick #[ticks]."
		log_debug(msg)
		message_admins(msg)
		//finished()

		// Allow inheritors to clean up if needed
		onKill()

		// set killed var to TRUE
		killed = TRUE

		// This should del
		del(src)

/// Updates the process status and detects when it has been running too long.
/process/proc/update()
	// Clear delta
	if (previousStatus != status)
		setStatus(status)

	var/elapsedTime = getElapsedTime()

	if (hung)
		handleHung()
		return
	else if (elapsedTime > hang_restart_time)
		hung()
	else if (elapsedTime > hang_alert_time)
		setStatus(PROCESS_STATUS_PROBABLY_HUNG)
	else if (elapsedTime > hang_warning_time)
		setStatus(PROCESS_STATUS_MAYBE_HUNG)

/// Returns the time since the current run started.
/process/proc/getElapsedTime()
	return TimeOfGame - run_start

/// Hook for extra detail about the current tick. Does nothing by default.
/process/proc/tickDetail()
	return

/// Returns a table row of the process's run time statistics.
/process/proc/getContext()
	return "<tr><td>[name]</td><td>[main.averageRunTime(src)]</td><td>[main.last_run_time[src]]</td><td>[main.highest_run_time[src]]</td><td>[ticks]</td></tr>\n"

/// Returns a list of the process's name, run times, ticks and schedule.
/process/proc/getContextData()
	return list(
	"name" = name,
	"averageRunTime" = main.averageRunTime(src),
	"lastRunTime" = main.last_run_time[src],
	"highestRunTime" = main.highest_run_time[src],
	"ticks" = ticks,
	"schedule" = schedule_interval,
	"status" = getStatusText(),
	"disabled" = disabled
	)

/// Returns the current status code.
/process/proc/getStatus()
	return status

/// Returns the status as text, for s or the current status.
/process/proc/getStatusText(var/s = FALSE)
	if (!s)
		s = status
	switch(s)
		if (PROCESS_STATUS_IDLE)
			return "idle"
		if (PROCESS_STATUS_QUEUED)
			return "queued"
		if (PROCESS_STATUS_RUNNING)
			return "running"
		if (PROCESS_STATUS_MAYBE_HUNG)
			return "maybe hung"
		if (PROCESS_STATUS_PROBABLY_HUNG)
			return "probably hung"
		if (PROCESS_STATUS_HUNG)
			return "HUNG"
		else
			return "UNKNOWN"

/// Returns the previous status code.
/process/proc/getPreviousStatus()
	return previousStatus

/// Returns the previous status as text.
/process/proc/getPreviousStatusText()
	return getStatusText(previousStatus)

/// Sets the status to newStatus and remembers the previous one.
/process/proc/setStatus(var/newStatus)
	previousStatus = status
	status = newStatus

/// Records the current task and the object being worked on.
/process/proc/setLastTask(var/task, var/object)
	last_task = task
	current = object

/// Copies the state of the old process target into this one, replacing it in the process list.
/process/proc/_copyStateFrom(var/process/target)

	// make sure we're set to the right datum in the processes list datum
	for (var/variable in processes.vars)
		var/process/P = processes.vars[variable]
		if (P == target)
			processes.vars[variable] = src

	main = target.main
	name = target.name
	schedule_interval = target.schedule_interval
	// BEGIN replacement configuration
	start_delay = target.start_delay
	priority = target.priority
	fires_at_gamestates = target.fires_at_gamestates.Copy()
	disabled = target.disabled
	paused = target.paused
	paused_nonvital = target.paused_nonvital
	always_runs = target.always_runs
	hang_warning_time = target.hang_warning_time
	hang_alert_time = target.hang_alert_time
	hang_restart_time = target.hang_restart_time
	last_fire_as_member = target.last_fire_as_member
	// END replacement configuration
	run_start = 0
	times_killed = target.times_killed
	ticks = target.ticks
	last_task = target.last_task
	current = target.current
	copyStateFrom(target)

/// Hook for subtypes to copy their own state from target. Does nothing by default.
/process/proc/copyStateFrom(var/process/target)
	return

/// Hook called when the process is killed. Does nothing by default.
/process/proc/onKill()
	return

/// Hook called when the process starts. Does nothing by default.
/process/proc/onStart()
	return

/// Hook called when a run finishes. Does nothing by default.
/process/proc/onFinish()
	return

/// Disables the process.
/process/proc/disable()
	disabled = TRUE

/// Enables the process.
/process/proc/enable()
	disabled = FALSE

/// Returns the average run time of this process.
/process/proc/getAverageRunTime()
	return main.averageRunTime(src)

/// Returns the last run time of this process.
/process/proc/getLastRunTime()
	return main.getProcessLastRunTime(src)

/// Returns the highest run time of this process.
/process/proc/getHighestRunTime()
	return main.getProcessHighestRunTime(src)

/// Returns how many times this process has run.
/process/proc/getTicks()
	return ticks

/// Adds this process's statistics to the stat panel of client C.
/process/proc/statProcess(client/C)
	var/averageRunTime = round(getAverageRunTime(), 0.1)/10
	var/lastRunTime = round(getLastRunTime(), 0.1)/10
	var/highestRunTime = round(getHighestRunTime(), 0.1)/10
	C.add_stat("[name]", "T#[getTicks()] | AR [averageRunTime] | LR [lastRunTime] | HR [highestRunTime]")

/// Returns this process's statistics as an HTML line.
/process/proc/htmlProcess()
	var/averageRunTime = round(getAverageRunTime(), 0.1)/10
	var/lastRunTime = round(getLastRunTime(), 0.1)/10
	var/highestRunTime = round(getHighestRunTime(), 0.1)/10
	return "T#[getTicks()] | AR [averageRunTime] | LR [lastRunTime] | HR [highestRunTime]<br>"

/// Logs an exception thrown by thrower during this process.
/process/proc/catchException(var/exception/e, var/thrower)
	if (ispath(thrower) || istext(thrower))
		log_to_dd("PROCESS SCHEDULER: [src].catchException() was given a path or text type, [thrower], which was set to null.")
		log_debug("PROCESS SCHEDULER: [src].catchException() was given a path or text type, [thrower], which was set to null.")
		thrower = null // I think this prevents crashes - Kachnov
		return

	if (istype(e)) // Real runtimes go to the real error handler
		// There are two newlines here, because handling desc sucks
		e.desc = "  Caught by process: [name]\n\n" + e.desc
		if (thrower)
#ifdef USE_CUSTOM_ERROR_HANDLER
			world.Error(e, e_src = thrower)
#else
			world.Error(e)
#endif
		else
			world.Error(e)
		return

	var/etext = "[e]"
	var/eid = "[e]" // Exception ID, for tracking repeated exceptions
	var/ptext = "" // "processing..." text, for what was being processed (if known)
	if (istype(e))
		etext += " in [e.file], line [e.line]"
		eid = "[e.file]:[e.line]"
	if (eid in exceptions)
		if (exceptions[eid]++ >= 10)
			return
	else
		exceptions[eid] = TRUE
	if (istype(thrower, /datum))
		var/datum/D = thrower
		ptext = " processing [D.type]"
		if (istype(thrower, /atom))
			var/atom/A = thrower
			ptext += " ([A]) ([A.x],[A.y],[A.z])"
	log_to_dd("\[[time_stamp()]\] Process [name] caught exception[ptext]: [etext]")
	if (exceptions[eid] >= 10)
		log_to_dd("This exception will now be ignored for ten minutes.")
		spawn(6000)
			exceptions[eid] = 0

/// Reports an object of an unexpected type found in the process queue.
/process/proc/catchBadType(var/datum/caught)
	if (isnull(caught) || !istype(caught) || caught.gcDestroyed)
		return // Only bother with types we can identify and that don't belong
	catchException("Type [caught.type] does not belong in process' queue")

/// sets current_list to an empty list (or null) by default
/process/proc/reset_current_list()
	if (priority != PROCESS_PRIORITY_IRRELEVANT)
		PROCESS_USE_FASTEST_LIST(list())

/// Returns how much run time this process may use, given recent run times and tick_usage_allowance.
/process/proc/may_run(tick_usage_allowance)
	var/list/history = main.last_twenty_run_times[src]
	if (runtime_history_reset_at && world.time >= runtime_history_reset_at)
		if (history)
			history.Cut()
		runtime_history_reset_at = 0
	. = 0
	if (history && history.len)
		for (var/runtime in history)
			. = max(., runtime)
	. = . <= ((tick_usage_allowance/100) * world.tick_lag)
	if (!. && !runtime_history_reset_at)
		runtime_history_reset_at = world.time + max(1, schedule_interval)

/datum/subsystem_module
	var/name = "module"
	var/process/parent = null
	var/disabled = FALSE

/datum/subsystem_module/New(process/P)
	parent = P

/// Does the module's work. Overridden by subtypes.
/datum/subsystem_module/proc/fire()
	return

/// schedule_interval is BYOND deciseconds. Lag/resumes do not add catch-up time.
/process/proc/configured_interval_seconds()
	return schedule_interval / (1 SECOND)
