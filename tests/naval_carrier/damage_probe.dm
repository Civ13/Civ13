// Turf-built vessels, phase 4: damage control. Blasts crater the flight deck
// (no runway until welded), breach the hull and buckle bulkheads of her
// hangar storey without tearing them out; craters ride hops; flooded compartments list the ship and take telegraph steps off
// her; at three flooded compartments she sinks, leaving her people in the
// water and wreckage where she was.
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
// Probe bodies have no species to pace their steps.
/mob/living/human/naval_probe/movement_delay()
	return 2
// Nor organs: the water below costs them nothing here.
/mob/living/human/naval_probe/adjustOxyLoss(amount)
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

/proc/naval_count_objects(z, path)
	. = 0
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/T = locate(x, y, z)
			for (var/atom/A in T)
				if (istype(A, path))
					.++

/proc/naval_lower_floors()
	. = 0
	for (var/obj/structure/loft/below_deck/vessel/P in world)
		if (P.loc && !QDELETED(P) && P.storey == -1)
			.++

/proc/naval_checks()
	naval_fixture()
	// Bow east with the south-west corner at (5, 26): the same ship as the
	// vessel probe. Her hangar deck is storey -1 and her island storey 1 of
	// the flight deck: hull piece at (6, 30), a bulkhead at (11, 29), hangar
	// floor at (25, 31), flight deck at (20, 30), helm at (25, 27), all on
	// level 2. Level 1 (rock) and level 3 (sky) are never touched.
	var/datum/vessel/carrier/C = carrier_lay_down(locate(5, 26, 2), EAST)
	naval_check(istype(C) && C.placed, "the carrier is laid down")
	if (!istype(C))
		return
	C.bunker(C.fuel_capacity)
	var/turf/below_tile = locate(25, 31, 2)
	var/mob/living/human/naval_probe/sailor = new(below_tile)
	sailor.loft_board(vessel_lower_floor_at(below_tile, -1))
	naval_check(storey_of(sailor) == -1, "a sailor stands in the hangar below")
	var/mob/living/human/naval_probe/deckhand = new(locate(30, 33, 2))
	var/obj/structure/closet/crate/crate = new(locate(20, 33, 2))
	var/obj/structure/vehicleparts/axis/aircraft/P = build_light_plane(locate(35, 28, 2))
	var/obj/structure/vessel_helm/helm = locate(/obj/structure/vessel_helm) in locate(25, 27, 2)
	naval_check(istype(P) && P.on_runway() && helm && helm.storey_fitting == 1, "a plane is parked on the deck and the wheel is on the island")

	// Craters.
	var/turf/floor/plating/carrier_deck/deck = locate(20, 30, 2)
	deck.ex_act(1)
	naval_check(istype(locate(20, 30, 2), /turf/floor/plating/carrier_deck) && deck.cratered && !aircraft_runway_at(deck) && findtext(deck.name, "cratered"), "a blast craters the flight deck instead of tearing it out, and the crater is no runway")
	deck.repair_crater()
	naval_check(!deck.cratered && aircraft_runway_at(deck) && deck.name == initial(deck.name), "welding the crater shut makes it runway again")
	deck.ex_act(1)
	var/obj/structure/loft/upper_deck/vessel/island = locate() in locate(25, 28, 2)
	island.ex_act(1)
	naval_check(island && !QDELETED(island), "a blast leaves the island deck standing")
	C.set_anchor(FALSE)
	C.set_speed(VESSEL_SPEED_SLOW)
	C.stop_sailing()
	naval_check(C.sail_tick() && C.ox == 7, "the ship hops two tiles")
	var/turf/floor/plating/carrier_deck/moved = locate(22, 30, 2)
	var/turf/floor/plating/carrier_deck/left = locate(20, 30, 2)
	naval_check(moved.cratered && !aircraft_runway_at(moved) && istype(left) && !left.cratered, "the crater rides the hop and the tile it left is whole")
	C.set_speed(VESSEL_SPEED_STOP)
	C.set_anchor(TRUE)
	naval_check(C.relocate(5, 26, EAST) && deck.cratered && storey_of(sailor) == -1, "moving the ship back brings the crater and the sailor below back")

	// Hull and bulkheads take damage but stay steel.
	var/obj/structure/loft/below_deck/vessel/hull/hull = locate() in locate(6, 30, 2)
	hull.ex_act(3)
	naval_check(!QDELETED(hull) && hull.hull_integrity == 900 && !hull.breached, "a light blast scars the hull (900/1000)")
	hull.ex_act(2)
	naval_check(hull.hull_integrity == 600 && !hull.breached, "a medium blast cracks it (600/1000)")
	hull.ex_act(1)
	naval_check(!QDELETED(hull) && hull.breached, "a heavy blast breaches the hull, with the hull still a hull")
	C.damage_tick()
	naval_check(C.lower_water_depth(CARRIER_COMP_ENGINE_ROOM) > 0, "the engine room takes water")
	var/obj/structure/loft/below_deck/vessel/bulkhead/bulkhead = locate() in locate(11, 29, 2)
	bulkhead.ex_act(3)
	naval_check(!QDELETED(bulkhead) && bulkhead.strength == 175 && bulkhead.watertight, "a light blast dents a bulkhead and it holds water")
	bulkhead.ex_act(1)
	naval_check(!QDELETED(bulkhead) && bulkhead.strength == 25 && !bulkhead.watertight, "a heavy blast buckles its seals, and it is still a bulkhead")
	hull.repair_breach()
	bulkhead.shore_seals()

	// Flooding lists the ship.
	C.lower_add_water(CARRIER_COMP_ENGINE_ROOM, 200)
	C.damage_tick()
	naval_check(C.flooded_compartments() == 1 && C.max_speed == VESSEL_SPEED_HALF, "a flooded engine room lists the ship: half ahead at most")
	C.set_anchor(FALSE)
	C.set_speed(VESSEL_SPEED_FULL)
	naval_check(C.speed == VESSEL_SPEED_HALF, "ringing full ahead gives half ahead")
	var/chart = C.chart_text()
	naval_check(findtext(chart, "1 of 6 compartments flooded") && findtext(chart, "half ahead is all she will make"), "the chart reports the flooding and the list ([chart])")
	C.lower_add_water(CARRIER_COMP_BUNKER, 200)
	C.damage_tick()
	naval_check(C.flooded_compartments() == 2 && C.max_speed == VESSEL_SPEED_SLOW && C.speed == VESSEL_SPEED_SLOW, "a second flooded compartment leaves slow ahead and slows the ship")
	C.lower_add_water(CARRIER_COMP_BUNKER, -500)
	C.damage_tick()
	naval_check(C.flooded_compartments() == 1 && C.max_speed == VESSEL_SPEED_HALF, "pumping a compartment out eases the list")

	// Three flooded compartments sink her.
	C.lower_add_water(CARRIER_COMP_BUNKER, 200)
	C.lower_add_water(CARRIER_COMP_QUARTERS, 200)
	C.damage_tick()
	naval_check(QDELETED(C) && !naval_vessels.len, "with three compartments flooded the ship sinks and leaves the registries")
	naval_check(naval_count(2, /turf/floor/plating/carrier_deck) == 0 && !naval_lower_floors() && naval_count(1, /turf/wall/rockwall) == world.maxx * world.maxy && naval_count(3, /turf/sky/building) == world.maxx * world.maxy, "the decks are gone, the sea is back, and the rock and sky were never touched")
	naval_check(sailor.loc == below_tile && istype(sailor.loc, /turf/floor/beach/water/deep) && !storey_of(sailor), "the sailor from the hangar deck comes up into the water")
	naval_check(deckhand.loc == locate(30, 33, 2) && crate.loc == locate(20, 33, 2) && istype(crate.loc, /turf/floor/beach/water/deep), "the deckhand and the crate are in the water where the deck was")
	naval_check(QDELETED(P) && naval_count_objects(2, /obj/structure/vehicleparts/frame) == 0 && QDELETED(helm), "the plane and the wheel go down with the ship")
	naval_check(naval_count_objects(2, /obj/structure/barricade/debris) == 5, "five pieces of wreckage float where she sank")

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
