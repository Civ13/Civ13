// Use ordinary held-pot clicks to water a wheat crop and its plot.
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

/obj/map_metadata/crop_watering_probe/New()
	map = src

var/crop_watering_checks = 0
var/crop_watering_failures = 0
var/crop_watering_runtime_error = FALSE

/proc/crop_watering_check(condition, label)
	crop_watering_checks++
	if (!condition)
		crop_watering_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	crop_watering_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/crop_watering_clicks()
	var/turf/floor/dirt/ploughed/plot = new(locate(3, 3, 1))
	var/turf/floor/dirt/ploughed/empty_plot = new(locate(4, 3, 1))
	var/obj/structure/farming/plant/wheat/crop = new(plot)
	var/mob/living/human/user = new(locate(3, 2, 1))
	user.hand = 0
	user.a_intent = I_HELP
	var/obj/item/weapon/reagent_containers/glass/small_pot/clay/pot = new
	crop_watering_check(user.put_in_r_hand(pot) && user.Adjacent(crop), "the player holds an open pot next to the crop")
	pot.amount_per_transfer_from_this = 10

	crop.water = 20
	pot.reagents.add_reagent("water", 20)
	pot.resolve_attackby(plot, user)
	crop_watering_check(crop.water == 30 && pot.reagents.total_volume == 10, "clicking the planted soil waters the crop with one pour")
	pot.resolve_attackby(empty_plot, user)
	crop_watering_check(pot.reagents.total_volume == 10, "clicking bare soil on Help keeps the remaining water")

	crop.water = 20
	pot.reagents.add_reagent("water", 10)
	pot.resolve_attackby(crop, user)
	crop_watering_check(crop.water == 30 && pot.reagents.total_volume == 10, "clicking the crop waters it with the same single pour")

	crop.water = 20
	pot.reagents.clear_reagents()
	pot.reagents.add_reagent("water", 10)
	pot.reagents.add_reagent("sugar", 10)
	pot.resolve_attackby(crop, user)
	crop_watering_check(crop.water == 25 && pot.reagents.get_reagent_amount("water") == 5 && pot.reagents.total_volume == 10, "a direct mixed pour credits only its water share")

	pot.flags &= ~OPENCONTAINER
	crop.water = 20
	var/before = pot.reagents.total_volume
	pot.resolve_attackby(crop, user)
	crop_watering_check(crop.water == 20 && pot.reagents.total_volume == before, "a sealed pot cannot water the crop")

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
		new /obj/map_metadata/crop_watering_probe
		crop_watering_clicks()
	catch(var/exception/e)
		crop_watering_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = crop_watering_checks, "failures" = crop_watering_failures, "runtime_error" = crop_watering_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
