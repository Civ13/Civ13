// Visual signalling animation belongs to the active action, not the save.
/world
	hub = ""
	hub_password = ""
	maxx = 9
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area/signal_reload_probe
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/area/signal_reload_probe
	location = AREA_OUTSIDE

/obj/map_metadata/signal_reload_probe/New()
	map = src

/mob/living/human/signal_reload_probe/New()
	icon_update = FALSE

var/signal_reload_failures = 0
var/signal_reload_runtime = FALSE

/proc/signal_reload_check(ok, label)
	if (!ok)
		signal_reload_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	signal_reload_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.dir_set_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/signal_reload_probe
		time_of_day = "Day"
		signal_reload_checks()
	catch(var/exception/e)
		signal_reload_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = signal_reload_failures, "runtime_error" = signal_reload_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/signal_reload_disk(obj/O, label)
	var/turf/site = get_turf(O)
	var/savefile/state = new("[label].sav")
	state["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/entry = map_storage.BuildVarDirectory(state, O, 1)
	state.Flush()
	state = null
	state = new("[label].sav")
	qdel(O)
	map_storage.clear_bookkeeping()
	var/obj/restored = map_storage.Load_Entry(state, entry, starting_loc = site)
	restored?.after_load()
	return restored

/proc/signal_reload_checks()
	var/obj/structure/semaphore_tower/T = new(locate(4, 4, 1))
	var/obj/structure/semaphore_tower/R = new(locate(8, 4, 1))
	var/mob/living/human/signal_reload_probe/H = new(locate(4, 3, 1))
	spawn(0)
		T.send(H, "A short test")
	sleep(3)
	signal_reload_check(T.busy && T.icon_state == "semaphore_tower_signalling" && !R.received, "the tower is saved during a real message before delivery")
	var/obj/structure/semaphore_tower/tower = signal_reload_disk(T, "tower")
	signal_reload_check(tower && !tower.busy && tower.icon_state == "semaphore_tower", "the restored tower looks idle")
	sleep(53)
	signal_reload_check(!R.received, "the unfinished message is not replayed after reload")
	if (tower)
		tower.send(H, "Ready")
		signal_reload_check(length(R.received) == 1 && R.received[1]["text"] == "Ready" && tower.icon_state == "semaphore_tower", "the restored tower can send a fresh message")

	for (var/path in list(/obj/item/flash_signaller/heliograph, /obj/item/flash_signaller/signal_lamp))
		var/obj/item/flash_signaller/source = new path(locate(3, 2, 1))
		var/idle_state = source.icon_state
		// The portable devices set these values after their text prompt.
		source.busy = TRUE
		source.icon_state = source.flash_state
		var/obj/item/flash_signaller/device = signal_reload_disk(source, idle_state)
		signal_reload_check(device && !device.busy && device.icon_state == idle_state, "[idle_state] no longer appears to flash after load")
