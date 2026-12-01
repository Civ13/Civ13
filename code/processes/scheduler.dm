/************
* Scheduler *
************/

/process/scheduler
	var/list/scheduled_tasks

/process/scheduler/setup()
	name = "scheduler"
	schedule_interval = 3 SECONDS
	scheduled_tasks = list()
	fires_at_gamestates = list(GAME_STATE_PREGAME, GAME_STATE_SETTING_UP, GAME_STATE_PLAYING, GAME_STATE_FINISHED)
	priority = PROCESS_PRIORITY_MEDIUM
	processes.scheduler = src

/process/scheduler/fire()
	for (current in current_list)
		var/datum/scheduled_task/scheduled_task = current
		try
			if (!QDELETED(scheduled_task) && world.time > scheduled_task.trigger_time)
				unschedule(scheduled_task)
				scheduled_task.pre_process()
				if (!QDELETED(scheduled_task))
					scheduled_task.process()
				if (!QDELETED(scheduled_task))
					scheduled_task.post_process()
		catch(var/exception/e)
			catchException(e, current)
			scheduled_tasks -= current

		PROCESS_LIST_CHECK
		PROCESS_TICK_CHECK

/process/scheduler/reset_current_list()
	PROCESS_USE_FASTEST_LIST(scheduled_tasks)

/process/scheduler/statProcess(client/C)
	..(C)
	C.add_stat("[scheduled_tasks.len] tasks")

/process/scheduler/htmlProcess()
	return ..() + "[scheduled_tasks.len] tasks"

/// Adds scheduled task st to the scheduler and unschedules it automatically if it is destroyed.
/process/scheduler/proc/schedule(var/datum/scheduled_task/st)
	scheduled_tasks += st
	GLOB.destroyed_event.register(st, src, TYPE_PROC_REF(/process/scheduler, unschedule))

/// Removes scheduled task st from the scheduler.
/process/scheduler/proc/unschedule(var/datum/scheduled_task/st)
	if (st in scheduled_tasks)
		scheduled_tasks -= st
		GLOB.destroyed_event.unregister(st, src)

/**********
* Helpers *
**********/
/proc/schedule_task_in(var/in_time, var/procedure, var/list/arguments = list())
	return schedule_task(world.time + in_time, procedure, arguments)

/// Schedules procedure to be called with arguments at trigger_time. Returns the new scheduled task.
/proc/schedule_task(var/trigger_time, var/procedure, var/list/arguments)
	var/datum/scheduled_task/st = new/datum/scheduled_task(trigger_time, procedure, arguments, GLOBAL_PROC_REF(destroy_scheduled_task), list())
	processes.scheduler.schedule(st)
	return st

/// Schedules procedure on source to be called with arguments at trigger_time. Returns the new task, which ends if source is destroyed.
/proc/schedule_task_with_source(var/trigger_time, var/source, var/procedure, var/list/arguments)
	var/datum/scheduled_task/st = new/datum/scheduled_task/source(trigger_time, source, procedure, arguments, GLOBAL_PROC_REF(destroy_scheduled_task), list())
	processes.scheduler.schedule(st)
	return st

/*************
* Task Datum *
*************/
/datum/scheduled_task
	var/trigger_time
	var/procedure
	var/list/arguments
	var/task_after_process
	var/list/task_after_process_args

/datum/scheduled_task/New(var/_trigger_time, var/_procedure, var/list/_arguments, var/_task_after_process, var/list/_task_after_process_args)
	..()
	trigger_time = _trigger_time
	procedure = _procedure
	arguments = _arguments ? _arguments : list()
	task_after_process = _task_after_process ? _task_after_process : GLOBAL_PROC_REF(destroy_scheduled_task)
	task_after_process_args = istype(_task_after_process_args) ? _task_after_process_args : list()
	task_after_process_args += src

/datum/scheduled_task/Destroy()
	procedure = null
	arguments.Cut()
	task_after_process = null
	task_after_process_args.Cut()
	return ..()

/// Raises the task triggered event just before the task runs.
/datum/scheduled_task/proc/pre_process()
	GLOB.task_triggered_event.raise_event(src)

/// Calls the task's procedure with its stored arguments.
/datum/scheduled_task/proc/process()
	if (procedure)
		call(procedure)(arglist(arguments))

/// Calls the task's after-process procedure with its stored arguments.
/datum/scheduled_task/proc/post_process()
	call(task_after_process)(arglist(task_after_process_args))

/// Resets the trigger time, has no effect if the task has already triggered
/datum/scheduled_task/proc/trigger_task_in(var/trigger_in)
	trigger_time = world.time + trigger_in

/datum/scheduled_task/source
	var/datum/source

/datum/scheduled_task/source/New(var/trigger_time, var/datum/_source, var/procedure, var/list/arguments, var/task_after_process, var/list/task_after_process_args)
	source = _source
	GLOB.destroyed_event.register(source, src, /datum/scheduled_task/source/proc/source_destroyed)
	..(trigger_time, procedure, arguments, task_after_process, task_after_process_args)

/datum/scheduled_task/source/Destroy()
	source = null
	return ..()

/datum/scheduled_task/source/process()
	call(source, procedure)(arglist(arguments))

/// Deletes the task when its source object is destroyed.
/datum/scheduled_task/source/proc/source_destroyed()
	qdel(src)

/// Deletes scheduled task st.
/proc/destroy_scheduled_task(var/datum/scheduled_task/st)
	qdel(st)

/// Reschedules st to trigger again after trigger_delay ticks.
/proc/repeat_scheduled_task(var/trigger_delay, var/datum/scheduled_task/st)
	st.trigger_time = world.time + trigger_delay
	processes.scheduler.schedule(st)
