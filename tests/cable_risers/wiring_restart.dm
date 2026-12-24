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
	map.ordinal_age = 8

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
		SET_LAZY_ON(engine, fueltank, tank)
		var/problem = ship.assemble(NORTH)
		riser_check("restart ship assembled ([problem])", !problem && wheel.ship == ship && ship.engine == engine, TRUE)
		var/mob/living/human/H = new(locate(6, 8, 1))
		var/obj/structure/lamp/lamp_small/lamp = new(locate(8, 8, 1))
		riser_check("restart ship wired by hand", riser_wire_device(H, engine, locate(6, 8, 1)) && riser_wire_device(H, lamp, locate(7, 8, 1)), TRUE)
		engine.turn_on(H)
		riser_check("restart ship lamp powered before save", lamp.draw_cable_power(), TRUE)
		engine.on = FALSE
		engine.power_off_connections()
		if (!stow_boat)
			riser_bilge_restart("save", H)
			var/turf/dock = locate(6, 8, 1)
			dock = dock.ChangeTurf(/turf/floor/plating)
			var/obj/structure/civ_generator/shore_port/outlet/outlet = new(dock)
			var/obj/structure/civ_generator/shore_port/inlet/inlet = new(engine.loc)
			riser_check("restart fixture installs the shore outlet and inlet", riser_fastened_shore_port(outlet, H) && riser_fastened_shore_port(inlet, H), TRUE)
			riser_check("restart fixture wires the shore outlet", riser_wire_device(H, outlet, engine.loc), TRUE)
			var/obj/item/stack/cable_coil/lead = new(H.loc, 1)
			H.put_in_active_hand(lead)
			inlet.attackby(lead, H)
			H.drop_from_inventory(lead)
			var/obj/structure/engine/riser_tester/shore_engine = new(dock)
			if (outlet.powersource)
				outlet.powersource.connections |= shore_engine
				shore_engine.connections |= outlet.powersource
			H.forceMove(dock)
			inlet.MouseDrop_T(outlet, H)
			riser_check("an actual live import powers the lamp before the world save", inlet.peer == outlet && !!outlet.peer && !engine.on && lamp.draw_cable_power() && outlet.powersource.powerflow == 70, TRUE)
		qdel(H)
		if (stow_boat)
			var/obj/structure/cable/lead = locate() in engine.loc
			var/obj/structure/battery/lithium_ion/cell = new(engine.loc)
			cell.anchored = TRUE
			cell.stored_energy = 75
			SET_LAZY_ON(cell, powersource, lead)
			lead.connections |= cell
			var/obj/structure/civ_generator/shore_port/inlet/stowed_inlet = new(engine.loc)
			stowed_inlet.anchored = TRUE
			SET_LAZY_ON(stowed_inlet, wiring_frame, lead.wiring_frame)
			SET_LAZY_ON(stowed_inlet, powersource, lead)
			lead.connections |= stowed_inlet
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
		var/obj/structure/civ_generator/shore_port/inlet/stowed_inlet = locate() in locate(7, 8, 1)
		riser_check("haul-out restores the inlet's original local lead without a shore connection", stowed_inlet?.connected() && stowed_inlet.powersource == cell?.powersource && !stowed_inlet.peer && !stowed_inlet.available_output(), TRUE)
	var/obj/structure/vehicleparts/shipwheel/wheel = locate() in locate(8, 7, 1)
	var/obj/structure/vehicleparts/axis/ship/ship = wheel?.ship
	var/obj/structure/engine/internal/gasoline/engine = ship?.engine
	var/obj/structure/lamp/lamp_small/lamp = locate() in locate(8, 8, 1)
	var/obj/structure/cable/source = locate() in locate(7, 8, 1)
	var/obj/structure/cable/load = lamp?.powersource
	riser_check("reload restores both wire mounts on the original frame tiles", source?.mounted_axis() == ship && load?.mounted_axis() == ship && !!ship, TRUE)
	riser_check("reload restores reciprocal device leads and fuel", engine?.fueltank?.reagents?.total_volume == 23 && (source in engine.connections) && (engine in source.connections) && (lamp in load.connections), TRUE)
	var/mob/living/human/operator = new(locate(6, 8, 1))
	if (!stow_boat)
		riser_bilge_restart("load", operator)
		operator.forceMove(locate(6, 8, 1))
		var/obj/structure/civ_generator/shore_port/outlet/outlet = locate() in locate(6, 8, 1)
		var/obj/structure/civ_generator/shore_port/inlet/inlet = locate() in locate(7, 8, 1)
		riser_check("restart restores both ports and leads but no live plug", outlet?.connected() && inlet?.connected() && inlet.powersource == source && !outlet.peer && !inlet.peer && !ship.shore_inlet, TRUE)
		riser_check("the restored world grid has generation without exporting to the reloaded ship", outlet?.powersource?.rebuild_supply() == 100 && lamp && !lamp.draw_cable_power(), TRUE)
		var/obj/structure/cellar_pump/sump/shore_pump = new(lamp.loc)
		operator.forceMove(lamp.loc)
		var/obj/item/stack/cable_coil/coil = new(operator.loc, 1)
		operator.put_in_active_hand(coil)
		shore_pump.attackby(coil, operator)
		qdel(coil)
		operator.forceMove(locate(6, 8, 1))
		riser_check("the modular sump uses the mounted lead and gets no power before plugging in", shore_pump.powersource == load && !shore_pump.draw_cable_power(), TRUE)
		inlet?.MouseDrop_T(outlet, operator)
		riser_check("explicitly replugging the restored ports supplies the original lamp", inlet?.peer == outlet && lamp.draw_cable_power(), TRUE)
		riser_check("the modular sump draws only through that explicit shore connection", shore_pump.draw_cable_power() && load.currentflow == lamp.powerneeded + shore_pump.powerneeded, TRUE)
		outlet?.attack_hand(operator)
		riser_check("unplugging again leaves the restored onboard circuit intact", !inlet?.peer && !lamp.draw_cable_power() && lamp.powersource == load, TRUE)
		riser_check("unplugging cuts shore power to the modular sump", !shore_pump.draw_cable_power() && shore_pump.powersource == load, TRUE)
		qdel(shore_pump)
	engine?.turn_on(operator)
	riser_check("normal engine start powers the reloaded lamp", lamp && lamp.draw_cable_power() && load.powerflow == engine.maxpower && load.currentflow == lamp.powerneeded, TRUE)

/proc/riser_bilge_restart(phase, mob/living/human/operator)
	if (phase == "save")
		for (var/x in 15 to 19)
			for (var/y in 6 to 13)
				new /turf/floor/beach/water/deep/saltwater(locate(x, y, 1))
	var/turf/helm_site = locate(16, 7, 1)
	var/turf/pump_site = locate(16, 8, 1)
	var/turf/engine_site = locate(17, 8, 1)
	var/turf/forward = locate(16, 11, 1)
	if (phase == "save")
		for (var/x in 16 to 18)
			for (var/y in 7 to 12)
				var/obj/covers/steelplating/plate = new(locate(x, y, 1))
				plate.updateturf()
		new /obj/structure/hull_bulkhead(locate(16, 10, 1))
		new /obj/structure/hull_bulkhead(locate(18, 10, 1))
		new /obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight(locate(17, 10, 1))
		var/obj/structure/hull_tiller/helm = new(helm_site)
		var/problem = helm.commission("Restart Bilge", NORTH)
		var/datum/hull_ledger/L = helm.craft?.ledger
		riser_check("save fixture commissions a built hull with two compartments ([problem])", isnull(problem) && L?.bays_split(), TRUE)
		if (!L)
			return
		var/obj/structure/cellar_pump/sump/P = new(pump_site)
		P.battery = 0
		var/obj/structure/engine/internal/diesel/engine = new(engine_site)
		engine.anchored = TRUE
		var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank = new(engine_site)
		tank.anchored = TRUE
		tank.reagents.add_reagent("diesel", 61, safety = TRUE)
		SET_LAZY_ON(engine, fueltank, tank)
		riser_check("the same held-tool path wires the built hull's pump for the world save", riser_wire_device(operator, engine, pump_site) && riser_wire_device(operator, P, engine_site), TRUE)
		L.add_water(24, L.capacity(), pump_site)
		L.add_water(12, L.capacity(), forward)
		return
	var/obj/structure/hull_tiller/helm = locate() in helm_site
	var/datum/hull_ledger/L = helm?.craft?.ledger
	var/obj/structure/cellar_pump/sump/P = locate() in pump_site
	var/obj/structure/engine/internal/diesel/engine = locate() in engine_site
	riser_check("fresh world restores the ship's separate water levels and fitted sump link", L?.bays_split() && L.water_at(pump_site) == 24 && L.water_at(forward) == 12 && P?.powersource && !P.battery && (P in P.powersource.connections), TRUE)
	operator.forceMove(engine_site)
	engine?.turn_on(operator)
	riser_check("starting the restored engine drains only the restored pump's compartment", engine?.on && L?.pump_bilge(60) == 24 && P.running && P.battery == 5 && L.water_at(forward) == 12, TRUE)
