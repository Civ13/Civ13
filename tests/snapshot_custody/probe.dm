// Headless save-record and memory-extraction probe. Test-only: run.py appends it to a
// temporary copy of civ13.dme with a small real map selected and runs one process per
// case, each on a copy of the files the one before it left. Saving, startup recovery, the
// journal and the operator API run unchanged; the probe starts the round, sets out a crate
// and asks for things over the API as a tool would.
var/global/datum/snapshot_custody_probe/snapshot_custody_probe = new

/datum/snapshot_custody_probe
	should_save = FALSE
	var/list/result = list("failed" = list())
	var/phase = "startup"
	var/token

/datum/snapshot_custody_probe/New()
	if (world.params["real_mode"] == "crash")
		spawn(1)
			stop_part_way()
	spawn(10)
		drive()

// Ends this process at once, without any clean-up, as soon as the load has begun to change the world.
/datum/snapshot_custody_probe/proc/stop_part_way()
	while (!persistence_active_operation || !persistence_active_operation.mutation_started || !persistence_active_operation.backend_started)
		sleep(world.tick_lag)
	mark("killed part-way")
	shell("kill -9 $PPID")

/datum/snapshot_custody_probe/proc/mark(name)
	phase = name
	fdel("phase.json")
	text2file(json_encode(list("phase" = name)), "phase.json")

/datum/snapshot_custody_probe/proc/check(condition, message)
	if (!condition)
		result["failed"] += message
		world.log << "PROBE FAIL: [message]"
	return !!condition

/datum/snapshot_custody_probe/proc/wait_for(proc_name, deadline_ds, message)
	var/until = world.time + deadline_ds
	while (!call(src, proc_name)())
		if (world.time > until)
			throw EXCEPTION(message)
		sleep(5)

/datum/snapshot_custody_probe/proc/pregame()
	return ticker && processScheduler && processes && config && ticker.current_state >= GAME_STATE_PREGAME

/datum/snapshot_custody_probe/proc/playing()
	return ticker.current_state == GAME_STATE_PLAYING

/datum/snapshot_custody_probe/proc/load_over()
	return persistence_startup_recovery_status != "pending" && !persistence_active_operation

// One operator API request, as world/Topic would hand it over.
/datum/snapshot_custody_probe/proc/ask(action, list/args)
	var/list/reply
	do // 30 requests a second is the most it answers.
		if (reply)
			sleep(2)
		reply = json_decode(agent_control.handle(list("agent" = "probe", "token" = token, "action" = action, "args" = json_encode(args)), "127.0.0.1"))
	while (reply["error"] == "rate_limited")
	if (!reply["ok"])
		return list("refused" = reply["error"], "detail" = reply["detail"])
	return reply["result"]

/datum/snapshot_custody_probe/proc/extract(name, list/args)
	var/list/head = ask("extract", args)
	while (head["extract"] && !head["done"])
		sleep(1)
		head = ask("extract_read", list("extract" = head["extract"]))
	var/list/rows = list()
	for (var/part = 1, part <= head["parts"], part++)
		var/list/reply = ask("extract_read", list("extract" = head["extract"], "part" = part, "end" = part == head["parts"]))
		rows += reply["rows"]
	fdel("extract-[name].json")
	text2file(json_encode(list("head" = head, "rows" = rows)), "extract-[name].json")
	return head

/datum/snapshot_custody_probe/proc/drive()
	var/failure = null
	try
		wait_for("pregame", 9000, "the scheduler never became ready")
		config.webhook_can_fire = FALSE
		world.visibility = 0
		token = trim(file2text("probe-token.txt"))
		call(src, "case_[world.params["real_mode"]]")()
	catch (var/exception/e)
		failure = "[e.name] ([e.file]:[e.line]) in [phase]"
	result["failure"] = failure
	result["note"] = snapshot_custody().last_note
	result["last_error"] = map_storage.last_error
	result["recovery"] = persistence_startup_recovery_status
	result["record"] = snapshot_custody().report()
	fdel("result.json")
	text2file(json_encode(result), "result.json")
	sleep(5)
	del(world)

/datum/snapshot_custody_probe/proc/find_crate()
	for (var/obj/structure/closet/crate/C in world)
		if (C.name == "probe crate")
			return C

/datum/snapshot_custody_probe/proc/case_write()
	ticker.admin_started = TRUE
	ticker.pregame_timeleft = min(ticker.pregame_timeleft, 1)
	wait_for("playing", 6000, "the round did not start")
	var/turf/place
	for (var/turf/T in block(locate(20, 20, 1), locate(world.maxx - 20, world.maxy - 20, world.maxz)))
		if (istype(T, /turf/floor) && !T.density && !(locate(/obj/structure) in T) && !(locate(/mob) in T))
			place = T
			break
	if (!place)
		throw EXCEPTION("no free ground on [world.maxx]x[world.maxy]x[world.maxz], [map]: [locate(50, 50, 1)]")
	var/obj/structure/closet/crate/C = new(place)
	C.name = "probe crate"
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(C)
	B.reagents.add_reagent("water", 12)
	new /obj/item/stack/material/wood(C, 7)
	C.original_target = place // Belongs to a throw, so a save drops it.

	mark("extract")
	var/list/head = extract("before", list("target" = "\ref[C]", "depth" = 3, "frozen" = TRUE))
	check(head["done"] && head["one_moment"], "a frozen copy was not read in one moment")
	head = extract("wide", list("target" = "turf:[place.x],[place.y],[place.z]", "depth" = 8, "limit" = 5000))
	result["wide"] = head
	var/started = world.timeofday
	head = extract("globals", list("target" = "global", "depth" = 1, "limit" = 5000, "all" = TRUE))
	result["globals"] = head
	result["globals_seconds"] = (world.timeofday - started) / 10
	check(ask("extract", list("target" = "\ref[C]", "depth" = 99))["refused"] == "bad_args", "an endless depth was allowed")
	check(ask("extract", list("target" = "\ref[agent_control]"))["refused"], "the API's own state was copied")
	check(ask("extract_read", list("extract" = "999"))["refused"] == "not_found", "an unknown copy was read")
	check(!agent_control.extracts.len, "a copy that was read to its end is still held")

	mark("save")
	started = world.timeofday
	check(ticker.savemap(), "the save failed: [map_storage.last_error]")
	result["save_seconds"] = (world.timeofday - started) / 10
	result["verified"] = ask("save_record", list("verify" = TRUE))

/datum/snapshot_custody_probe/proc/case_crash()
	wait_for("load_over", 9000, "the load never ended")
	check(FALSE, "the world was not stopped while loading")

/datum/snapshot_custody_probe/proc/case_load()
	mark("load")
	wait_for("load_over", 9000, "the load never ended")
	var/obj/structure/closet/crate/C = find_crate()
	result["crate"] = !!C
	if (C)
		extract("after", list("target" = "\ref[C]", "depth" = 3, "frozen" = TRUE))
	result["policy_left"] = !!map_storage.restore_policy
	result["verified"] = ask("save_record", list("verify" = TRUE))
	result["can_save"] = !persistence_import_held() && !persistence_load_recovery_required
