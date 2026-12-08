// Restoring a running bell-sequencer cam drum from a disk checkpoint.
/world
	hub = ""
	hub_password = ""
	maxx = 9
	maxy = 7
	maxz = 1
	turf = /turf/floor/plating
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/cam_restore_probe/New()
	return

var/cam_restore_failures = 0
var/cam_restore_runtime = FALSE

/proc/cam_restore_check(ok, label)
	if (!ok)
		cam_restore_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	cam_restore_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	makeDatumRefLists()
	Master.start_timer_loop()
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		map = new /obj/map_metadata/cam_restore_probe
		map.ordinal_age = 0
		movementMachine = new
		cam_restore_checks()
	catch (var/exception/e)
		cam_restore_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = cam_restore_failures, "runtime_error" = cam_restore_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/cam_restore_checks()
	var/turf/site = locate(5, 4, 1)
	var/turf/drive_site = locate(6, 4, 1)
	var/obj/structure/workshop_machine/mover/counterweight/weight = new(drive_site)
	var/obj/structure/mechanism/cam_drum/drum = new(site)
	var/obj/structure/bell/first = new(locate(5, 6, 1))
	var/obj/structure/bell/second = new(locate(3, 4, 1))
	drum.links = "0,2;-2,0"
	drum.set_running(TRUE)
	weight.add_fall(3000)
	cam_restore_check(drum.cam_step() && drum.turning && drum.icon_state == "cam_drum_on" && first.next_ring > world.time && !second.next_ring, "a powered drum looks active and pulls the first bell")

	var/savefile/state = new("cam-drum.sav")
	state["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(state, drum, 1)
	state.Flush()
	state = null
	state = new("cam-drum.sav")
	qdel(drum)
	qdel(weight)
	map_storage.clear_bookkeeping()
	var/obj/structure/mechanism/cam_drum/restored = map_storage.Load_Entry(state, ref, starting_loc = site)
	cam_restore_check(restored && restored.running && restored.cam_index == 1, "disk load preserves the run switch and next cord")
	if (!restored)
		return
	restored.after_load()
	cam_restore_check(!restored.turning && restored.icon_state == restored.base_state && (restored in processing_objects), "a restored drum looks idle while it waits for power")
	cam_restore_check(!restored.cam_step() && !second.next_ring && restored.icon_state == restored.base_state, "an unpowered tick stays visibly idle and pulls nothing")

	var/obj/structure/workshop_machine/mover/counterweight/replacement = new(drive_site)
	replacement.add_fall(3000)
	cam_restore_check(restored.cam_step() && restored.turning && restored.icon_state == "cam_drum_on" && second.next_ring > world.time, "returning power animates the drum and pulls its next cord")
	restored.set_running(FALSE)
	cam_restore_check(!restored.turning && restored.icon_state == restored.base_state && !(restored in processing_objects), "stopping the drum restores the idle sprite and removes its tick")
