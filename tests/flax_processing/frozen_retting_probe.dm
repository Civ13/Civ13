// Native flax/hemp entry and completion, with only the work waits shortened.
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

/obj/map_metadata/frozen_retting_probe/New()
	map = src

/mob/living/human/frozen_retting_probe/flax_processing_wait(delay, atom/target)
	return TRUE

/mob/living/human/frozen_retting_probe/rope_making_wait(delay, atom/target)
	return TRUE

var/retting_ice_checks = 0
var/retting_ice_failures = 0
var/retting_ice_runtime = FALSE

/proc/retting_ice_check(condition, label)
	retting_ice_checks++
	if (!condition)
		retting_ice_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	retting_ice_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		populate_material_list()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/frozen_retting_probe
		map.ordinal_age = 8
		build_research_tree()
		retting_surface_checks(2, /turf/floor/beach/water/ice, FALSE)
		retting_surface_checks(5, /turf/floor/beach/water, TRUE)
	catch(var/exception/e)
		retting_ice_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = retting_ice_checks, "failures" = retting_ice_failures, "runtime_error" = retting_ice_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/retting_surface_checks(row, water_type, liquid)
	var/turf/floor/beach/water/W = locate(4, row, 1)
	W = W.ChangeTurf(water_type, FALSE, FALSE)
	W.salty = FALSE
	var/mob/living/human/frozen_retting_probe/F = new(locate(3, row, 1))
	var/mob/living/human/frozen_retting_probe/H = new(locate(5, row, 1))
	var/obj/item/flax_bundle/flax = new
	var/obj/item/hemp_rope_bundle/hemp = new
	retting_ice_check(F.put_in_active_hand(flax) && H.put_in_active_hand(hemp) && is_liquid_water(W) == liquid, "[W] is the requested surface and both bundles start in hand")
	flax.afterattack(W, F, TRUE)
	hemp.afterattack(W, H, TRUE)
	if (liquid)
		var/obj/item/stack/rotten_flax/output = locate() in W
		retting_ice_check(QDELETED(flax) && output?.amount == 2, "fresh liquid water still produces two portions of retted flax")
		retting_ice_check(hemp.loc == W && hemp.stage == 1, "fresh liquid water still rets the hemp bundle")
	else
		retting_ice_check(!QDELETED(flax) && flax.loc == F && !flax.soak_stage, "ice leaves the unprocessed flax in the worker's hand")
		retting_ice_check(hemp.loc == H && !hemp.stage, "ice leaves the unprocessed hemp in the worker's hand")
		// A bundle left behind when the water freezes cannot continue on the ice.
		var/obj/item/flax_bundle/frozen_flax = new(W)
		var/obj/item/hemp_rope_bundle/frozen_hemp = new(W)
		retting_ice_check(!frozen_flax.soak(F, W) && !QDELETED(frozen_flax) && !frozen_flax.soak_stage, "flax left in frozen water cannot complete soaking")
		retting_ice_check(!frozen_hemp.ret(H, W) && !frozen_hemp.stage, "hemp left in frozen water cannot complete retting")
