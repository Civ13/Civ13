// Upper decks on player-built hulls (naval/hull_storeys.dm): a roof built over
// her deck lays upper deck planking, a storey of her own tiles, and that upper
// deck sails and turns with her, ladders, riders and the indoor areas under her
// roofs carried along. The level over the sea only matters for her masts.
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
var/naval_research_done = FALSE
/obj/map_metadata/naval_probe/New()
	return
/obj/map_metadata/naval_probe/is_node_done(faction, node_id)
	return naval_research_done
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

// Rock under everything, sand ashore (x 1-20) and deep sea beyond, sky above.
/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(x <= 20 ? /turf/floor/beach/sand : /turf/floor/beach/water/deep/saltwater)
			var/turf/S = locate(x, y, 3)
			S.ChangeTurf(/turf/sky/building)

/obj/structure/probe_gun
	name = "probe gun"
	anchored = TRUE
/obj/structure/probe_rock
	name = "probe rock"
	anchored = TRUE
	density = TRUE

// A plank laid the way a player lays one, with its first update already run.
/proc/hull_lay(x, y)
	var/turf/T = locate(x, y, 2)
	var/obj/covers/repairedfloor/ship/C = new(T)
	C.updateturf()
	return C

/proc/hull_planks(turf/T)
	. = 0
	for (var/obj/covers/C in T)
		.++

// The steps a half minute covers at her speed: a gliding hull makes one tile
// a step. TRUE when every step moved her.
/proc/hull_leg(datum/craft/C)
	var/steps = 0
	while (steps < C.speed * VESSEL_TILES_PER_STEP)
		if (!C.sail_tick())
			return FALSE
		steps++
	return steps > 0


// A roof built the way a player builds one, with its upper floor above.
/proc/deck_roof(x, y)
	return building_construct_roof(locate(x, y, 2), /obj/roof/wood, null)

/proc/deck_floors(turf/T)
	. = 0
	for (var/obj/covers/C in T)
		.++

/proc/deck_ms(t)
	return (world.tick_usage - t) * world.tick_lag

/proc/naval_checks()
	naval_fixture()
	for (var/x = 22, x <= 60, x++)
		for (var/y = 4, y <= 50, y++)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(/turf/floor/beach/water)
	naval_check(building_upper_z(2) == 3, "the building level stands over the sea")

	// ---- A small hull, roofed over: her upper deck is a storey of her own tiles ----
	for (var/x = 30, x <= 34, x++)
		for (var/y = 10, y <= 12, y++)
			hull_lay(x, y)
	var/obj/structure/hull_tiller/tiller = new(locate(30, 11, 2))
	naval_check(isnull(tiller.commission("Heron", EAST)) && tiller.craft, "she is commissioned")
	var/datum/craft/C = tiller.craft
	var/datum/craft_body/built/B = C.body
	new /obj/structure/roof_support(locate(32, 11, 2))
	var/roofs = 0
	for (var/x = 30, x <= 34, x++)
		for (var/y = 10, y <= 12, y++)
			if (deck_roof(x, y))
				roofs++
	naval_check(roofs == 15 && loft_at(locate(32, 11, 2), 1) && !deck_floors(locate(32, 11, 3)), "a pillar holds a roof over all fifteen planks, each with upper deck planking on her own tile and nothing on the level above ([roofs])")
	var/obj/structure/loft_stairs/deck_ladder/ladder = new(locate(31, 12, 2))
	ladder.dir = EAST
	naval_check(ladder.storey == 1 && loft_walkable(ladder.top_turf(), null, 1), "a deck ladder climbs from her deck to the upper deck")
	naval_check(!B.upper_z() && B.upper_tile_count() == 15, "her upper deck is fifteen tiles ([B.upper_tile_count()])")
	naval_check(findtext(tiller.status_text(), "15 tiles of hull and 15 of upper deck"), "the tiller reads out both decks ([tiller.status_text()])")
	// ---- Weight (naval/hull_weight.dm) ----
	C.fit_drives()
	naval_check(C.structure_weight == 15 && C.mass() == 30, "her upper deck weighs like a second deck of planks: mass [C.mass()] for 15 tiles of hull")
	naval_check(C.turn_time() == VESSEL_PATH_WARNING, "a hull five tiles long comes about after the usual warning ([C.turn_time()])")
	naval_check(abs(hull_material_weight("wood") - 1) < 0.001 && abs(hull_material_weight("steel") - 1.67) < 0.001 && abs(hull_material_weight("aluminium") - 0.92) < 0.001, "floors weigh by the vehicles' hull table against planks ([hull_material_weight("wood")], [hull_material_weight("steel")], [hull_material_weight("aluminium")])")
	naval_check(istype(get_area(locate(33, 11, 2)), /area/caribbean/roofed) && !istype(get_area(locate(35, 11, 2)), /area/caribbean/roofed), "under her roofs is indoors and the sea beside her is not")

	var/mob/living/human/naval_probe/bea = new(locate(33, 11, 2))
	bea.real_name = "Bea"
	bea.loft_floor = loft_at(get_turf(bea), 1)
	bea.loft_hide_from_below()
	var/obj/item/weapon/reagent_containers/glass/bucket/pail = new(locate(34, 12, 2))
	pail.loft_item_put_up(1)
	var/bea_health = bea.health
	naval_check((bea in B.aboard()) && storey_of(bea) == 1 && storey_of(pail) == 1, "a sailor and a pail on the upper deck are aboard")

	// ---- One step east ----
	var/turf/O = B.origin()
	naval_check(B.move_to(O.x + 1, O.y, EAST), "she steps one tile east ([B.last_refusal])")
	naval_check(bea.x == 34 && bea.y == 11 && bea.z == 2 && storey_of(bea) == 1 && bea.health == bea_health, "the sailor on the upper deck rides along on her feet ([bea.x],[bea.y],[bea.z])")
	naval_check(pail.x == 35 && storey_of(pail) == 1, "a pail on the upper deck rides along")
	naval_check(!loft_at(locate(30, 11, 2), 1) && loft_at(locate(35, 11, 2), 1) && loft_at(locate(33, 11, 2), 1), "the upper deck moved with her and none is left behind")
	naval_check(B.upper_tile_count() == 15, "every tile of her upper deck came along ([B.upper_tile_count()])")
	naval_check(ladder.x == 32 && ladder.z == 2, "the ladder came along")
	naval_check(istype(get_area(locate(35, 11, 2)), /area/caribbean/roofed) && !istype(get_area(locate(30, 11, 2)), /area/caribbean/roofed), "the indoors moved with her roofs and the sea behind her is open sky again")

	// ---- The level over the sea is no longer hers ----
	var/obj/covers/repairedfloor/bridge = new(locate(36, 10, 3))
	O = B.origin()
	naval_check(B.move_to(O.x + 1, O.y, EAST) && tiller.x == 32, "a floor on the level above no longer stops her: her upper deck is on her own tiles ([B.last_refusal])")
	qdel(bridge)

	// ---- Coming about ----
	naval_check(B.turn_to(NORTH) && B.dir == NORTH, "she comes about to the north")
	naval_check(B.upper_tile_count() == 15, "her upper deck swung with her")
	naval_check(storey_of(bea) == 1 && B.contains(get_turf(bea)), "the sailor still stands on the upper deck, over her hull")
	naval_check(B.contains(get_turf(ladder)), "the ladder swung with her")

	// ---- Crossing the sea ----
	var/sea_refusal = tiller.crossing_refusal(null)
	naval_check(!sea_refusal || !findtext(sea_refusal, "upper deck"), "her upper deck does not keep her from crossing the sea (cargo_probe.dm)")

	tiller.decommission()
	qdel(tiller)
	qdel(bea)

	// ---- A mast under a bridge ----
	for (var/x = 50, x <= 52, x++)
		for (var/y = 10, y <= 12, y++)
			hull_lay(x, y)
	var/obj/structure/vehicleparts/movement/sail/mast = new(locate(51, 11, 2))
	var/obj/structure/hull_tiller/sloop_tiller = new(locate(50, 11, 2))
	naval_check(isnull(sloop_tiller.commission("Wren", EAST)) && sloop_tiller.craft, "a sloop with a mast and no deck above is commissioned")
	var/datum/craft_body/built/SB = sloop_tiller.craft.body
	var/turf/SO = SB.origin()
	var/obj/covers/repairedfloor/low_bridge = new(locate(52, 11, 3))
	naval_check(!SB.move_to(SO.x + 1, SO.y, EAST) && findtext(SB.last_refusal, "over her mast") && mast.x == 51, "a floor on the level above stops her mast, with the reason ([SB.last_refusal])")
	var/obj/covers/repairedfloor/beside = new(locate(53, 12, 3))
	qdel(low_bridge)
	naval_check(SB.move_to(SO.x + 1, SO.y, EAST) && mast.x == 52, "a floor over her plain deck lets her pass; only her mast needs the air clear ([SB.last_refusal])")
	qdel(beside)
	sloop_tiller.decommission()
	qdel(sloop_tiller)

	// ---- A steel deck weighs more ----
	for (var/x = 52, x <= 55, x++)
		var/obj/covers/steelplating/plate = new(locate(x, 45, 2))
		plate.updateturf()
	var/obj/structure/hull_tiller/cutter = new(locate(52, 45, 2))
	naval_check(isnull(cutter.commission("Iron", EAST)), "a steel-plated hull is commissioned")
	cutter.craft.fit_drives()
	naval_check(abs(cutter.craft.structure_weight - 2.7) < 0.01 && abs(cutter.craft.mass() - 6.7) < 0.01, "four steel tiles weigh 6.7 tiles of plank hull ([cutter.craft.mass()])")
	cutter.decommission()
	qdel(cutter)

	// ---- The cap on her decks, and the timing at it ----
	for (var/x = 40, x <= 49, x++)
		for (var/y = 20, y <= 39, y++)
			hull_lay(x, y)
	var/obj/structure/hull_tiller/big = new(locate(40, 20, 2))
	naval_check(isnull(big.commission("Leviathan", NORTH)), "a 200-tile hull is commissioned")
	for (var/x = 41, x <= 49, x += 3)
		for (var/y = 21, y <= 39, y += 3)
			new /obj/structure/roof_support(locate(x, y, 2))
	roofs = 0
	for (var/x = 40, x <= 49, x++)
		for (var/y = 20, y <= 39, y++)
			if (deck_roof(x, y))
				roofs++
	naval_check(roofs == 200, "her whole deck is roofed over ([roofs])")
	var/datum/craft_body/built/BB = big.craft.body
	var/turf/BO = BB.origin()
	naval_check(!BB.move_to(BO.x, BO.y + 1, NORTH) && findtext(BB.last_refusal, "more than [BUILT_HULL_MAX_DECK_TILES] in all"), "with 200 tiles of upper deck as well her decks are too large to sail ([BB.last_refusal])")
	for (var/x = 45, x <= 49, x++)
		for (var/y = 20, y <= 39, y++)
			for (var/obj/roof/R in locate(x, y, 2))
				qdel(R)
			for (var/obj/structure/loft/upper_deck/U in locate(x, y, 2))
				qdel(U)
	naval_check(BB.upper_tile_count() == 100, "taking down half her upper deck leaves 100 tiles ([BB.upper_tile_count()])")
	big.craft.fit_drives()
	naval_check(big.craft.mass() == 300 && big.craft.turn_time() == VESSEL_PATH_WARNING + 50, "200 tiles of hull and 100 of upper deck weigh 300, and twenty tiles long she takes ten seconds to come about ([big.craft.mass()], [big.craft.turn_time()])")
	for (var/i = 1, i <= 10, i++)
		var/obj/item/weapon/reagent_containers/glass/bucket/up_pail = new(locate(40 + (i % 5), 30, 2))
		up_pail.loft_item_put_up(1)
		var/mob/living/human/naval_probe/up_hand = new(locate(40 + (i % 5), 25, 2))
		up_hand.loft_floor = loft_at(get_turf(up_hand), 1)
		up_hand.loft_hide_from_below()
	var/worst = 0
	var/total = 0
	for (var/i = 1, i <= 4, i++)
		sleep(1)
		BO = BB.origin()
		// As the sailing loop does it: ask, then move.
		var/t = world.tick_usage
		var/ok = BB.can_move_to(BO.x, BO.y + 1, NORTH) && BB.move_to(BO.x, BO.y + 1, NORTH)
		var/ms = deck_ms(t)
		naval_check(ok, "step [i] at the cap of 300 deck tiles ([BB.last_refusal])")
		worst = max(worst, ms)
		total += ms
	world.log << "TIMING: a step of 200 tiles of hull with 100 of upper deck: worst [worst] ms, mean [total / 4] ms"
	naval_check(worst < 100, "a step at the cap stays well inside a tick ([worst] ms)")
	naval_check(BB.upper_tile_count() == 100, "after four steps her upper deck is whole")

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
