// Saving a sink during an ordinary item wash must not keep it busy on load.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/sink_reload_probe/New()
	map = src

/mob/living/human/sink_reload_probe/New()
	icon_update = FALSE

/obj/item/weapon/wrench/sink_reload_probe
	var/washes = 0

/obj/item/weapon/wrench/sink_reload_probe/clean_blood()
	washes++
	return ..()

var/sink_reload_failures = 0
var/sink_reload_runtime = FALSE

/proc/sink_reload_check(ok, label)
	if (!ok)
		sink_reload_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	sink_reload_runtime = TRUE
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
		new /obj/map_metadata/sink_reload_probe
		sink_reload_checks()
	catch(var/exception/e)
		sink_reload_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sink_reload_failures, "runtime_error" = sink_reload_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/sink_reload_checks()
	var/turf/site = locate(4, 4, 1)
	var/obj/structure/sink/S = new(site)
	S.volume = 238
	var/mob/living/human/sink_reload_probe/H = new(locate(4, 3, 1))
	H.hand = TRUE
	var/obj/item/weapon/wrench/sink_reload_probe/W = new(H)
	H.l_hand = W
	spawn(0)
		S.attackby(W, H)
	sleep(3)
	sink_reload_check(S.busy && W.washes == 0, "the snapshot is taken during the normal item wash")

	var/savefile/state = new("sink.sav")
	state["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/entry = map_storage.BuildVarDirectory(state, S, 1)
	state.Flush()
	state = null
	state = new("sink.sav")
	qdel(S)
	sleep(44)
	map_storage.clear_bookkeeping()
	var/obj/structure/sink/restored = map_storage.Load_Entry(state, entry, starting_loc = site)
	if (!restored)
		sink_reload_check(FALSE, "the sink reloads from disk")
		return
	restored.after_load()
	sink_reload_check(restored.volume == 238, "saved water volume is unchanged")
	sink_reload_check(!restored.busy, "no unfinished item wash is restored")
	restored.attackby(W, H)
	sink_reload_check(W.washes == 1 && !restored.busy, "the next item wash runs normally and releases the sink")

	// Old saves may still contain the in-progress flag from an item wash.
	var/entry_dir = map_storage.entry_path(state, entry)
	state["[entry_dir]/busy"] << TRUE
	state.Flush()
	state = null
	state = new("sink.sav")
	qdel(restored)
	map_storage.clear_bookkeeping()
	var/obj/structure/sink/old_save = map_storage.Load_Entry(state, entry, starting_loc = site)
	old_save?.after_load()
	sink_reload_check(old_save && !old_save.busy && old_save.volume == 238, "old saves ignore the stale busy flag and keep the water volume")
