// Frame ships over sea edges (ship_frame_crossing.dm, vehicle_codec.dm): a
// hand-built boat with a mast and a wheel, a landing craft with an engine,
// and a surfaced submarine pack for a crossing with their helmsman, come
// back on open water whole, and refuse with a reason when they cannot go.
/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 60
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/frame_ship_probe/New()
	return
/mob/living/human/frame_ship_probe/New()
	return
/mob/living/human/frame_ship_probe/travel_held()
	return TRUE
/mob/living/human/frame_ship_probe/regenerate_icons()
	return
/mob/living/human/frame_ship_probe/update_icons()
	return
/mob/living/human/frame_ship_probe/limb_seat()
	return
var/fs_failures = 0
var/fs_runtime_error = FALSE
/proc/fs_check(condition, label)
	if (!condition)
		fs_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
	return condition
/world/Error(exception/e)
	fs_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Packs ship A for a crossing with H at her wheel. Returns the capture.
/proc/fs_capture(obj/structure/vehicleparts/axis/ship/A, mob/living/human/H)
	var/obj/structure/vehicleparts/shipwheel/W = A.ship_wheel()
	if (W && H)
		H.loc = get_turf(W)
		W.user = H
	A.ground_edge_asking = TRUE
	var/datum/extraction_vehicle_transfer/t = new
	t.ignore_ground = TRUE
	t.ground_crew = H ? list(H) : list()
	t.capture(A, TRUE, TRUE)
	return t

/proc/fs_remove(obj/structure/vehicleparts/axis/A, datum/extraction_vehicle_transfer/t)
	for (var/obj/item/I in t.cargo)
		qdel(I)
	for (var/obj/O in t.parts - t.cargo)
		for (var/obj/child in O.contents.Copy())
			if (!istype(child, /atom/movable/lighting_overlay))
				qdel(child)
		if (O != A)
			qdel(O)
	qdel(A)

// Packs, sends over the wire, removes and rebuilds A at destination.
/proc/fs_roundtrip(obj/structure/vehicleparts/axis/ship/A, mob/living/human/H, turf/destination, label, check_arrival_search = FALSE)
	var/datum/extraction_vehicle_transfer/t = fs_capture(A, H)
	if (!fs_check(!t.last_error, "[label] packs for a crossing ([t.last_error || "ok"])"))
		return null
	var/datum/extraction_vehicle_codec/codec = new
	codec.ignore_ground = TRUE
	var/list/record = codec.encode(A, t)
	if (!fs_check(islist(record), "[label] record is made ([codec.last_error || "ok"])"))
		return null
	var/list/wire = json_decode(json_encode(record))
	fs_check(codec.validate(wire), "[label] record survives the wire")
	fs_check(ground_crossing_vehicle_ok(list("v" = 1, "record" = wire, "name" = "x", "dir" = NORTH, "gear" = 0, "from" = list(1, 1, 1), "edge" = list("east", 0.5, "beyond"), "sea" = list("west", 0.25))), "[label] crossing record with a sea route is accepted")
	fs_check(ship_frame_crossing_clear(wire, destination), "[label] fits on the open water she is sent to")
	fs_remove(A, t)
	sleep(2)
	var/obj/structure/vehicleparts/axis/ship/back
	if (check_arrival_search)
		var/list/vehicle = list("v" = 1, "record" = wire, "name" = label,
			"dir" = wire["dir"] || EAST, "gear" = 0, "from" = list(5, 5, 1),
			"edge" = list("west", 0.5, "beyond"), "sea" = list("west", 0.5),
			"plan" = list("to" = "europe", "channel" = "Sable Sound", "speed" = 2))
		fs_check(ground_crossing_vehicle_ok(vehicle), "a voyage plan rides in the record")
		vehicle["plan"]["to"] = "nowhere"
		fs_check(!ground_crossing_vehicle_ok(vehicle), "a plan for no known land is refused")
		vehicle["plan"]["to"] = "europe"
		var/list/offsets = ship_frame_crossing_offsets(wire)
		var/turf/preferred = sea_edge_anchorage(offsets, vehicle["sea"], "beyond")
		if (!fs_check(preferred && ship_frame_crossing_anchorage(vehicle, "beyond") == preferred, "an empty approach keeps the preferred landing"))
			return null
		var/list/first_offset = offsets[1]
		var/turf/occupied = locate(preferred.x + first_offset[1], preferred.y + first_offset[2], preferred.z)
		var/obj/item/weapon/material/shovel/trench/blocker = new(occupied)
		fs_check(sea_crossing_water(occupied) && !ship_frame_crossing_clear(wire, preferred), "loose cargo only blocks the frame ship footprint")
		var/trip = "teal-alternate-landing"
		var/turf/arrival = ground_crossing_arrival_turf(list("from" = "beyond", "ground_trip" = trip, "vehicle" = vehicle), TRUE)
		back = ground_crossing_find(trip)
		fs_check(arrival && arrival != preferred && istype(back) && get_turf(back) == arrival, "production arrival searches past a blocked footprint and rebuilds the ship")
		var/datum/voyage_plan/plan = back ? back.voyage_plan : null
		fs_check(plan && plan.frame_ship == back && plan.goal == "europe" && plan.channel == "Sable Sound" && plan.speed == 2, "she carries on with her voyage plan")
		fs_check(blocker.loc == occupied, "the arrival leaves the loose cargo in place")
		qdel(blocker)
		return back
	back = codec.decode(wire, destination)
	fs_check(istype(back) && (back in codec.built), "[label] is rebuilt on the water")
	return back

/proc/fs_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/T = locate(x, y, 1)
			T.ChangeTurf(x <= 2 ? /turf/floor/beach/sand : /turf/floor/beach/water/deep/saltwater)
	// ---- A hand-built boat: three by two ship frames, a mast, a wheel ----
	for (var/dx = 0, dx < 3, dx++)
		for (var/dy = 0, dy < 2, dy++)
			new /obj/structure/vehicleparts/frame/ship(locate(5 + dx, 5 + dy, 1))
	var/obj/structure/vehicleparts/movement/sail/premade/mast = new(locate(6, 6, 1))
	var/obj/structure/vehicleparts/shipwheel/wheel = new(locate(5, 5, 1))
	var/obj/structure/vehicleparts/axis/ship/boat = new(locate(5, 5, 1))
	boat.name = "Teal"
	var/why = boat.assemble(EAST)
	if (!fs_check(isnull(why) && boat.masts.len == 1 && wheel.ship == boat, "the Teal is assembled with her mast and wheel ([why])"))
		return
	mast.sails_on = TRUE
	mast.crows_nest = TRUE
	mast.update_icon()
	mast.canvas = 60
	boat.anchor = FALSE
	var/obj/structure/closet/crate/crate = new(locate(7, 6, 1))
	new /obj/item/stack/material/rope(crate)
	new /obj/item/weapon/material/shovel/trench(locate(7, 5, 1))
	var/mob/living/human/frame_ship_probe/helmsman = new(locate(5, 5, 1))
	// Nobody at the wheel: nobody can take her on.
	fs_check(isnull(boat.crossing_driver()), "with nobody at the wheel there is no helmsman")
	wheel.user = helmsman
	fs_check(boat.crossing_driver() == helmsman, "the sailor at the wheel is her helmsman")
	fs_check(isnull(boat.ship_edge_route()), "with sea edge travel off she sails nowhere")
	// Never into a garage.
	var/datum/extraction_vehicle_transfer/stored = new
	stored.ignore_ground = TRUE
	fs_check(!stored.capture(boat, TRUE) && findtext(stored.last_error, "boathouse"), "a frame ship is not put into vehicle storage ([stored.last_error])")
	var/obj/structure/vehicleparts/axis/ship/teal = fs_roundtrip(boat, helmsman, locate(30, 10, 1), "the Teal", TRUE)
	if (teal)
		var/obj/structure/vehicleparts/movement/sail/mast2 = teal.masts.len ? teal.masts[1] : null
		fs_check(mast2 && mast2.sails && mast2.sails.loc == mast2 && mast2.sails_on && mast2.canvas == 60 && mast2.axis == teal, "her mast comes back rigged, sail set and canvas worn as it was")
		fs_check(mast2 && mast2.crows_nest && mast2.icon == 'icons/obj/vehicles/ship_mast_nest.dmi', "with the crow's nest built on it")
		var/obj/structure/vehicleparts/shipwheel/wheel2 = teal.ship_wheel()
		fs_check(wheel2 && wheel2.ship == teal && teal.name == "Teal" && !teal.anchor, "her wheel steers her again and she keeps her name and raised anchor")
		var/obj/structure/closet/crate/crate2 = locate() in range(4, get_turf(teal))
		fs_check(crate2 && locate(/obj/item/stack/material/rope) in crate2, "the crate on her deck comes along with what it holds")
		fs_check(locate(/obj/item/weapon/material/shovel/trench) in range(4, get_turf(teal)), "loose deck cargo comes along")
		fs_check(teal in ship_axes, "she is on the ship list again")
		ship_frame_crossing_take_helm(teal, helmsman)
		fs_check(get_turf(helmsman) == get_turf(wheel2) && wheel2.user == helmsman, "the helmsman is back at the wheel")
	fs_check(!ship_frame_crossing_clear(list("nodes" = list(list("parent" = 0, "dx" = 0, "dy" = 0))), locate(1, 30, 1)), "a ship is never put down on the shore")
	var/list/bad_sea = list("v" = 1, "record" = null, "name" = "x", "dir" = NORTH, "gear" = 0, "from" = list(1, 1, 1), "edge" = list("east", 0.5, "beyond"), "sea" = list("up", 2))
	fs_check(!ground_crossing_vehicle_ok(bad_sea), "a bad sea route is refused")

	// ---- A landing craft with her diesel ----
	new /obj/effects/premadevehicles/ship/lc13(locate(20, 40, 1))
	sleep(40)
	var/obj/structure/vehicleparts/axis/ship/heavy/lc
	for (var/obj/structure/vehicleparts/axis/ship/heavy/L in world)
		lc = L
	if (fs_check(istype(lc) && lc.engine, "a landing craft is built with her engine"))
		var/engine_type = lc.engine.type
		var/mob/living/human/frame_ship_probe/cox = new(get_turf(lc))
		var/obj/structure/vehicleparts/axis/ship/lc2 = fs_roundtrip(lc, cox, locate(40, 40, 1), "the landing craft")
		if (lc2)
			fs_check(lc2.engine && lc2.engine.type == engine_type && lc2.engine.fueltank && lc2.components.len == 15, "the landing craft keeps her engine, tank and all 15 frames")

	// ---- A Scout submarine ----
	var/obj/structure/vehicleparts/axis/ship/submarine/sub = build_submarine(locate(10, 25, 1), "Minnow")
	if (fs_check(istype(sub), "a Scout submarine is built"))
		var/mob/living/human/frame_ship_probe/skipper = new(get_turf(sub))
		sub.battery = 123
		sub.air_bank = 45
		sub.submerged = TRUE
		var/datum/extraction_vehicle_transfer/dived = fs_capture(sub, skipper)
		fs_check(dived.last_error && findtext(dived.last_error, "surface"), "a submerged submarine must surface first ([dived.last_error])")
		fs_check(findtext(sub.ground_crossing_refusal(skipper), "surface"), "the skipper of a submerged submarine is told to surface")
		sub.submerged = FALSE
		var/stations = 0
		for (var/obj/structure/vehicleparts/sub_station/S in range(5, get_turf(sub)))
			stations++
		var/obj/structure/vehicleparts/axis/ship/submarine/sub2 = fs_roundtrip(sub, skipper, locate(40, 20, 1), "the submarine")
		if (sub2)
			fs_check(sub2.name == "Minnow" && sub2.battery == 123 && sub2.air_bank == 45 && sub2.hull_class == "scout" && (sub2 in player_submarines), "the submarine keeps her name, battery, air bank and class")
			var/stations2 = 0
			for (var/obj/structure/vehicleparts/sub_station/S in range(5, get_turf(sub2)))
				if (S.boat() == sub2)
					stations2++
			fs_check(stations && stations2 == stations, "her ballast station is fitted to her again ([stations2] of [stations])")
			fs_check(locate(/obj/structure/closet/dive_locker) in range(5, get_turf(sub2)), "her dive locker comes along")

	// ---- Returning from Atlantic Ocean breakers to Gaia ----
	var/old_enabled = shard_group ? shard_group.enabled : FALSE
	var/old_oceans = shard_group ? shard_group.edge_travel_oceans : FALSE
	var/old_region = shard_group ? shard_group.region : null
	var/list/old_atlantic_insets = world_insets["atlantic"]
	if (!shard_group)
		shard_group = new
	shard_group.enabled = TRUE
	shard_group.edge_travel_oceans = TRUE
	shard_group.region = "atlantic"
	world_insets["atlantic"] = list("gaia" = list(45, 25, 50, 30))
	for (var/bx = 45, bx <= 50, bx++)
		for (var/by = 25, by <= 30, by++)
			var/turf/BT = locate(bx, by, 1)
			BT.ChangeTurf(/turf/floor/beach/water/deep/saltwater/breakers)
	var/turf/ret_start = locate(43, 27, 1)
	for (var/rdx = 0, rdx < 2, rdx++)
		for (var/rdy = 0, rdy < 2, rdy++)
			new /obj/structure/vehicleparts/frame/ship(locate(43 + rdx, 27 + rdy, 1))
	var/obj/structure/vehicleparts/movement/sail/premade/ret_mast = new(ret_start)
	var/obj/structure/vehicleparts/shipwheel/ret_wheel = new(ret_start)
	var/obj/structure/vehicleparts/axis/ship/ret_boat = new(ret_start)
	var/mob/living/human/frame_ship_probe/ret_helm = new(ret_start)
	var/ret_why = ret_boat.assemble(EAST)
	ret_boat.anchor = FALSE
	ret_boat.dir = EAST
	ret_wheel.user = ret_helm
	ret_mast.sails_on = TRUE
	var/list/ret_route = ret_boat.ship_edge_route()
	fs_check(isnull(ret_why) && islist(ret_route) && ret_route[1] == "gaia", "frame ship beside Atlantic breakers routes to Gaia ([ret_why || (islist(ret_route) ? jointext(ret_route, ",") : ret_route)])")
	ret_boat.ground_edge_refused_at = -1000
	var/ret_ok = ret_boat.do_vehicle_check()
	fs_check(!ret_ok && (ret_boat.ground_edge_asking || ret_boat.ground_edge_refused_at > -1000), "sailing into Atlantic breakers triggers ship_edge_sail_on()")
	qdel(ret_helm)
	qdel(ret_wheel)
	qdel(ret_mast)
	for (var/atom/movable/rp in ret_boat.components.Copy())
		if (rp != ret_boat)
			qdel(rp)
	qdel(ret_boat)
	for (var/bx = 45, bx <= 50, bx++)
		for (var/by = 25, by <= 30, by++)
			var/turf/BT = locate(bx, by, 1)
			BT.ChangeTurf(/turf/floor/beach/water/deep/saltwater)
	world_insets["atlantic"] = old_atlantic_insets
	shard_group.enabled = old_enabled
	shard_group.edge_travel_oceans = old_oceans
	shard_group.region = old_region

	// ---- Wired frame ship crossing ----
	var/turf/w_a = locate(15, 10, 1)
	var/turf/w_b = locate(16, 10, 1)
	var/obj/structure/vehicleparts/frame/ship/wf_a = new(w_a)
	new /obj/structure/vehicleparts/frame/ship(w_b)
	new /obj/structure/vehicleparts/frame/ship(locate(15, 11, 1))
	new /obj/structure/vehicleparts/frame/ship(locate(16, 11, 1))
	new /obj/structure/vehicleparts/movement/sail/premade(w_a)
	var/obj/structure/vehicleparts/shipwheel/w_wheel = new(w_a)
	var/obj/structure/vehicleparts/axis/ship/w_boat = new(w_a)
	var/mob/living/human/frame_ship_probe/w_helm = new(w_a)
	var/mob/living/human/frame_ship_probe/w_pass = new(w_a)
	var/w_why = w_boat.assemble(EAST)
	w_wheel.user = w_helm
	var/obj/structure/cable/w_cab = new(w_a)
	w_cab.anchored = TRUE
	w_cab.wiring_frame = wf_a
	w_cab.d1 = 0
	w_cab.d2 = EAST
	w_cab.tiledir = "horizontal"
	w_cab.tilepos = "under"
	w_cab.cable_color = cable_colors[1]
	var/obj/structure/lamp/lamp_small/w_lamp = new(w_b)
	w_lamp.anchored = TRUE
	w_lamp.powersource = w_cab
	w_cab.connections |= w_lamp
	w_boat.ground_edge_asking = TRUE
	var/datum/extraction_vehicle_transfer/wt = new
	wt.ignore_ground = TRUE
	wt.include_wiring = TRUE
	wt.ground_crew = list(w_helm, w_pass)
	var/w_cap = wt.capture(w_boat, TRUE, TRUE)
	var/datum/extraction_vehicle_codec/w_codec = new
	w_codec.ignore_ground = TRUE
	var/list/w_rec = w_cap ? w_codec.encode(w_boat, wt) : null
	fs_check(isnull(w_why) && islist(w_rec) && w_rec["schema"] == 2, "wired frame ship encodes schema 2 ([w_why || wt.last_error || w_codec.last_error || "ok"])")
	if (islist(w_rec))
		var/list/w_wire = list("v" = 1, "record" = json_decode(json_encode(w_rec)), "name" = "WiredBoat", "dir" = EAST, "gear" = 0, "from" = list(15, 10, 1), "edge" = list("east", 0.5, "beyond"), "sea" = list("west", 0.5))
		fs_check(ground_crossing_vehicle_ok(w_wire), "wired frame ship passes ground_crossing_vehicle_ok()")
		fs_remove(w_boat, wt)
		var/obj/structure/vehicleparts/axis/ship/w_back = ground_crossing_build(w_wire, locate(35, 35, 1), "wired-ship-1")
		fs_check(istype(w_back), "wired frame ship rebuilds via ground_crossing_build()")
		if (istype(w_back))
			var/obj/structure/lamp/lamp_small/w_lamp2 = null
			var/obj/structure/cable/w_cab2 = null
			for (var/obj/structure/vehicleparts/frame/wf2 in w_back.components)
				if (!w_lamp2)
					w_lamp2 = locate(/obj/structure/lamp/lamp_small) in get_turf(wf2)
				if (!w_cab2)
					w_cab2 = locate(/obj/structure/cable) in get_turf(wf2)
			fs_check(w_lamp2 && w_cab2 && w_lamp2.powersource == w_cab2 && (w_lamp2 in w_cab2.connections), "wired frame ship restores cable-to-lamp links")
			// ---- Passenger seating ----
			var/obj/structure/bed/chair/carseat/p_seat = new(get_turf(w_back))
			ground_crossing_seat(w_back, w_helm, list(w_helm, w_pass))
			fs_check(w_pass.buckled == p_seat, "ground_crossing_seat seats non-driver passengers in a free chair")
			qdel(p_seat)
		qdel(w_helm)
		qdel(w_pass)
	fs_check(!fs_runtime_error, "the fixture completed cleanly")

/proc/fs_run()
	try
		fs_checks()
	catch(var/exception/e)
		fs_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = fs_failures, "runtime_error" = fs_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/frame_ship_probe
	catch(var/exception/e)
		fs_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		fs_run()
