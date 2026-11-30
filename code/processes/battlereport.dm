/process/battle_report
	var/BR_ticks = 0
	var/max_BR_ticks = 300 // 10 minutes
	var/pirates_deaths_this_cycle = 0
	var/british_deaths_this_cycle = 0
	var/next_can_grant_points = -1

/process/battle_report/setup()
	name = "battle report"
	schedule_interval = 2 SECONDS
	fires_at_gamestates = list(GAME_STATE_PLAYING, GAME_STATE_FINISHED)
	priority = PROCESS_PRIORITY_IRRELEVANT
	processes.battle_report = src

/process/battle_report/statProcess(client/C)
	..(C)
	if (persistence_round_active())
		return
	C.add_stat("Next battle report: [(max_BR_ticks - BR_ticks) * schedule_interval / 10] seconds")

/process/battle_report/htmlProcess()
	if (persistence_round_active())
		return ..()
	return ..() + "Next battle report: [(max_BR_ticks - BR_ticks) * schedule_interval / 10] seconds"

/process/battle_report/fire()
	if (persistence_round_active())
		return
	++BR_ticks
	if (BR_ticks >= max_BR_ticks)
		show_global_battle_report(null)
		BR_ticks = 0
		british_deaths_this_cycle = 0
		pirates_deaths_this_cycle = 0
