// Full-source probe: the head of a deep shaft sunk in the rock storeys
// (mine_heads.dm, docs/rock-storeys.md "Deep shaft"). Where a deep shaft may be
// dug (storey -25 and deeper), the head as a fitting of its storey, what the
// first descent asks the coordinator for, and the way back: a miner coming up
// from the mine, or turned back on the way down, comes out on the same storey.
// The mine world itself is the same trip as a deep shaft dug on a cave level
// (tests/mine_trip covers the trip between two worlds).
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 2
	fps = 20
	turf = /turf/floor/plating/storey_mine_shaft_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_mine_shaft_probe
	ID = "NOMADS_PROBE"

/obj/map_metadata/storey_mine_shaft_probe/New()
	map = src

/turf/floor/plating/storey_mine_shaft_probe
	is_diggable = TRUE

/mob/living/human/storey_mine_shaft_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_mine_shaft_probe_checks = 0

// A head on a fourth cave level, which this probe's world has no levels for.
/obj/structure/region_gate/mine_head/storey_mine_shaft_probe_cave/head_depth()
	return 4

/proc/storey_mine_shaft_probe_assert(ok, label)
	storey_mine_shaft_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_mine_shaft_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_mine_shaft_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_mine_shaft_probe_run()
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
	map = new /obj/map_metadata/storey_mine_shaft_probe
	map.rock_caverns = FALSE
	storey_mine_shaft_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")

	// Mines off: nothing is offered.
	var/turf/shaft_at = locate(10, 10, 1)
	var/obj/structure/loft/cellar/rock/deep_floor = rock_storey_open(shaft_at, -25)
	rock_storey_open(locate(11, 10, 1), -25)
	rock_storey_open(locate(12, 10, 1), -25)
	var/mob/living/human/storey_mine_shaft_probe/miner = storey_mine_shaft_probe_actor(10, 10, "Dagny")
	miner.loft_board(deep_floor)
	storey_mine_shaft_probe_assert(storey_of(miner) == -25 && miner.loft_floor == deep_floor, "miner_on_storey_minus_25")
	storey_mine_shaft_probe_assert(!mines_enabled() && !mine_head_offer_here(miner), "no_offer_while_mines_are_off")

	// A land of a region group with mines on.
	shard_group.enabled = TRUE
	shard_group.kind = "LAND"
	shard_group.region = "probe"
	shard_group.mines = TRUE
	transfer_bridge.port = 1
	transfer_bridge.token = "probeprobeprobeprobeprobeprobeprobe"
	storey_mine_shaft_probe_assert(mines_enabled(), "mines_on")
	// The coordinator is not asked here: its list of mines is already read.
	mine_heads_known = list("mines" = list())
	mine_heads_read_at = world.time

	// Where a deep shaft may be dug: depth band 4 of the rock, under the land itself.
	storey_mine_shaft_probe_assert(mine_head_flavor_at(shaft_at, 0) == "pit", "pit_on_the_ground")
	storey_mine_shaft_probe_assert(isnull(mine_head_flavor_at(shaft_at, -1)) && isnull(mine_head_flavor_at(shaft_at, -2)), "no_mine_head_from_a_cellar")
	storey_mine_shaft_probe_assert(isnull(mine_head_flavor_at(shaft_at, -3)) && isnull(mine_head_flavor_at(shaft_at, -24)), "no_deep_shaft_above_band_four")
	storey_mine_shaft_probe_assert(mine_head_flavor_at(shaft_at, -25) == "deep" && mine_head_flavor_at(shaft_at, -33) == "deep", "deep_shaft_from_band_four")
	storey_mine_shaft_probe_assert(mine_head_offer_here(miner), "offered_to_the_miner_at_minus_25")
	var/obj/structure/loft/cellar/rock/shallow_floor = rock_storey_open(locate(20, 20, 1), -24)
	var/mob/living/human/storey_mine_shaft_probe/shallow = storey_mine_shaft_probe_actor(20, 20, "Ulf")
	shallow.loft_board(shallow_floor)
	storey_mine_shaft_probe_assert(storey_of(shallow) == -24 && !mine_head_offer_here(shallow), "not_offered_at_minus_24")

	// The site: a gallery floor, clear on that storey.
	storey_mine_shaft_probe_assert(findtext(mine_head_site_problem(locate(15, 15, 1), "deep", -25), "floor of a gallery"), "undug_rock_refused")
	storey_mine_shaft_probe_assert(isnull(mine_head_site_problem(shaft_at, "deep", -25)), "gallery_floor_accepted")
	var/obj/structure/table/table = new(locate(11, 10, 1))
	table.storey_fitting_put(-25)
	storey_mine_shaft_probe_assert(findtext(mine_head_site_problem(locate(11, 10, 1), "deep", -25), "in the way"), "fitting_on_the_storey_in_the_way")
	qdel(table)

	// A deep head on a fourth cave level is at the same depth, whatever its level.
	rock_storey_open(locate(26, 10, 1), -25)
	var/obj/structure/region_gate/mine_head/storey_mine_shaft_probe_cave/cave_head = new(locate(25, 10, 2))
	cave_head.set_flavor("deep")
	storey_mine_shaft_probe_assert(findtext(mine_head_site_problem(locate(26, 10, 1), "deep", -25), "too close") && isnull(mine_head_site_problem(locate(26, 10, 1), "pit", 0)), "deep_heads_keep_apart_across_levels")
	qdel(cave_head)

	// Sinking it: a fitting of storey -25.
	var/obj/structure/region_gate/mine_head/head = mine_head_sink(shaft_at, "deep", -25)
	storey_mine_shaft_probe_assert(head.flavor == "deep" && head.name == "deep shaft head" && head.storey_fitting == -25, "head_is_a_fitting_of_its_storey")
	storey_mine_shaft_probe_assert(head.invisibility == deep_floor.hide_level && storey_of(head) == -25 && head.head_depth() == 4, "head_drawn_on_its_storey_at_depth_four")
	storey_mine_shaft_probe_assert(!storey_out_of_reach(miner, head) && storey_out_of_reach(shallow, head), "only_its_storey_reaches_it")
	storey_mine_shaft_probe_assert("storey_fitting" in head.get_saved_vars(), "storey_kept_in_a_save")
	head.invisibility = 0
	head.after_load()
	storey_mine_shaft_probe_assert(head.invisibility == deep_floor.hide_level, "storey_look_back_after_a_load")

	// Spacing goes by depth: another deep head close by refuses, a pit over it does not.
	storey_mine_shaft_probe_assert(findtext(mine_head_site_problem(locate(12, 10, 1), "deep", -25), "too close"), "deep_heads_keep_apart")
	storey_mine_shaft_probe_assert(isnull(mine_head_site_problem(locate(12, 10, 1), "pit", 0)), "pit_over_the_gallery_allowed")

	// The first descent asks for a deep shaft of depths 5 to 8, headed at depth 4.
	var/list/dig = head.dig_request(miner, shaft_at)
	var/list/at = dig["head"]
	storey_mine_shaft_probe_assert(dig["flavor"] == "deep" && dig["top_depth"] == 5 && at["depth"] == 4 && at["x"] == 10 && at["y"] == 10 && at["storey"] == -25 && length(at) == 4 && dig["origin_map"] == "NOMADS_PROBE", "dig_request_depth_four [json_encode(dig)]")
	head.mine_id = "mine-7"
	var/list/extra = head.travel_extra(miner)
	storey_mine_shaft_probe_assert(json_encode(extra) == json_encode(list("mine" = list("mine-7", "down"))), "trip_down_carries_the_mine")

	// Coming up after the miner went down (the trip took them off the land).
	miner.loft_leave(null, "moved")
	miner.forceMove(locate(5, 5, 1))
	var/list/up = list("mine" = list("mine-7", "up"))
	var/list/spot = mine_trip_arrival(up, TRUE)
	storey_mine_shaft_probe_assert(spot && spot[1] == shaft_at && spot[2] == -25 && mine_trip_arrival_turf(up, TRUE) == shaft_at, "arrives_at_the_head_on_minus_25")
	var/turf/back_at = spot[1]
	var/mob/living/human/storey_mine_shaft_probe/back = storey_mine_shaft_probe_actor(back_at.x, back_at.y, "Dagny again")
	mine_trip_arrived(back, up, TRUE)
	storey_mine_shaft_probe_assert(storey_of(back) == -25 && istype(back.loft_floor, /obj/structure/loft/cellar/rock) && get_turf(back) == shaft_at, "came_back_to_the_same_storey")
	// A second traveller in the same party comes out beside the first.
	spot = mine_trip_arrival(up, TRUE)
	var/turf/second_at = spot[1]
	storey_mine_shaft_probe_assert(spot[2] == -25 && second_at != shaft_at && get_dist(second_at, shaft_at) <= 2 && loft_at(second_at, -25), "second_traveller_beside_the_first")
	var/mob/living/human/storey_mine_shaft_probe/second = storey_mine_shaft_probe_actor(second_at.x, second_at.y, "Ivar")
	mine_trip_arrived(second, up, TRUE)
	storey_mine_shaft_probe_assert(storey_of(second) == -25, "second_traveller_on_the_storey")
	// Up a drift dug from that mine, out at the parent's head.
	spot = mine_trip_arrival(list("mine" = list("mine-9", "up", "mine-7")), TRUE)
	storey_mine_shaft_probe_assert(spot && spot[2] == -25 && loft_at(spot[1], -25), "drift_comes_out_at_the_parents_head")
	// Turned back on the way down: back on the gallery, not the ground over it.
	spot = mine_trip_arrival(list("mine" = list("mine-7", "down")), FALSE)
	storey_mine_shaft_probe_assert(spot && spot[2] == -25 && loft_at(spot[1], -25), "turned_back_stays_on_the_gallery")
	storey_mine_shaft_probe_assert(isnull(mine_trip_arrival(list("mine" = list("mine-7", "down")), TRUE)) && isnull(mine_trip_arrival(list("mine" = list("mine-7", "up")), FALSE)), "only_those_trips")
	// Held at the head and let go: kept on the storey.
	back.loft_leave(null, "moved")
	storey_mine_shaft_probe_assert(storey_of(back) == 0, "moved_off_the_storey")
	head.keep_on_storey(back)
	storey_mine_shaft_probe_assert(storey_of(back) == -25, "kept_on_the_storey_after_a_trip_that_did_not_go")

	// A pit head on the ground is unchanged: out on the ground.
	var/obj/structure/region_gate/mine_head/pit = mine_head_sink(locate(25, 25, 1), "pit", 0)
	pit.mine_id = "mine-8"
	spot = mine_trip_arrival(list("mine" = list("mine-8", "up")), TRUE)
	storey_mine_shaft_probe_assert(!pit.storey_fitting && (!spot || !spot[2]), "pit_head_stays_on_the_ground")
	storey_mine_shaft_probe_assert(isnull(mine_trip_arrival(list("mine" = list("mine-8", "down")), FALSE)), "pit_turned_back_as_before")

	// The head itself gone: the record's place and depth find the gallery.
	mine_heads_known = list("mines" = list("mine-11" = list("head" = list("x" = 11, "y" = 10, "depth" = 4))))
	mine_heads_read_at = world.time
	spot = mine_trip_arrival(list("mine" = list("mine-11", "up")), TRUE)
	storey_mine_shaft_probe_assert(spot && spot[2] == -25 && loft_at(spot[1], -25), "record_finds_the_gallery [json_encode(spot)]")

	// Two galleries in the same depth band share a backing tile. Only the
	// recorded storey may recover the return when the shaft was removed.
	var/turf/removed_shaft = locate(12, 10, 1)
	rock_storey_open(removed_shaft, -28)
	mine_heads_known["mines"]["mine-12"] = list("head" = list("x" = 12, "y" = 10, "depth" = 4, "storey" = -28))
	spot = mine_trip_arrival(list("mine" = list("mine-12", "up")), TRUE)
	storey_mine_shaft_probe_assert(spot && spot[1] == removed_shaft && spot[2] == -28, "missing_head_returns_to_the_recorded_gallery")

	// A matching stack on the surface must not claim recovered gallery stock.
	var/list/entry = list("kind" = "stack:iron", "amount" = 3)
	var/surface_type = region_travel_item_path(entry["kind"], entry["amount"])
	var/obj/item/stack/surface = new surface_type(removed_shaft, 5, FALSE)
	var/obj/item/stack/recovered = mine_store_make(entry, removed_shaft, -28)
	storey_mine_shaft_probe_assert(recovered && !QDELETED(recovered) && recovered.loc == removed_shaft && recovered.amount == 3 && storey_of(recovered) == -28, "recovered_iron_stays_on_its_gallery")
	storey_mine_shaft_probe_assert(!QDELETED(surface) && surface.amount == 5 && storey_of(surface) == 0, "surface_iron_is_untouched")

	// Mines off again: the offer goes.
	shard_group.mines = FALSE
	storey_mine_shaft_probe_assert(!mine_head_offer_here(second), "no_offer_once_mines_are_off")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_mine_shaft_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_mine_shaft_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
