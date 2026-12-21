// ============================================================
// Submarine Process - drives the flooding/atmos tick for
// flooding-controlled vessels.
// ============================================================

/process/submarine

/process/submarine/setup()
	name = "submarine process"
	schedule_interval = 1 SECOND
	fires_at_gamestates = list(GAME_STATE_PLAYING)
	priority = PROCESS_PRIORITY_MEDIUM
	processes.submarine = src

/process/submarine/fire()
	// A copy: a sinking vessel takes its controller out of the list mid-tick.
	for(var/datum/flooding_controller/F in flooding_controllers.Copy())
		F.process_tick()
