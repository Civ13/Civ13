// The carrier's island as a storey of the flight deck (naval/vessel_storeys.dm):
// a world with no level above the sea, like Gaia once its upper levels are
// removed. Adapted from probe.dm.
// Turf-built vessels, phase 1: the aircraft carrier is laid down as three
// decks on three stacked levels, hops along its heading with everything
// aboard, refuses land, obstacles and the map edge, comes about, and is taken
// off the map again. Its hangar deck reports to its own flooding controller.
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 60
	maxz = 2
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

/proc/naval_count(z, path)
	. = 0
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			if (istype(locate(x, y, z), path))
				.++

/proc/island_floors(storey = 1)
	. = 0
	for (var/obj/structure/loft/upper_deck/vessel/F in world)
		if (F.z == 2 && F.storey == storey && !QDELETED(F))
			.++

/proc/naval_checks()
	naval_fixture()
	naval_check(vessel_storey_decks(2), "with no level above the sea, upper decks are storeys")
	var/datum/vessel/carrier/C = carrier_lay_down(locate(5, 26, 2), EAST)
	naval_check(istype(C) && C.placed, "the carrier is laid down with no level above ([istype(C) ? "placed" : "refused: [C ? C["refused"] : "null"]"])")
	if (!istype(C))
		return
	var/datum/vessel_level/island = null
	for (var/datum/vessel_level/L in C.levels)
		if (L.dz == 1)
			island = L
	naval_check(island && island.storey == 1 && island.z == 2, "the island deck is storey 1 of the flight deck's level")
	var/list/cells = C.cells()
	var/deck_cells = 0
	for (var/turf/T in cells)
		if (T.z == 2) deck_cells++
	naval_check(deck_cells == 360 && cells.len == 360 + 342, "cells are the flight deck and the hangar only ([deck_cells], [cells.len])")
	naval_check(island_floors() == 15, "15 island deck floors on storey 1 ([island_floors()])")
	var/obj/structure/vessel_helm/helm = locate(/obj/structure/vessel_helm) in locate(25, 27, 2)
	naval_check(helm && helm.vessel == C && helm.storey_fitting == 1 && storey_of(helm) == 1, "the helm is a fitting of storey 1 over the flight deck and knows its ship")
	naval_check(istype(locate(25, 27, 2), /turf/floor/plating/carrier_deck), "the flight deck runs on under the island")
	var/obj/structure/loft_stairs/upper_ladder/vessel/up = locate() in locate(23, 28, 2)
	naval_check(up && up.from_storey == 0 && up.storey == 1 && !(locate(/obj/structure/multiz/ladder/up) in locate(23, 28, 2)), "one ladder climbs from the flight deck onto the island")
	naval_check(locate(/obj/structure/searchlight) in locate(23, 26, 2), "a searchlight stands on the island")

	// A hop carries the island along.
	C.bunker(C.fuel_capacity)
	C.set_anchor(FALSE)
	C.set_speed(VESSEL_SPEED_FULL)
	C.stop_sailing()
	naval_check(C.sail_tick() && C.ox == 11, "a hop at full ahead moves the ship six tiles ([C.ox],[C.oy])")
	naval_check(helm.loc == locate(31, 27, 2) && helm.storey_fitting == 1 && helm.vessel == C, "the helm rides along on storey 1")
	naval_check(island_floors() == 15 && !(locate(/obj/structure/loft/upper_deck/vessel) in locate(25, 27, 2)) && (locate(/obj/structure/loft/upper_deck/vessel) in locate(31, 27, 2)), "the island deck rides along and nothing is left behind")
	var/obj/structure/loft_stairs/upper_ladder/vessel/up2 = locate() in locate(29, 28, 2)
	naval_check(up2 == up, "the island ladder rides along")

	// Saved and restored, the island stays a storey.
	var/text = C.save_state()
	var/datum/vessel/R = vessel_restore_state(text)
	var/datum/vessel_level/again = null
	if (R)
		for (var/datum/vessel_level/L in R.levels)
			if (L.dz == 1)
				again = L
	naval_check(again && again.storey == 1 && again.z == 2, "a restored carrier keeps her island a storey")
	if (R)
		R.placed = FALSE
		qdel(R)

	// Coming about turns the island with her.
	naval_check(C.turn_to(NORTH) && C.dir == NORTH, "she comes about ([C.last_refusal])")
	naval_check(island_floors() == 15 && helm.storey_fitting == 1 && C.contains(get_turf(helm)), "the island keeps its 15 floors and the helm after turning ([island_floors()])")

	// Off the map, the island goes with her.
	C.remove()
	var/ladders_left = 0
	for (var/obj/structure/loft_stairs/upper_ladder/vessel/L in world)
		if (L.loc && !QDELETED(L))
			ladders_left++
	naval_check(!C.placed && !island_floors() && !ladders_left, "removing the ship takes the island deck and its ladder away ([island_floors()] floors, [ladders_left] ladders)")
	qdel(C)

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
