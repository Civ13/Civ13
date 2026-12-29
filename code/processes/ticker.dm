/process/ticker
	var/lastTickerTimeDuration
	var/lastTickerTime
	var/playtime_elapsed = 0

/process/ticker/setup()
	name = "ticker process"
	schedule_interval = 2 SECONDS

	lastTickerTime = world.timeofday

	if (!ticker)
		ticker = new

	fires_at_gamestates = list(GAME_STATE_PREGAME, GAME_STATE_SETTING_UP, GAME_STATE_PLAYING, GAME_STATE_FINISHED)
	priority = PROCESS_PRIORITY_IRRELEVANT

	// what happens as soon as the server starts up
	spawn(0)
		if (ticker)
			ticker.pregame()
		start_serverswap_loop()
		start_serverdata_loop()
		start_messaging_loop()
		start_persistence_loop()
		start_wall_clock_watch()
	processes.ticker = src

/process/ticker/fire()
	var/currentTime = world.timeofday

	if (currentTime < lastTickerTime) // check for midnight rollover
		lastTickerTimeDuration = (currentTime - (lastTickerTime - TICKS_IN_DAY)) / TICKS_IN_SECOND
	else
		lastTickerTimeDuration = (currentTime - lastTickerTime) / TICKS_IN_SECOND

	lastTickerTime = currentTime

	ticker.process()
	ecology_autostart_check()
	terrain_shading_check()
	floor_icons_after_load_check()
	flora_autostart_check()
	willow_seed_check()
	wild_herb_seed_check()

	// for keeping track of time - Kachnov
	if (ticker.current_state >= GAME_STATE_PLAYING)
		playtime_elapsed += schedule_interval

/// Returns the duration of the last ticker run.
/process/ticker/proc/getLastTickerTimeDuration()
	return lastTickerTimeDuration
