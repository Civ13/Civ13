// Native probe for lifts between storeys
// (code/modules/multiz/lifts.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/lifts/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 8
	maxz = 3
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/lf_probe/New()
	return
/mob/living/human/lf_fixture
	m_intent = "stealth"
	var/mood_gain = 0
/mob/living/human/lf_fixture/New()
	return
/mob/living/human/lf_fixture/adaptStat(stat, amount)
	return
/mob/living/human/lf_fixture/update_body(update_icons = 1, forced = FALSE)
	return
/mob/living/human/lf_fixture/update_icons()
	return
/mob/living/human/lf_fixture/regenerate_icons()
	return
/mob/living/human/lf_fixture/adjust_mood(amount, reason)
	mood_gain += amount
/mob/living/human/lf_fixture/adjustBruteLoss(amount)
	return

/obj/structure/lf_refuse_storey
	anchored = FALSE

/obj/structure/lf_refuse_storey/storey_fitting_put(storey)
	if (storey != -1)
		return ..()

/obj/structure/lift_platform/iron/lf_probe
	var/requests = 0

/obj/structure/lift_platform/iron/lf_probe/attack_hand(mob/user)
	requests++

var/lf_failures = 0
var/lf_runtime_error = FALSE
/proc/lf_check(condition, label)
	if (!condition)
		lf_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	lf_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/lf_probe
		lf_checks()
		lf_check_dug_shaft()
		lf_check_native_freight()
		lf_check_shared_freight()
	catch(var/exception/e)
		lf_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = lf_failures, "runtime_error" = lf_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/lf_checks()
	new /turf/sky/building(locate(5, 5, 2))
	new /turf/sky/building(locate(5, 5, 3))
	var/turf/bottom = locate(5, 5, 1)
	var/obj/structure/lift_platform/P = new(bottom)
	var/list/levels = P.shaft_levels()
	lf_check(levels.len == 3 && levels[1] == 1 && levels[3] == 3, "the shaft reaches three stops ([json_encode(levels)])")
	lf_check(P.drive_kind(P.best_drive()) == 0 && P.travel_time(P.best_drive(), 2) == 120, "with no drive it is wound by hand, a minute a storey")

	var/obj/item/stack/rods/R = new(bottom)
	lf_check(P.arrive(3) && P.z == 3 && R.z == 3, "it rides to the top with what stands on it")
	lf_check(castle_trapdoor_holds(locate(5, 5, 3), R), "the platform is floor in the open air")
	levels = P.shaft_levels()
	lf_check(levels.len == 3 && levels[1] == 1, "from the top it still sees the whole shaft ([json_encode(levels)])")

	var/obj/structure/lift_call/C = new(locate(4, 5, 2))
	lf_check(C.find_platform() == P, "a bell beside the shaft finds the platform above")

	var/obj/structure/lift_drive/steam/E = new(locate(6, 5, 1))
	E.fuel = 10
	lf_check(P.drive_kind(P.best_drive()) == 2, "a fuelled steam engine beside the shaft drives it")
	lf_check(P.travel_time(P.best_drive(), 2) == 42, "steam winds two storeys in about four seconds ([P.travel_time(P.best_drive(), 2)])")
	lf_check(E.spend(2) && E.fuel == 8, "each storey burns fuel")
	E.fuel = 0
	lf_check(P.drive_kind(P.best_drive()) == 0, "a cold engine leaves it to the hand winch")

	lf_check(P.arrive(1) && P.z == 1, "it comes back down")
	lf_check_transactions(P, bottom)
	lf_check_reachable_call()

	var/obj/structure/anvil/A = new(bottom)
	A.anchored = TRUE
	lf_check(!P.load_refusal(), "anchored equipment is not part of the initial load")
	A.anchored = FALSE
	lf_check(P.load_refusal(), "a wooden lift won't take a loose anvil")
	var/mob/living/human/lf_fixture/operator = new(bottom)
	lf_check(!P.finish_travel(operator, 2, P.shaft_levels()) && P.loc == bottom && A.loc == bottom, "completion rechecks new load before moving")
	var/obj/structure/lift_platform/iron/I = new(locate(8, 5, 1))
	A.loc = I.loc
	lf_check(!I.load_refusal(), "an iron lift car takes it")

	new /obj/covers/repairedfloor(locate(5, 5, 2))
	levels = P.shaft_levels()
	lf_check(levels.len == 1, "a floor laid over the shaft blocks it ([json_encode(levels)])")


// Stay with a fixed seat, but travel with a portable seat in either direction.
/proc/lf_check_transactions(obj/structure/lift_platform/P, turf/bottom)
	var/mob/living/human/lf_fixture/fixed_rider = new(bottom)
	var/mob/living/human/lf_fixture/portable_rider = new(bottom)
	var/obj/structure/bed/chair/fixed_seat = new(bottom)
	var/obj/structure/bed/chair/portable_seat = new(bottom)
	fixed_seat.anchored = TRUE
	portable_seat.anchored = FALSE
	lf_check(fixed_seat.buckle_mob(fixed_rider) && portable_seat.buckle_mob(portable_rider), "fixtures buckle both riders to their chairs")
	var/list/carried = P.riders()
	lf_check(!(fixed_rider in carried) && !(fixed_seat in carried) && (portable_rider in carried) && (portable_seat in carried), "load includes only the portable seat and its rider")
	lf_check(P.arrive(2) && fixed_rider.loc == bottom && fixed_rider.buckled == fixed_seat && fixed_seat.loc == bottom, "fixed seat and rider stay together at the starting stop")
	lf_check(portable_rider.loc == P.loc && portable_rider.buckled == portable_seat && portable_seat.loc == P.loc, "portable seat and rider arrive together")
	lf_check(P.arrive(1) && portable_rider.loc == bottom && portable_seat.loc == bottom, "portable seat and rider return together")
	qdel(fixed_seat)
	qdel(portable_seat)
	qdel(fixed_rider)
	qdel(portable_rider)

// The middle floor stops the lower lift but is the upper lift's bottom stop.
/proc/lf_check_reachable_call()
	new /turf/sky/building(locate(3, 2, 3))
	var/obj/structure/lift_platform/lower = new(locate(3, 2, 1))
	var/obj/structure/lift_platform/upper = new(locate(3, 2, 3))
	var/obj/structure/lift_call/button/call_button = new(locate(2, 2, 2))
	lf_check(!(2 in lower.shaft_levels()) && (2 in upper.shaft_levels()), "the two lifts belong to different shafts")
	lf_check(call_button.find_platform() == upper, "the call finds a platform that reaches this floor")
	qdel(upper)
	lf_check(!call_button.find_platform(), "an unreachable platform is not called")


// A player-dug opening is an object on ordinary dirt, not an open-air turf.
/// Checks a lift ride in a dug shaft in both directions and with obstructions.
/proc/lf_check_dug_shaft()
	map.underground_compiled_z = 3
	underground_levels_refresh()
	var/turf/mouth = locate(7, 6, 1)
	var/turf/bottom = locate(7, 6, 3)
	lf_check(multiz_level_below(mouth.z) == bottom.z && !building_open_turf(mouth), "the dug shaft uses physical cave order and ordinary dirt")
	var/obj/structure/multiz/ladder/ww2/tunneltop/pit/hole = new(mouth)
	var/obj/structure/lift_platform/iron/lf_probe/lift = new(mouth)
	var/mob/living/human/lf_fixture/rider = new(mouth)
	var/obj/item/stack/rods/load = new(mouth)
	var/obj/structure/anvil/heavy = new(mouth)
	heavy.anchored = FALSE
	lf_check(!!hole && !hole.leaf_covered, "the player-dug opening is uncovered")
	var/list/levels = lift.shaft_levels()
	lf_check(levels.len == 2 && levels[1] == bottom.z && levels[2] == mouth.z, "the platform discovers the cave stop below the dug hole")
	var/obj/structure/loft/overhead = new(mouth)
	var/mob/living/human/lf_fixture/bystander = new(mouth)
	bystander.loft_floor = overhead
	var/obj/item/stack/rods/loft_cargo = new(mouth)
	loft_cargo.loft_item_put_up(overhead.storey)
	var/list/initial_riders = lift.riders()
	lf_check(!(bystander in initial_riders) && !(loft_cargo in initial_riders), "a physical lift does not count people or cargo on the loft above it")
	lf_check(lift.finish_travel(rider, bottom.z, levels) && lift.loc == bottom && rider.loc == bottom && load.loc == bottom && heavy.loc == bottom, "the iron lift takes its rider and heavy cargo down the dug shaft")
	lf_check(bystander.loc == mouth && bystander.loft_floor == overhead && loft_cargo.loc == mouth, "the lift leaves the loft bystander and cargo in place")
	lift.persistence_set_loc(bottom)
	rider.persistence_set_loc(bottom)
	load.persistence_set_loc(bottom)
	heavy.persistence_set_loc(bottom)
	levels = lift.shaft_levels()
	lf_check(lift.finish_travel(rider, mouth.z, levels) && lift.loc == mouth && rider.loc == mouth && load.loc == mouth && heavy.loc == mouth, "the iron lift takes its rider and heavy cargo back up the dug shaft")
	lf_check(lift.arrive(bottom.z, list(rider, load, heavy, bystander, loft_cargo)) && rider.loc == bottom && bystander.loc == mouth && loft_cargo.loc == mouth, "a supplied load list cannot move people or cargo from the loft")
	qdel(loft_cargo)
	qdel(bystander)
	qdel(overhead)
	qdel(heavy)

	lift.persistence_set_loc(mouth)
	rider.persistence_set_loc(locate(6, 6, 1))
	rider.forceMove(mouth)
	lf_check(rider.loc == mouth, "boarding the lift covering a pit does not drop the rider")
	hole.attack_hand(rider)
	lf_check(lift.requests == 1, "clicking the hole while aboard opens the lift control")
	lift.persistence_set_loc(bottom)
	rider.persistence_set_loc(locate(6, 6, 1))
	rider.forceMove(mouth)
	lf_check(rider.loc == bottom, "the hole still drops a rider when the platform is away")
	rider.persistence_set_loc(bottom)
	var/obj/structure/simple_door/key_door/anyone/trapdoor/hatch = new(mouth)
	hatch.state = 0
	lf_check(!(mouth.z in lift.shaft_levels()), "a shut trapdoor blocks the shaft")
	hatch.state = 1
	lf_check(mouth.z in lift.shaft_levels(), "opening the trapdoor restores the shaft")
	var/list/open_stops = lift.shaft_levels()
	hatch.state = 0
	lf_check(!lift.finish_travel(rider, mouth.z, open_stops) && lift.loc == bottom, "a hatch shut before arrival stops the lift")
	qdel(hatch)

	hole.leaf_covered = TRUE
	lf_check(!(mouth.z in lift.shaft_levels()), "a leaf-covered hole is not a clear shaft")
	hole.leaf_covered = FALSE
	var/obj/structure/anvil/obstruction = new(mouth)
	obstruction.density = TRUE
	lf_check(!(mouth.z in lift.shaft_levels()), "dense furniture still blocks the shaft")
	qdel(obstruction)
	var/obj/covers/repairedfloor/covering = new(mouth)
	lf_check(!(mouth.z in lift.shaft_levels()), "a floor placed over a dug hole blocks the shaft")
	qdel(covering)
	qdel(hole)
	lf_check(!(mouth.z in lift.shaft_levels()), "solid dirt remains blocked once the hole is filled")

	var/turf/air = locate(7, 6, 2)
	new /turf/sky/building(air)
	air = locate(7, 6, 2)
	lift.persistence_set_loc(mouth)
	var/obj/structure/simple_door/key_door/anyone/trapdoor/sky_hatch = new(air)
	lf_check(!(air.z in lift.shaft_levels()), "a closed trapdoor still blocks an ordinary open-air shaft")
	sky_hatch.state = 1
	lf_check(air.z in lift.shaft_levels(), "an open trapdoor clears an ordinary open-air shaft")

/obj/structure/trains/storage/miningcart/lf_refuses
	var/turf/refuses_target

/obj/structure/trains/storage/miningcart/lf_refuses/persistence_set_loc(atom/destination)
	if (refuses_target && destination == refuses_target)
		return FALSE
	return ..()

// Actual pushing, ordinary travel completion and legacy rail lookups.
/proc/lf_check_native_freight()
	var/turf/ship = locate(3, 6, 1)
	var/turf/above = locate(3, 6, 2)
	new /turf/sky/building(above)
	above = locate(3, 6, 2)
	var/turf/start = locate(2, 6, 1)
	var/turf/landing = locate(4, 6, 2)
	track_make_rail(start, EAST, FALSE)
	track_make_rail(landing, EAST, FALSE)
	var/obj/structure/lift_platform/iron/P = new(ship)
	var/obj/structure/trains/storage/miningcart/lf_refuses/C = new(start)
	C.set_dir(EAST)
	var/obj/item/stack/ore/iron/load = new(C.storage, 6)
	var/mob/living/human/lf_fixture/H = new(locate(1, 6, 1))
	H.dir = EAST
	P.moving = TRUE
	lf_check(!C.Bumped(H) && C.loc == start, "a moving deck cannot accept a cart")
	P.moving = FALSE
	lf_check(C.Bumped(H) && C.loc == ship && !rail_at(ship), "hand push rolls cart onto native deck without fake network rail")
	H.persistence_set_loc(start)
	lf_check(P.freight_operator(H), "operator may wind loaded freight from the landing")
	var/obj/structure/trains/wagon = new(above)
	lf_check(!P.finish_travel(H, 2, P.shaft_levels()) && P.loc == ship && C.loc == ship, "occupied physical landing blocks lift and load before any movement")
	qdel(wagon)
	var/obj/item/stack/rods/loose_freight = new(ship)
	C.refuses_target = above
	lf_check(!P.finish_travel(H, 2, P.shaft_levels()) && P.loc == ship && C.loc == ship && loose_freight.loc == ship, "injected cart movement refusal leaves every part of the load at departure")
	C.refuses_target = null
	lf_check(P.finish_travel(H, 2, P.shaft_levels()) && C.loc == above && load.loc == C.storage && load.amount == 6, "physical freight ride preserves cart and ore count")
	H.persistence_set_loc(locate(3, 7, 2))
	lf_check(C.freight_lift_push(H, EAST, TRUE) && C.loc == landing && load.loc == C.storage, "cart rolls back onto unchanged landing track")
	lf_check(!(C in P.riders()) && !rail_at(above), "empty lift carries no stale cart or fixed rails")

/proc/lf_check_shared_freight()
	var/turf/shaft = locate(9, 4, 1)
	var/turf/west = locate(8, 4, 1)
	var/turf/east = locate(10, 4, 1)
	var/turf/side = locate(9, 5, 1)
	storey_cellar_lay(shaft, -1)
	storey_cellar_lay(east, -1)
	storey_cellar_lay(side, -1)
	var/obj/structure/rails/ground_rail = track_make_rail(east, NORTH, FALSE)
	var/obj/structure/rail_bed/B = track_place_bed(east, EAST, -1)
	B.place_rails()
	var/obj/structure/rails/lower_rail = B.spike()
	lf_check(lower_rail.storey_fitting == -1 && rail_at(east) == ground_rail && rail_at(east, -1) == lower_rail, "finished freight rails remain separate from rails upstairs")
	track_make_rail(west, EAST, FALSE)
	var/obj/structure/lift_platform/iron/P = new(shaft)
	var/obj/structure/trains/storage/miningcart/C = new(west)
	C.set_dir(EAST)
	var/obj/item/stack/ore/iron/load = new(C.storage, 6)
	var/obj/item/stack/rods/loose = new(shaft, 2)
	var/mob/living/human/lf_fixture/H = new(locate(7, 4, 1))
	H.dir = EAST
	lf_check(C.Bumped(H), "cart hand-push enters the shared shaft car from ground rail")
	lf_check(!P.freight_storey_arrive(-1) && C.storey_fitting == 0, "overlapping excavated floor without a shaft guide does not admit freight")
	H.persistence_set_loc(west)
	H.hand = FALSE
	H.may_do_after = TRUE
	var/obj/item/stack/rail_lengths/guide = new(H, 2)
	H.r_hand = guide
	P.attackby(guide, H)
	lf_check(guide.amount == 1 && P.freight_shaft_link(-1, 0), "installer uses exactly one held iron rail pair to fit a shaft guide")
	P.attackby(guide, H)
	lf_check(guide.amount == 1, "fitting the same shaft guide again does not consume rails")
	H.r_hand = null
	lf_check(P.freight_operator(H) && (-1 in P.freight_stops()) && !P.freight_stops().Find(-2), "real shaft guide exposes only the excavated shared stop")
	var/obj/structure/trains/storage/miningcart/blocker = new(shaft)
	blocker.storey_fitting_put(-1)
	lf_check(!P.freight_storey_arrive(-1) && C.loc == shaft && !C.storey_fitting && !P.storey_fitting, "same XY on occupied receiving floor is refused before any storey changes")
	qdel(blocker)
	var/obj/structure/lf_refuse_storey/refusing = new(shaft)
	lf_check(!P.freight_storey_arrive(-1) && !P.storey_fitting && !C.storey_fitting && !storey_of(loose) && load.loc == C.storage, "a refused shared-floor fitting restores the lift, cart and loose load to their original floors")
	qdel(refusing)
	C.connected = new /obj/structure/trains(west)
	lf_check(!P.freight_storey_arrive(-1) && !C.storey_fitting, "coupled cart cannot operate the shared lift")
	qdel(C.connected)
	C.connected = null
	H.may_do_after = TRUE
	lf_check(P.freight_storey_travel(H, -1) && P.storey_fitting == -1 && C.storey_fitting == -1 && C.z == 1 && load.loc == C.storage && load.amount == 6, "shared freight ride changes storey without changing z or unloading")
	lf_check(loose.loc == shaft && storey_of(loose) == -1 && loose.amount == 2, "loose deck cargo travels in addition to the cart's nested cargo")
	// Write the lowered car, cart, and loose cargo with the ordinary native save
	// serializer. Destroy the originals before loading, so stale pointers cannot pass.
	var/savefile/F = new("freight-ended-run.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/car_ref = map_storage.BuildVarDirectory(F, P, 1)
	var/cart_ref = map_storage.BuildVarDirectory(F, C, 1)
	var/loose_ref = map_storage.BuildVarDirectory(F, loose, 1)
	map_storage.clear_bookkeeping()
	qdel(P)
	qdel(C)
	qdel(loose)
	P = map_storage.Load_Entry(F, car_ref, null, shaft)
	C = map_storage.Load_Entry(F, cart_ref, null, shaft)
	loose = map_storage.Load_Entry(F, loose_ref, null, shaft)
	P?.after_load()
	P?.persistence_restore_finished()
	C?.after_load()
	C?.persistence_restore_finished()
	loose?.after_load()
	loose?.persistence_restore_finished()
	load = locate(/obj/item/stack/ore/iron) in C?.storage
	lf_check(P && C && P.storey_fitting == -1 && C.storey_fitting == -1 && C.dir == EAST && C.storage.loc == C && load && load.amount == 6 && !P.moving, "cold save entries restore stopped lift, same cart floor and facing, and nested cargo")
	lf_check(loose && loose.loc == shaft && storey_of(loose) == -1 && loose.amount == 2, "cold save entries restore the loose cargo on the lowered deck")
	if (!P || !C || !load || !loose)
		return
	lf_check(!C.freight_lift_push(H, EAST, TRUE), "upstairs operator cannot roll a cart downstairs")
	H.persistence_set_loc(side)
	H.loft_wake_on(-1)
	lower_rail.storey_fitting_put(1)
	lf_check(!C.freight_lift_push(H, EAST, TRUE) && C.loc == shaft && C.storey_fitting == -1 && load.loc == C.storage, "wrong-floor exit rails at the same XY cannot unload a cart")
	lower_rail.storey_fitting_put(-1)
	lf_check(C.freight_lift_push(H, EAST, TRUE) && C.loc == east && storey_of(C) == -1 && load.loc == C.storage, "cart rolls off onto an existing underground rail")
	lf_check(rail_at(east, -1) == lower_rail && rail_at(east) == ground_rail, "unloading leaves both rail networks in place")
	var/obj/structure/trains/ordinary = new(west)
	lf_check(!ordinary.rail_hit(east, EAST, 0.1) && C.loc == east, "an ordinary train above does not hit a mine cart below")
	var/mob/living/human/lf_fixture/deep_worker = new(locate(8, 4, 1))
	storey_cellar_lay(deep_worker.loc, -1)
	track_make_rail(deep_worker.loc, EAST, FALSE, -1)
	deep_worker.loft_wake_on(-1)
	var/obj/structure/trains/storage/miningcart/return_cart = new(shaft)
	return_cart.storey_fitting_put(-1)
	return_cart.set_dir(EAST)
	qdel(C)
	deep_worker.loft_step(EAST, 1)
	lf_check(return_cart.loc == east && storey_of(return_cart) == -1, "actual cellar walk bumps the cart off the freight deck along landing rails")
