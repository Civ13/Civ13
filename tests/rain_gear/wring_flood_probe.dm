// Exercise the actual Wring Out Clothes verb as floodwater rises.
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 8
	maxy = 6
	maxz = 1
	turf = /turf/floor/plating
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/wring_flood_probe/New()
	map = src

var/wring_probe_failures = 0
var/wring_probe_checks = 0
var/wring_probe_runtime = FALSE

/proc/wring_probe_check(condition, label)
	wring_probe_checks++
	if (!condition)
		wring_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	wring_probe_runtime = TRUE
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
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/wring_flood_probe
		wring_probe_run()
	catch(var/exception/e)
		wring_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = wring_probe_checks, "failures" = wring_probe_failures, "runtime_error" = wring_probe_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/wring_probe_run()
	var/turf/site = locate(3, 3, 1)
	var/mob/living/human/H = new(site)
	H.cold_wetness = 0.8
	var/datum/river_flood/F = new
	F.maxx = world.maxx
	F.maxy = world.maxy
	F.z_level = site.z
	F.count = 1
	for (var/y in 1 to F.maxy)
		F.label_rows += "0101010101010101"
		F.threshold_rows += "00000000"
	F.stage = list(0)
	map.river_flood_cache = F
	map.river_flood_loaded = TRUE

	wring_probe_check(!H.in_soaking_water(), "the player starts on dry ground")
	H.wring_out_clothes()
	wring_probe_check(abs(H.cold_wetness - 0.3) < 0.001, "wringing on dry land leaves clothes damp")
	H.cold_wetness = 0.8
	spawn(4)
		wring_probe_check(!H.may_do_after, "water rises while the real wringing action is underway")
		F.stage[1] = 1
		wring_probe_check(H.loc == site && H.in_soaking_water(), "the same tile is now under waist-deep water")
	H.wring_out_clothes()
	wring_probe_check(abs(H.cold_wetness - 0.8) < 0.001, "flooding interrupts the wring without reducing wetness")

	F.stage[1] = 0
	H.wring_out_clothes()
	wring_probe_check(abs(H.cold_wetness - 0.3) < 0.001, "the player can wring their clothes again once the flood recedes")

	// Same map tile, but the loft stays dry until the water reaches it.
	var/obj/structure/loft/upper = new(site)
	H.loft_floor = upper
	F.stage[1] = 1
	wring_probe_check(!H.in_soaking_water(), "waist-deep water below does not soak clothes on the dry loft")
	H.cold_wetness = 0.8
	H.wring_out_clothes()
	wring_probe_check(abs(H.cold_wetness - 0.3) < 0.001, "the player can wring on the dry loft while the ground is flooded")
	F.stage[1] = STOREY_HEIGHT_LEVELS * 2
	wring_probe_check(H.in_soaking_water(), "clothes soak when floodwater reaches the loft itself")
	H.loft_floor = null
