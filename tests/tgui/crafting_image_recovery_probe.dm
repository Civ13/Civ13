// Isolates the server side of crafting thumbnail recovery. The browser-side
// first-load error is covered by CraftingWindow.test.tsx.
// Run with tests/ecology_spawning/run_linux.py . tests/tgui/crafting_image_recovery_probe.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 2
	maxy = 2
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/craft_picture_failures = 0
var/craft_picture_runtime = FALSE
/proc/craft_picture_check(ok, what)
	if (!ok)
		craft_picture_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [what]"
/world/Error(exception/e)
	craft_picture_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/datum/crafting_window/picture_probe
	var/list/last_recovery
	var/pushes = 0
/datum/crafting_window/picture_probe/push_cached()
	pushes++
	last_recovery = image_recovery

/world/New()
	OpenPort("none")
	try
		var/datum/crafting_window/picture_probe/W = new
		W.cached = list("unrelated" = 1)
		var/key = "craft_[md5("stone block")].png"
		W.image_types = list()
		W.image_types[key] = /obj/item/stack/material/stone
		W.recover_images("not-an-offered-image")
		craft_picture_check(!W.pushes, "unoffered names are ignored")
		W.recover_images("[key],[key],[key],[key],[key],[key],[key],[key],[key]")
		craft_picture_check(!W.pushes, "overlong retry batches are ignored")
		W.recover_images("[key],[key]")
		var/bytes = W.last_recovery?[key]
		craft_picture_check(W.pushes == 1 && length(W.last_recovery) == 1 && findtext(bytes, "iVBORw0KGgo") == 1, "one real PNG is returned for a duplicate request")
		craft_picture_check(!("image_recovery" in W.cached) && W.cached["unrelated"], "normal snapshots do not retain fallback bytes")
		W.recover_images(key)
		craft_picture_check(W.pushes == 1, "the same PNG cannot be requested repeatedly")
	catch (var/exception/e)
		craft_picture_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = craft_picture_failures, "runtime_error" = craft_picture_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
