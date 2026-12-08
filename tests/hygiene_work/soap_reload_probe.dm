// Interrupt a real wash with a disk reload. The bar keeps its wear, not the wait.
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

/obj/map_metadata/soap_reload_probe/New()
	map = src

/mob/living/human/soap_reload_probe/New()
	icon_update = FALSE

var/soap_reload_failures = 0
var/soap_reload_runtime = FALSE

/proc/soap_reload_check(ok, label)
	if (!ok)
		soap_reload_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	soap_reload_runtime = TRUE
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
		new /obj/map_metadata/soap_reload_probe
		soap_reload_checks()
	catch(var/exception/e)
		soap_reload_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = soap_reload_failures, "runtime_error" = soap_reload_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/soap_reload_checks()
	var/turf/site = locate(4, 4, 1)
	new /obj/structure/sink(site)
	var/mob/living/human/soap_reload_probe/H = new(site)
	H.hygiene = 100
	H.hand = TRUE
	var/obj/item/weapon/soap/lard/S = new(H)
	S.used = 7
	S.update_icon()
	H.l_hand = S
	spawn(0)
		H.attackby(S, H)
	sleep(3)
	soap_reload_check(S.washing && !H.may_do_after && S.used == 7, "the snapshot is taken in a real wash before any soap is spent")

	var/savefile/state = new("soap.sav")
	state["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/entry = map_storage.BuildVarDirectory(state, S, 1)
	state.Flush()
	state = null
	state = new("soap.sav")
	H.l_hand = null
	qdel(S)
	sleep(42)
	map_storage.clear_bookkeeping()
	var/obj/item/weapon/soap/lard/restored = map_storage.Load_Entry(state, entry, starting_loc = H)
	if (!restored)
		soap_reload_check(FALSE, "the bar reloads from disk")
		return
	restored.after_load()
	soap_reload_check(restored.used == 7 && restored.icon_state == "soap_lard_2", "saved wear and its sprite are preserved")
	soap_reload_check(!restored.washing, "the restored bar has no unfinished wash")
	H.l_hand = restored
	H.attackby(restored, H)
	soap_reload_check(H.hygiene == HYGIENE_LEVEL_CLEAN && restored.used == 8 && !restored.washing, "the next real wash cleans the player and spends one use")

	// A world already saved by an older build can still contain the old flag.
	var/entry_dir = map_storage.entry_path(state, entry)
	state["[entry_dir]/washing"] << TRUE
	state.Flush()
	state = null
	state = new("soap.sav")
	H.l_hand = null
	qdel(restored)
	map_storage.clear_bookkeeping()
	var/obj/item/weapon/soap/lard/old_save = map_storage.Load_Entry(state, entry, starting_loc = H)
	old_save?.after_load()
	soap_reload_check(old_save && !old_save.washing && old_save.used == 7, "a save from before the fix ignores the obsolete busy flag without resetting wear")
