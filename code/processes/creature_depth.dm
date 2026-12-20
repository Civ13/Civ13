/// Per-screen creature depth (code/modules/visibility/creature_depth.dm): hides the creatures near players whose map is turned and keeps every nearby player's depth images in line.
/process/creature_depth
	/// Mob = TRUE for every creature drawn only through depth images now.
	var/list/hidden = list()

/process/creature_depth/setup()
	name = "creature depth"
	schedule_interval = 5
	start_delay = 10 SECONDS
	priority = PROCESS_PRIORITY_LOW
	fires_at_gamestates = list(GAME_STATE_PREGAME, GAME_STATE_SETTING_UP, GAME_STATE_PLAYING, GAME_STATE_FINISHED)

/process/creature_depth/fire()
	creature_depth_update(hidden)
