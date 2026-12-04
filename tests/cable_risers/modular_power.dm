/proc/riser_wire_device(mob/living/human/H, obj/device, turf/standing)
	H.forceMove(standing)
	var/obj/item/stack/cable_coil/coil = new(standing, 1)
	if (!H.put_in_active_hand(coil))
		return FALSE
	device.attackby(coil, H)
	if (!QDELETED(coil) && H.item_is_in_hands(coil))
		H.drop_from_inventory(coil)
	return !!QDELETED(coil)

/proc/riser_ship_power(mob/living/human/H)
	for (var/x in 7 to 16)
		for (var/y in 7 to 16)
			new /turf/floor/beach/water/deep/saltwater(locate(x, y, 1))
	var/turf/engine_site = locate(10, 10, 1)
	var/turf/lamp_site = locate(11, 10, 1)
	var/obj/structure/cable/quay = riser_cable(10, 10, 1)
	var/obj/structure/cable/shore_above = riser_cable(10, 10, 2)
	var/obj/item/connector/shore_riser = riser_secure(/obj/item/connector/riser, 10, 10, 2)
	for (var/x in 10 to 12)
		for (var/y in 9 to 12)
			new /obj/structure/vehicleparts/frame/ship(locate(x, y, 1))
	var/obj/structure/vehicleparts/shipwheel/W = new(locate(11, 9, 1))
	W.anchored = TRUE
	var/obj/structure/engine/internal/gasoline/E = new(engine_site)
	// A 4L motor built by the engine maker can haul this full hull.
	E.enginesize = 4000
	E.maxpower *= 4
	E.fuelefficiency *= 4
	E.anchored = TRUE
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank = new(engine_site)
	E.fueltank = tank
	tank.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
	var/obj/structure/vehicleparts/axis/ship/A = new(locate(10, 9, 1))
	var/reason = A.assemble(NORTH)
	riser_check("modular ship assembles with original wheel and engine ([reason])", !reason && W.ship == A && A.engine == E, TRUE)
	if (reason || W.ship != A || A.engine != E)
		return
	var/obj/structure/lamp/lamp_small/inside = new(lamp_site)
	riser_check("ship engine accepts its own cable over a world cable", riser_wire_device(H, E, locate(9, 10, 1)), TRUE)
	riser_check("ship lamp accepts an onboard cable", riser_wire_device(H, inside, engine_site), TRUE)
	var/obj/structure/cable/feed
	for (var/obj/structure/cable/C in E.connections)
		feed = C
	var/obj/structure/cable/load = inside.powersource
	if (!feed || !load)
		return
	riser_check("engine off gives no ship power", inside.draw_cable_power(), FALSE)
	var/fuel_before = tank.reagents.total_volume
	var/start_time = world.time
	E.turn_on(H)
	riser_check("running engine powers a real lamp aboard", E.on && inside.draw_cable_power(), TRUE)
	riser_check("ship counts one rated source", load.powerflow, E.maxpower)
	riser_check("ship counts one real load", load.currentflow, inside.powerneeded)
	riser_check("ship source does not feed overlapping world wire", quay.rebuild_supply(), 0)
	var/obj/structure/cellar_pump/sump/pump = new(lamp_site)
	var/obj/item/stack/cable_coil/pump_coil = new(H.loc, 1)
	H.put_in_active_hand(pump_coil)
	pump.attackby(pump_coil, H)
	riser_check("a sump connects to a modular ship's own cable without gaining a built-hull bilge", pump.powersource == load && load.mounted_axis() == A && pump.draw_cable_power() && !hull_ledger_at(lamp_site) && !quay.rebuild_supply(), TRUE)
	pump.release_power()
	qdel(pump)
	qdel(pump_coil)
	var/obj/item/connector/riser/onboard_riser = new(get_turf(H))
	H.put_in_active_hand(onboard_riser)
	onboard_riser.attack_self(H)
	riser_check("hand-installed ship riser belongs to the frame", onboard_riser.anchored && onboard_riser.wiring_frame == feed.wiring_frame, TRUE)
	riser_check("aligned world riser stays separate", shore_riser.anchored && !onboard_riser.riser_partners().len && !shore_above.rebuild_supply(), TRUE)
	riser_check("save retains frame mounting", ("wiring_frame" in feed.get_saved_vars()) && ("wiring_frame" in onboard_riser.get_saved_vars()), TRUE)
	A.anchor = FALSE
	A.moving = TRUE
	A.currentspeed = 1
	H.forceMove(get_turf(W))
	riser_check("normal modular helm turns the ship", W.turndir(H, "left"), TRUE)
	riser_check("turn keeps original lamps, leads and demand", inside.powersource == load && inside.draw_cable_power() && load.currentflow == inside.powerneeded && (feed in E.connections), TRUE)
	riser_check("turn rotates the deck cable shape", feed.tiledir, "vertical")
	var/turf/before = get_turf(A)
	riser_check("normal checked ship step moves", A.do_vehicle_check() && A.do_move() && get_turf(A) != before, TRUE)
	riser_check("ship step retains source, riser, and load", inside.powersource == load && onboard_riser.anchored && onboard_riser.loc == feed.loc && inside.draw_cable_power() && load.powerflow == E.maxpower, TRUE)
	riser_check("world wire stays in place and unpowered", quay.loc == engine_site && !QDELETED(quay) && !quay.rebuild_supply(), TRUE)
	if (world.time <= W.lastdirchange)
		sleep(W.lastdirchange - world.time + 1)
	riser_check("opposite helm turn restores orientation without interrupting power", W.turndir(H, "right") && feed.tiledir == "horizontal" && inside.draw_cable_power(), TRUE)
	var/fuel_tick = start_time + E.starting_snd_len + 12
	if (world.time < fuel_tick)
		sleep(fuel_tick - world.time)
	riser_check("onboard generation still consumes its engine fuel", tank.reagents.total_volume < fuel_before, TRUE)
	H.forceMove(get_turf(feed))
	var/obj/item/weapon/wirecutters/cutters = new(H.loc)
	H.put_in_active_hand(cutters)
	feed.attackby(cutters, H)
	riser_check("cutting the onboard cable drops power and engine membership", !inside.draw_cable_power() && !(feed in E.connections), TRUE)
	H.drop_from_inventory(cutters)
	E.on = FALSE
	A.stopmovementloop()

/proc/riser_aircraft_power(mob/living/human/H)
	for (var/x in 18 to 29)
		for (var/y in 8 to 19)
			new /turf/sky/building(locate(x, y, 2))
	var/obj/structure/vehicleparts/axis/aircraft/A = build_light_plane(locate(22, 13, 1))
	var/obj/structure/engine/internal/E = A.engine
	var/turf/source = get_turf(E)
	var/turf/target = get_step(source, EAST)
	if (!modular_wiring_frame(target))
		target = get_step(source, WEST)
	var/obj/structure/lamp/lamp_small/L = new(target)
	var/obj/structure/cable/standing_wire = riser_cable(source.x, source.y, source.z)
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		new /obj/covers/roads/modern/runway(F.loc)
	E.fueltank.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
	riser_check("plane engine wires on its own frame", riser_wire_device(H, E, target), TRUE)
	riser_check("plane lamp wires on the adjacent frame", riser_wire_device(H, L, source), TRUE)
	E.turn_on(H)
	var/obj/structure/cable/load = L.powersource
	riser_check("plane engine feeds same accounting as ship", load && L.draw_cable_power() && load.powerflow == E.maxpower, TRUE)
	riser_check("normal takeoff shifts the wired aircraft one level", A.try_takeoff() && A.flight_z() == 2, TRUE)
	riser_check("flight lift keeps the original powered lamp on board", L.z == 2 && load?.z == 2 && L.powersource == load && L.draw_cable_power() && load.currentflow == L.powerneeded, TRUE)
	riser_check("ground wire stays under the runway", standing_wire.loc == source && !standing_wire.rebuild_supply(), TRUE)
	var/datum/extraction_vehicle_transfer/T = new
	A.driver = H
	A.air_crossing_asking = TRUE
	T.flight_crew = list(H)
	riser_check("unsupported aircraft wiring refuses bounded capture safely", !T.capture(A, TRUE) && findtext(T.last_error, "Unsupported footprint atom") && L.powersource == load && L.draw_cable_power(), TRUE)
	A.air_crossing_asking = FALSE
	E.on = FALSE
	riser_check("engine shutdown removes aircraft power immediately", !L.draw_cable_power(), TRUE)
	E.turn_on(H)
	var/obj/structure/vehicleparts/frame/mount = load?.wiring_frame
	if (mount)
		mount.forceMove(locate(31, 20, 2))
	riser_check("a frame removed alone detaches its cable and consumer", mount && !load.wiring_frame && !L.powersource && !L.draw_cable_power(), TRUE)
	E.on = FALSE

/proc/riser_submarine_power(mob/living/human/H)
	map.sea_layer_surface_z = 3
	for (var/x in 22 to 31)
		for (var/y in 1 to 7)
			new /turf/floor/beach/water/deep/saltwater(locate(x, y, 3))
			new /turf/floor/beach/water/deep/saltwater/underwater/sea_layer(locate(x, y, 2))
	var/obj/structure/vehicleparts/axis/ship/submarine/S = build_submarine(locate(24, 2, 3))
	var/obj/structure/engine/internal/E = S?.engine
	if (!E)
		riser_check("working modular submarine builds", FALSE, TRUE)
		return
	var/turf/source = get_turf(E)
	var/turf/site = get_step(source, WEST)
	if (modular_wiring_frame(site)?.axis != S)
		site = get_step(source, EAST)
	var/obj/structure/lamp/lamp_small/L = new(site)
	riser_check("submarine engine and lamp accept held cable on their own frames", riser_wire_device(H, E, site) && riser_wire_device(H, L, source), TRUE)
	var/obj/structure/cable/load = L.powersource
	if (!load)
		return
	E.fueltank.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
	E.turn_on(H)
	riser_check("running submarine engine powers its lamp at the surface", L.draw_cable_power() && load.powerflow == E.maxpower, TRUE)
	var/obj/structure/cable/seabed = riser_cable(load.x, load.y, 2)
	var/turf/below = get_turf(seabed)
	S.moving = TRUE
	riser_check("refused dive keeps the original circuit on the surface", !!S.change_depth(TRUE) && L.z == 3 && L.powersource == load && L.draw_cable_power(), TRUE)
	S.moving = FALSE
	var/refusal = S.change_depth(TRUE)
	riser_check("ballast dive carries the same powered circuit below ([refusal])", !refusal && S.submerged && L.z == 2 && load.mounted_axis() == S && L.powersource == load && L.draw_cable_power(), TRUE)
	riser_check("cable on the seabed stays separate", seabed.loc == below && !seabed.rebuild_supply(), TRUE)
	refusal = S.change_depth(FALSE)
	riser_check("surfacing carries the same circuit back up ([refusal])", !refusal && !S.submerged && L.z == 3 && L.powersource == load && L.draw_cable_power(), TRUE)
	E.on = FALSE
	map.sea_layer_surface_z = 0

/proc/riser_hand_vertical(mob/living/human/H)
	var/turf/lower = locate(20, 4, 1)
	var/turf/upper = locate(20, 4, 2)
	var/obj/structure/engine/riser_tester/E = new(lower)
	E.anchored = TRUE
	var/obj/structure/lamp/lamp_small/L = new(upper)
	riser_check("wire a real upper lamp and lower engine", riser_wire_device(H, E, locate(19, 4, 1)) && riser_wire_device(H, L, locate(19, 4, 2)), TRUE)
	riser_check("same XY gives no power without risers", !L.draw_cable_power(), TRUE)
	H.forceMove(lower)
	var/obj/item/connector/riser/bottom = new(lower)
	H.put_in_active_hand(bottom)
	bottom.attack_self(H)
	riser_check("one hand-installed riser gives no power", bottom.anchored && !L.draw_cable_power(), TRUE)
	H.forceMove(upper)
	var/obj/item/connector/riser/top = new(upper)
	H.put_in_active_hand(top)
	top.attack_self(H)
	L.do_light()
	riser_check("two installed risers illuminate the upper lamp", top.anchored && L.light_range && L.powersource.currentflow == L.powerneeded, TRUE)
	var/obj/item/weapon/wrench/W = new(upper)
	H.put_in_active_hand(W)
	top.attackby(W, H)
	L.do_light()
	riser_check("unfastening the upper riser extinguishes the lamp", !top.anchored && !L.light_range && !L.powersource.riser_links, TRUE)
	top.attackby(W, H)
	L.do_light()
	riser_check("refastening the same riser restores the lamp", top.anchored && !!L.light_range, TRUE)
	H.drop_from_inventory(W)

/proc/riser_adjacent_vehicles(mob/living/human/H)
	var/turf/source = locate(22, 22, 1)
	var/turf/target = locate(23, 22, 1)
	var/obj/structure/vehicleparts/axis/car/first = new(source)
	var/obj/structure/vehicleparts/axis/car/second = new(target)
	var/obj/structure/vehicleparts/frame/car/F = new(source)
	var/obj/structure/vehicleparts/frame/car/G = new(target)
	F.axis = first
	G.axis = second
	first.components |= F
	second.components |= G
	var/obj/structure/engine/riser_tester/E = new(source)
	E.anchored = TRUE
	var/obj/structure/lamp/lamp_small/L = new(target)
	riser_check("place matching leads on adjacent but different vehicles", riser_wire_device(H, E, locate(21, 22, 1)) && riser_wire_device(H, L, source), TRUE)
	riser_check("adjacent vehicles do not share engine supply", L.powersource?.mounted_axis() == second && !L.draw_cable_power(), TRUE)

/proc/riser_check_modular_power()
	var/mob/living/human/H = new(locate(8, 9, 1))
	riser_hand_vertical(H)
	riser_adjacent_vehicles(H)
	riser_ship_power(H)
	riser_aircraft_power(H)
	riser_submarine_power(H)
