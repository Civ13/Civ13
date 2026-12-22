// The carrier's hangar deck as a storey under her flight deck
// (naval/vessel_lower_storeys.dm, naval/carrier_storey_hangar.dm): a world of
// one level, like a land whose cave and sea levels are gone. Adapted from
// flight_deck_probe.dm and damage_probe.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 60
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/naval_probe/New()
	return
/mob/living/human/naval_probe/New()
	return
// Probe bodies have no species to pace their steps.
/mob/living/human/naval_probe/movement_delay()
	return 2
// Nor organs: count the damage dealt instead.
/mob/living/human/naval_probe/var/choked = 0
/mob/living/human/naval_probe/adjustOxyLoss(amount)
	choked += amount
/obj/structure/naval_probe_wall
	name = "probe wall"
	density = TRUE
	anchored = TRUE
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"


// One level of deep sea and nothing under it, as on a land whose cave and sea
// levels are gone.
/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/W = locate(x, y, 1)
			W.ChangeTurf(/turf/floor/beach/water/deep/saltwater)

/proc/naval_count(z, path)
	. = 0
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			if (istype(locate(x, y, z), path))
				.++

// Pieces of her deck below: floors (walls = FALSE) or hull and bulkheads.
/proc/naval_lower_pieces(walls)
	. = 0
	for (var/obj/structure/loft/below_deck/vessel/P in world)
		if (P.loc && !QDELETED(P) && P.storey == -1 && (walls ? P.blocks : !P.blocks))
			.++

/proc/naval_fittings(path, storey)
	. = 0
	for (var/obj/structure/S in world)
		if (S.loc && !QDELETED(S) && istype(S, path) && S.storey_fitting == storey)
			.++

/proc/naval_frames_left(obj/structure/vehicleparts/axis/aircraft/A)
	. = 0
	for (var/obj/structure/vehicleparts/frame/F in world)
		if (F.loc && !QDELETED(F))
			.++

// All frames on level z, inside the x and y ranges given.
/proc/naval_frames_in(obj/structure/vehicleparts/axis/aircraft/A, z, x1, x2, y1, y2)
	var/list/F = A.frames()
	if (F.len != 12)
		return FALSE
	for (var/obj/structure/vehicleparts/frame/FR in F)
		if (FR.z != z || FR.x < x1 || FR.x > x2 || FR.y < y1 || FR.y > y2)
			return FALSE
	return TRUE

/proc/naval_frames_on(obj/structure/vehicleparts/axis/aircraft/A, path)
	for (var/obj/structure/vehicleparts/frame/FR in A.frames())
		if (!istype(get_turf(FR), path))
			return FALSE
	return TRUE

/proc/naval_front_y(obj/structure/vehicleparts/axis/aircraft/A)
	. = 1000
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		. = min(., F.y)

/proc/naval_step(obj/structure/vehicleparts/axis/aircraft/A)
	if (!A.do_vehicle_check())
		return FALSE
	if (!A.do_move())
		return FALSE
	A.after_aircraft_move()
	return TRUE

/proc/naval_roll(obj/structure/vehicleparts/axis/aircraft/A, steps)
	A.moving = TRUE
	A.currentspeed = A.speeds
	for (var/i = 1, i <= steps, i++)
		if (A.airborne() || !naval_step(A))
			return i - 1
	return steps

/proc/naval_fuel(obj/structure/vehicleparts/axis/aircraft/A)
	var/obj/structure/engine/internal/E = A.engine
	E.fueltank.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
	E.on = TRUE

/proc/naval_checks()
	naval_fixture()

	// The carrier lies bow north with its south-west corner at (10, 10): ship
	// cell (u, v) is world tile (10 + v, 10 + u), as in flight_deck_probe.dm.
	// The elevator platforms lie at x 11-14, y 24-27 and y 36-39 with their
	// levers at (12, 28) and (12, 35); the ladder to the hangar is at (14, 30).
	var/datum/vessel/carrier/C = carrier_lay_down(locate(10, 10, 1), NORTH)
	naval_check(istype(C) && C.placed, "the carrier is laid down on a sea of one level ([istype(C) ? "placed" : "refused: [C ? C["refused"] : "null"]"])")
	if (!istype(C))
		return
	var/datum/vessel_level/hangar = C.lower_storey_level()
	naval_check(hangar && hangar.dz == -1 && hangar.storey == -1 && hangar.z == 1, "the hangar deck is storey -1 of the flight deck's level")
	naval_check(C.cells().len == 360 && naval_count(1, /turf/floor/plating/carrier_deck) == 360, "her cells are the 360 flight deck tiles ([C.cells().len])")
	naval_check(naval_lower_pieces(FALSE) == 222 && naval_lower_pieces(TRUE) == 120, "222 hangar deck floors and 120 hull and bulkhead pieces lie under the flight deck ([naval_lower_pieces(FALSE)], [naval_lower_pieces(TRUE)])")
	var/list/parts = C.lower_storey_parts()
	var/list/count = parts["count"]
	naval_check(C.compartments().len == 6 && count[CARRIER_COMP_HANGAR] == 113 && count[CARRIER_COMP_ENGINE_ROOM] == 28, "six compartments, the hangar of 113 floors and the engine room of 28 ([C.compartments().len], [count[CARRIER_COMP_HANGAR]], [count[CARRIER_COMP_ENGINE_ROOM]])")
	var/list/doors = parts["doors"]
	naval_check(doors.len == 5 && naval_fittings(/obj/structure/simple_door/blast, -1) == 5, "five blast doors stand in her bulkheads below ([doors.len])")
	naval_check(naval_fittings(/obj/structure/vessel_lever/elevator, -1) == 2 && naval_fittings(/obj/structure/vessel_lever/elevator, 0) == 2, "each elevator has a lever on the flight deck and one in the hangar")
	naval_check(naval_fittings(/obj/structure/vessel_bunker, -1) == 1 && naval_fittings(/obj/structure/shellrack/bombs, -1) >= 1, "the bunker filling point and the bomb racks are fittings of the hangar deck")
	var/turf/hatch_tile = locate(14, 30, 1)
	var/obj/structure/loft_stairs/below_deck/hatch/vessel/hatch = locate() in hatch_tile
	naval_check(hatch && hatch.storey == -1 && hatch.from_storey == 0 && !(locate(/obj/structure/multiz) in hatch_tile), "one hatch in the flight deck leads down to the hangar")
	var/obj/structure/loft/below_deck/vessel/hull/H1 = locate() in locate(10, 30, 1)
	naval_check(H1 && H1.icon_state != "sub0" && !loft_walkable(get_turf(H1), null, -1), "her hull below is a wall nobody walks through, drawn joined to its neighbours ([H1 ? H1.icon_state : "none"])")

	// A sailor goes below by the hatch.
	var/mob/living/human/naval_probe/sailor = new(hatch_tile)
	var/obj/structure/loft/below_deck/vessel/foot = vessel_lower_floor_at(hatch_tile, -1)
	naval_check(foot && foot.compartment_id == CARRIER_COMP_HANGAR && loft_walkable(hatch_tile, sailor, -1) == foot, "the foot of the ladder is hangar deck floor")
	sailor.loft_board(foot)
	naval_check(storey_of(sailor) == -1 && vessel_storey_apart(sailor), "the sailor stands on the hangar deck under the flight deck")

	// A hop carries the hangar deck along.
	C.bunker(C.fuel_capacity)
	C.set_anchor(FALSE)
	C.set_speed(VESSEL_SPEED_SLOW)
	C.stop_sailing()
	naval_check(C.sail_tick() && C.ox == 10 && C.oy == 12, "a hop at slow ahead moves the ship two tiles north ([C.ox],[C.oy])")
	naval_check(naval_lower_pieces(FALSE) == 222 && naval_lower_pieces(TRUE) == 120 && hatch.loc == locate(14, 32, 1) && sailor.loc == locate(14, 32, 1) && storey_of(sailor) == -1, "the hangar deck, its hatch and the sailor below ride the hop")
	naval_check(!(locate(/obj/structure/loft/below_deck/vessel) in locate(12, 11, 1)) && istype(locate(12, 11, 1), /turf/floor/beach/water/deep), "nothing of her is left behind")
	naval_check(C.relocate(10, 10, NORTH) && sailor.loc == hatch_tile, "moving the ship back brings them back")
	var/hangar_level = storey_hide_level(-1)
	var/showing = 0
	for (var/obj/structure/S in world)
		if (S.loc && !QDELETED(S) && S.storey_fitting == -1 && S.invisibility != hangar_level)
			showing++
	naval_check(!showing, "her fittings below stay out of sight of the flight deck after the moves ([showing])")

	// Saved and restored, the hangar stays a storey and keeps its water.
	C.lower_add_water(CARRIER_COMP_QUARTERS, 40)
	var/datum/vessel/R = vessel_restore_state(C.save_state())
	var/datum/vessel_level/again = R ? R.lower_storey_level() : null
	naval_check(again && again.storey == -1 && again.z == 1 && R.lower_water_depth(CARRIER_COMP_QUARTERS) == 40 && naval_lower_pieces(FALSE) == 222, "a restored carrier keeps her hangar a storey, lays no second one and keeps its water")
	if (R)
		R.placed = FALSE
		qdel(R)
	C.lower_add_water(CARRIER_COMP_QUARTERS, -40)

	// A carrier saved with her hangar on a level that is gone gets it back as a storey.
	var/list/state = json_decode(C.save_state())
	for (var/list/deck in state["decks"])
		if (deck["dz"] < 0)
			deck["storey"] = 0
	C.clear_lower_storey_deck(hangar)
	naval_check(!naval_lower_pieces(FALSE) && !naval_lower_pieces(TRUE) && !storey_of(sailor), "clearing her storey decks takes the hangar away and brings the sailor up")
	R = vessel_restore_state(json_encode(state))
	again = R ? R.lower_storey_level() : null
	naval_check(again && again.storey == -1 && naval_lower_pieces(FALSE) == 222 && naval_lower_pieces(TRUE) == 120 && naval_fittings(/obj/structure/vessel_lever/elevator, -1) == 2, "restored from a save whose hangar level is gone, the hangar is laid as a storey ([naval_lower_pieces(FALSE)], [naval_lower_pieces(TRUE)])")
	if (R)
		R.placed = FALSE
		qdel(R)
	C.lower_parts = null
	parts = C.lower_storey_parts()
	doors = parts["doors"]
	hatch = locate() in hatch_tile
	foot = vessel_lower_floor_at(hatch_tile, -1)
	sailor.loft_board(foot)

	// The elevator: crew and cargo change storey on the platform.
	var/obj/structure/vessel_lever/elevator/L1 = null
	var/obj/structure/vessel_lever/elevator/L1_hangar = null
	for (var/obj/structure/vessel_lever/elevator/E in locate(12, 28, 1))
		if (E.storey_fitting < 0)
			L1_hangar = E
		else
			L1 = E
	naval_check(L1 && L1_hangar && L1.lowers() && !L1_hangar.lowers() && L1.platform().len == 16 && L1_hangar.deck_lever() == L1, "the forward elevator's two levers stand on one tile, one on each deck")
	var/mob/living/human/naval_probe/pilot = new(locate(13, 26, 1))
	var/obj/structure/closet/crate/load = new(locate(13, 25, 1))
	var/obj/item/weapon/wrench/tool = new(locate(12, 25, 1))
	var/refusal = L1.operate(pilot)
	naval_check(!refusal && storey_of(pilot) == -1 && load.storey_fitting == -1 && storey_of(tool) == -1 && pilot.loc == locate(13, 26, 1), "the deck lever lowers the crew, a crate and a tool on the platform to the hangar ([refusal])")
	refusal = L1.operate(pilot)
	naval_check(refusal && !L1.stored_vehicles.len, "with the platform clear and nothing struck below the deck lever has nothing to do ([refusal])")
	refusal = L1_hangar.operate(pilot)
	naval_check(!refusal && !storey_of(pilot) && !load.storey_fitting && !storey_of(tool) && load.invisibility == initial(load.invisibility), "the hangar lever lifts them back to the flight deck ([refusal])")
	qdel(tool)
	qdel(load)
	pilot.loc = locate(30, 5, 1)

	// A plane on the flight deck is not stopped by what stands in the hangar.
	var/obj/structure/vehicleparts/axis/aircraft/A = build_light_plane(locate(11, 20, 1))
	naval_check(istype(A) && A.frames().len == 12 && A.on_runway(), "a light plane built on the deck stands on runway")
	var/obj/structure/simple_door/blast/door = doors[1]
	naval_check(door.density && !A.obstacle_at(get_turf(door)) && !aircraft_obstacle_height(get_turf(door)) && !aircraft_building_at(get_turf(door)), "a shut blast door in the hangar is no obstacle to a plane on the flight deck")
	naval_check(vehicle_ground_leaves(door, get_turf(door)) && vehicle_ground_leaves(foot, hatch_tile) && vehicle_ground_leaves(hatch, hatch_tile) && vehicle_ground_leaves(sailor, hatch_tile), "a vehicle on her deck leaves the hangar deck, its fittings and its crew alone")
	A.aircraft_shift(1, 0, 24 - naval_front_y(A))
	A.add_transporting(FALSE)
	var/carried = 0
	for (var/atom/movable/M in A.transporting)
		if (vessel_storey_apart(M))
			carried++
	naval_check(naval_frames_on(A, /turf/floor/plating/carrier_deck/elevator) && !carried, "the plane parked on the forward elevator carries nothing of the hangar under it")

	// The plane is struck below and brought up again.
	var/label = vehicle_storage_label(A)
	refusal = L1.operate(pilot)
	naval_check(!refusal && L1.stored_vehicles.len == 1 && !naval_frames_left() && naval_lower_pieces(FALSE) == 222, "the deck lever strikes the plane below: it leaves the flight deck and the hangar deck under it stays ([refusal])")
	naval_check(findtext(L1_hangar.struck_below_text(), label), "either lever tells what is struck below ([L1_hangar.struck_below_text()])")
	refusal = L1_hangar.operate(pilot)
	var/obj/structure/vehicleparts/axis/aircraft/B = null
	for (var/obj/structure/vehicleparts/frame/F in locate(13, 25, 1))
		B = F.axis
	naval_check(!refusal && !L1.stored_vehicles.len && istype(B) && naval_frames_in(B, 1, 11, 14, 24, 27) && vehicle_storage_label(B) == label && naval_lower_pieces(FALSE) == 222, "the hangar lever brings it back up onto the platform where it stood ([refusal])")
	var/obj/structure/naval_probe_wall/wall = new(locate(13, 25, 1))
	if (B)
		B.aircraft_shift(1, 0, -6)
		refusal = L1.operate(pilot)
		naval_check(refusal, "nothing on the platform but a wall, and nothing below: the lever stays ([refusal])")
		B.aircraft_shift(1, 0, 6)
	qdel(wall)

	// Flooding by compartment.
	var/obj/structure/loft/below_deck/vessel/hull/breach = null
	for (var/obj/structure/loft/below_deck/vessel/hull/P in parts["hull"])
		for (var/turf/T in range(1, P))
			var/obj/structure/loft/below_deck/vessel/F = vessel_lower_floor_at(T, -1)
			if (F && F.compartment_id == CARRIER_COMP_ENGINE_ROOM)
				breach = P
				break
		if (breach)
			break
	naval_check(breach && parts["hull"].len + parts["bulkhead"].len == 120, "her hull and bulkheads below are found for damage control")
	breach.ex_act(1)
	naval_check(!breach.breached && breach.hull_integrity == 400, "one heavy blast weakens the hull below without breaching it")
	breach.ex_act(1)
	naval_check(breach.breached && !breach.shored, "a second breaches it")
	for (var/i = 1, i <= 10, i++)
		C.damage_tick()
	var/depth = C.lower_water_depth(CARRIER_COMP_ENGINE_ROOM)
	naval_check(depth > 0 && depth < 150 && C.flooded_compartments() == 0 && C.max_speed == VESSEL_SPEED_FULL, "ten seconds of a breach fill the engine room a little, short of flooded ([depth] cm)")
	breach.shore_breach()
	C.damage_tick()
	var/seep = C.lower_water_depth(CARRIER_COMP_ENGINE_ROOM) - depth
	naval_check(breach.shored && seep > 0 && seep < depth / 10, "shored, the breach only seeps ([seep] cm a second)")
	breach.apply_breach_damage(10)
	naval_check(!breach.shored, "a hit knocks the shoring out")
	breach.repair_breach()
	depth = C.lower_water_depth(CARRIER_COMP_ENGINE_ROOM)
	C.damage_tick()
	naval_check(!breach.breached && C.lower_water_depth(CARRIER_COMP_ENGINE_ROOM) == depth, "welded shut, no more comes in")
	C.lower_add_water(CARRIER_COMP_ENGINE_ROOM, 200)
	C.damage_tick()
	naval_check(C.flooded_compartments() == 1 && C.max_speed == VESSEL_SPEED_HALF, "a flooded engine room lists the ship: half ahead at most")
	var/next_door = 0
	for (var/cid in C.compartments())
		if (cid != CARRIER_COMP_ENGINE_ROOM && C.lower_water_depth(cid) > 0)
			next_door++
	naval_check(!next_door, "her bulkheads and shut doors hold the water in the engine room")
	// The bulkhead between the engine room and the next compartment gives way.
	var/obj/structure/loft/below_deck/vessel/bulkhead/weak = null
	var/next_cid = null
	for (var/obj/structure/loft/below_deck/vessel/bulkhead/K in parts["bulkhead"])
		var/list/sides = list()
		for (var/d in cardinal)
			var/obj/structure/loft/below_deck/vessel/F = vessel_lower_floor_at(get_step(K, d), -1)
			if (F && F.compartment_id)
				sides |= F.compartment_id
		if (sides.len == 2 && (CARRIER_COMP_ENGINE_ROOM in sides))
			weak = K
			next_cid = (sides - CARRIER_COMP_ENGINE_ROOM)[1]
			break
	naval_check(weak && next_cid, "a bulkhead parts the engine room from the next compartment")
	weak.take_bulkhead_damage(120)
	C.damage_tick()
	naval_check(!weak.watertight && C.lower_water_depth(next_cid) > 0, "a buckled bulkhead lets the water through to the next compartment")
	weak.shore_seals()
	depth = C.lower_water_depth(next_cid)
	C.damage_tick()
	naval_check(weak.watertight && C.lower_water_depth(next_cid) == depth, "wedged shut, it holds again")

	// The crew below are warned, and driven up when their compartment fills.
	naval_check(below_deck_flood_share(hatch_tile, -1) == 0 && !hatch.climb_refusal(pilot), "the dry hangar can be climbed down to")
	C.lower_add_water(CARRIER_COMP_HANGAR, 75)
	naval_check(below_deck_flood_share(hatch_tile, -1) == 0.5, "the hangar half flooded is half full to the crew below ([below_deck_flood_share(hatch_tile, -1)])")
	C.lower_add_water(CARRIER_COMP_HANGAR, 200)
	naval_check(below_deck_flood_tick(sailor) && !storey_of(sailor) && sailor.choked > 0, "the flooded hangar drives the sailor up onto the flight deck, half drowned")
	naval_check(hatch.climb_refusal(pilot) && L1.operate(pilot), "nobody goes down into the flooded hangar by the hatch or the elevator ([hatch.climb_refusal(pilot)])")
	C.damage_tick()
	naval_check(C.flooded_compartments() == 2 && !C.sunk, "two flooded compartments leave her afloat")

	// Three flooded compartments sink her.
	C.lower_add_water(CARRIER_COMP_HANGAR, -200)
	sailor.loft_board(foot)
	naval_check(storey_of(sailor) == -1, "the sailor is below again in the pumped-out hangar")
	C.lower_add_water(CARRIER_COMP_HANGAR, 200)
	C.lower_add_water(next_cid, 200)
	C.damage_tick()
	naval_check(QDELETED(C) && !naval_vessels.len, "with three compartments flooded the ship sinks")
	naval_check(!naval_lower_pieces(FALSE) && !naval_lower_pieces(TRUE) && !naval_fittings(/obj/structure/vessel_lever/elevator, -1) && !naval_fittings(/obj/structure/simple_door/blast, -1), "her hangar deck goes down with her")
	naval_check(!storey_of(sailor) && !sailor.loft_floor && istype(get_turf(sailor), /turf/floor/beach/water/deep), "the sailor who was below is left swimming where she sank")
	naval_check(naval_count(1, /turf/floor/plating/carrier_deck) == 0, "the sea closes over her")

	// A motor freighter on the same one-level sea: her hold is laid under her
	// deck, and she sails as a built hull with it (slipway_hull.dm).
	var/datum/vessel/freighter/FV = new
	naval_check(FV.place(30, 5, 1, EAST), "a motor freighter is laid down on the one-level sea ([FV.last_refusal])")
	var/datum/vessel_level/fh = FV.lower_storey_level()
	naval_check(fh && fh.storey == -1 && naval_lower_pieces(FALSE) == 82 && naval_fittings(/obj/structure/vessel_bunker, -1) == 1, "her hold and engine room are 82 tiles under her deck with the bunker point ([naval_lower_pieces(FALSE)])")
	naval_check(FV.hull_convertible(), "she can sail as a built hull")
	FV.bunker(100)
	// Something solid on the sea bed neither stops her nor rides along with her.
	var/turf/ahead = get_step(FV.cell_turf(FV.level_for_z(1), FV.length - 1, round(FV.beam / 2), FV.ox, FV.oy, FV.dir), EAST)
	var/bed_storey = sea_seabed_storey(ahead)
	var/obj/structure/naval_probe_wall/works = new(ahead)
	works.storey_fitting_put(bed_storey)
	naval_check(bed_storey < 0 && FV.relocate(FV.ox + 1, FV.oy, EAST) && vessel_at(ahead) == FV && works.loc == ahead, "she sails over works on the sea bed ([bed_storey], [FV.last_refusal])")
	naval_check(storey_in_open_water(works) && !works.craft_cargo(), "under her deck they are still in the water, not cargo")
	naval_check(FV.relocate(FV.ox + 2, FV.oy, EAST) && works.loc == ahead, "and her next hop leaves them where they stand ([works.x] of [ahead.x])")
	naval_check(FV.relocate(FV.ox - 3, FV.oy, EAST) && works.loc == ahead && isnull(vessel_at(ahead)), "as does going back")
	qdel(works)
	var/turf/stow = FV.cell_turf(fh, 12, 3, FV.ox, FV.oy, FV.dir)
	var/mob/living/human/naval_probe/stoker = new(stow)
	stoker.loft_board(vessel_lower_floor_at(stow, -1))
	var/obj/structure/closet/crate/cargo = new(get_step(stow, EAST))
	cargo.storey_fitting_put(-1)
	var/obj/item/weapon/wrench/spanner = new(stow)
	spanner.loft_item_put_up(-1)
	naval_check(storey_of(stoker) == -1 && storey_of(cargo) == -1 && storey_of(spanner) == -1, "a stoker, a crate and a wrench are down in her hold")
	var/obj/structure/hull_tiller/FT = vessel_to_built_hull(FV)
	var/datum/craft_body/built/FB = (FT && FT.craft) ? FT.craft.body : null
	naval_check(FB && FB.tile_count() == 132 && FB.lower_tile_count() == 82, "she becomes a built hull of 132 tiles with 82 of hold ([FB ? FB.tile_count() : 0], [FB ? FB.lower_tile_count() : 0])")
	if (!FB)
		return
	naval_check(QDELETED(FV) && !naval_vessels.len && !naval_lower_pieces(FALSE) && !naval_lower_pieces(TRUE), "the tile ship and her own hold pieces are gone")
	naval_check(storey_of(stoker) == -1 && istype(stoker.loft_floor, /obj/structure/loft/below_deck/hold) && stoker.loc == stow, "the stoker stands on the built hull's hold floor where he stood ([storey_of(stoker)], [stoker.loft_floor ? stoker.loft_floor.type : "none"], [stoker.x],[stoker.y] of [stow.x],[stow.y])")
	naval_check(storey_of(cargo) == -1 && cargo.loc == get_step(stow, EAST) && storey_of(spanner) == -1 && spanner.loc == stow, "the crate and the wrench are still in the hold ([storey_of(cargo)] [cargo.x],[cargo.y]; [storey_of(spanner)] [spanner.x],[spanner.y])")
	var/obj/structure/engine/internal/diesel/FE = null
	var/obj/structure/loft_stairs/below_deck/hatch/way = null
	var/vessel_hatches = 0
	for (var/atom/movable/M in FB.aboard())
		if (istype(M, /obj/structure/engine/internal/diesel))
			FE = M
		else if (istype(M, /obj/structure/loft_stairs/below_deck/hatch/vessel))
			vessel_hatches++
		else if (istype(M, /obj/structure/loft_stairs/below_deck/hatch))
			way = M
	naval_check(FE && storey_of(FE) == -1 && FE.fueltank && FE.fueltank.reagents.get_reagent_amount("diesel") == 100, "her engine stands in the engine room below with her fuel in its barrel")
	naval_check(way && way.storey == -1 && !vessel_hatches && !way.climb_refusal(stoker), "a deck hatch leads down into her hold")
	naval_check(naval_fittings(/obj/structure/simple_door/blast, -1) == 1 && !naval_fittings(/obj/structure/vessel_bunker, -1), "the blast door between hold and engine room stays; the bunker point is gone")
	var/below_level = storey_hide_level(-1)
	var/shown = 0
	for (var/atom/movable/M in FB.aboard())
		if (storey_of(M) == -1 && M.invisibility != below_level)
			shown++
	naval_check(!shown && cargo.invisibility == below_level && spanner.invisibility == below_level, "nothing in her hold shows on her deck ([shown])")

	// The light cruiser the same way, her turrets fed from the racks below.
	var/datum/vessel/freighter/cruiser/warship = new
	naval_check(warship.place(30, 20, 1, EAST), "a light cruiser is laid down on the one-level sea ([warship.last_refusal])")
	var/obj/structure/hull_tiller/CT = vessel_to_built_hull(warship)
	var/datum/craft_body/built/CB = (CT && CT.craft) ? CT.craft.body : null
	naval_check(CB && CB.tile_count() == 132 && CB.lower_tile_count() == 82, "she becomes a built hull of 132 tiles with 82 of hold")
	if (!CB)
		return
	var/turrets = 0
	var/fed = 0
	for (var/obj/structure/cannon/modern/ship_turret/G in CB.aboard())
		turrets++
		if (G.magazine())
			fed++
	naval_check(turrets == 2 && fed == 2, "both turrets stand over a shell rack in her hold ([turrets], [fed])")

/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/naval_probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
