// Holds for hulls already afloat (code/modules/naval/berth_refit_hold.dm): a
// hull refitted at a berth to a draught with a hold gets that hold laid under
// her deck from the tiller, floors first and then the hatches; a gangway on a
// hull with a deck above runs its gangplank over water; foundering carries
// her hold with her.
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 60
	maxz = 4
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
			for (var/z = 3, z <= 4, z++)
				var/turf/S = locate(x, y, z)
				S.ChangeTurf(/turf/sky/building)

/proc/hull_lay(x, y)
	var/turf/T = locate(x, y, 2)
	var/obj/covers/repairedfloor/ship/C = new(T)
	C.updateturf()
	return C

/proc/hold_floors_at(x, y)
	return hull_hold_cover(locate(x, y, 1))

/proc/naval_checks()
	naval_fixture()
	naval_research_done = TRUE
	for (var/x = 22, x <= 60, x++)
		for (var/y = 4, y <= 50, y++)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(/turf/floor/beach/water)

	// ---- A hull hauled out on a slipway gets a hold in a refit ----
	var/obj/structure/slipway/post = new(locate(3, 15, 2))
	post.dir = EAST
	for (var/x = 4, x <= 8, x++)
		for (var/y = 14, y <= 16, y++)
			hull_lay(x, y)
	var/obj/structure/hull_tiller/tiller = new(locate(4, 15, 2))
	naval_check(isnull(tiller.commission("Gull", EAST)) && tiller.craft && craft_berth(tiller.craft) == post, "the Gull is commissioned on the slipway")
	var/datum/craft_body/built/B = tiller.craft.body
	naval_check(B.lower_tile_count() == 0, "she has no hold yet")
	var/datum/ship_draught/D = ship_draught_survey(tiller)
	naval_check(istype(D), "her lines can be drawn ([D])")
	// World x,y lies at sheet (16 - y, x - 4) with her bow to the east.
	D.set_deck(-1, 1, 2, TRUE)
	D.set_deck(-1, 1, 3, TRUE)
	var/list/rung = D.decks["-1"]["1,2"]
	rung[1] = "X"
	tiller.refit_code = D.to_code()
	qdel(D)
	var/list/diff = tiller.mark_refit()
	naval_check(islist(diff) && !diff.len && tiller.refit_code && tiller.refit_hold_left == 3, "her deck matches but the refit keeps her hold to dig: two floors and a ladder ([islist(diff) ? diff.len : diff], [tiller.refit_hold_left])")
	var/mob/living/human/naval_probe/wright = new(locate(5, 16, 2))
	var/list/options = tiller.refit_options(wright)
	naval_check(("Dig out the hold" in options) && ("Check the refit" in options), "the tiller offers to dig out the hold")
	D = ship_draught_from_code(tiller.refit_code)
	var/list/work = tiller.refit_hold_work(D)
	naval_check(islist(work) && work.len == 3 && work[1][1] == "floor" && work[3][1] == "ladder", "floors come before the hatch down to them")
	var/list/ladder = work[3]
	naval_check(ladder[2] == locate(6, 15, 2), "the hatch goes where the draught has it, in her deck at 6,15")
	naval_check(findtext(tiller.refit_hold_refusal(ladder), "before the ladder"), "the hatch waits for the hold floor under it ([tiller.refit_hold_refusal(ladder)])")
	var/list/cost = refit_hold_cost(work[1])
	naval_check(cost["steel"] == 1 && refit_hold_cost(ladder)["wood"] == 4, "a hold floor costs 1 steel and a ladder 4 wood, as on the slipway")
	for (var/list/W in work)
		if (W[1] == "floor")
			naval_check(isnull(tiller.refit_hold_refusal(W)) && tiller.refit_hold_place(W), "a hold floor is laid under her deck at [W[2]:x],[W[2]:y]")
	naval_check(loft_at(locate(6, 15, 2), -1) && loft_at(locate(7, 15, 2), -1) && istype(locate(6, 15, 1), /turf/wall/rockwall), "her hold is the storey under her deck; the rock below is left alone")
	naval_check(B.lower_tile_count() == 2 && !loft_at(locate(8, 15, 2), -1), "she has her new hold of two tiles")
	naval_check(isnull(tiller.refit_hold_refusal(ladder)) && tiller.refit_hold_place(ladder), "the hatch is fitted once the floor is down")
	var/obj/structure/loft_stairs/below_deck/hatch/hold_hatch = locate() in locate(6, 15, 2)
	naval_check(hold_hatch && hold_hatch.storey == -1 && hold_hatch.top_turf() == hold_hatch.loc, "a deck hatch leads down into her hold")
	work = tiller.refit_hold_work(D)
	naval_check(islist(work) && !work.len, "nothing is left to fit")
	qdel(D)
	diff = tiller.mark_refit()
	naval_check(islist(diff) && !diff.len && !tiller.refit_code && !tiller.refit_hold_left, "she matches her draught and the refit is done")
	// A hold under a tile that is not hers is refused.
	var/list/bad = list("floor", locate(12, 15, 2), locate(12, 15, 2))
	naval_check(findtext(tiller.refit_hold_refusal(bad), "deck must be laid"), "no hold goes under a tile that is not her deck ([tiller.refit_hold_refusal(bad)])")
	var/obj/item/stack/material/steel/plate = new(locate(5, 16, 2))
	plate.amount = 5
	var/obj/structure/closet/crate/crate = new(locate(7, 15, 2))
	crate.storey_fitting_put(-1)
	naval_check((crate in B.aboard()) && storey_of(crate) == -1, "a crate in her new hold is aboard her, weighed with her load")
	qdel(plate)

	// ---- Boarding a hull with a deck above ----
	for (var/x = 30, x <= 34, x++)
		for (var/y = 10, y <= 12, y++)
			hull_lay(x, y)
	new /obj/structure/roof_support(locate(32, 11, 2))
	for (var/x = 30, x <= 34, x++)
		for (var/y = 10, y <= 12, y++)
			building_construct_roof(locate(x, y, 2), /obj/roof/wood, null)
	var/obj/structure/hull_tiller/osprey_tiller = new(locate(30, 11, 2))
	naval_check(isnull(osprey_tiller.commission("Osprey", EAST)) && osprey_tiller.craft, "the Osprey is commissioned with a deck above")
	// Her deck above is a storey of her own tiles: a gangway runs over water from her main deck.
	// A gangway on her main deck still wants water under the plank.
	var/obj/structure/railing/built/gunwale/gangway/low = new(locate(34, 10, 2))
	low.set_dir(EAST)
	var/obj/covers/repairedfloor/pier = new(locate(37, 10, 2))
	pier.updateturf()
	var/list/plan = hull_gangplank_plan(low)
	naval_check(islist(plan) && plan.len == 2 && plan[1] == locate(35, 10, 2), "a gangway on her main deck still runs over water to a pier")

	var/datum/craft/C = osprey_tiller.craft
	naval_check(isnull(hull_run_out_gangplank(low)) && low.planks.len == 2 && C.gangplank_refusal(), "the intact pier holds the source ship")
	qdel(pier)
	naval_check(!C.gangplank_refusal() && !C.turning_to && !low.planks.len, "removing the pier takes in its unsupported plank and releases the ship")

	// Register both planks on the main deck of the same hull. The valid one
	// comes first and must not hide an invalid later one.
	pier = new(locate(37, 10, 2))
	pier.updateturf()
	var/obj/structure/railing/built/gunwale/gangway/way = new(locate(34, 11, 2))
	way.set_dir(EAST)
	var/obj/covers/repairedfloor/second_pier = new(locate(37, 11, 2))
	second_pier.updateturf()
	naval_check(isnull(hull_run_out_gangplank(way)) && isnull(hull_run_out_gangplank(low)), "both main-deck gangways can extend to separate piers")
	var/obj/covers/repairedfloor/rope/boarding/gangplank/lower_first = low.planks[1]
	var/obj/covers/repairedfloor/rope/boarding/gangplank/lower_last = low.planks[2]
	qdel(pier)
	naval_check(C.gangplank_refusal() && C.turning_to && way.planks.len == 2, "the correctly supported plank still holds the ship")
	naval_check(!low.planks.len && QDELETED(lower_first) && QDELETED(lower_last) && !(low in hull_gangways_out), "the unsupported plank retracts during the same check")
	naval_check(hull_take_in_gangplank(way) && !C.gangplank_refusal() && !C.turning_to, "taking in the last valid gangplank releases the ship")

	naval_check(isnull(hull_run_out_gangplank(way)), "the main-deck gangway can extend again")
	var/obj/covers/repairedfloor/rope/boarding/gangplank/first_plank = way.planks[1]
	var/obj/covers/repairedfloor/rope/boarding/gangplank/last_plank = way.planks[2]
	way.forceMove(locate(34, 12, 2))
	naval_check(get_dist(way, first_plank) == 1 && !C.gangplank_refusal() && QDELETED(first_plank) && QDELETED(last_plank), "a sideways shift retracts the formerly adjacent gangplank")
	way.forceMove(locate(34, 11, 2))
	naval_check(isnull(hull_run_out_gangplank(way)), "the gangway can extend again after the shift")
	way.set_dir(NORTH)
	naval_check(!C.gangplank_refusal() && !way.planks.len && !C.turning_to, "turning the gate away also retracts both boards")

	// Use an independent, lifted quay for the open-air landing; the recent
	// hull port puts the Osprey's upper decking on the main map level.
	var/obj/structure/railing/built/gunwale/gangway/raised = new(locate(40, 15, 3))
	raised.set_dir(EAST)
	var/turf/landing = locate(43, 15, 3)
	var/obj/covers/repairedfloor/quay = new(landing)
	quay.updateturf()
	naval_check(isnull(hull_run_out_gangplank(raised)) && raised.planks.len == 2, "a raised quay takes two boards over open air")
	first_plank = raised.planks[1]
	last_plank = raised.planks[2]
	qdel(quay)
	naval_check(!hull_floor_in(landing) && building_open_turf(landing) && !QDELETED(first_plank) && !QDELETED(last_plank), "removing the raised quay leaves both boards lined up over open air")
	C.gangplank_refusal()
	naval_check(!raised.planks.len && QDELETED(first_plank) && QDELETED(last_plank) && !(raised in hull_gangways_out), "the next check retracts both boards when the raised landing is gone")
	quay = new(landing)
	quay.updateturf()
	naval_check(isnull(hull_run_out_gangplank(raised)) && raised.planks.len == 2, "restoring the quay allows a new open-air gangplank")
	naval_check(hull_take_in_gangplank(raised), "the raised plank can be stowed normally")

	// Losing the only board has to let the hull answer movement again.
	var/obj/covers/repairedfloor/close_pier = new(locate(36, 11, 2))
	close_pier.updateturf()
	way.set_dir(EAST)
	naval_check(isnull(hull_run_out_gangplank(way)) && way.planks.len == 1 && C.turning_to, "a single board spanning the gap to a close pier holds the ship")
	var/obj/covers/repairedfloor/rope/boarding/gangplank/only_board = way.planks[1]
	qdel(only_board)
	naval_check(!way.planks.len && !(way in hull_gangways_out) && !C.gangplank_refusal() && C.order_turn(C.body.heading()), "destroying the only gangplank board releases the ship")
	qdel(close_pier)

	// Retracting the gangplank must leave an active docking manoeuvre held.
	var/obj/structure/berth/quay/landing_quay = new(locate(20, 11, 2))
	var/obj/covers/repairedfloor/docking_pier = new(locate(36, 11, 2))
	docking_pier.updateturf()
	var/ordered_dock = C.order_dock(landing_quay)
	naval_check(ordered_dock && C.docking && C.turning_to, "the ship has an active docking hold")
	naval_check(isnull(hull_run_out_gangplank(way)) && way.planks.len == 1, "a one-board gangplank is out while the berth is reserved")
	var/obj/covers/repairedfloor/rope/boarding/gangplank/docking_board = way.planks[1]
	qdel(docking_board)
	naval_check(!way.planks.len && C.docking && C.turning_to && !C.order_turn(C.body.heading()), "losing the board preserves the docking hold")

	naval_check(isnull(hull_run_out_gangplank(way)) && way.planks.len == 1, "the gangplank can extend again beside the same pier")
	qdel(docking_pier)
	naval_check(!C.gangplank_refusal() && !way.planks.len && C.docking && C.turning_to && !C.order_turn(C.body.heading()), "losing the landing preserves the docking hold")
	naval_check(C.finish_dock() && C.berth == landing_quay && !C.docking && !C.turning_to, "arrival releases the docking hold")

// Foundering a level down takes her hold, a storey of her own tiles, with her.
/proc/hold_depth_checks()
	for (var/x = 48 to 53)
		for (var/y = 43 to 47)
			var/turf/bottom = locate(x, y, 1)
			bottom.ChangeTurf(/turf/floor/beach/water/deep/saltwater/underwater/sea_layer)
			var/turf/floor/beach/water/deep/saltwater/underwater/sea_layer/middle = locate(x, y, 2)
			middle.ChangeTurf(/turf/floor/beach/water/deep/saltwater/underwater/sea_layer)
			middle.depth_zone = SEA_ZONE_OPEN
			var/turf/surface = locate(x, y, 3)
			surface.ChangeTurf(/turf/floor/beach/water/deep/saltwater)
			var/obj/covers/repairedfloor/ship/deck = new(surface)
			deck.updateturf()

	var/obj/structure/hull_tiller/T = new(locate(48, 43, 3))
	naval_check(isnull(T.commission("Sounder Hold", EAST)) && T.craft, "depth fixture has a commissioned hull")
	if (!T.craft)
		return
	var/obj/structure/loft/below_deck/hold/hold_floor = below_deck_hold_lay(locate(50, 44, 3))
	var/datum/craft_body/built/body = T.craft.body
	var/obj/structure/closet/crate/chest = new(locate(50, 44, 3))
	chest.storey_fitting_put(-1)
	var/obj/item/stack/material/wood/manifest = new(chest)
	var/mob/living/human/naval_probe/inside = new(locate(50, 44, 3))
	inside.loft_floor = hold_floor
	inside.loft_hide_from_below()
	naval_check(hold_floor && body.lower_tile_count() == 1, "she has a hold of one tile")
	naval_check(body.shift_foundering_level(2, FALSE) && body.z == 2 && T.z == 2 && hold_floor.z == 2 && chest.z == 2 && storey_of(chest) == -1 && inside.z == 2 && storey_of(inside) == -1 && manifest.loc == chest, "main deck, hold, occupants and nested cargo descend as one")
	naval_check(body.shift_foundering_level(3, TRUE) && body.z == 3 && T.z == 3 && hold_floor.z == 3 && chest.z == 3 && storey_of(chest) == -1 && inside.z == 3 && manifest.loc == chest, "refloat brings her back with her hold and its crew and cargo")

/proc/naval_run()
	try
		naval_checks()
		hold_depth_checks()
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
