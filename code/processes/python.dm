/process/python
	var/last = 0
/process/python/setup()
	name = "python"
	schedule_interval = 2 SECONDS
	start_delay = 1 SECOND
	fires_at_gamestates = list()
	priority = PROCESS_PRIORITY_IRRELEVANT
	processes.python = src

/process/python/fire()
	return

/// Runs the script command with py_args through the shell. Returns FALSE if it cannot run or one is already running.
/process/python/proc/execute(var/command, var/list/py_args = list())
	if (! shell())
		return FALSE
	if (world.realtime - last < 300)
		log_debug("python script \"[command]\" already running!")
		return FALSE

	if(world.realtime > last+300)
		for (var/argument in py_args)
			command = "[command] [argument]"
		log_debug("Executing python3 command '[command]'")
		last = world.realtime
		if (world.system_type == UNIX)
			return shell("[unix_runner()] [getScriptDir()]/[command]")
		return shell("python3 [getScriptDir()]/windows/[command]")

/// Returns the name of the directory that holds the scripts.
/process/python/proc/getScriptDir()
	return "scripts"

/// UNPRIVILEGED_SCRIPTS in config.txt runs server scripts as the DreamDaemon
/// user, for hosts where a service manager owns the server process.
/process/python/proc/unix_runner()
	return (config && config.unprivileged_scripts) ? "python3" : "sudo python3"
