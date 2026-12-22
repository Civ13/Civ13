// External effects are counted adapters; no script, audio or live server runs.
var/shell_calls = 0
var/failures = 0

/world
	maxx = 1
	maxy = 1
	maxz = 1
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/process/python
	var/last = 0
/process/python/proc/getScriptDir()
	return "scripts"
/process/python/proc/unix_runner()
	return "sudo python3"
/proc/log_debug(message)
	return
/proc/compat_shell(command)
	shell_calls++
	return TRUE
/proc/check(value, label)
	if (!value)
		failures++
		world.log << "FAIL [label]"

/world/New()
	world.OpenPort("none")
	check(!world.port, "fixture listening port closed")
	var/process/python/runner = new()
	check(runner.execute("mapswap.py", list("NOMADS")), "script adapter succeeds")
	check(!runner.execute("other.py", list()), "cooldown refuses a second script")
	sleep(2)
	check(shell_calls == 3, "shell adapter calls preserved")
	world.log << "DONE script dispatch"
	if (!failures)
		world.log << "PASS script dispatch"
	del(world)
