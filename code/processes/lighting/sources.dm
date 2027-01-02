/process/lighting_sources
	// Detach at most one bounded FIFO batch so drainage is O(N) instead of O(N^2)
	// list-removal scans and never skips alternating entries while mutating the queue.
	var/tmp/batch_index = 1
	var/tmp/processing_batch = FALSE

/process/lighting_sources/setup()
	name = "lighting sources process"
	schedule_interval = 0.1 SECONDS
	start_delay = 1 SECOND
	fires_at_gamestates = list(GAME_STATE_PLAYING, GAME_STATE_FINISHED)
	priority = PROCESS_PRIORITY_HIGH
	always_runs = TRUE // hacky stuff, but this is a very expensive process and it needs this
	processes.lighting_sources = src

/process/lighting_sources/fire()
	if (processing_batch)
		return PROCESS_TICK_CHECK_RETURNED_EARLY
	if (!current_list && lighting_update_lights && !lighting_update_lights.len)
		current_list = null
		batch_index = 1
		processing_batch = FALSE
		return
	processing_batch = TRUE
	if (!current_list)
		var/batch_size = min(lighting_update_lights.len, 2000)
		current_list = lighting_update_lights.Copy(1, batch_size + 1)
		lighting_update_lights.Cut(1, batch_size + 1)
		batch_index = 1
	while (batch_index <= current_list.len)
		var/datum/light_source/L = current_list[batch_index]
		current_list[batch_index++] = null
		if (!isDeleted(L))
			current = L
			. = L.check()
			if (L.destroyed || . || L.force_update)
				L.remove_lum(L.destroyed)
				if (!L.destroyed)
					L.apply_lum()
					civ13_lazy_flush_unlights()
			else if (L.vis_update) // We smartly update only tiles that became (in) visible to use.
				L.smart_vis_update()
			L.vis_update = FALSE
			L.force_update = FALSE
			L.needs_update = FALSE
		else
			catchBadType(L)
		if (priority != PROCESS_PRIORITY_VERY_HIGH && (world.tick_usage - run_time_tick_usage >= run_time_tick_usage_allowance || world.tick_usage >= PROCESS_TICK_CEILING))
			processing_batch = FALSE
			if (batch_index <= current_list.len)
				return PROCESS_TICK_CHECK_RETURNED_EARLY
			break
	current = null
	current_list = null
	processing_batch = FALSE

/process/lighting_sources/reset_current_list()
	return

/process/lighting_sources/copyStateFrom(process/lighting_sources/target)
	current_list = target.current_list
	batch_index = target.batch_index
	target.current_list = null

/process/lighting_sources/onKill()
	if (current_list)
		lighting_update_lights.Insert(1, current_list.Copy(batch_index))
	current_list = null
	processing_batch = FALSE
