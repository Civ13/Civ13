// Two fresh processes use the normal world save, validation and import paths.
/proc/riser_wiring_restart(phase)
	var/stow_boat = world.params["stored_boat"] == "1"
	config = new
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	ticker = new /datum/controller/gameticker
	processes.time_of_day = new
	processes.weather = new
	processes.garbage = new
	processes.garbage.setup()
	GLOB = new
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	makeDatumRefLists()
	initialize_chemical_reagents()
	first_names_male = list("Test")
	first_names_female = list("Test")
	last_names = list("Sailor")
	movementMachine = new
	time_of_day = "Morning"
	times_of_day = list("Morning")
	game_hour = 9
	game_id = "wired-vehicle-fixture"
	map = new /obj/map_metadata/nomads(locate(1, 1, 1))
	map.durable_timer_queue().cancel_all()
	map.persistence = TRUE

	if (phase == "save")
		for (var/x in 5 to 12)
			for (var/y in 5 to 12)
				new /turf/floor/beach/water/deep/saltwater(locate(x, y, 1))
		for (var/x in 7 to 9)
			for (var/y in 7 to 9)
				new /obj/structure/vehicleparts/frame/ship(locate(x, y, 1))
		var/obj/structure/vehicleparts/axis/ship/ship = new(locate(7, 7, 1))
		var/obj/structure/vehicleparts/shipwheel/wheel = new(locate(8, 7, 1))
		wheel.anchored = TRUE
		var/obj/structure/engine/internal/gasoline/engine = new(locate(7, 8, 1))
		engine.anchored = TRUE
		var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank = new(engine.loc)
		tank.anchored = TRUE
		tank.reagents.add_reagent(engine.fuels[1], 23, safety = TRUE)
		engine.fueltank = tank
		var/problem = ship.assemble(NORTH)
		riser_check("restart ship assembled ([problem])", !problem && wheel.ship == ship && ship.engine == engine, TRUE)
		var/mob/living/human/H = new(locate(6, 8, 1))
		var/obj/structure/lamp/lamp_small/lamp = new(locate(8, 8, 1))
		riser_check("restart ship wired by hand", riser_wire_device(H, engine, locate(6, 8, 1)) && riser_wire_device(H, lamp, locate(7, 8, 1)), TRUE)
		engine.turn_on(H)
		riser_check("restart ship lamp powered before save", lamp.draw_cable_power(), TRUE)
		engine.on = FALSE
		engine.power_off_connections()
		qdel(H)
		if (stow_boat)
			var/obj/structure/cable/lead = locate() in engine.loc
			var/obj/structure/battery/lithium_ion/cell = new(engine.loc)
			cell.anchored = TRUE
			cell.stored_energy = 75
			cell.powersource = lead
			lead.connections |= cell
			var/obj/structure/boathouse/house = new(locate(5, 5, 1))
			var/obj/structure/boathouse_stored/record = house.store_boat(ship)
			riser_check("wired craft is stowed before saving", record?.boat() == ship && lamp.powersource && (cell in lead.connections), TRUE)
		riser_check("full world saved ([map_storage.last_error])", map_storage.Save_World(), TRUE)
		riser_check("save published its completion marker", fexists("map_saves/save_complete.txt"), TRUE)
		return

	riser_check("fresh process starts with no vehicle", !locate(/obj/structure/vehicleparts/axis/ship), TRUE)
	var/datum/persistence_world_operation/operation = begin_persistence_operation(map_storage, "load")
	if (!operation || !map_storage.validate_world_save())
		riser_check("saved world passes preflight ([map_storage.last_error])", FALSE, TRUE)
		return
	map_storage.suspend_durable_world()
	map_storage.ClearMap()
	var/loaded = map_storage.run_world_operation("load", operation) && map_storage.load_map_metadata()
	riser_check("full world imported ([map_storage.last_error])", loaded, TRUE)
	if (!loaded)
		return
	map_storage.restore_durable_world()
	riser_check("full load releases the operation", operation.finish(TRUE), TRUE)
	if (stow_boat)
		var/obj/structure/boathouse/house = locate() in locate(5, 5, 1)
		var/obj/structure/boathouse_stored/record = locate() in house
		riser_check("fresh import keeps the wired boat stored until haul-out", record?.boat() && !(record.boat() in ship_axes), TRUE)
		if (record)
			riser_check("boathouse hauls out the restored boat", !!house.retrieve_boat(record), TRUE)
		var/obj/structure/battery/lithium_ion/cell = locate() in locate(7, 8, 1)
		riser_check("haul-out restores the battery lead and original charge without energizing it", cell?.powersource?.loc == cell?.loc && cell?.stored_energy == 75 && cell.mode == "off", TRUE)
	var/obj/structure/vehicleparts/shipwheel/wheel = locate() in locate(8, 7, 1)
	var/obj/structure/vehicleparts/axis/ship/ship = wheel?.ship
	var/obj/structure/engine/internal/gasoline/engine = ship?.engine
	var/obj/structure/lamp/lamp_small/lamp = locate() in locate(8, 8, 1)
	var/obj/structure/cable/source = locate() in locate(7, 8, 1)
	var/obj/structure/cable/load = lamp?.powersource
	riser_check("reload restores both wire mounts on the original frame tiles", source?.mounted_axis() == ship && load?.mounted_axis() == ship && !!ship, TRUE)
	riser_check("reload restores reciprocal device leads and fuel", engine?.fueltank?.reagents?.total_volume == 23 && (source in engine.connections) && (engine in source.connections) && (lamp in load.connections), TRUE)
	riser_check("reloaded lamp requires the engine to be started", lamp && !lamp.draw_cable_power(), TRUE)
	var/mob/living/human/operator = new(locate(6, 8, 1))
	engine?.turn_on(operator)
	riser_check("normal engine start powers the reloaded lamp", lamp && lamp.draw_cable_power() && load.powerflow == engine.maxpower && load.currentflow == lamp.powerneeded, TRUE)
