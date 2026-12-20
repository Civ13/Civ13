// Full-source probe: storey edge cases for people, vehicles and trains.
// Someone whose floor goes lands on the next floor down that holds, not on the
// ground under it; a cellar floor going leaves them on the ground with no fall;
// a person thrown along a storey stays on it where its floor runs and falls
// past its edge; a building's upper storey over the road counts as overhead
// for roof riders, a vehicle's own deck does not.

/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_edges_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_edges_probe/New()
	map = src
	persistence = TRUE

/turf/floor/plating/storey_edges_probe

/mob/living/human/storey_edges_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_edges_probe_checks = 0

/proc/storey_edges_probe_assert(ok, label)
	storey_edges_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_edges_probe_actor(tx, ty)
	var/mob/living/human/storey_edges_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	return H

/proc/storey_edges_probe_floor(turf/T, storey)
	var/obj/structure/loft/L = new(T)
	L.storey = storey
	L.hide_level = storey_hide_level(storey)
	return L

/proc/storey_edges_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/storey_edges_probe
	storey_edges_probe_assert(world.byond_version == 516 && world.byond_build == 1693, "pinned_native_engine")

	// A three-storey house: floors of storeys 1 and 2 over the ground.
	for (var/x in 8 to 12)
		storey_edges_probe_floor(locate(x, 10, 1), 1)
		storey_edges_probe_floor(locate(x, 10, 1), 2)
	var/turf/T = locate(10, 10, 1)
	storey_edges_probe_assert(storey_fall_landing(T, 2) == 1, "landing_is_the_floor_below")
	storey_edges_probe_assert(storey_fall_floor(T, 2) == loft_at(T, 1), "fall_floor_is_storey_one")
	storey_edges_probe_assert(isnull(storey_fall_floor(T, 1)), "storey_one_falls_to_the_ground")

	// The top floor goes: they land on storey 1, not on the ground under it.
	var/mob/living/human/storey_edges_probe/H = storey_edges_probe_actor(10, 10)
	storey_edges_probe_assert(H.loft_wake_on(2) && storey_of(H) == 2, "up_on_storey_two")
	qdel(loft_at(T, 2))
	H.loft_check()
	storey_edges_probe_assert(storey_of(H) == 1, "fell_to_storey_one")
	storey_edges_probe_assert(H.invisibility == loft_at(T, 1).hide_level && H.layer == LOFT_WALKER_LAYER, "drawn_on_storey_one")

	// That floor goes too: down to the ground.
	qdel(loft_at(T, 1))
	H.loft_check()
	storey_edges_probe_assert(storey_of(H) == 0 && !H.loft_floor, "fell_to_the_ground")
	storey_edges_probe_assert(!storey_from_hide_level(H.invisibility), "drawn_on_the_ground")

	// Someone already on the floor below is no reason to fall through it.
	var/turf/T2 = locate(11, 10, 1)
	var/mob/living/human/storey_edges_probe/below = storey_edges_probe_actor(11, 10)
	storey_edges_probe_assert(below.loft_wake_on(1), "someone_on_storey_one")
	var/mob/living/human/storey_edges_probe/faller = storey_edges_probe_actor(11, 10)
	storey_edges_probe_assert(faller.loft_wake_on(2), "faller_on_storey_two")
	qdel(loft_at(T2, 2))
	faller.loft_check()
	storey_edges_probe_assert(storey_of(faller) == 1, "lands_beside_whoever_is_below")

	// A cellar floor going leaves them on the ground, unhurt.
	var/turf/C = locate(4, 4, 1)
	storey_edges_probe_floor(C, -1)
	var/mob/living/human/storey_edges_probe/D = storey_edges_probe_actor(4, 4)
	storey_edges_probe_assert(D.loft_wake_on(-1) && storey_of(D) == -1, "down_in_the_cellar")
	var/brute = D.getBruteLoss()
	qdel(loft_at(C, -1))
	D.loft_check()
	storey_edges_probe_assert(storey_of(D) == 0, "cellar_gone_on_the_ground")
	storey_edges_probe_assert(D.getBruteLoss() == brute && !D.weakened, "cellar_gone_no_fall")

	// Thrown along storey 2: kept on it where its floor runs, falls past its edge.
	var/mob/living/human/storey_edges_probe/thrown = storey_edges_probe_actor(8, 10)
	storey_edges_probe_assert(thrown.loft_wake_on(2), "thrown_starts_on_storey_two")
	thrown.forceMove(locate(9, 10, 1))
	thrown.throw_land_storey(thrown.loc)
	storey_edges_probe_assert(storey_of(thrown) == 2 && get_turf(thrown.loft_floor) == thrown.loc, "thrown_kept_on_the_storey")
	thrown.loft_check()
	storey_edges_probe_assert(storey_of(thrown) == 2, "thrown_still_on_the_storey_next_tick")
	thrown.forceMove(locate(9, 11, 1))
	thrown.throw_land_storey(thrown.loc)
	storey_edges_probe_assert(storey_of(thrown) == 0 && !thrown.loft_floor, "thrown_past_the_edge_falls")

	// Thrown off storey 2 over a tile where storey 1 still runs: lands there.
	var/mob/living/human/storey_edges_probe/thrown2 = storey_edges_probe_actor(12, 10)
	storey_edges_probe_assert(thrown2.loft_wake_on(2), "thrown2_on_storey_two")
	var/turf/ledge = locate(12, 11, 1)
	storey_edges_probe_floor(ledge, 1)
	thrown2.forceMove(ledge)
	thrown2.throw_land_storey(ledge)
	storey_edges_probe_assert(storey_of(thrown2) == 1, "thrown_off_lands_on_storey_one")

	// Overhead for riders on top of a vehicle.
	var/mob/living/human/storey_edges_probe/rider = storey_edges_probe_actor(3, 10)
	storey_edges_probe_assert(isnull(vehicle_overhead_storey(locate(3, 10, 1), rider)), "open_road_nothing_overhead")
	var/obj/structure/loft/over = vehicle_overhead_storey(locate(9, 10, 1), rider)
	storey_edges_probe_assert(over && over.storey >= 1, "building_storey_overhead")
	var/turf/deck = locate(3, 12, 1)
	new /obj/structure/loft/upper_deck(deck)
	storey_edges_probe_assert(isnull(vehicle_overhead_storey(deck, rider)), "own_deck_not_overhead")
	storey_edges_probe_assert(isnull(vehicle_overhead_storey(locate(9, 10, 1), thrown2)), "someone_up_there_not_under_it")

	// A ground vehicle leaves people up on a building's storey alone.
	storey_edges_probe_assert(vehicle_ground_leaves(thrown2, get_turf(thrown2)), "vehicle_leaves_storey_people")
	storey_edges_probe_assert(!vehicle_ground_leaves(rider, get_turf(rider)), "vehicle_hits_ground_people")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_edges_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_edges_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
