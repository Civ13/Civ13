#define SOIL_RECOVERY_BATCH 512
/// Dirt turfs whose soil nutrition is below the maximum, filed by when their
/// next recovery step falls due (code/datums/deadline_queue.dm). Full turfs
/// are not filed; see /turf/floor/dirt in
/// code/game/turfs/flooring/flooring_premade.dm for registration.
var/global/datum/deadline_queue/soil_recovery_pending

/// The soil recovery queue, made on first use.
/proc/soil_recovery_queue()
	if (!soil_recovery_pending)
		soil_recovery_pending = new /datum/deadline_queue(1 SECOND)
	return soil_recovery_pending

/process/soil_recovery/setup()
	name = "soil nutrition recovery"
	schedule_interval = 5 SECONDS
	start_delay = 5 SECONDS
	priority = PROCESS_PRIORITY_LOW
	fires_at_gamestates = list(GAME_STATE_PREGAME, GAME_STATE_SETTING_UP, GAME_STATE_PLAYING, GAME_STATE_FINISHED)
	processes.soil_recovery = src

/process/soil_recovery/fire()
	if (!soil_recovery_pending || !soil_recovery_pending.count)
		return
	for (var/turf/floor/dirt/D in soil_recovery_pending.pop_due(world.time, SOIL_RECOVERY_BATCH))
		if (isnull(D.soil_recovery_deadline))
			continue
		if (world.time >= D.soil_recovery_deadline)
			D.soil_nutrition_recover()
			if (!isnull(D.soil_recovery_deadline) && D.soil_nutrition < D.max_soil_nutrition && weather_soil_moisture_at(D) >= 0.4)
				var/remaining = D.soil_recovery_deadline - world.time
				if (remaining > 0)
					D.soil_recovery_deadline = world.time + round(remaining * 0.75)
					soil_recovery_queue().schedule(D, D.soil_recovery_deadline)
		else
			soil_recovery_pending.schedule(D, D.soil_recovery_deadline)

/process/soil_recovery/reset_current_list()
	return // No copied candidate list or per-turf sleeping callback.
