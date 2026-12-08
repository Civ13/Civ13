// Native save and reload of an ordinary hand pump while someone is operating it.
/world
	hub = ""
	hub_password = ""
	maxx = 15
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/lever_reload_probe/New()
	map = src

/mob/living/human/lever_reload_probe/New()
	icon_update = FALSE
	hand = FALSE

var/lever_reload_checks = 0
var/lever_reload_failures = 0
var/lever_reload_runtime = FALSE

/proc/lever_reload_check(result, message)
	lever_reload_checks++
	if (!result)
		lever_reload_failures++
	world.log << "[result ? "PASS" : "FAIL"]: [message]"

/world/Error(exception/e)
	lever_reload_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new
		GLOB.stat_set_event = new
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		movementMachine = new
		new /obj/map_metadata/lever_reload_probe
		Master.start_timer_loop()
		lever_reload_test()
	catch(var/exception/e)
		lever_reload_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = lever_reload_checks, "failures" = lever_reload_failures, "runtime_error" = lever_reload_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/lever_reload_test()
	var/obj/structure/cellar_pump/lever/pump = new(locate(5, 5, 1))
	var/mob/living/human/lever_reload_probe/H = new(locate(5, 4, 1))
	spawn(0)
		pump.attack_hand(H)
	sleep(2)
	lever_reload_check(pump.busy && pump.icon_state == "lever_pump_use", "a player operating the pump displays its moving handle")
	var/savefile/F = new("lever-reload.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, pump, 1)
	F.Flush()
	del(F)
	H.forceMove(locate(8, 4, 1))
	sleep(2)
	F = new("lever-reload.sav")
	map_storage.clear_bookkeeping()
	var/obj/structure/cellar_pump/lever/restored = map_storage.Load_Entry(F, ref, starting_loc = locate(8, 5, 1))
	restored?.after_load()
	lever_reload_check(restored && !restored.busy && !restored.cellar_pumping() && restored.icon_state == "lever_pump", "the saved pump is idle after reload, with no operator or dry-time credit")
	if (!restored)
		return
	spawn(0)
		restored.attack_hand(H)
	sleep(35)
	lever_reload_check(restored.busy && restored.cellar_pumping() && restored.icon_state == "lever_pump_use", "a real stroke works on the restored pump")
	H.forceMove(locate(10, 4, 1))
	sleep(2)
	lever_reload_check(!restored.busy && restored.cellar_pumping() && restored.icon_state == "lever_pump", "the stopped handle is drawn idle while the completed stroke still gives dry time")
