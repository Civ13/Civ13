// Sol Zero survival, mining, tech unlock, hydroponics, hose and beacon loop probe
// (code/modules/landing_party/, code/modules/space/surface_mining.dm, rocks.dm, hydroponics.dm).
// Run via tests/ecology_spawning/run_linux.py or Windows headless dd.exe probe runner.
/world
	hub = ""
	hub_password = ""
	maxx = 28
	maxy = 24
	maxz = 1
	turf = /turf/floor/dirt/dust/regolith
	area = /area/caribbean/nomads/barren
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/surv_failures = 0
var/surv_runtimes = 0

/world/Error(exception/e)
	surv_runtimes++
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/surv_check(condition, label)
	if (!condition)
		surv_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/mob/living/human/surv_probe/New()
	species = new /datum/species/human
/mob/living/human/surv_probe/Life()
	return
/mob/living/human/surv_probe/pressure_suit_sealed()
	return FALSE

/// Lightweight mock cable that supplies fixed power for probe checks.
/obj/structure/cable/surv_mock
	powerflow = 100
	currentflow = 0
	rebuild_time = 0

/obj/structure/cable/surv_mock/conducts()
	return TRUE

/obj/structure/cable/surv_mock/rebuild_supply(obj/requester = null, req_need = 0)
	rebuild_time = world.time
	if (requester)
		power_consumers[requester] = req_need
	return TRUE

/obj/structure/cable/surv_mock/reservation_engines_running()
	return TRUE

/proc/surv_put(path, x, y)
	var/obj/item/stack/printed/P = new path(null, 1)
	return P.place_on(locate(x, y, 1))

/proc/surv_connect_mock_power(obj/structure/S)
	var/obj/structure/cable/surv_mock/CB = new(get_turf(S))
	SET_LAZY_ON(S, powersource, CB)
	CB.connections |= S
	return CB

/proc/surv_tech_checks()
	var/mob/living/human/surv_probe/H = new(locate(4, 4, 1))
	H.original_job_title = "Lander crew"
	H.civilization = "none"
	H.setStat("crafting", 110)
	surv_check(map.ordinal_age == 9 && map.default_research >= 240, "Sol Zero runs at era 9 with full spaceflight research")
	surv_check(crafting_recipe_allowed(H, "/obj/structure/drill/regolith_rig"), "Lander crew can craft regolith drill rig")
	surv_check(crafting_recipe_allowed(H, "/obj/structure/reagent_dispensers/ice_melter"), "Lander crew can craft ice melter")
	surv_check(crafting_recipe_allowed(H, "/obj/structure/life_support/electrolyser"), "Lander crew can craft electrolyser")
	surv_check(crafting_recipe_allowed(H, "/obj/structure/life_support/water_recycler"), "Lander crew can craft water recycler")
	surv_check(crafting_recipe_allowed(H, "/obj/structure/reagent_dispensers/propellant_plant/methalox"), "Lander crew can craft methalox plant")
	surv_check(crafting_recipe_allowed(H, "/obj/item/rover_kit"), "Lander crew can craft packed Lodge rover")
	surv_check(crafting_recipe_allowed(H, "/obj/item/transfer_hose"), "Lander crew can craft transfer hose")
	surv_check(crafting_recipe_allowed(H, "/obj/structure/bulk_tank"), "Lander crew can craft bulk tank")
	surv_check(islist(loom_catalog("hydroponics")), "Lander crew can print hydroponics tray kits on the Loom")
	surv_check(civ_generation_can_build(H, /obj/structure/civ_generator/solar/panel), "Lander crew with crafting 110 can build solar panels")
	var/material/steel_mat = get_material_by_name("steel")
	if (steel_mat)
		var/list/recs = steel_mat.get_recipes_civs(H, TRUE)
		surv_check(length(recs) > 0, "Lander crew gets steel material recipes via map.nomad_role()")
	qdel(H)

/proc/surv_mining_and_refining_checks()
	var/mob/living/human/surv_probe/H = new(locate(5, 8, 1))
	H.loc = locate(5, 8, 1)
	H.may_do_after = TRUE
	var/obj/item/weapon/material/pickaxe/steel/pick = new(H)
	H.r_hand = pick
	H.hand = 0
	if (H.get_active_hand() != pick)
		H.hand = 1

	// Surface Mars ice harvesting and depletion to crater regolith.
	var/turf/ice_t = locate(6, 8, 1)
	ice_t = ice_t.ChangeTurf(/turf/floor/beach/water/ice, FALSE, FALSE)
	var/turf/floor/beach/water/ice/IT = ice_t
	IT.barren_ice_remaining = 2
	surv_check(IT.barren_ice_harvest(pick, H), "pickaxe harvests Martian water ice")
	var/obj/item/stack/ore/ice/ice_drop = locate() in locate(5, 8, 1)
	surv_check(istype(ice_drop) && ice_drop.amount == 2, "ice harvest yields 2 water ice chunks")
	surv_check(istype(locate(6, 8, 1), /turf/floor/dirt/dust/regolith/crater), "depleted Mars ice turns into crater regolith")
	if (ice_drop)
		qdel(ice_drop)

	// Basalt mining yields stone, iron and copper ore.
	var/turf/rock_t = locate(6, 9, 1)
	var/obj/structure/wild/rock/basalt/B = new(rock_t)
	surv_check(B.barren_mine(pick, H) && QDELETED(B), "pickaxe breaks Martian basalt")
	var/obj/item/stack/ore/iron/fe = locate() in rock_t
	var/obj/item/stack/ore/copper/cu = locate() in rock_t
	var/obj/item/stack/material/stone/st = locate() in rock_t
	surv_check(istype(fe) && fe.amount >= 4 && istype(cu) && cu.amount >= 2 && istype(st) && st.amount >= 3, "basalt drops iron ore, copper ore and stone")

	// Copper ore electric sintering on unfolded Loom.
	var/obj/structure/print_loom/L = new(locate(5, 10, 1))
	L.unfold(SOUTH)
	L.charge = 100
	H.loc = locate(5, 9, 1)
	cu.loc = H
	H.r_hand = cu
	H.l_hand = cu
	L.sinter_copper(cu, H)
	var/obj/item/stack/material/copper/cu_sheet = locate() in L.out_turf()
	surv_check(istype(cu_sheet) && cu_sheet.amount >= 2 && L.charge < 100, "unfolded Loom electrically sinters copper ore into copper sheets")
	if (cu_sheet)
		qdel(cu_sheet)
	if (fe)
		qdel(fe)
	if (st)
		qdel(st)
	qdel(L)
	H.r_hand = null
	H.l_hand = null
	qdel(pick)
	qdel(H)

/proc/surv_hose_chain_checks()
	// ice_melter (water out) -> electrolyser (water in, powered oxygen out) -> air_unit (oxygen in).
	var/obj/structure/reagent_dispensers/ice_melter/M = new(locate(10, 5, 1))
	var/obj/structure/cable/surv_mock/cm = surv_connect_mock_power(M)
	var/obj/item/stack/ore/ice/ice = new(locate(10, 5, 1), 5)
	surv_check(M.melt_ice(ice) == 5 && M.hose_fits() && M.hose_kind() == "water" && M.hose_level("water") == 100, "powered ice melter melts ice and exposes water hose source")
	var/obj/structure/life_support/electrolyser/E = new(locate(12, 5, 1))
	var/obj/structure/cable/surv_mock/ce = surv_connect_mock_power(E)
	var/obj/item/transfer_hose/H1 = new(locate(12, 5, 1))
	SET_WEAK_ON(H1, source, M)
	surv_check(E.hose_fits() && !H1.refusal(M, E) && H1.start(E), "transfer hose couples ice melter to electrolyser")
	H1.pump()
	H1.pump()
	surv_check(E.water >= 20 && M.hose_level("water") <= 80, "hose transfers melted water into electrolyser ([E.water])")
	H1.stop(null)
	surv_check(E.hose_kind() == "oxygen" && E.hose_level("oxygen") >= 40, "powered electrolyser with water exposes oxygen hose output")
	var/obj/structure/life_support/air_unit/AU = new(locate(14, 5, 1))
	AU.bottle = 100
	H1.forceMove(locate(14, 5, 1))
	SET_WEAK_ON(H1, source, E)
	surv_check(!H1.refusal(E, AU) && H1.start(AU), "transfer hose couples electrolyser oxygen output to air unit")
	H1.pump()
	surv_check(AU.bottle >= 110 && E.water < 20, "electrolyser feeds oxygen by hose into air unit ([AU.bottle])")
	H1.stop(null)

	// water_recycler hose source.
	var/obj/structure/life_support/water_recycler/WR = new(locate(10, 7, 1))
	WR.water = 50
	surv_check(WR.hose_fits() && WR.hose_kind() == "water" && WR.hose_level("water") == 50, "water recycler exposes reclaimed water to transfer hoses")
	WR.hose_move("water", -15)
	surv_check(WR.water == 35, "water recycler hose_move deducts drawn water")
	qdel(H1)
	qdel(AU)
	qdel(E)
	qdel(M)
	qdel(WR)
	qdel(cm)
	qdel(ce)
	if (ice && !QDELETED(ice))
		qdel(ice)

/proc/surv_room_hydro_beacon_checks()
	// Build a 3x3 printed room at (16..18, 12..14) with walls around it and an air unit.
	for (var/x in 16 to 18)
		for (var/y in 12 to 14)
			surv_put(/obj/item/stack/printed/floor, x, y)
	for (var/y in 12 to 14)
		surv_put(/obj/item/stack/printed/wall, 15, y)
		surv_put(/obj/item/stack/printed/wall, 19, y)
	for (var/x in 16 to 18)
		surv_put(/obj/item/stack/printed/wall, x, 15)
		surv_put(/obj/item/stack/printed/wall, x, 11)
	// Roof only the interior first, leaving room unpressurized (empty vacuum under roof!).
	for (var/x in 16 to 18)
		for (var/y in 12 to 14)
			surv_put(/obj/item/stack/printed/roof, x, y)
	compartment_flush()
	var/turf/mid = locate(17, 13, 1)

	// Hydroponics tray under roof in Martian vacuum MUST fail weather_exposure!
	var/obj/structure/hydroponics_tray/T = new(locate(16, 13, 1))
	surv_check(!!T.weather_exposure(), "hydroponics tray under bare roof in Martian vacuum is exposed ([T.weather_exposure()])")

	// Colony beacon refuses activation before room is breathable.
	var/obj/structure/colony_beacon/CB = new(locate(18, 13, 1))
	var/obj/structure/cable/surv_mock/cb_wire = surv_connect_mock_power(CB)
	var/mob/living/human/surv_probe/H = new(mid)
	H.loc = mid
	CB.attack_hand(H)
	surv_check(!CB.active, "colony beacon refuses activation in unpressurized room")

	// Pressurize the room with an air unit.
	var/obj/structure/life_support/air_unit/U = surv_put(/obj/item/stack/printed/air_unit, 17, 14)
	compartment_flush()
	var/datum/compartment/R = compartment_at(mid)
	for (var/i in 1 to 75)
		R.settled_at -= 10
		R.air()
	U.look()
	surv_check(mid.outside_air_breathable() && mid.outside_ambient_c() >= 10, "printed room reaches breathable warm air")
	surv_check(!T.weather_exposure(), "hydroponics tray is sheltered once printed room is pressurized and warm")

	// Colony beacon activates once room is sealed, breathable and powered.
	CB.attack_hand(H)
	surv_check(CB.active, "colony beacon activates inside sealed powered room")
	qdel(cb_wire)
	qdel(CB)
	qdel(T)
	qdel(U)
	qdel(H)

/proc/surv_run_checks()
	try
		surv_tech_checks()
		surv_mining_and_refining_checks()
		surv_hose_chain_checks()
		surv_room_hydro_beacon_checks()
	catch(var/exception/e)
		surv_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = surv_failures, "runtime_error" = surv_runtimes > 0, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		populate_material_list()
		build_research_tree()
		map = new /obj/map_metadata/nomads/barren/landing_party
		fcopy('config/crafting/material_recipes_global.txt', "config/crafting/material_recipes_global.txt")
		load_recipes()
		start_timers()
	catch(var/exception/e)
		surv_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		surv_run_checks()
