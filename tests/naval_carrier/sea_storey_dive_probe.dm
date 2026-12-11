// Submarines down the water storeys (code/modules/naval/hull_sea_storeys.dm,
// ocean depths slice 3a): on a land with no sea layer a commissioned hull
// built to dive goes down the storeys of the sea under her, on her own level.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 10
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

/mob/living/human/sea_storey_dive_probe/New()
	return

// A diver sealed in a suit good for open water.
/mob/living/human/sea_storey_dive_probe/suited/can_walk_seabed()
	return TRUE
/mob/living/human/sea_storey_dive_probe/suited/seabed_diving_rating()
	return SEA_ZONE_OPEN

/obj/map_metadata/sea_storey_dive_probe_fixture
	sea_layer_surface_z = 0
	building_levels = TRUE
/obj/map_metadata/sea_storey_dive_probe_fixture/New()
	return

var/sea_storey_dive_failures = 0
var/sea_storey_dive_runtime_error = FALSE
/proc/sea_storey_dive_check(condition, label)
	if (!condition)
		sea_storey_dive_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sea_storey_dive_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/sea_storey_dive_world()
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
	map = new /obj/map_metadata/sea_storey_dive_probe_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.persistence = TRUE
	map.times_of_day = list("Morning", "Evening")
	times_of_day = map.times_of_day
	season = "SUMMER"
	time_of_day = "Evening"
	game_id = "synthetic-sea-storey-dive"
	var/area/caribbean/nomads/semiarid/base = new
	// Land along the west edge, the sea out to the east; open air above.
	for (var/turf/T in world)
		base.contents += T
		T.ChangeTurf(T.z == 2 ? /turf/sky/building : (T.x == 1 ? /turf/floor/plating : /turf/floor/beach/water/deep/saltwater), FALSE, FALSE)
	initialize_persistence_zones()
	map_storage.record_compiled_dimensions()
	hull_ledger_timer_off = TRUE
	sea_storey_dive_check(sea_storey_diving_on() && !sea_layer_z(), "no sea layer: hulls dive down the water storeys")

// A 5x5 steel hull far out (x 30-34): every tile plated and under a concrete
// slab, the rim watertight bulkheads round a 3x3 compartment.
/proc/sea_storey_dive_hull()
	for (var/x = 30 to 34)
		for (var/y = 3 to 7)
			var/turf/T = locate(x, y, 1)
			var/obj/covers/steelplating/F = new(T)
			F.updateturf()
	for (var/x = 30 to 34)
		for (var/y = 3 to 7)
			var/turf/T = locate(x, y, 1)
			if (building_design_error(T))
				var/obj/structure/roof_support/S = new(T)
				S.density = FALSE
			building_construct_roof(T, /obj/roof/concrete, null)
			if (x == 34 && y == 5)
				new /obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight(T)
			else if (x == 30 || x == 34 || y == 3 || y == 7)
				new /obj/structure/hull_bulkhead(T)
	var/obj/structure/hull_tiller/H = new(locate(32, 5, 1))
	sea_storey_dive_check(isnull(H.commission("Storey diver", NORTH)) && H.craft && H.craft.ledger, "a sealed steel hull commissions")
	return H

/proc/sea_storey_dive_probe()
	sea_storey_dive_world()
	var/obj/structure/hull_tiller/H = sea_storey_dive_hull()
	var/datum/craft/C = H.craft
	var/datum/craft_body/built/B = C.body
	var/datum/hull_ledger/L = C.ledger
	var/obj/structure/hull_dive_station/station = new(locate(31, 4, 1))
	new /obj/structure/hull_ballast(locate(33, 6, 1))
	sea_storey_dive_check(station.ledger() == L && L.submersible() && isnull(L.unsealed_tile()), "station, ballast and sealed compartments")
	var/turf/inside = locate(32, 4, 1)
	var/mob/living/human/sea_storey_dive_probe/crew = new(inside)
	var/mob/living/human/sea_storey_dive_probe/swimmer = new(locate(37, 5, 1))
	var/obj/item/stack/material/wood/crate = new(locate(33, 4, 1))
	var/seabed = 0
	for (var/turf/T in B.cells())
		var/bed = sea_seabed_storey(T)
		seabed = seabed ? max(seabed, bed) : bed
	sea_storey_dive_check(seabed <= -5, "deep water under her ([seabed])")

	// ---- Diving ----
	var/why = L.dive_refusal()
	sea_storey_dive_check(isnull(why), "a sealed, trimmed hull in deep water may dive ([why])")
	why = L.dive()
	sea_storey_dive_check(isnull(why) && L.dived && L.depth_disabled && L.dive_storey == -1 && C.sea_dived() && B.z == 1, "she dives to periscope depth on her own level ([why])")
	sea_storey_dive_check(crew.aloft_in == C && crate.aloft_in == C && storey_of(crew) == SEA_DIVED_STOREY && storey_of_own(crew) == 0, "what is on her decks goes down aboard")
	sea_storey_dive_check(crew.invisibility >= storey_hide_level(-1) && crate.invisibility >= storey_hide_level(-1) && sea_dived_see_level(crew) == storey_hide_level(-1), "she is hidden from the surface, not from her crew")
	sea_storey_dive_check(!storey_same_actual_floor(crew, swimmer) && storey_apart(crew, swimmer), "crew and swimmer are apart")
	sea_storey_dive_check(sea_dived_blocks(inside, swimmer) && !sea_dived_blocks(inside, crew) && !sea_dived_blocks(locate(36, 5, 1), swimmer) && !inside.CanPass(swimmer, locate(35, 4, 1)), "nobody swims onto the water over her")
	sea_storey_dive_check(hull_depth_underwater(inside) && submerged_built_hull_deck(inside) && hull_depth_zone(inside) == sea_zone_for_storey(-1), "her deck is under the water, in her storey's zone")
	sea_storey_dive_check(inside.outside_air_breathable(crew) && isnull(inside.outside_ambient_c(crew)), "her crew breathe her compartment's air")
	sea_storey_dive_check(isnull(sea_storey_piece(inside, -1)) && istype(sea_storey_piece(inside, -2), /obj/structure/loft/sea_water), "a diver cannot swim into her storey, only under it")

	var/list/DR = station.mfd_reading("DIVE", null, null)
	sea_storey_dive_check(DR["storey"] == -1 && DR["zone"] == sea_zone_name(sea_zone_for_storey(-1)) && json_encode(DR["controls"]) == json_encode(list("Deeper", "Rise", "Surface")), "her DIVE page reads her storey and offers Deeper, Rise and Surface ([json_encode(DR)])")
	// ---- Deeper and up ----
	why = L.dive_order("Deeper")
	sea_storey_dive_check(isnull(why) && L.dive_storey == -2 && crew.invisibility >= storey_hide_level(-2), "she trims down a storey ([why])")
	sea_storey_dive_check(findtext(L.sea_storey_room(-14), "deeper than her hull"), "her rating stops her ([L.sea_storey_room(-14)])")
	var/rating = L.dive_rating
	L.dive_rating = SEA_ZONE_ABYSS
	sea_storey_dive_check(findtext(L.sea_storey_room(seabed - 1), "bottom"), "the bottom stops her ([L.sea_storey_room(seabed - 1)])")
	L.dive_rating = rating
	why = L.sea_rise()
	sea_storey_dive_check(isnull(why) && L.dive_storey == -1, "she trims up a storey ([why])")
	L.sea_deeper()
	sea_storey_dive_check(findtext(L.dive_text(), "2 storeys under"), "her board reads her storey ([L.dive_text()])")

	// ---- Making way ----
	var/turf/o = B.origin()
	var/old_px = B.px
	swimmer.forceMove(locate(35, 5, 1))
	sea_storey_dive_check(!B.can_move_to(o.x + 1, o.y, B.dir) && findtext(B.last_refusal, "in the water"), "a swimmer over her path is in her way ([B.last_refusal])")
	swimmer.forceMove(locate(38, 5, 1))
	for (var/y = 3 to 7)
		var/turf/W = locate(35, y, 1)
		W.ChangeTurf(/turf/floor/beach/water/ice/salty/deep)
	sea_storey_dive_check(B.move_to(o.x + 1, o.y, B.dir) && B.px == old_px + 1, "she makes way under the ice ([B.last_refusal])")
	sea_storey_dive_check(crew.loc == locate(33, 4, 1) && crew.aloft_in == C && crate.loc == locate(34, 4, 1) && crew.invisibility >= storey_hide_level(-2), "what is aboard rides with her and stays hidden")
	sea_storey_dive_check(crew.sea_dived_step(SOUTH) && crew.loc == locate(33, 3, 1) && crew.aloft_in == C, "her crew walk her decks")
	sea_storey_dive_check(!crew.sea_dived_step(SOUTH) && crew.loc == locate(33, 3, 1), "the sea presses on her hull: nobody steps off")
	crew.sea_dived_step(NORTH)

	// ---- Docking to a seabed module at her storey (multiz/storey_sea_habitats.dm) ----
	var/turf/door_at = locate(35, 5, 1)
	var/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight/WD = locate() in door_at
	var/turf/hatch_at = locate(36, 5, 1)
	var/obj/structure/habitat_core/M = habitat_storey_unfold(locate(38, 5, 1), L.dive_storey, "quarters", /obj/structure/habitat_core, SOUTH, FALSE)
	habitat_storey_place_hatch(hatch_at, L.dive_storey)
	var/obj/structure/simple_door/habitat_hatch/HH = habitat_storey_hatch_at(hatch_at, L.dive_storey)
	sea_storey_dive_check(WD && M && HH && hull_dock_module(door_at, hatch_at) == M && L.pressure_docked_edge(door_at, hatch_at), "her watertight door meets a module's hatch at her storey: docked")
	sea_storey_dive_check(isnull(hull_dock_module(door_at, hatch_at, -1)), "a deck of hers off the module's storey does not meet it")
	crew.next_calculate_tally = world.time + 100000
	crew.forceMove(door_at)
	sea_storey_dive_check(!crew.sea_dived_step(EAST) && crew.loc == door_at && crew.aloft_in == C, "with the collar shut nobody steps through")
	WD.density = FALSE
	WD.state = TRUE
	HH.density = FALSE
	HH.state = TRUE
	sea_storey_dive_check(crew.sea_dived_step(EAST) && crew.loc == hatch_at && !crew.aloft_in && istype(crew.loft_floor, /obj/structure/loft/habitat) && storey_of(crew) == L.dive_storey && habitat_core_of(crew) == M, "with door and hatch open her crew step through into the module")
	sea_storey_dive_check(crew.loft_step(WEST) && crew.loc == door_at && crew.aloft_in == C && !crew.loft_floor && storey_of_own(crew) == 0, "and back aboard her")
	L.pressure_mapped_at = -1
	sea_storey_dive_check(habitat_hatch_docked_hull(hatch_at, M), "the module's open hatch is no breach while she is docked")
	sea_storey_dive_check(!B.can_move_to(B.origin().x + 1, B.origin().y, B.dir) && findtext(B.last_refusal, "seabed base"), "the module is in her way ([B.last_refusal])")
	crew.forceMove(locate(33, 4, 1))
	for (var/turf/T in block(locate(36, 3, 1), locate(40, 7, 1)))
		for (var/obj/structure/loft/P in T)
			if (P.storey == L.dive_storey)
				qdel(P)
		for (var/obj/O in T)
			if (!istype(O, /obj/structure/loft) && O.storey_fitting == L.dive_storey)
				qdel(O)
	WD.density = TRUE
	WD.state = FALSE
	seabed = 0
	for (var/turf/T in B.cells())
		var/bed = sea_seabed_storey(T)
		seabed = seabed ? max(seabed, bed) : bed

	// ---- The personal submersible (submersible_storeys.dm) ----
	var/obj/structure/hull_sub_bay/bay = new(locate(32, 6, 1))
	aloft_mark(bay, C)
	var/obj/structure/submersible/S = new(locate(28, 5, 1))
	var/mob/living/human/sea_storey_dive_probe/pilot = new(S)
	S.pilot = pilot
	sea_storey_dive_check(!S.submerged() && isnull(S.dive_refusal()), "the submersible may dive from open deep water ([S.dive_refusal()])")
	sea_storey_dive_check(S.dive(pilot) && S.submerged() && S.storey_fitting == -1 && storey_of(S) == -1 && S.invisibility == storey_hide_level(-1) && S.z == 1, "it dives a storey down on its own level")
	sea_storey_dive_check(sea_container_see_level(pilot) == storey_hide_level(-1) && S.water_zone() == sea_zone_for_storey(-1), "its crew see its storey; its water is that storey's")
	sea_storey_dive_check(S.sea_storey_sub_can_enter(locate(33, 5, 1)) && S.can_enter(locate(27, 5, 1)), "it passes over her hull a storey above her")
	sea_storey_dive_check(findtext(S.sea_storey_sub_room(-13), "too deep"), "its rating stops it ([S.sea_storey_sub_room(-13)])")
	sea_storey_dive_check(findtext(S.dock_refusal(bay), "depth"), "it docks only at her depth ([S.dock_refusal(bay)])")
	sea_storey_dive_check(isnull(S.sea_storey_sub_deeper(pilot)) && S.storey_fitting == -2 && json_encode(S.mfd_dive_controls(pilot)) == json_encode(list("Deeper", "Rise", "Surface", "Dock", "Lamps on", "Sonar ping")), "it trims down to her depth and finds her bay ([json_encode(S.mfd_dive_controls(pilot))])")
	sea_storey_dive_check(!S.sea_storey_sub_can_enter(locate(33, 5, 1)), "at her depth her hull is in its way")
	sea_storey_dive_check(S.ping(pilot) && length(S.last_sonar) == 4, "its sonar pings along its storey")
	sea_storey_dive_check(S.dock_into(bay) && S.docked == bay && S.aloft_in == C && S.storey_fitting == 0 && !S.submerged() && S.invisibility >= storey_hide_level(-2), "it docks in her bay and rides aboard her, still hidden")
	var/turf/launch = bay.submersible_launch_site()
	sea_storey_dive_check(launch && sea_storey_is_water(launch, -2) && !B.contains(launch), "her bay launches onto open water at her storey")
	sea_storey_dive_check(S.undock() && !S.docked && !S.aloft_in && S.storey_fitting == -2 && S.submerged(), "it launches back out at her storey")
	sea_storey_dive_check(isnull(S.sea_storey_sub_rise(pilot)) && S.storey_fitting == -1, "it trims up a storey")
	var/turf/sub_at = S.loc
	sub_at = sub_at.ChangeTurf(/turf/floor/beach/water/ice/salty/deep)
	sea_storey_dive_check(!S.surface(pilot) && S.storey_fitting == -1, "ice over it keeps it down")
	sub_at = sub_at.ChangeTurf(/turf/floor/beach/water/deep/saltwater)
	sea_storey_dive_check(S.surface(pilot) && !S.submerged() && !S.storey_fitting && S.invisibility == 0 && !sea_container_see_level(pilot), "it surfaces where the water over it is open")
	qdel(S)
	aloft_unmark(bay)
	qdel(bay)

	// ---- A moon pool is open to the sea (hull_moon_pool.dm) ----
	var/obj/structure/hull_sub_bay/moon_pool/pool = new(locate(34, 5, 1))
	aloft_mark(pool, C)
	sea_storey_dive_check(!pool.opens_on_storeys() && !pool.submersible_dock_site() && !pool.submersible_launch_site(), "her moon pool takes nothing while she is under")
	aloft_unmark(pool)

	// ---- Saved ----
	L.step_ledger(30)
	sea_storey_dive_check(L.dived && L.dive_storey == -2, "a ledger step keeps her trim")
	var/list/saved = L.to_list()
	sea_storey_dive_check(saved["dive_storey"] == -2 && saved["dived"] == 1, "she saves with her storey")
	L.dive_storey = 0
	L.from_list(saved)
	sea_storey_dive_check(L.dive_storey == -2 && L.dived, "and loads at it")
	saved["depth_disabled"] = 0
	var/list/surface_record = saved.Copy()
	L.from_list(surface_record)
	sea_storey_dive_check(!L.dive_storey, "a record not under water never loads down the storeys")
	L.from_list(L.to_list() + list("depth_disabled" = 1, "dived" = 1, "dive_storey" = -2))

	// ---- Settling and surfacing ----
	L.add_water(L.capacity() * 0.85, L.capacity())
	L.step_dive(30)
	sea_storey_dive_check(!L.dived && L.dive_storey <= -2 && L.dive_storey == max(seabed, -33) && C.sea_dived(), "too much water and she settles on the bottom ([L.dive_storey])")
	sea_storey_dive_check(findtext(L.surface_refusal(), "not dived"), "lying there she cannot blow her tanks")
	L.water = 0
	L.step_hull_depth()
	sea_storey_dive_check(L.dived, "pumped out she holds her trim again")
	while (L.dive_storey < -1)
		why = L.sea_rise()
		if (why)
			break
	sea_storey_dive_check(L.dive_storey == -1, "she rises to periscope depth ([why])")
	for (var/y = 3 to 7)
		var/turf/W = locate(35, y, 1)
		W.ChangeTurf(/turf/floor/beach/water/deep/saltwater)
	var/turf/iced = locate(32, 5, 1)
	iced = iced.ChangeTurf(/turf/floor/beach/water/ice/salty/deep)
	sea_storey_dive_check(findtext(L.surface_refusal(), "Ice"), "ice over her keeps her down ([L.surface_refusal()])")
	iced = iced.ChangeTurf(/turf/floor/beach/water/deep/saltwater)
	L.air_bank = HULL_AIR_BANK_MAX
	why = L.surface()
	sea_storey_dive_check(isnull(why) && !L.dived && !L.depth_disabled && !L.dive_storey && !C.sea_dived() && !length(sea_dived_hulls), "she blows her tanks and breaks the surface ([why])")
	sea_storey_dive_check(!crew.aloft_in && !crate.aloft_in && crew.invisibility == 0 && storey_of(crew) == 0 && !sea_dived_blocks(inside, swimmer), "what was aboard is back on the surface")

	// ---- The moon pool works on the surface ----
	sea_storey_dive_check(pool.opens_on_storeys() && pool.pool_storey() == -1 && pool.submersible_launch_site() == get_turf(pool), "on the surface her moon pool opens onto the storey under her")
	sea_storey_dive_check(findtext(L.dive_refusal(), "moon pool"), "she cannot dive with a moon pool fitted ([L.dive_refusal()])")
	var/obj/structure/submersible/S2 = new(locate(30, 5, 1))
	var/mob/living/human/sea_storey_dive_probe/pilot2 = new(S2)
	S2.pilot = pilot2
	S2.dive(pilot2)
	sea_storey_dive_check(S2.storey_fitting == -1 && S2.bay_near() == pool && S2.dock_into(pool) && S2.docked == pool && !S2.aloft_in, "a submersible under her docks up into the moon pool ([S2.storey_fitting])")
	sea_storey_dive_check(S2.undock() && S2.storey_fitting == -1 && get_turf(S2) == get_turf(pool) && S2.submerged(), "it drops out through the moon pool under her")
	pilot2.loc = null
	qdel(S2)
	crew.forceMove(get_turf(pool))
	// The probe's people have no species: keep their pace fixed.
	crew.next_calculate_tally = world.time + 100000
	why = pool.diver_out(crew)
	sea_storey_dive_check(isnull(why) && storey_of(crew) == -1 && sea_storey_under(crew) && crew.free_diving, "a crewman drops through the moon pool into the water ([why])")
	sea_storey_dive_check(crew.sea_storey_rise() && !crew.loft_floor && !crew.free_diving && storey_of(crew) == 0, "and climbs back in from below")
	qdel(pool)
	sea_storey_dive_check(isnull(L.moon_pool_refusal()), "without it she may dive again")

	// Foundering on the surface she goes down as a wreck (hull_sea_storeys.dm).
	for (var/turf/T in B.cells())
		for (var/obj/structure/hull_ballast/ballast in T)
			qdel(ballast)
	sea_storey_dive_check(!L.submersible() && !L.dive_storey, "with her ballast gone she is a plain hull on the surface")
	L.depth_disabled = TRUE
	sea_storey_dive_check(L.sea_storey_founder() && C.sea_dived() && !L.dived && L.dive_storey < -1 && crew.aloft_in == C && crew.invisibility >= storey_hide_level(L.dive_storey), "foundering over deep water she settles on the bottom with her crew aboard ([L.dive_storey])")
	var/wreck_storey = L.dive_storey
	// Divers climb aboard her where she lies, and swim out (multiz/storey_sea_works.dm).
	var/turf/beside_door = locate(WD.x + 1, WD.y, 1)
	var/obj/structure/loft/sea_water/beside_water = sea_storey_piece(beside_door, wreck_storey)
	sea_storey_dive_check(beside_water, "open water beside her door at her storey")
	if (beside_water)
		var/mob/living/human/sea_storey_dive_probe/suited/wreck_diver = new(beside_door)
		wreck_diver.next_calculate_tally = world.time + 100000
		wreck_diver.loft_board(beside_water)
		var/mob/living/human/sea_storey_dive_probe/bare_swimmer = new(beside_door)
		bare_swimmer.next_calculate_tally = world.time + 100000
		bare_swimmer.loft_board(beside_water)
		sea_storey_dive_check(!wreck_diver.loft_step(WEST) && !wreck_diver.aloft_in, "her shut door keeps a diver out")
		WD.density = FALSE
		WD.state = TRUE
		sea_storey_dive_check(!bare_swimmer.loft_step(WEST) && !bare_swimmer.aloft_in, "only a sealed diver climbs aboard")
		sea_storey_dive_check(wreck_diver.loft_step(WEST) && wreck_diver.loc == get_turf(WD) && wreck_diver.aloft_in == C && !wreck_diver.loft_floor, "through her open door a diver climbs aboard the wreck")
		sea_storey_dive_check(wreck_diver.sea_dived_step(EAST) && wreck_diver.loc == beside_door && !wreck_diver.aloft_in && storey_of(wreck_diver) == wreck_storey && sea_storey_under(wreck_diver), "and swims back out")
		wreck_diver.loft_leave(null, "moved")
		bare_swimmer.loft_leave(null, "moved")
		qdel(wreck_diver)
		qdel(bare_swimmer)
		WD.density = TRUE
		WD.state = FALSE
	sea_storey_dive_check(L.sea_step_sunk() && L.dive_storey == wreck_storey + 1, "pumped out, she lifts a storey from the bottom")
	for (var/i = 1 to 40)
		if (!L.dive_storey)
			break
		L.sea_step_sunk()
	sea_storey_dive_check(!L.dive_storey && !L.depth_disabled && !C.sea_dived() && !crew.aloft_in && storey_of(crew) == 0, "and breaks the surface with everything back on it")

// A frame-built Scout (ships/submarine_storeys.dm) down the water storeys.
/proc/sea_storey_dive_frame_sub()
	var/obj/structure/vehicleparts/axis/ship/submarine/S = build_submarine(locate(8, 3, 1), "storey boat")
	sea_storey_dive_check(istype(S) && length(S.frames()) == 15 && !S.submerged, "a Scout builds on the open sea")
	if (!istype(S))
		return
	var/obj/structure/vehicleparts/sub_station/station = null
	for (var/obj/structure/vehicleparts/sub_station/ST in world)
		if (ST.boat() == S)
			station = ST
	var/turf/deck = get_turf(station)
	var/mob/living/human/sea_storey_dive_probe/crew = new(deck)
	var/mob/living/human/sea_storey_dive_probe/swimmer = new(locate(20, 5, 1))
	var/obj/structure/vehicleparts/frame/F1 = S.frames()[1]
	var/turf/frame_turf = get_turf(F1)
	var/why = S.depth_refusal(TRUE)
	sea_storey_dive_check(isnull(why), "a stopped Scout over deep water may dive ([why])")
	why = S.change_depth(TRUE)
	sea_storey_dive_check(isnull(why) && S.submerged && S.dive_storey == -1 && S.storey_dived() && F1.z == 1, "she dives to periscope depth on her own level ([why])")
	sea_storey_dive_check(crew.aloft_in == S && F1.aloft_in == S && station.aloft_in == S && storey_of(crew) == SEA_DIVED_STOREY && crew.invisibility >= storey_hide_level(-1) && F1.invisibility >= storey_hide_level(-1), "her frames and crew go aboard, hidden from the surface")
	sea_storey_dive_check(sea_dived_blocks(frame_turf, swimmer) && !sea_dived_blocks(frame_turf, crew) && sea_frame_sub_at(frame_turf) == S, "nobody swims onto the water over her")
	sea_storey_dive_check(deck.outside_air_breathable(crew) == S.air_breathable() && isnull(deck.outside_ambient_c(crew)) && S.boat_zone() == sea_zone_for_storey(-1), "her crew breathe her hull air in her storey's zone")
	sea_storey_dive_check(S.storey_trim(crew, -1) && S.dive_storey == -2 && crew.invisibility >= storey_hide_level(-2), "the ballast station trims her down a storey")
	var/list/lines = S.sonar_lines()
	sea_storey_dive_check(length(lines) >= 2, "her sonar reads along her storey")
	// Under way: ice ahead is nothing to her; what is on the surface ahead is not hit.
	var/obj/structure/engine/internal/E = S.engine
	E.fueltank.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
	E.on = TRUE
	S.anchor = FALSE
	S.moving = TRUE
	S.currentspeed = 1
	var/front = 100
	for (var/obj/structure/vehicleparts/frame/F in S.frames())
		front = min(front, F.y)
	var/turf/ahead = locate(F1.x, front - 1, 1)
	for (var/obj/structure/vehicleparts/frame/F in S.frames())
		var/turf/A = locate(F.x, front - 1, 1)
		A.ChangeTurf(/turf/floor/beach/water/ice/salty/deep)
	var/obj/structure/closet/crate/floating = new(ahead)
	floating.density = TRUE
	sea_storey_dive_check(S.do_vehicle_check() && S.do_move(), "she makes way under the ice")
	var/new_front = 100
	for (var/obj/structure/vehicleparts/frame/F in S.frames())
		new_front = min(new_front, F.y)
	sea_storey_dive_check(new_front == front - 1 && crew.aloft_in == S && get_turf(crew) != deck && !QDELETED(floating) && floating.loc == ahead && !floating.aloft_in, "she moves a tile with her crew and passes under what floats there")
	S.moving = FALSE
	E.on = FALSE
	// Her lock-out hatch onto her water storey (seabed.dm, submarine_storeys.dm).
	var/obj/structure/vehicleparts/frame/ship/steel/submarine/hatch/hatch = locate() in S.frames()
	sea_storey_dive_check(istype(hatch), "she has a lock-out hatch")
	if (istype(hatch))
		var/mob/living/human/sea_storey_dive_probe/suited/suited = new(get_turf(hatch))
		suited.next_calculate_tally = world.time + 100000
		aloft_mark(suited, S)
		var/turf/exit = hatch.lockout_exit()
		sea_storey_dive_check(exit && sea_storey_is_water(exit, S.dive_storey) && !sea_frame_sub_at(exit), "the outer hatch opens onto open water at her storey")
		sea_storey_dive_check(exit && hatch.storey_lock_out(suited, exit) && !suited.aloft_in && storey_of(suited) == S.dive_storey && sea_storey_under(suited) && !suited.free_diving, "a sealed diver locks out into the water beside her")
		sea_storey_dive_check(hatch.lock_in_reach(suited) && isnull(hatch.lock_in_refusal()), "and can reach the outer hatch from the water")
		hatch.storey_lock_in(suited)
		suited.forceMove(get_turf(hatch))
		sea_storey_dive_check(suited.aloft_in == S && !suited.loft_floor && storey_of(suited) == SEA_DIVED_STOREY, "and locks back in aboard her")
		sea_storey_dive_check(isnull(hatch.escape_refusal()) && hatch.escape_surface() == exit && hatch.escape_zone() == sea_zone_for_storey(S.dive_storey), "from shallow water her crew can make a free ascent ([hatch.escape_refusal()])")
		exit.ChangeTurf(/turf/floor/beach/water/ice/salty/deep)
		sea_storey_dive_check(findtext(hatch.escape_refusal(), "Ice"), "ice over the hatch stops a free ascent")
		exit.ChangeTurf(/turf/floor/beach/water/deep/saltwater)
		aloft_unmark(suited)
		suited.loc = null
		qdel(suited)
	// Torpedoes and anti-submarine gear at her storey (torpedo_storeys.dm).
	var/datum/craft/sub_craft = craft_of_axis(S)
	var/turf/sub_turf = null
	for (var/obj/structure/vehicleparts/frame/F in S.frames())
		var/turf/FT = get_turf(F)
		if (FT && is_liquid_water(FT) && !istype(FT, /turf/floor/beach/water/ice))
			sub_turf = FT
			break
	sea_storey_dive_check(sub_craft && !torpedo_craft_on(sub_turf, 0) && torpedo_craft_on(sub_turf, S.dive_storey) == sub_craft && !torpedo_craft_on(sub_turf, S.dive_storey - 1), "a torpedo just under the surface runs over her; one at her storey strikes her")
	sea_storey_dive_check(isnull(depth_charge_drop_problem(sub_turf)), "a depth charge can go over the side above her ([depth_charge_drop_problem(sub_turf)])")
	var/obj/structure/hydrophone/phone = new(locate(F1.x, F1.y + 6, 1))
	phone.anchored = TRUE
	var/list/heard = phone.hydrophone_lines()
	sea_storey_dive_check(length(heard) == 1 && findtext(heard[1], "boat"), "a hydrophone on her level hears her ([json_encode(heard)])")
	qdel(phone)
	var/obj/structure/naval_mine/torpedo/fish = new(sub_turf)
	fish.run_by_timer = FALSE
	fish.run_from_sub(S)
	sea_storey_dive_check(fish.run_storey == S.dive_storey && fish.storey_fitting == S.dive_storey, "a torpedo fired at her depth runs at her storey")
	sea_storey_dive_check(fish.strike_here() && QDELETED(fish), "and strikes a hull at that storey")
	var/obj/effect/depth_charge_sinking/charge = depth_charge_sink(sub_turf, FALSE)
	sea_storey_dive_check(charge && charge.burst() == 1, "a depth charge bursts against her down the water column")
	// Locking out through a torpedo tube in her bow.
	var/turf/bow = null
	for (var/obj/structure/vehicleparts/frame/F in S.frames())
		var/turf/ahead_of = get_step(F, S.dir)
		if (ahead_of && submarine_at(ahead_of) != S && sea_column_water(get_turf(F)))
			bow = get_turf(F)
			break
	sea_storey_dive_check(bow, "she has a bow section")
	if (bow)
		var/obj/structure/torpedo_tube/tube = new(bow)
		tube.anchored = TRUE
		aloft_mark(tube, S)
		var/turf/tube_out = tube.tube_exit()
		sea_storey_dive_check(tube_out && sea_storey_is_water(tube_out, S.dive_storey), "her tube opens onto the water ahead of her bow at her storey")
		var/mob/living/human/sea_storey_dive_probe/suited/swimmer2 = new(bow)
		swimmer2.next_calculate_tally = world.time + 100000
		aloft_mark(swimmer2, S)
		sea_storey_dive_check(tube_out && tube.tube_storey_lock_out(swimmer2, S, tube_out) && !swimmer2.aloft_in && storey_of(swimmer2) == S.dive_storey && sea_storey_under(swimmer2), "a sealed diver locks out through the tube")
		sea_storey_dive_check(tube.tube_lock_in_reach(swimmer2, S), "and reaches its breech from the water")
		tube.tube_storey_lock_in(swimmer2, S)
		swimmer2.forceMove(bow)
		sea_storey_dive_check(swimmer2.aloft_in == S && !swimmer2.loft_floor && storey_of(swimmer2) == SEA_DIVED_STOREY, "and locks back in through it")
		aloft_unmark(swimmer2)
		swimmer2.loc = null
		qdel(swimmer2)
		aloft_unmark(tube)
		qdel(tube)
	why = S.depth_refusal(FALSE)
	sea_storey_dive_check(findtext(why, "periscope depth"), "she surfaces from periscope depth ([why])")
	S.storey_trim(crew, 1)
	why = S.depth_refusal(FALSE)
	sea_storey_dive_check(findtext(why, "ice") || findtext(why, "above"), "ice or something over her keeps her down ([why])")
	qdel(floating)
	for (var/obj/structure/vehicleparts/frame/F in S.frames())
		var/turf/A = get_turf(F)
		if (istype(A, /turf/floor/beach/water/ice))
			A.ChangeTurf(/turf/floor/beach/water/deep/saltwater)
	why = S.change_depth(FALSE)
	sea_storey_dive_check(isnull(why) && !S.submerged && !S.dive_storey && !crew.aloft_in && !F1.aloft_in && crew.invisibility == 0 && !sea_frame_sub_at(get_turf(F1)), "she surfaces with everything back on the surface ([why])")

// Lines on the seabed storey (multiz/storey_sea_works.dm, slice 4a).
/proc/sea_storey_dive_seabed_works()
	// Two neighbouring tiles where the bottom drops a storey.
	var/turf/near = null
	var/turf/far = null
	for (var/x = 3 to 25)
		var/turf/A = locate(x, 9, 1)
		var/turf/N = locate(x + 1, 9, 1)
		if (sea_seabed_storey(A) && sea_seabed_storey(N) && sea_seabed_storey(A) != sea_seabed_storey(N))
			near = A
			far = N
			break
	sea_storey_dive_check(near && far, "the bottom drops a storey somewhere along the row")
	if (!near)
		return
	var/near_bed = sea_seabed_storey(near)
	var/far_bed = sea_seabed_storey(far)
	// What lies in the water storeys stays put under a ship.
	var/mob/living/human/sea_storey_dive_probe/diver = new(near)
	diver.next_calculate_tally = world.time + 100000
	diver.loft_board(sea_storey_piece(near, near_bed))
	sea_storey_dive_check(storey_of(diver) == near_bed && storey_in_open_water(diver) && !diver.craft_cargo(), "a diver on the bottom is not carried by a ship over him")
	var/obj/item/stack/material/wood/plank = new(near)
	plank.loft_item_put_up(near_bed)
	var/obj/item/stack/material/wood/deck_plank = new(near)
	sea_storey_dive_check(!plank.craft_cargo() && deck_plank.craft_cargo(), "nor is a thing on the bottom; a thing on the surface is")
	// Laying cable from under the water.
	sea_storey_dive_check(findtext(sea_storey_cable_refusal(near, -1), "drifts") && isnull(sea_storey_cable_refusal(near, near_bed)), "cable goes only on the bottom")
	var/obj/structure/cable/bare = new(near)
	bare.storey_fitting_put(near_bed)
	sea_storey_dive_check(cable_shorted(bare) && !bare.conducts(), "bare cable on the bottom shorts out")
	qdel(bare)
	var/obj/structure/cable/subsea/west = new(near)
	west.storey_fitting_put(near_bed)
	west.set_cable_shape(WEST, EAST)
	var/obj/structure/cable/subsea/east = new(far)
	east.storey_fitting_put(far_bed)
	east.set_cable_shape(WEST, EAST)
	east.link_end_neighbors()
	sea_storey_dive_check(!cable_shorted(west) && (west in east.connections) && (east in west.connections), "subsea cable on the bottom meets across a drop ([near_bed] to [far_bed])")
	sea_storey_dive_check(!west.craft_cargo(), "and a ship sailing over it leaves it there")
	// The surface piece feeds the bottom piece on the same tile.
	var/obj/structure/cable/subsea/top = new(near)
	top.set_cable_shape(NORTH, SOUTH)
	top.cable_laid(null)
	sea_storey_dive_check((west in top.riser_links) && (top in west.riser_links), "subsea cable on the surface feeds the bottom under it")
	// A trawl snags only the bottom.
	sea_storey_dive_check(subsea_seabed_under(near) == near && subsea_cable_trawled(near) == 1 && west.severed && !top.severed, "a trawl snags the cable on the bottom, not the one at the surface")
	// The drum pays out onto the bottom.
	var/turf/drum_at = locate(near.x, 8, 1)
	var/obj/structure/subsea_cable_drum/drum = new(drum_at)
	drum.stored = 10
	drum.paying = TRUE
	drum.run_start = drum.seabed_below()
	var/turf/drum_to = locate(near.x + 3, 8, 1)
	var/laid = drum.lay_to(drum_to)
	var/on_bottom = 0
	for (var/x = near.x + 1 to near.x + 3)
		var/turf/T = locate(x, 8, 1)
		for (var/obj/structure/cable/subsea/C in T)
			if (C.storey_fitting == sea_seabed_storey(T))
				on_bottom++
	sea_storey_dive_check(drum.run_start == drum_at && laid == 3 && on_bottom == 3, "the drum pays its run out along the bottom ([laid], [on_bottom])")
	// Cargo washed overboard sinks to the bottom of its tile.
	var/obj/structure/flotsam/cargo/F = new(far)
	var/obj/item/stack/material/wood/lost = new(F)
	sea_cargo_sink(F)
	var/obj/structure/flotsam/cargo/F2 = new(near)
	var/obj/structure/closet/crate/box = new(F2)
	sea_cargo_sink(F2)
	sea_storey_dive_check(lost.loc == far && lost.loft_item && lost.invisibility == storey_hide_level(far_bed) && box.loc == near && box.storey_fitting == near_bed, "cargo washed overboard lies on the bottom")
	// Anything else that sinks comes to rest there too; what is down there stays.
	var/obj/item/weapon/wrench/dropped = new(far)
	sea_storey_dive_check(sea_storey_sinks_to_bottom(dropped, far) && dropped.invisibility == storey_hide_level(far_bed) && sea_storey_sinks_to_bottom(east, far) && east.storey_fitting == far_bed, "a thing dropped in deep water sinks to the bottom; cable on the bottom stays")
	// A marker buoy's line runs down to the bottom of its tile.
	var/turf/buoy_at = locate(far.x, 6, 1)
	var/obj/structure/buoy/marker/buoy = new(buoy_at)
	var/mob/living/human/sea_storey_dive_probe/suited/line_diver = new(locate(far.x - 1, 6, 1))
	line_diver.next_calculate_tally = world.time + 100000
	var/mob/living/human/sea_storey_dive_probe/unsuited = new(locate(far.x + 1, 6, 1))
	unsuited.next_calculate_tally = world.time + 100000
	var/buoy_bed = sea_seabed_storey(buoy_at)
	sea_storey_dive_check(buoy.over_seabed() && findtext(buoy.line_storeys_text(), "[-buoy_bed] storey"), "a marker buoy over deep water marks the bottom below ([buoy.line_storeys_text()])")
	sea_storey_dive_check(findtext(buoy.line_down_refusal(unsuited), "sealed diving suit") && isnull(buoy.line_down_refusal(line_diver)), "only a sealed diver goes down its line ([buoy.line_down_refusal(line_diver)])")
	sea_storey_dive_check(buoy.line_down_finish(line_diver) && line_diver.loc == buoy_at && storey_of(line_diver) == buoy_bed && istype(sea_storey_under(line_diver), /obj/structure/loft/sea_water/seabed) && !line_diver.free_diving, "and reaches the bottom at the foot of the line")

/world/New()
	OpenPort("none")
	try
		sea_storey_dive_check(!world.port, "fixture has no listening port")
		sea_storey_dive_probe()
		sea_storey_dive_frame_sub()
		sea_storey_dive_seabed_works()
	catch (var/exception/e)
		sea_storey_dive_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sea_storey_dive_failures, "runtime_error" = sea_storey_dive_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
