// Habitat modules on the water storeys (code/modules/multiz/storey_sea_habitats.dm,
// ocean depths slice 4b-1): on a land with no sea layer a diver unfolds a
// module kit on the bottom as storey pieces.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 32
	maxz = 2
	turf = /turf
	visibility = 0
	sleep_offline = FALSE

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/mob/living/human/sea_storey_hab_probe/New()
	return

// A diver sealed in a suit good for open water.
/mob/living/human/sea_storey_hab_probe/suited/can_walk_seabed()
	return TRUE
/mob/living/human/sea_storey_hab_probe/suited/seabed_diving_rating()
	return SEA_ZONE_OPEN

/obj/map_metadata/sea_storey_hab_probe_fixture
	building_levels = TRUE
/obj/map_metadata/sea_storey_hab_probe_fixture/New()
	return

var/sea_storey_hab_failures = 0
var/sea_storey_hab_runtime_error = FALSE
/proc/sea_storey_hab_check(condition, label)
	if (!condition)
		sea_storey_hab_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sea_storey_hab_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/sea_storey_hab_world()
	config = new
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	job_master = new /datum/controller/occupations()
	ticker = new
	ticker.current_state = GAME_STATE_PLAYING
	processes.time_of_day = new
	processes.weather = new
	movementMachine = new
	map = new /obj/map_metadata/sea_storey_hab_probe_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.persistence = TRUE
	map.times_of_day = list("Morning", "Evening")
	times_of_day = map.times_of_day
	season = "SUMMER"
	time_of_day = "Evening"
	game_id = "synthetic-sea-storey-hab"
	var/area/caribbean/nomads/semiarid/base = new
	// Land along the west edge, the sea out to the east; open air above.
	for (var/turf/T in world)
		base.contents += T
		T.ChangeTurf(T.z == 2 ? /turf/sky/building : (T.x == 1 ? /turf/floor/plating : /turf/floor/beach/water/deep/saltwater), FALSE, FALSE)
	initialize_persistence_zones()
	map_storage.record_compiled_dimensions()
	hull_ledger_timer_off = TRUE
	sea_storey_hab_check(sea_storey_diving_on(), "hulls dive down the water storeys")


/// Returns a diver of type path put in the water at storey of T.
/proc/sea_storey_hab_diver(turf/T, storey, path = /mob/living/human/sea_storey_hab_probe/suited)
	var/mob/living/human/H = new path(T)
	H.next_calculate_tally = world.time + 100000
	H.loft_board(sea_storey_piece(T, storey))
	return H

/proc/sea_storey_hab_probe()
	sea_storey_hab_world()
	// A level storey every tile of the site reaches: the shallowest bottom round x 20-32, y 3-13.
	var/storey = -100
	for (var/turf/T in block(locate(18, 2, 1), locate(34, 14, 1)))
		storey = max(storey, sea_seabed_storey(T))
	sea_storey_hab_check(storey < -1, "deep water off the shore ([storey])")
	var/turf/centre = locate(22, 6, 1)
	var/mob/living/human/sea_storey_hab_probe/suited/diver = sea_storey_hab_diver(centre, storey)
	sea_storey_hab_check(habitat_storey_kit_here(diver) && habitat_storey_of_kit(diver) == storey, "a diver in the water may unfold a kit there")
	var/mob/living/human/sea_storey_hab_probe/suited/onring = sea_storey_hab_diver(locate(20, 6, 1), storey)
	sea_storey_hab_check(findtext(habitat_storey_refusal(centre, storey, diver), "in the way"), "someone in the water where it goes is in the way")
	onring.loft_floor = null
	onring.loc = null
	qdel(onring)
	var/why = habitat_storey_refusal(centre, storey, diver)
	sea_storey_hab_check(isnull(why), "the site is clear ([why])")
	var/obj/structure/habitat_core/C = habitat_storey_unfold(centre, storey, "quarters", /obj/structure/habitat_core, SOUTH, TRUE, diver)
	var/floors = 0
	var/walls = 0
	for (var/turf/T in block(locate(20, 4, 1), locate(24, 8, 1)))
		if (habitat_storey_floor_at(T, storey))
			floors++
		if (habitat_storey_wall_at(T, storey))
			walls++
	sea_storey_hab_check(C && C.storey_fitting == storey && floors == 9 && walls == 16 && !C.breaches(), "it unfolds as floor and hull pieces on that storey ([floors], [walls], [C ? C.breaches() : -1])")
	sea_storey_hab_check(istype(diver.loft_floor, /obj/structure/loft/habitat) && storey_of(diver) == storey && !sea_storey_under(diver), "the diver now stands on its floor")
	sea_storey_hab_check(isnull(sea_storey_piece(locate(21, 5, 1), storey)) && isnull(sea_storey_piece(locate(20, 5, 1), storey)), "the water is shut out of it")
	var/bunks = 0
	for (var/obj/structure/bed/lander_bunk/B in range(1, centre))
		if (B.storey_fitting == storey)
			bunks++
	sea_storey_hab_check(bunks == 2, "its bunks stand on its storey ([bunks])")
	// Breathing in it.
	var/mob/living/human/sea_storey_hab_probe/bare = new(locate(23, 7, 1))
	bare.next_calculate_tally = world.time + 100000
	bare.sea_storey_move(habitat_storey_floor_at(locate(23, 7, 1), storey))
	sea_storey_hab_check(habitat_core_of(bare) == C && C.breathers() == 2, "people on its floor are in it ([C.breathers()])")
	var/turf/bare_at = bare.loc
	sea_storey_hab_check(bare_at.outside_air_breathable(bare), "they breathe its air")
	sea_storey_hab_check(bare_at.outside_ambient_c(bare) == C.air().temperature, "and feel its warmth")
	bare.drowning = TRUE
	bare.handle_drowning()
	sea_storey_hab_check(!bare.drowning && !bare.free_diving, "nobody drowns or swims on its floor")
	// A second module docks beside it on the same storey.
	var/turf/site = habitat_storey_site(locate(26, 6, 1), storey)
	sea_storey_hab_check(site == locate(26, 6, 1), "a kit unfolded beside it snaps to dock")
	var/obj/structure/habitat_core/N = habitat_storey_unfold(site, storey, "workshop")
	var/turf/shared = locate(24, 6, 1)
	var/obj/structure/simple_door/habitat_hatch/hatch = habitat_storey_hatch_at(shared, storey)
	sea_storey_hab_check(N && hatch && !C.breaches() && !N.breaches() && C.neighbour_through(shared) == N, "they share a hull with a hatch between them")
	hatch.density = FALSE
	sea_storey_hab_check(N in C.open_neighbours(), "an open hatch joins them")
	hatch.density = TRUE
	// A breach floods it.
	var/obj/structure/loft/wall/habitat/W = habitat_storey_wall_at(locate(20, 8, 1), storey)
	qdel(W)
	sea_storey_hab_check(C.breaches() == 1, "a hull piece gone is a breach")
	C.step_air(2, 0)
	sea_storey_hab_check(C.water > 0, "and the sea comes in ([C.water])")
	// A moon pool lets a diver out into the water and back in.
	var/turf/pool_at = locate(30, 11, 1)
	var/obj/structure/habitat_core/moon_pool/P = habitat_storey_unfold(pool_at, storey, "moon pool", /obj/structure/habitat_core/moon_pool)
	var/mob/living/human/sea_storey_hab_probe/suited/swimmer = new(locate(31, 11, 1))
	swimmer.next_calculate_tally = world.time + 100000
	swimmer.sea_storey_move(habitat_storey_floor_at(locate(31, 11, 1), storey))
	var/turf/out = P.dive_exit()
	sea_storey_hab_check(out && max(abs(out.x - 30), abs(out.y - 11)) == 3 && sea_storey_is_water(out, storey), "its pool lets out into the water beside it")
	sea_storey_hab_check(out && habitat_storey_swim_out(P, swimmer, out) && sea_storey_under(swimmer) && storey_of(swimmer) == storey, "a diver swims out at its storey")
	var/obj/structure/loft/wall/habitat/beside = null
	for (var/obj/structure/loft/wall/habitat/HW in range(1, swimmer))
		if (HW.storey == storey && max(abs(HW.x - P.x), abs(HW.y - P.y)) == 2)
			beside = HW
			break
	sea_storey_hab_check(beside && habitat_storey_pool_beside(beside, swimmer) == P, "and finds its hull beside them")
	sea_storey_hab_check(habitat_storey_swim_in(P, swimmer) && istype(swimmer.loft_floor, /obj/structure/loft/habitat) && habitat_core_of(swimmer) == P, "and comes back up through its pool")
	// A personal submersible at its storey docks in its pool (naval/submersible_storeys.dm).
	var/obj/structure/submersible/S = new(out)
	var/mob/living/human/sea_storey_hab_probe/pilot = new(S)
	S.pilot = pilot
	S.sea_storey_sub_set(storey)
	var/obj/structure/submersible/S2 = new(out)
	var/mob/living/human/sea_storey_hab_probe/pilot2 = new(S2)
	S2.pilot = pilot2
	sea_storey_hab_check(findtext(S2.dock_refusal(P), "depth"), "a submersible on the surface does not dock in it ([S2.dock_refusal(P)])")
	sea_storey_hab_check(S.submerged() && S.bay_near() == P && isnull(S.dock_refusal(P)), "a submersible at its storey finds its moon pool ([S.dock_refusal(P)])")
	sea_storey_hab_check(S.dock_into(P) && S.docked == P && S.storey_fitting == storey && get_turf(S) == get_turf(P) && !S.aloft_in && S.invisibility == storey_hide_level(storey), "and docks in it, down on the module's storey")
	sea_storey_hab_check(S.undock() && !S.docked && S.storey_fitting == storey && S.submerged() && get_turf(S) != get_turf(P), "and drops back out into the water at its storey")
	sea_storey_hab_check(!S.sea_storey_sub_can_enter(locate(P.x + 2, P.y, 1)), "the module's hull is in its way")
	pilot.loc = null
	pilot2.loc = null
	qdel(S)
	qdel(S2)

// The seabed works office founds a base on the bottom storey under its buoy (slice 4b-2).
/proc/sea_storey_hab_seabase()
	var/turf/buoy_at = locate(22, 24, 1)
	var/obj/structure/buoy/marker/B = new(buoy_at)
	var/obj/structure/seabed_works/W = new(locate(15, 24, 1))
	sea_storey_hab_check(W.buoy() == B && isnull(W.start_refusal(null, "probe party")) || findtext(W.start_refusal(null, "probe party"), "1969"), "the office works on a land with no sea layer ([W.start_refusal(null, "probe party")])")
	var/datum/seabase_plan/D = seabase_plan_from_code(seabase_plan_examples()[1].to_code())
	D.set_rating(SEA_ZONE_OPEN)
	W.party = "probe party"
	W.plan_code = D.to_code()
	for (var/kind in W.requirements())
		W.delivered[kind] = W.requirements()[kind][2]
	var/storey = seabase_storey_for(D, buoy_at)
	sea_storey_hab_check(storey < -1, "the base stands on the shallowest bottom under it ([storey])")
	var/datum/seabase_plan/shelf = seabase_plan_from_code(D.to_code())
	shelf.set_rating(SEA_ZONE_SHELF)
	var/shelf_why = seabase_storey_site_refusal(shelf, buoy_at, storey)
	sea_storey_hab_check(sea_zone_for_storey(storey) == SEA_ZONE_SHELF ? isnull(shelf_why) : findtext(shelf_why, "deeper than her hull"), "her hull rating is held to the depth ([shelf_why])")
	var/mob/living/human/sea_storey_hab_probe/boss = new(locate(15, 25, 1))
	boss.next_calculate_tally = world.time + 100000
	var/obj/structure/habitat_core/C = W.found(boss)
	sea_storey_hab_check(istype(C) && W.founded && C.storey_fitting == storey && C.x == buoy_at.x && C.y == buoy_at.y, "the office founds the base under the buoy, command module in the middle")
	var/count = 0
	var/sealed = TRUE
	for (var/obj/structure/habitat_core/M in habitat_cores)
		if (M.y < 20)
			continue
		count++
		if (M.storey_fitting != storey || M.breaches() || M.hull_rating != D.hull_rating || !M.submerged())
			sealed = FALSE
	sea_storey_hab_check(count == D.module_count() && sealed, "every module stands sealed on that storey ([count])")
	var/machines = 0
	var/powered = 0
	for (var/obj/structure/life_support/L in range(1, C))
		if (L.storey_fitting == storey)
			machines++
			if (L.powersource && storey_of(L.powersource) == storey)
				powered++
	sea_storey_hab_check(machines == 4 && powered == 4 && C.air().breathable(), "its command module's machines and their cable stand on its storey ([machines], [powered] powered)")
	var/obj/structure/closet/crate/supplies = storey_locate(/obj/structure/closet/crate, locate(C.x - 1, C.y - 1, 1), C)
	sea_storey_hab_check(supplies && supplies.contents.len == 11, "its supply crate stands there with 11 things in it ([supplies ? supplies.contents.len : "no crate"])")
	var/obj/structure/life_support/water_recycler/recycler = new(locate(C.x - 1, C.y, 1))
	recycler.storey_fitting = storey
	sea_storey_hab_check(recycler.module_core() == C, "a water recycler on its storey works for it")
	qdel(recycler)
	// The buoy's line lands a diver in the water by the base.
	var/mob/living/human/sea_storey_hab_probe/suited/line_diver = new(locate(22, 25, 1))
	line_diver.next_calculate_tally = world.time + 100000
	var/list/landing = B.line_landing()
	var/turf/land_at = landing ? landing[1] : null
	sea_storey_hab_check(landing && landing[2] == storey && !habitat_storey_core_for(land_at, storey) && B.line_down_finish(line_diver) && sea_storey_under(line_diver), "the buoy's line lands a diver in the water by the base ([land_at ? "[land_at.x],[land_at.y] [landing[2]]" : "none"])")

// Data cable on the storeys and the data riser (multiz/storey_data_lan.dm).
/proc/sea_storey_hab_data()
	var/turf/T = locate(10, 29, 1)
	var/turf/E = locate(11, 29, 1)
	var/seabed = sea_seabed_storey(T)
	var/east_bed = sea_seabed_storey(E)
	sea_storey_hab_check(seabed < -1 && east_bed < 0, "deep water for a data riser ([seabed], [east_bed])")
	var/mob/living/human/bottom_diver = sea_storey_hab_diver(T, seabed)
	var/mob/living/human/mid_diver = sea_storey_hab_diver(T, -1)
	sea_storey_hab_check(civ_data_lan_lay_storey(bottom_diver, T) == seabed, "a diver on the bottom lays data cable there")
	sea_storey_hab_check(isnull(civ_data_lan_lay_storey(mid_diver, T)), "but not in open water above it")
	sea_storey_hab_check(civ_data_lan_site_at(T, TRUE, seabed) && !civ_data_lan_site_at(T, FALSE, seabed) && !civ_data_lan_site_at(T, TRUE, -1), "only sealed cable lies on the bottom, and only there")
	var/obj/structure/data_lan_cable/sealed/top = new(T)
	top.port_mask = NORTH|SOUTH
	var/obj/structure/data_lan_cable/sealed/low = new(T)
	low.storey_fitting_put(seabed)
	var/obj/structure/data_lan_cable/sealed/east_low = new(E)
	east_low.storey_fitting_put(east_bed)
	var/obj/structure/data_lan_cable/sealed/east_top = new(E)
	sea_storey_hab_check(civ_data_lan_at(T, 0) == top && civ_data_lan_at(T, seabed) == low && top.valid_segment() && low.valid_segment(), "the surface and the bottom each hold their own piece")
	var/list/net = civ_data_lan_component(low)
	sea_storey_hab_check(net && net[east_low] && !net[east_top] && !net[top], "bottom pieces meet across the step, not the surface ([net ? net.len : -1])")
	sea_storey_hab_check(top.data_riser_site() && low.data_riser_site(), "both ends can take a feedthrough")
	top.vertical_feed = TRUE
	sea_storey_hab_check(!top.data_riser_neighbor(), "one open feedthrough is not a riser")
	low.vertical_feed = TRUE
	net = civ_data_lan_component(top)
	sea_storey_hab_check(top.data_riser_neighbor() == low && low.data_riser_neighbor() == top && net && net[low] && net[east_low] && !net[east_top], "the riser joins the surface to the bottom below it")
	var/obj/structure/telecom/terminal/data_lan/D = new(T)
	D.storey_fitting_put(seabed)
	sea_storey_hab_check(D.data_endpoint() == low && D.data_address() == "10.29.1.[seabed]", "a terminal on the bottom plugs into the bottom piece ([D.data_address()])")
	var/obj/structure/loft/habitat/F = null
	for (var/obj/structure/loft/habitat/H in locate(22, 6, 1))
		F = H
	sea_storey_hab_check(F && civ_data_lan_dry_at(F.loc, F.storey) && !civ_data_lan_dry_at(F.loc, F.storey - 1), "a habitat floor is dry floor for land data cable ([F ? F.storey : "none"])")

/world/New()
	OpenPort("none")
	try
		sea_storey_hab_check(!world.port, "fixture has no listening port")
		sea_storey_hab_probe()
		sea_storey_hab_seabase()
		sea_storey_hab_data()
	catch (var/exception/e)
		sea_storey_hab_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sea_storey_hab_failures, "runtime_error" = sea_storey_hab_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
