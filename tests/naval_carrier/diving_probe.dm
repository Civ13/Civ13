// Large submarines from the slipway (code/modules/naval/hull_diving.dm, step 6
// of the underwater bases plan), on a synthetic open sea with no clients.
/world
	hub = ""
	hub_password = ""
	maxx = 24
	maxy = 10
	maxz = 4
	turf = /turf
	visibility = 0
	sleep_offline = FALSE

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/mob/living/human/diving_probe/New()
	return

/obj/map_metadata/diving_probe_fixture
	sea_layer_surface_z = 3
	building_levels = TRUE
/obj/map_metadata/diving_probe_fixture/New()
	return

var/diving_failures = 0
var/diving_runtime_error = FALSE
/proc/diving_probe_check(condition, label)
	if (!condition)
		diving_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	diving_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/diving_probe_world()
	config = new
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	job_master = new /datum/controller/occupations()
	ticker = new
	ticker.current_state = GAME_STATE_PLAYING
	processes.time_of_day = new
	processes.weather = new
	map = new /obj/map_metadata/diving_probe_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.persistence = TRUE
	map.times_of_day = list("Morning", "Evening")
	times_of_day = map.times_of_day
	season = "SUMMER"
	time_of_day = "Evening"
	game_id = "synthetic-diving"
	var/area/caribbean/nomads/semiarid/base = new
	for (var/turf/T in world)
		base.contents += T
		T.ChangeTurf(T.z <= 2 ? /turf/floor/beach/water/deep/saltwater/underwater/sea_layer : (T.z == 3 ? /turf/floor/beach/water/deep/saltwater : /turf/sky/building), FALSE, FALSE)
	initialize_persistence_zones()
	map_storage.record_compiled_dimensions()
	seabed_zone_pass(1)
	seabed_zone_pass(2)
	hull_ledger_timer_off = TRUE
	diving_probe_check(multiz_level_below(3) == 2 && multiz_level_below(2) == 1 && sea_layer_cell(locate(4, 4, 2)) && sea_layer_open_surface(locate(4, 4, 3)) && building_open_turf(locate(4, 4, 4)) && seabed_zones_ready, "synthetic navigable shelf exists under the hull")



// A 5x5 steel hull: every tile plated and under a concrete slab, the rim
// watertight bulkheads round a 3x3 compartment.
/proc/diving_probe_hull()
	for (var/x = 3 to 7)
		for (var/y = 3 to 7)
			var/turf/T = locate(x, y, 3)
			var/obj/covers/steelplating/F = new(T)
			F.updateturf()
	for (var/x = 3 to 7)
		for (var/y = 3 to 7)
			var/turf/T = locate(x, y, 3)
			// Nearby pillars also support slabs; one pillar per tile would
			// exceed the crossing cargo limit before testing the circuit.
			if (building_design_error(T))
				var/obj/structure/roof_support/S = new(T)
				S.density = FALSE
			building_construct_roof(T, /obj/roof/concrete, null)
			if (x == 7 && y == 5)
				new /obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight(T)
			else if (x == 3 || x == 7 || y == 3 || y == 7)
				new /obj/structure/hull_bulkhead(T)
	var/obj/structure/hull_tiller/H = new(locate(5, 5, 3))
	diving_probe_check(isnull(H.commission("Diving test", NORTH)) && H.craft && H.craft.ledger, "a sealed steel hull commissions")
	return H

// Docks her east door (8,5) to a lone seabed airlock whose outer hatch
// (9,5) faces it (code/modules/naval/hull_docking.dm).
/proc/diving_probe_docking(datum/hull_ledger/L)
	var/obj/structure/habitat_core/airlock/A = habitat_unfold(locate(11, 5, 2), "airlock", /obj/structure/habitat_core/airlock, WEST)
	A.hull_rating = SEA_ZONE_DEEP
	var/turf/collar = locate(9, 5, 2)
	var/turf/door_tile = locate(8, 5, 2)
	var/turf/inside = locate(6, 5, 2)
	var/obj/structure/simple_door/habitat_hatch/hatch = locate() in collar
	var/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight/D = locate() in door_tile
	diving_probe_check(hatch && D && A.submerged() && A.breaches() == 0 && !A.flooded(), "a dry seabed airlock stands with its outer hatch against her shut door")
	diving_probe_check(hull_dock_module(door_tile, collar) == A && L.pressure_docked_edge(door_tile, collar), "her door and the hatch make a docking collar")
	// Door and hatch must stand on the same storey (sub_storeys.dm).
	D.storey_fitting = 1
	diving_probe_check(!hull_dock_module(door_tile, collar) && !L.pressure_docked_edge(door_tile, collar) && !L.pressure_docked_edge(door_tile, collar, 1), "a door on her upper deck makes no collar with a hatch at the seabed")
	hatch.storey_fitting = 1
	diving_probe_check(hull_dock_module(door_tile, collar, 1) == A && L.pressure_docked_edge(door_tile, collar, 1), "with the hatch on that storey too, they make a collar on her upper deck")
	D.storey_fitting = 0
	hatch.storey_fitting = 0
	hatch.density = FALSE
	diving_probe_check(A.breaches() == 0, "the hatch opens onto her shut door without a breach")
	D.state = TRUE
	D.door_opened()
	diving_probe_check(L.pressure_room_intact(inside) && L.pressure_room_intact(door_tile) && sunken_hull_pressure_breath(inside), "with both open her compartment stays sealed and breathable")
	diving_probe_check(A.breaches() == 0, "and the module takes no water through the collar")
	var/mob/living/human/crew = new(collar)
	// The door animation timer never runs here: open its way as it would.
	D.density = FALSE
	diving_probe_check(!crew.can_walk_seabed() && door_tile.Enter(crew), "unsuited crew step aboard from the base")
	crew.loc = door_tile
	diving_probe_check(inside.Enter(crew) || sunken_hull_pressure_same_shelter(door_tile, inside), "and on into her compartment")
	diving_probe_check(!hull_docked_step(locate(10, 5, 2), door_tile), "only the collar's hatch leads aboard")
	hatch.density = TRUE
	L.pressure_mapped_at = -1
	diving_probe_check(L.pressure_room_intact(inside), "with the hatch shut again her open door is still sealed")
	A.set_water(A.max_water())
	L.pressure_mapped_at = -1
	diving_probe_check(A.flooded() && !hull_dock_module(door_tile, collar) && !L.pressure_room_intact(inside), "a flooded module is no collar: her open door lets the sea in")
	A.set_water(0)
	D.density = TRUE
	D.state = FALSE
	D.door_closed()
	L.pressure_mapped_at = -1
	diving_probe_check(L.pressure_room_intact(inside), "shutting her door seals her again")
	hatch.density = FALSE
	var/turf/east = locate(13, 5, 2)
	east = east.ChangeTurf(/turf/floor/habitat, FALSE, FALSE)
	var/obj/structure/simple_door/habitat_hatch/plain = new(east)
	plain.density = FALSE
	diving_probe_check(!habitat_hatch_docked_hull(plain.loc, A) && A.breaches() == 1, "a hatch open to the sea with no submarine there is a breach")
	qdel(plain)
	locate(13, 5, 2).ChangeTurf(/turf/wall/habitat_shell, FALSE, FALSE)
	hatch.density = TRUE
	qdel(crew)

// A submersible bay on her deck (code/modules/naval/hull_sub_bay.dm): a
// personal submersible docks while she is dived and goes where she goes.
/proc/diving_probe_sub_bay(datum/hull_ledger/L)
	var/datum/craft_body/built/B = L.craft.body
	var/obj/structure/hull_sub_bay/bay = new(locate(6, 6, 2))
	diving_probe_check(bay.ledger() == L && bay.dived() && submersible_bay_site(bay) == get_turf(bay), "a bay on her deck takes a submersible while she is dived")
	var/obj/structure/submersible/S = new(locate(3, 5, 2))
	diving_probe_check(S.submerged() && S.bay_near() == bay, "a submersible close by on the seabed finds her bay")
	diving_probe_check(S.dock_into(bay) && S.docked == bay && get_turf(S) == get_turf(bay) && submersible_in_bay(bay) == S && !S.submerged(), "it docks into her bay and its hatch can open")
	var/turf/hatch_out = S.exit_turf()
	diving_probe_check(hatch_out && craft_at(hatch_out) == L.craft, "its crew climb out onto her deck")
	var/obj/structure/submersible/S2 = new(locate(3, 4, 2))
	diving_probe_check(S2.dock_refusal(bay) == "The bay already holds a submersible." && S2.bay_near() != bay, "her bay holds one submersible")
	qdel(S2)
	// Her box corner is (4, 3) since she moved along the seabed.
	diving_probe_check(B.move_to(3, 3, B.dir) && bay.x == 5 && get_turf(S) == get_turf(bay) && S.docked == bay, "she carries the docked submersible when she moves ([B.last_refusal])")
	var/turf/out = bay.submersible_launch_site()
	diving_probe_check(out && sea_layer_cell(out) && !craft_at(out) && get_dist(out, bay) <= 3, "her bay launches onto clear seabed beside her")
	diving_probe_check(S.undock() && !S.docked && S.submerged() && !submersible_in_bay(bay), "the submersible launches back out into the sea")
	diving_probe_check(B.move_to(4, 3, B.dir), "she moves back ([B.last_refusal])")
	qdel(S)
	qdel(bay)
	var/obj/structure/hull_sub_bay/loose = new(locate(1, 1, 2))
	diving_probe_check(!loose.ledger() && !submersible_bay_site(loose) && !loose.submersible_launch_site(), "a bay off any hull serves nothing")
	qdel(loose)

// The surface leg must round-trip the fitted station and its real power lead.
/proc/diving_probe_crossing(obj/structure/hull_tiller/H, obj/structure/hull_dive_station/station)
	initialize_chemical_reagents()
	initialize_chemical_reactions()
	var/turf/wire_at = get_turf(station)
	var/obj/structure/cable/lead = new(wire_at)
	var/obj/structure/engine/internal/diesel/engine = new(wire_at)
	engine.anchored = TRUE
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank = new(wire_at)
	tank.reagents.add_reagent("diesel", 60, safety = TRUE)
	engine.fueltank = tank
	lead.connections |= list(station, engine)
	station.powersource = lead
	engine.connections |= lead

	var/packed = sea_crossing_pack(H)
	var/list/record = islist(packed) ? packed["record"] : null
	diving_probe_check(record && record["v"] == 2 && sea_crossing_record_ok(record), "the surfaced hull can pack a cabled diving station ([istext(packed) ? packed : "ok"])")
	if (!record)
		return
	var/turf/pivot = locate(18, 6, 3)
	for (var/turf/floor/beach/water/deep/saltwater/underwater/sea_layer/T in block(locate(15, 3, 2), locate(21, 9, 2)))
		T.depth_zone = SEA_ZONE_OPEN
	var/list/wire = json_decode(json_encode(record))
	var/obj/structure/hull_tiller/received = sea_crossing_build(wire, pivot, "diving-probe")
	var/datum/hull_ledger/arrived = received?.craft?.ledger
	diving_probe_check(arrived && arrived.air_bank == H.craft.ledger.air_bank && arrived.ballast() == H.craft.ledger.ballast() && arrived.submersible(), "the arriving hull retains its ballast and partially depleted air bank")
	if (!arrived)
		return
	var/obj/structure/hull_dive_station/installed = arrived.dive_station()
	var/turf/installed_at = get_turf(installed)
	var/obj/structure/cable/new_lead = locate() in installed_at
	var/obj/structure/engine/internal/diesel/new_engine = locate() in installed_at
	diving_probe_check(installed && new_lead && installed.powersource == new_lead && (installed in new_lead.connections) && !installed.has_power(), "arrival restores the reciprocal lead but does not power a stopped engine")
	var/why = arrived.dive()
	diving_probe_check(isnull(why) && arrived.dived, "the reassembled hull dives again ([why])")
	if (why || !new_engine || !installed)
		return
	var/mob/living/human/skipper = new /mob/living/human/diving_probe(get_turf(new_engine))
	new_engine.turn_on(skipper)
	arrived.air_bank -= 80
	var/bank = arrived.air_bank
	arrived.step_dive(30)
	diving_probe_check(new_engine.on && installed.has_power() && arrived.air_bank > bank, "the restored circuit refills the air bank underwater")
	qdel(skipper)

/proc/diving_probe()
	diving_probe_world()
	// The seabed under her is open water out to x 8, the deep beyond.
	for (var/turf/floor/beach/water/deep/saltwater/underwater/sea_layer/S in block(locate(1, 1, 2), locate(world.maxx, world.maxy, 2)))
		S.depth_zone = S.x <= 8 ? SEA_ZONE_OPEN : SEA_ZONE_DEEP
	var/obj/structure/hull_tiller/H = diving_probe_hull()
	var/datum/craft/C = H.craft
	var/datum/craft_body/built/B = C.body
	var/datum/hull_ledger/L = C.ledger
	diving_probe_check(L.tiles == 25 && !L.submersible(), "a plain hull is not a submarine")
	diving_probe_check(findtext(L.dive_refusal(), "diving station"), "she cannot dive with no diving station ([L.dive_refusal()])")
	var/obj/structure/hull_dive_station/station = new(locate(4, 4, 3))
	diving_probe_check(station.ledger() == L && findtext(L.dive_refusal(), "ballast"), "with a station she still needs ballast tanks ([L.dive_refusal()])")
	new /obj/structure/hull_ballast(locate(6, 6, 3))
	diving_probe_check(L.ballast() == 40 && L.submersible(), "one tank trims her 25 tiles")
	diving_probe_check(isnull(L.unsealed_tile()), "every tile of her deck is inside a sealed compartment or a bulkhead")
	L.dive_rating = SEA_ZONE_SHELF
	diving_probe_check(findtext(L.dive_refusal(), "deeper than her hull"), "a shelf hull cannot dive over open water ([L.dive_refusal()])")
	L.dive_rating = SEA_ZONE_OPEN
	L.add_water(L.capacity() * 0.30, L.capacity())
	diving_probe_check(findtext(L.dive_refusal(), "bilge"), "she must be pumped out to dive ([L.dive_refusal()])")
	L.water = 0
	diving_probe_check(isnull(L.dive_refusal()), "a sealed, trimmed hull over open water may dive")

	// ---- The DIVE display (hull_mfd.dm, dive_reading()) ----
	var/list/tp = H.mfd_pages(null)
	diving_probe_check(tp && ("DIVE" in tp), "her tiller's displays gain a DIVE page once she has a diving station ([json_encode(tp)])")
	var/list/sp = station.mfd_pages(null)
	diving_probe_check(station.mfd_kind() == "hull" && sp && sp.len == 1 && sp[1] == "DIVE" && station.mfd_title(null) == "Diving test", "the diving station offers DIVE, drawn as a hull's")
	var/mob/living/human/diving_probe/diver = new(locate(4, 5, 3))
	diving_probe_check(station.mfd_usable(diver) && !station.mfd_usable(null), "who stands at the station may watch")
	var/list/DR = station.mfd_reading("DIVE", diver, null)
	diving_probe_check(!DR["dived"] && DR["station"] && DR["ballast"] == 40 && DR["tiles"] == 25 && DR["zone"] == "open water" && DR["rating"] == "open water" && isnull(DR["refusal"]) && isnull(DR["unsealed"]) && DR["air_bank"] == L.air_bank, "DIVE reads her trimmed, sealed and ready over open water ([json_encode(DR)])")
	var/list/dk = DR["controls"]
	diving_probe_check(dk && dk.len == 1 && dk[1] == "Dive", "the station's key is Dive")
	var/list/TR = H.mfd_reading("DIVE", diver, null)
	diving_probe_check(TR["ballast"] == 40 && !length(TR["controls"]), "the tiller reads DIVE but has no diving keys")
	var/datum/vehicle_mfd/view = new
	diving_probe_check(station.mfd_order("DIVE", "control", "Surface", diver, view) == "That valve is not to hand just now." && !L.dived, "a valve that is not to hand does nothing")
	L.dive_rating = SEA_ZONE_SHELF
	DR = station.mfd_reading("DIVE", diver, null)
	diving_probe_check(DR["too_deep"] && findtext(DR["refusal"], "deeper"), "DIVE says when the water is deeper than her rating")
	diving_probe_check(findtext(station.mfd_order("DIVE", "control", "Dive", diver, view), "deeper") && !L.dived, "and the Dive key gives the board's own refusal")
	L.dive_rating = SEA_ZONE_OPEN

	var/surfaced_speed = C.max_speed()
	// The frame checks who may work it before an order reaches the station;
	// the probe's hand steps off her deck so the dive carries nobody extra.
	diver.loc = null
	var/dove = station.mfd_order("DIVE", "control", "Dive", diver, view)
	diving_probe_check(isnull(dove) && L.dived, "she dives from the display ([dove])")
	DR = station.mfd_reading("DIVE", diver, null)
	diving_probe_check(DR["dived"] && length(DR["rooms"]) && DR["controls"][1] == "Surface" && DR["zone"] == "open water", "dived, DIVE reads her compartments' air and offers Surface ([json_encode(DR)])")
	qdel(diver)
	diving_probe_check(B.z == 2 && H.z == 2 && station.z == 2 && L.dived && L.depth_disabled, "diving takes her decks down onto the sea layer")
	diving_probe_check(length(L.pressure_air) && L.air_bank == HULL_AIR_BANK_MAX, "her compartment holds air and her bank is full")
	var/turf/inside = locate(5, 4, 2)
	diving_probe_check(sunken_hull_pressure_sheltered(inside) && sunken_hull_pressure_breath(inside), "her crew breathe in the sealed compartment")
	diving_probe_check(C.max_speed() == min(surfaced_speed, VESSEL_SPEED_HALF), "dived she makes way at half ahead at most")
	C.set_speed(VESSEL_SPEED_SLOW)
	diving_probe_check(C.speed == VESSEL_SPEED_SLOW, "dived she answers a ring for way")
	C.set_speed(VESSEL_SPEED_STOP)
	diving_probe_check(B.move_to(4, 3, B.dir) && B.px == 6 && B.z == 2, "she moves along the seabed ([B.last_refusal])")
	diving_probe_check(!B.can_move_to(5, 3, B.dir) && findtext(B.last_refusal, "deeper than her hull"), "she will not go into water deeper than her rating ([B.last_refusal])")
	C.last_refusal = null
	C.order_turn(WEST)
	diving_probe_check(C.last_refusal != "she sits on the bottom", "dived she may be ordered to turn ([C.last_refusal])")
	C.turning_to = null
	diving_probe_check(findtext(H.crossing_refusal(null), "Surface her"), "she must surface before leaving the map")
	diving_probe_docking(L)
	diving_probe_sub_bay(L)
	L.step_ledger(30)
	diving_probe_check(B.z == 2 && L.dived && L.depth_disabled, "a ledger step leaves her holding her trim, not sinking")

	for (var/key in L.pressure_air)
		L.pressure_air[key] = 5
	var/bank = L.air_bank
	L.step_dive(30)
	var/topped = TRUE
	for (var/key in L.pressure_air)
		if (L.pressure_air[key] != 30)
			topped = FALSE
	diving_probe_check(topped && L.air_bank < bank, "her air bank tops up her compartment")
	var/list/saved = L.to_list()
	diving_probe_check(saved["dived"] == 1 && saved["air_bank"] == L.air_bank && saved["depth_disabled"] == 1, "a dived hull saves as dived, with her air bank")
	L.dived = FALSE
	L.air_bank = 0
	L.from_list(saved)
	diving_probe_check(L.dived && L.air_bank == saved["air_bank"], "and loads dived again")
	saved["depth_disabled"] = 0
	L.from_list(saved)
	diving_probe_check(!L.dived, "a record that is not under water never loads as dived")
	L.from_list(L.to_list() + list("depth_disabled" = 1, "dived" = 1))
	diving_probe_check(L.dived, "restore the dived record")

	L.air_bank = 10
	diving_probe_check(findtext(L.surface_refusal(), "air bank"), "with too little air she cannot blow her tanks ([L.surface_refusal()])")
	L.air_bank = HULL_AIR_BANK_MAX
	diving_probe_check(isnull(L.surface()), "she surfaces")
	diving_probe_check(B.z == 3 && !L.dived && !L.depth_disabled && !length(L.pressure_air) && L.air_bank == HULL_AIR_BANK_MAX - 25, "blowing her tanks brings her up and spends a breath per tile")
	diving_probe_check(C.max_speed() == surfaced_speed, "surfaced she makes the way she made before")
	diving_probe_check(isnull(L.dive_refusal()) && findtext(L.dive_text(), "ballast"), "her board reports her tanks and air")

	diving_probe_crossing(H, station)

	diving_probe_check(isnull(L.dive()) && L.dived, "she dives again")
	L.add_water(L.capacity() * 0.85, L.capacity())
	L.step_dive(30)
	diving_probe_check(!L.dived && L.depth_disabled && C.max_speed() == VESSEL_SPEED_STOP, "too much water and she loses her trim and lies foundered")

	// Deep hull plating rates her for the deep: one sheet per 40 tiles.
	diving_probe_check(findtext(L.add_plating(), "surface"), "plating is fitted on the surface")
	L.dived = FALSE
	L.depth_disabled = FALSE
	diving_probe_check(L.plates_needed() == 1 && isnull(L.add_plating()) && L.dive_rating == SEA_ZONE_DEEP && L.dive_plates == 0, "one sheet rates a 25-tile hull for the deep")
	diving_probe_check(findtext(L.add_plating(), "already"), "a deep hull takes no more plating")
	diving_probe_check(L.to_list()["dive_rating"] == SEA_ZONE_DEEP, "her rating is saved")
	L.tiles = 100
	L.dive_rating = SEA_ZONE_OPEN
	diving_probe_check(L.plates_needed() == 3 && isnull(L.add_plating()) && L.dive_rating == SEA_ZONE_OPEN && L.dive_plates == 1 && L.to_list()["dive_plates"] == 1, "a 100-tile hull needs three sheets and counts them")
	L.dive_plates = 0
	L.from_list(list("dive_plates" = 2))
	diving_probe_check(L.dive_plates == 2, "fitted sheets load back")

	build_research_tree()
	diving_probe_check(get_recipe_node_req("/obj/structure/hull_ballast") == "sealed_habitats" && get_recipe_node_req("/obj/structure/hull_dive_station") == "sealed_habitats" && get_recipe_node_req("/obj/structure/hull_sub_bay") == "sealed_habitats", "ballast tanks, the diving station and the submersible bay are gated on Sealed Habitats")

/world/New()
	OpenPort("none")
	try
		diving_probe_check(!world.port, "fixture has no listening port")
		diving_probe()
	catch (var/exception/e)
		diving_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = diving_failures, "runtime_error" = diving_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
