// Isolated native regression for motorcycle rider-cover overlays on involuntary exit.
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/motorcycle_cover_probe/New()
	return

/obj/structure/motorcycle_cover_probe_obstacle
	name = "motorcycle probe obstacle"
	density = TRUE

var/motorcycle_cover_failures = 0
var/motorcycle_cover_runtime_error = FALSE

/world/Error(exception/e)
	motorcycle_cover_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new /decl/observ/name_set
		GLOB.stat_set_event = new /decl/observ/stat_set
		makeDatumRefLists()
		movementMachine = new
		map = new /obj/map_metadata/motorcycle_cover_probe
		check_motorcycle_cover_exit(locate(3, 3, 1), TRUE)
		check_motorcycle_cover_exit(locate(8, 8, 1), FALSE)
	catch(var/exception/e)
		motorcycle_cover_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = motorcycle_cover_failures, "runtime_error" = motorcycle_cover_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/motorcycle_cover_check(condition, label)
	if (!condition)
		motorcycle_cover_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/motorcycle_overlay_states(obj/structure/vehicle/motorcycle/bike)
	var/list/states = list()
	for (var/overlay in bike.overlays)
		var/image/appearance = new /image(overlay)
		states += appearance.icon_state
	return states

/proc/check_motorcycle_cover_exit(turf/start, crash)
	var/scenario = crash ? "crash" : "rider moved off the tile"
	var/obj/structure/vehicle/motorcycle/m125/full/bike = new(start)
	bike.set_dir(EAST)
	var/mob/living/human/rider = new(start)
	sleep(5) // Complete the stock bike's delayed engine and color setup.
	var/base_state = "[bike.icon_state]_frame2_mask"
	var/cover_state = "[bike.icon_state]_overlay"
	var/cover_mask = "[bike.icon_state]_overlay_mask"
	var/list/empty_states = motorcycle_overlay_states(bike)
	motorcycle_cover_check((base_state in empty_states) && !(cover_state in empty_states) && !(cover_mask in empty_states), "[scenario]: empty bike shows only the frame from these overlays")

	// Establish the mounted state used by vehicle/MouseDrop_T without a client.
	bike.driver = rider
	rider.driver = TRUE
	rider.driver_vehicle = bike
	bike.ontop += rider
	motorcycle_cover_check(bike.buckle_mob(rider), "[scenario]: rider buckles to the bike")
	bike.update_overlay()
	var/list/occupied_states = motorcycle_overlay_states(bike)
	motorcycle_cover_check((cover_state in occupied_states) && (cover_mask in occupied_states), "[scenario]: seated rider shows both covers")

	bike.engine.on = TRUE
	bike.axis.currentspeed = 3
	bike.moving = TRUE
	motorcycle_cover_check(bike.check_engine(), "[scenario]: the engine check permits movement")
	if (crash)
		new /obj/structure/motorcycle_cover_probe_obstacle(get_step(bike, EAST))
	else
		rider.forceMove(get_step(bike, NORTH))
	bike.do_vehicle_check()

	motorcycle_cover_check(!bike.driver && !rider.driver_vehicle && !(rider in bike.ontop), "[scenario]: driver links are cleared")
	var/list/after_states = motorcycle_overlay_states(bike)
	motorcycle_cover_check(!(cover_state in after_states) && !(cover_mask in after_states), "[scenario]: both rider covers are cleared")
	motorcycle_cover_check(base_state in after_states, "[scenario]: the frame color overlay remains")
