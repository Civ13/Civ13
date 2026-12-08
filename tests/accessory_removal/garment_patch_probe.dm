// Native: patch the garment selected by the player, not its attached tie.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/plating
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/garment_patch_probe/New()
	map = src

var/garment_patch_checks = 0
var/garment_patch_failures = 0
var/garment_patch_runtime = FALSE

/proc/garment_patch_check(condition, label)
	garment_patch_checks++
	if (!condition)
		garment_patch_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	garment_patch_runtime = TRUE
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
		Master.start_timer_loop()
		new /obj/map_metadata/garment_patch_probe
		garment_patch_trial(TRUE, /obj/item/stack/material/rags, 5, 2)
		garment_patch_trial(TRUE, /obj/item/stack/material/cloth, 10, 4)
		garment_patch_trial(FALSE, /obj/item/stack/material/woolcloth, 12, 6)
	catch (var/exception/e)
		garment_patch_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("checks" = garment_patch_checks, "failures" = garment_patch_failures, "runtime_error" = garment_patch_runtime, "commit" = world.params["tested_commit"], "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/garment_patch_trial(with_tie, patch_type, amount_healed, x)
	var/turf/site = locate(x, 3, 1)
	var/mob/living/human/U = new(locate(x, 2, 1))
	var/obj/item/clothing/under/loincotton/garment = new(site)
	garment.health = 10
	var/obj/item/clothing/accessory/tie
	if (with_tie)
		tie = new
		garment_patch_check(U.put_in_active_hand(tie), "tie is held before fitting")
		garment.attackby(tie, U)
		garment_patch_check(tie.loc == garment && (tie in garment.accessories), "the ordinary tie is still attached")
		tie.health = 10
	var/obj/item/stack/supply = new patch_type
	supply.amount = 2
	garment_patch_check(U.put_in_active_hand(supply), "[patch_type]: patching material is held")
	garment.attackby(supply, U)
	garment_patch_check(garment.health == 10 + amount_healed, "[patch_type]: repairs the selected garment")
	if (with_tie)
		garment_patch_check(tie.loc == garment && tie.health == 10, "[patch_type]: leaves the attached tie unchanged")
	garment_patch_check(supply.loc == U && supply.amount == 1, "[patch_type]: uses exactly one piece")
