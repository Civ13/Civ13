// Turf-built vessels, phase 1: on a map of three stacked levels the aircraft
// carrier is still laid down on the surface alone, her hangar and island as
// storeys of it; she hops along her heading with everything aboard, refuses
// land, obstacles and the map edge, comes about, and is taken off the map
// again, never writing to the levels below or above.
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 60
	maxz = 3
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
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Rock under the sea, deep water at the surface, open air above: Gaia's
// three levels around the ocean.
/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(/turf/floor/beach/water/deep/saltwater)
			var/turf/S = locate(x, y, 3)
			S.ChangeTurf(/turf/sky/building)

/proc/naval_count(z, path)
	. = 0
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			if (istype(locate(x, y, z), path))
				.++

/proc/naval_near(a, b, tolerance = 0.01)
	return abs(a - b) <= tolerance

// Pieces of her deck below: floors (walls = FALSE) or hull and bulkheads.
/proc/naval_lower_pieces(walls)
	. = 0
	for (var/obj/structure/loft/below_deck/vessel/P in world)
		if (P.loc && !QDELETED(P) && P.storey == -1 && (walls ? P.blocks : !P.blocks))
			.++

/proc/naval_island_floors()
	. = 0
	for (var/obj/structure/loft/upper_deck/vessel/F in world)
		if (F.loc && !QDELETED(F) && F.storey == 1)
			.++

// TRUE while the levels under and over the sea hold nothing of hers.
/proc/naval_levels_untouched()
	return naval_count(1, /turf/wall/rockwall) == world.maxx * world.maxy && naval_count(3, /turf/sky/building) == world.maxx * world.maxy

/proc/naval_checks()
	naval_fixture()
	var/water_tiles = naval_count(2, /turf/floor/beach/water/deep)
	var/rock_tiles = naval_count(1, /turf/wall/rockwall)
	var/sky_tiles = naval_count(3, /turf/sky/building)
	naval_check(water_tiles == world.maxx * world.maxy && rock_tiles == water_tiles && sky_tiles == water_tiles, "fixture: rock under deep water under open air")

	// The Submarine Commander boat keeps its global controller.
	var/datum/flooding_controller/subcom = new
	naval_check(global.subcom_flooding == subcom && (subcom in flooding_controllers) && !subcom.vessel, "a bare flooding controller is still SUBCOM13's global one")
	var/turf/plain = locate(60, 55, 2)
	plain = plain.ChangeTurf(/turf/floor/sub_deck/galley)
	var/turf/floor/sub_deck/plain_deck = plain
	naval_check(plain_deck.flooding_owner == subcom && plain_deck.compartment_air() == subcom.get_air(SUB_COMP_GALLEY), "a deck tile outside any vessel reports to the SUBCOM13 controller")
	subcom.unregister_turf(plain_deck)
	plain.ChangeTurf(/turf/floor/beach/water/deep/saltwater)

	// Lay the carrier down: south-west corner (5, 26), bow east. Even with a
	// level under the sea and one over it, every deck of hers is a storey of
	// the surface: nothing of her is written on the other levels.
	var/datum/vessel/carrier/C = carrier_lay_down(locate(5, 26, 2), EAST)
	naval_check(istype(C) && C.placed && C.ox == 5 && C.oy == 26 && C.dir == EAST, "the carrier is laid down bow east ([istype(C) ? "placed" : "refused: [C ? C["refused"] : "null"]"])")
	if (!istype(C))
		return
	var/storeys_ok = TRUE
	for (var/datum/vessel_level/L in C.levels)
		if (L.z != 2 || L.storey != L.dz)
			storeys_ok = FALSE
	naval_check(storeys_ok && C.levels.len == 3, "with levels below and above the sea, her hangar and island are storeys -1 and 1 of the surface")
	var/list/cells = C.cells()
	var/deck_cells = 0
	for (var/turf/T in cells)
		if (T.z == 2) deck_cells++
	naval_check(deck_cells == 360 && cells.len == 360, "her cells are the 360 flight deck tiles ([deck_cells], [cells.len])")
	naval_check(naval_lower_pieces(FALSE) == 222 && naval_lower_pieces(TRUE) == 120 && naval_island_floors() == 15, "222 hangar floors and 120 hull and bulkhead pieces lie under the flight deck, 15 island floors over it ([naval_lower_pieces(FALSE)], [naval_lower_pieces(TRUE)], [naval_island_floors()])")
	naval_check(naval_levels_untouched(), "the rock below and the sky above are untouched")
	naval_check(istype(locate(5, 26, 2), /turf/floor/plating/carrier_deck) && istype(locate(44, 34, 2), /turf/floor/plating/carrier_deck), "the flight deck spans the whole box")
	var/obj/structure/vessel_helm/helm = locate(/obj/structure/vessel_helm) in locate(25, 27, 2)
	naval_check(helm && helm.vessel == C && helm.storey_fitting == 1, "the helm is a fitting of the island storey and knows its ship")
	var/obj/structure/loft_stairs/below_deck/hatch/vessel/hatch = locate() in locate(25, 30, 2)
	var/obj/structure/loft_stairs/upper_ladder/vessel/up = locate() in locate(23, 28, 2)
	naval_check(hatch && hatch.storey == -1 && up && up.storey == 1, "a hatch leads down to the hangar and a ladder up onto the island")
	var/ladders = 0
	for (var/obj/structure/multiz/M in world)
		if (M.loc && !QDELETED(M))
			ladders++
	naval_check(!ladders, "no ladder joins levels ([ladders])")
	naval_check(vessel_at(locate(10, 30, 2)) == C && !vessel_at(locate(4, 30, 2)) && !vessel_at(locate(10, 30, 3)) && !vessel_at(locate(10, 30, 1)), "vessel_at finds the ship on the surface and nowhere else")

	// Cargo and crew aboard.
	var/obj/structure/closet/crate/crate = new(locate(10, 30, 2))
	var/mob/living/human/naval_probe/sailor = new(locate(12, 30, 2))

	// One hop at full ahead: six tiles east with everything aboard. The
	// bunkers are filled first; the shipyard probe covers dry ones.
	C.bunker(C.fuel_capacity)
	C.set_anchor(FALSE)
	C.set_speed(VESSEL_SPEED_FULL)
	naval_check(C.hop_timer, "weighing anchor at full ahead starts the hop timer")
	C.stop_sailing()
	naval_check(C.sail_tick() && C.ox == 11 && C.oy == 26, "a hop at full ahead moves the ship six tiles ([C.ox],[C.oy])")
	world.log << "hop took [C.last_hop_ms] ms"
	naval_check(C.last_hop_ms < 3000, "a hop finishes in under three seconds ([C.last_hop_ms] ms)")
	naval_check(crate.loc == locate(16, 30, 2) && sailor.loc == locate(18, 30, 2), "crate and sailor ride along")
	naval_check(helm.loc == locate(31, 27, 2) && helm.vessel == C && helm.storey_fitting == 1, "the helm rides along on the island")
	naval_check(hatch.loc == locate(31, 30, 2) && naval_lower_pieces(FALSE) == 222 && naval_island_floors() == 15, "her storey decks ride along")
	naval_check(istype(locate(5, 26, 2), /turf/floor/beach/water/deep) && istype(locate(10, 34, 2), /turf/floor/beach/water/deep) && naval_levels_untouched(), "the sea comes back where the ship was and the other levels stay untouched")
	naval_check(istype(locate(50, 30, 2), /turf/floor/plating/carrier_deck), "the bow now reaches tile 50")

	// Land ahead stops the ship where it is.
	var/turf/land = locate(51, 30, 2)
	land.ChangeTurf(/turf/floor/dirt)
	naval_check(!C.sail_tick() && C.ox == 11 && C.speed == VESSEL_SPEED_STOP && findtext(C.last_refusal, "ahead"), "land off the bow stops the ship ([C.last_refusal])")
	land.ChangeTurf(/turf/floor/beach/water/deep/saltwater)
	// A rock three tiles off the bow: the ship closes up to it with a shorter hop.
	var/obj/structure/closet/crate/rock = new(locate(53, 30, 2))
	C.set_speed(VESSEL_SPEED_FULL)
	naval_check(C.sail_tick() && C.ox == 13 && findtext(C.last_refusal, "in the way"), "an obstacle three tiles ahead leaves a two-tile hop ([C.ox])")
	naval_check(!C.sail_tick() && C.ox == 13 && C.speed == VESSEL_SPEED_STOP, "hard against the obstacle the ship stops")
	qdel(rock)
	// A level that is being saved is never rewritten.
	C.set_speed(VESSEL_SPEED_FULL)
	persistence_save_in_progress = TRUE
	naval_check(!C.sail_tick() && C.ox == 13 && C.speed == VESSEL_SPEED_FULL, "no hop while a world save runs")
	persistence_save_in_progress = FALSE
	// The map edge.
	var/datum/vessel/carrier/edge = new
	naval_check(!edge.place(40, 50, 2, EAST) && edge.last_refusal == "the edge of the world" && !edge.placed, "a ship that would cross the map edge is refused")
	naval_check(!edge.place(20, 30, 2, EAST) && findtext(edge.last_refusal, "ahead") && !edge.placed, "a second ship cannot be laid over the first ([edge.last_refusal])")
	qdel(edge)

	// The water ahead is marked before a hop and before a turn.
	var/list/hop = C.next_hop()
	var/was_x = C.ox
	naval_check(hop && hop[1] > was_x && hop[2] == C.oy && C.ox == was_x, "next_hop() names the hop and moves nothing")
	var/marked = C.warn_tick()
	naval_check(marked > 0 && marked == C.path_markers.len && naval_count(2, /turf/floor/plating/carrier_deck) == 360, "the warning marks the water ahead and lays no deck ([marked])")
	var/obj/effect/vessel_path/mark = C.path_markers[1]
	naval_check(mark.loc && !C.contains(mark.loc) && !mark.density && !mark.should_save, "the marks lie outside the hull, block nothing and are never saved")
	naval_check(C.sail_tick() && C.ox == hop[1] && !C.path_markers.len && QDELETED(mark), "the hop lands where it was marked and clears the marks ([C.ox])")
	C.set_anchor(TRUE)
	naval_check(isnull(C.next_hop()) && !C.warn_tick() && !C.path_markers.len, "a ship at anchor marks nothing")
	C.set_anchor(FALSE)
	was_x = C.ox
	naval_check(C.order_turn(NORTH) && C.turning_to == NORTH && C.dir == EAST && C.path_markers.len > 0, "a turn ordered at the wheel marks the water first ([C.path_markers.len])")
	naval_check(!C.order_turn(SOUTH) && findtext(C.last_refusal, "already"), "one turn at a time")
	naval_check(!C.sail_tick() && C.ox == was_x && C.speed == VESSEL_SPEED_FULL, "she does not hop while she waits to turn")
	naval_check(C.finish_turn() && C.dir == NORTH && !C.turning_to && !C.path_markers.len, "then she comes about and the marks are gone")
	naval_check(C.turn_to(EAST) && C.dir == EAST, "and back to the east")
	// A turn that falls due during a world save waits for it: relocate()
	// itself refuses while a save runs, so no order rewrites the decks then.
	naval_check(C.order_turn(NORTH) && C.turning_to == NORTH, "a turn is ordered just before a save")
	persistence_save_in_progress = TRUE
	naval_check(!C.finish_turn() && C.dir == EAST && C.turning_to == NORTH, "the turn waits while the world saves")
	naval_check(!C.relocate(C.ox + 1, C.oy, EAST) && C.last_refusal == "holding for a world save" && C.dir == EAST, "relocate() refuses any move while a save runs")
	persistence_save_in_progress = FALSE
	naval_check(C.finish_turn() && C.dir == NORTH && !C.turning_to, "and she comes about once the save is done")
	naval_check(C.turn_to(EAST) && C.dir == EAST && C.last_hop_ms >= 0, "back east; the hop cost is measured in milliseconds ([C.last_hop_ms] ms)")
	C.set_speed(VESSEL_SPEED_STOP)

	// Coming about: north, around the centre of the ship.
	naval_check(C.turn_to(NORTH) && C.dir == NORTH, "the ship comes about to the north ([C.ox],[C.oy], [C.last_refusal])")
	naval_check(istype(locate(C.ox, C.oy, 2), /turf/floor/plating/carrier_deck) && istype(locate(C.ox + 8, C.oy + 39, 2), /turf/floor/plating/carrier_deck) && !istype(locate(C.ox + 9, C.oy, 2), /turf/floor/plating/carrier_deck), "the footprint is now 9 wide and 40 long")
	// Ship cell (u 20, v 7) heading north lies at dx = 7, dy = 20.
	naval_check(helm.loc == locate(C.ox + 7, C.oy + 20, 2) && helm.storey_fitting == 1, "the helm is where the island now stands")
	naval_check(sailor.loc && sailor.loc.z == 2 && istype(sailor.loc, /turf/floor/plating/carrier_deck), "the sailor is still on the flight deck")
	naval_check(naval_count(2, /turf/floor/plating/carrier_deck) == 360 && naval_lower_pieces(FALSE) == 222 && naval_lower_pieces(TRUE) == 120 && naval_island_floors() == 15 && naval_levels_untouched(), "no deck or hull was left behind by the turn")
	hatch = locate() in locate(C.ox + 4, C.oy + 20, 2)
	naval_check(hatch && hatch.storey == -1, "the hatch is where it should be after the turn")

	// Off the map.
	C.remove()
	naval_check(!C.placed && naval_count(2, /turf/floor/beach/water/deep) == world.maxx * world.maxy && naval_levels_untouched(), "removing the ship puts back every tile of sea")
	naval_check(!naval_lower_pieces(FALSE) && !naval_lower_pieces(TRUE) && !naval_island_floors(), "her storey decks go with her")
	naval_check(istype(crate.loc, /turf/floor/beach/water/deep) && !vessel_at(crate.loc), "what stood on deck is left in the water")
	qdel(C)
	naval_check(!(C in naval_vessels) && !(C.flooding in flooding_controllers), "a deleted vessel leaves the registries")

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
