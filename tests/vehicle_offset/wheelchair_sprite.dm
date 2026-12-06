// Exercise the real wheelchair appearance on creation and rotation.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/wheelchair_probe/New()
	map = src

var/wheelchair_probe_checks = 0
var/wheelchair_probe_failures = 0
var/wheelchair_probe_runtime_error = FALSE

/proc/wheelchair_probe_check(condition, label)
	wheelchair_probe_checks++
	if (!condition)
		wheelchair_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	wheelchair_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/wheelchair_probe
		var/turf/T = locate(3, 2, 1)
		var/obj/structure/bed/chair/wheelchair/C = new(T)
		var/image/appearance = C.overlays.len ? C.overlays[1] : null
		wheelchair_probe_check(C.icon_state == "wheelchair" && appearance?.icon_state == "wheelchair_overlay", "a fresh wheelchair draws its existing frame art")
		var/mob/living/human/rider = new(T)
		rider.buckled = C
		C.buckled_mob = rider
		for (var/facing in list(NORTH, EAST, SOUTH, WEST))
			C.set_dir(facing)
			appearance = C.overlays.len ? C.overlays[1] : null
			wheelchair_probe_check(C.overlays.len == 1 && (appearance?.icon_state in icon_states(C.icon)), "the overlay refers to a real state when turning to [facing]")
			wheelchair_probe_check(appearance?.dir == facing && rider.dir == facing, "the frame and rider turn together to [facing]")
		C.update_icon()
		wheelchair_probe_check(C.overlays.len == 1, "refreshing the icon replaces rather than duplicates the frame")

		var/obj/structure/bed/chair/wheelchair/saved = new(locate(6, 6, 1))
		saved.set_dir(EAST)
		var/savefile/F = new("wheelchair.sav")
		F["/format_version"] << 2
		map_storage.clear_bookkeeping()
		map_storage.saving_z = 1
		var/ref = map_storage.BuildVarDirectory(F, saved, 1)
		map_storage.clear_bookkeeping()
		var/obj/structure/bed/chair/wheelchair/restored = map_storage.Load_Entry(F, ref, starting_loc = locate(7, 6, 1))
		for (var/datum/D in map_storage.all_loaded.Copy())
			D.after_load()
		appearance = restored?.overlays.len ? restored.overlays[1] : null
		wheelchair_probe_check(restored?.dir == EAST && appearance?.dir == EAST && appearance?.icon_state == "wheelchair_overlay", "a restored wheelchair draws its frame in the saved direction")
	catch(var/exception/e)
		wheelchair_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = wheelchair_probe_checks, "failures" = wheelchair_probe_failures, "runtime_error" = wheelchair_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
