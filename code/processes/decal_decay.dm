#define DECAL_DECAY_BATCH 256
/// Decals that disappear at a deadline, filed by when they fall due
/// (code/datums/deadline_queue.dm). A pass takes only the due ones.
var/global/datum/deadline_queue/timed_cleanables

/// The timed decal queue, made on first use.
/proc/timed_cleanable_queue()
	if (!timed_cleanables)
		timed_cleanables = new /datum/deadline_queue(1)
	return timed_cleanables

/process/decal_decay/setup()
	name = "timed decal decay"
	schedule_interval = 1 SECOND
	start_delay = 1 SECOND
	priority = PROCESS_PRIORITY_LOW
	fires_at_gamestates = list(GAME_STATE_PREGAME, GAME_STATE_SETTING_UP, GAME_STATE_PLAYING, GAME_STATE_FINISHED)
	processes.decal_decay = src

/process/decal_decay/fire()
	if (!timed_cleanables || !timed_cleanables.count)
		return
	for (var/obj/effect/decal/cleanable/C in timed_cleanables.pop_due(world.time, DECAL_DECAY_BATCH))
		if (C.gcDestroyed)
			continue
		if (!isnull(C.decay_deadline) && world.time >= C.decay_deadline)
			qdel(C)
		else if (!isnull(C.decay_deadline))
			timed_cleanables.schedule(C, C.decay_deadline)

/process/decal_decay/reset_current_list()
	return // No copied candidate list or per-decal sleeping callback.
