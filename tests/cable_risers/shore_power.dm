/proc/riser_fastened_shore_port(obj/structure/civ_generator/shore_port/P, mob/living/human/H)
	H.forceMove(get_turf(P))
	var/obj/item/weapon/wrench/W = new(H.loc)
	if (!H.put_in_active_hand(W))
		return FALSE
	P.attackby(W, H)
	H.drop_from_inventory(W)
	return P.anchored

/proc/riser_shore_power()
	map.ordinal_age = 8
	// Same modular hull and stock electrical interactions as the movement fixture.
	for (var/x in 1 to 7)
		for (var/y in 15 to 23)
			new /turf/floor/beach/water/deep/saltwater(locate(x, y, 1))
	var/turf/dock = new /turf/floor/plating(locate(2, 18, 1))
	var/turf/inlet_site = locate(3, 18, 1)
	var/turf/lamp_site = locate(4, 18, 1)
	var/turf/battery_site = locate(5, 18, 1)
	var/turf/fridge_site = locate(6, 18, 1)
	var/mob/living/human/H = new(dock)
	for (var/x in 3 to 6)
		for (var/y in 17 to 20)
			new /obj/structure/vehicleparts/frame/ship(locate(x, y, 1))
	var/obj/structure/vehicleparts/shipwheel/W = new(locate(4, 17, 1))
	W.anchored = TRUE
	var/obj/structure/engine/internal/gasoline/E = new(locate(5, 20, 1))
	E.enginesize = 4000
	E.maxpower *= 4
	E.fuelefficiency *= 4
	E.anchored = TRUE
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank = new(E.loc)
	E.fueltank = tank
	tank.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
	var/obj/structure/vehicleparts/axis/ship/A = new(locate(3, 17, 1))
	var/reason = A.assemble(NORTH)
	riser_check("shore fixture assembles a powered-capable but stopped ship ([reason])", !reason && W.ship == A && A.engine == E && !E.on, TRUE)
	if (reason || W.ship != A || A.engine != E)
		return

	var/obj/structure/civ_generator/shore_port/outlet/O = new(dock)
	var/obj/structure/civ_generator/shore_port/inlet/I = new(inlet_site)
	riser_check("wrench fits shore outlet and frame inlet", riser_fastened_shore_port(O, H) && riser_fastened_shore_port(I, H) && !O.wiring_frame && I.wiring_frame == modular_wiring_frame(inlet_site), TRUE)
	var/obj/structure/lamp/lamp_small/L = new(lamp_site)
	var/obj/structure/battery/lithium_ion/B = new(battery_site)
	var/obj/structure/closet/fridge/fridge = new(fridge_site)
	B.anchored = TRUE
	riser_check("players can wire the ports, lamp, refrigerator and onboard battery", riser_wire_device(H, O, inlet_site) && riser_wire_device(H, I, dock) && riser_wire_device(H, L, inlet_site) && riser_wire_device(H, B, lamp_site) && riser_wire_device(H, fridge, battery_site), TRUE)
	var/obj/structure/cable/shore_lead = O.powersource
	var/obj/structure/cable/inlet_lead = I.powersource
	var/obj/structure/cable/load = L.powersource
	if (!shore_lead || !inlet_lead || !load || !B.powersource || !fridge.powersource)
		return
	var/obj/structure/engine/riser_tester/source = new(dock)
	shore_lead.connections |= source
	source.connections |= shore_lead
	riser_check("shore power present without leaking onto an unplugged ship", shore_lead.rebuild_supply() == 100 && !L.draw_cable_power() && dock != inlet_site, TRUE)
	H.forceMove(dock)
	A.currentspeed = 1
	I.MouseDrop_T(O, H)
	riser_check("player cannot plug in an underway vehicle", !I.peer && !O.peer && !L.draw_cable_power(), TRUE)
	A.currentspeed = 0
	I.MouseDrop_T(O, H)
	L.do_light()
	fridge.process()
	var/load_demand = L.powerneeded + fridge.powerneeded
	riser_check("dragging the outlet onto the parked inlet runs the original lamp and refrigerator", I.peer == O && O.peer == I && L.light_range && fridge.refrigeration_powered() && load.currentflow == load_demand, TRUE)
	riser_check("plugged ports draw the tether halves toward each other", I.shore_tether_image?.icon_state == "0-[get_dir(I, O)]" && O.shore_tether_image?.icon_state == "0-[get_dir(O, I)]" && I.overlays.len == 1 && O.overlays.len == 1, TRUE)
	riser_check("shore import spends a 30 PU generator budget on a separate grid", shore_lead.powerflow == 70 && inlet_lead.powerflow == 30 && !(shore_lead in inlet_lead.battery_network()), TRUE)
	B.attack_hand(H)
	B.settle_tick()
	riser_check("stock battery stores only import remaining after the two loads", B.stored_energy, 30 - load_demand)
	B.settle_tick()
	riser_check("same storage interval cannot charge twice", B.stored_energy, 30 - load_demand)

	I.attack_hand(H)
	L.do_light()
	riser_check("normal unplug cuts both isolated ship loads", !I.peer && !O.peer && !L.light_range && !fridge.refrigeration_powered() && L.powersource == load && I.powersource == inlet_lead && shore_lead.powerflow == 70, TRUE)
	riser_check("unplugging removes both tether halves", !I.shore_tether_image && !O.shore_tether_image && !I.overlays.len && !O.overlays.len, TRUE)
	I.MouseDrop_T(O, H)
	riser_check("same interval replug cannot mint another power budget", I.peer == O && !L.draw_cable_power() && shore_lead.powerflow == 70, TRUE)
	sleep(11)
	I.settle_generation()
	riser_check("same terminals reconnect and carry fresh import", I.peer == O && L.draw_cable_power() && shore_lead.powerflow == 70, TRUE)
	riser_check("save records the mounting and excludes the live plug", ("wiring_frame_ref" in I.get_saved_vars()) && !("peer" in I.get_saved_vars()), TRUE)
	riser_check("save excludes the tether drawing", I.persistence_runtime_var("overlays") && I.persistence_runtime_var("shore_tether_image"), TRUE)
	I.after_load()
	riser_check("load rebuilds the lead with the live plug dropped", !I.peer && !O.peer && !L.draw_cable_power() && I.powersource == inlet_lead && L.powersource == load, TRUE)

	I.MouseDrop_T(O, H)
	riser_check("plug can be restored explicitly after load", I.peer == O && L.draw_cable_power(), TRUE)
	var/obj/item/weapon/wrench/wrench = new(dock)
	H.put_in_active_hand(wrench)
	O.attackby(wrench, H)
	riser_check("unfastening the station outlet drops power and releases the vehicle", !I.peer && !O.peer && !A.shore_inlet && !O.powersource && !L.draw_cable_power() && L.powersource == load, TRUE)
	O.attackby(wrench, H)
	H.drop_from_inventory(wrench)
	// Joining the existing lead leaves the paid one-second budget intact.
	var/obj/item/stack/cable_coil/coil = new(dock, 1)
	H.put_in_active_hand(coil)
	O.attackby(coil, H)
	H.drop_from_inventory(coil)
	riser_check("refastening reconnects the original shore lead", O.powersource == shore_lead, TRUE)
	sleep(11)
	I.MouseDrop_T(O, H)
	riser_check("the original outlet can supply the ship again", I.peer == O && L.draw_cable_power(), TRUE)
	source.on = FALSE
	B.attack_hand(H)
	sleep(11)
	I.settle_generation()
	B.settle_tick()
	riser_check("an onboard battery powers the lamp without feeding the unpowered outlet", I.peer == O && !I.output_power && L.draw_cable_power() && !shore_lead.rebuild_supply(), TRUE)
	B.attack_hand(H)
	source.on = TRUE
	sleep(11)
	I.settle_generation()
	riser_check("the shore source can restore cabin power after an outage", I.peer == O && L.draw_cable_power(), TRUE)
	var/turf/before = get_turf(A)
	var/charge_before = B.stored_energy
	E.turn_on(H)
	A.anchor = FALSE
	A.moving = TRUE
	A.currentspeed = 1
	riser_check("the stock ship step still drives away from the outlet", A.do_vehicle_check() && A.do_move() && get_turf(A) != before, TRUE)
	riser_check("driving away removes the tether", !I.shore_tether_image && !O.shore_tether_image, TRUE)
	riser_check("movement unplugs while preserving both original leads and stored charge", !I.peer && !O.peer && !A.shore_inlet && !L.draw_cable_power() && L.powersource == load && I.powersource == inlet_lead && O.loc == dock && O.powersource == shore_lead && B.stored_energy == charge_before, TRUE)
	A.stopmovementloop()
	E.on = FALSE
