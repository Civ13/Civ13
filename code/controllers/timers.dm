// addtimer(), deltimer() and timeleft() are the shared core's (core/core/controllers/subsystems/timer.dm). They
// run on its scheduler, beside the process scheduler (code/processes) that runs the rest of the game.

/// Starts the loop that fires addtimer() callbacks. Later calls do nothing.
/proc/start_timers()
	scheduler().start()
