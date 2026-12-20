#define OBJECT_WAKE_BATCH 256
/// Objects that only have work at a known time (a screw's next lift, a
/// cistern's next minute of rain) file themselves here instead of sitting on
/// the 2 s object loop. A pass pops only the due ones and calls their
/// deadline_wake(), which files them again if they should wake once more.
var/global/datum/deadline_queue/object_wakes

/// The object wake queue, made on first use.
/proc/object_wake_queue()
	if (!object_wakes)
		object_wakes = new /datum/deadline_queue(1 SECOND)
	return object_wakes

/// Files O to have deadline_wake() called at world.time `when`.
/proc/object_wake_at(obj/O, when)
	if (O && !QDELETED(O))
		object_wake_queue().schedule(O, when)

/// Takes O out of the wake queue.
/proc/object_wake_cancel(obj/O)
	if (object_wakes && O)
		object_wakes.cancel(O)

/// Returns TRUE when O waits in the wake queue.
/proc/object_wake_filed(obj/O)
	return object_wakes && O && !isnull(object_wakes.where[O])

/// Called by the object wake process once the time O was filed for has come.
/obj/proc/deadline_wake()
	return

/process/object_wake/setup()
	name = "object wakes"
	schedule_interval = 1 SECOND
	start_delay = 1 SECOND
	priority = PROCESS_PRIORITY_LOW
	fires_at_gamestates = list(GAME_STATE_PLAYING, GAME_STATE_FINISHED)
	processes.object_wake = src

/process/object_wake/fire()
	if (!object_wakes || !object_wakes.count)
		return
	for (var/obj/O in object_wakes.pop_due(world.time, OBJECT_WAKE_BATCH))
		if (QDELETED(O))
			continue
		try
			O.deadline_wake()
		catch(var/exception/e)
			catchException(e, O)

/process/object_wake/reset_current_list()
	return // pops only due items; no copied list

/process/object_wake/statProcess(client/C)
	..(C)
	C.add_stat("[object_wakes ? object_wakes.count : 0] objects waiting")

#undef OBJECT_WAKE_BATCH
