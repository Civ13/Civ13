// Verify replacement of the actual civilian helicopter skin image at cabin entry.
#include "../probe_support/probe_guard.dm"

/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/cabin_roof_probe/New()
	map = src

/mob/living/human/cabin_roof_probe/New()
	icon_update = FALSE
	return

var/cabin_roof_failures = 0
var/cabin_roof_runtime = FALSE

/proc/cabin_roof_check(ok, label)
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"
	if (!ok)
		cabin_roof_failures++
		probe_guard_fail(label)

/world/Error(exception/e)
	cabin_roof_runtime = TRUE
	cabin_roof_check(FALSE, "runtime [e] [e.file]:[e.line]")

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.dir_set_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/cabin_roof_probe
		cabin_roof_checks()
		probe_guard_finish()
	catch(var/exception/e)
		cabin_roof_runtime = TRUE
		cabin_roof_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = cabin_roof_failures + (!!probe_guard_verdict() && !cabin_roof_failures), "runtime_error" = cabin_roof_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/cabin_roof_checks()
	var/turf/outside = locate(4, 4, 1)
	var/turf/inside = locate(5, 4, 1)
	var/obj/structure/vehicleparts/frame/car/aircraft/r4/cockpit/right/cabin = new(inside)
	var/mob/living/human/cabin_roof_probe/H = new(outside)
	var/image/unrelated = image('icons/obj/vehicles/r4_airframe.dmi', outside, "r4_2_2_floor")
	var/list/images = list(unrelated)
	var/list/had = H.sync_vehicle_roofs(images, null, outside, 3)
	var/image/old_roof = cabin.roof
	cabin_roof_check(old_roof && (old_roof in images), "outside view shows the cabin's roof")
	cabin.update_icon()
	var/image/current = cabin.roof
	cabin_roof_check(current != old_roof, "a cabin redraw replaces the roof image")
	had = H.sync_vehicle_roofs(images, had, outside, 3)
	cabin_roof_check((current in images) && !(old_roof in images), "outside refresh removes the replaced helicopter roof")
	H.forceMove(inside)
	had = H.sync_vehicle_roofs(images, had, inside, 3)
	cabin_roof_check(!(current in images) && !(old_roof in images), "boarding removes both roof images so neither covers the cabin")
	H.forceMove(outside)
	had = H.sync_vehicle_roofs(images, had, outside, 3)
	cabin_roof_check((current in images) && !(old_roof in images), "leaving the cabin redraws only the current roof")
	H.forceMove(locate(12, 4, 1))
	had = H.sync_vehicle_roofs(images, had, get_turf(H), 2)
	cabin_roof_check(images.len == 1 && (unrelated in images), "leaving the preload range removes the old roof but not unrelated images")
