// Native probe for water storage and treatment (code/modules/1713/water_treatment.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/water_treatment/probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 16
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/wt_probe/New()
	return
var/wt_failures = 0
var/wt_checks = 0
var/wt_runtime_error = FALSE
/proc/wt_check(condition, label)
	wt_checks++
	if (!condition)
		wt_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	wt_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/wt_probe
		Master.start_timer_loop()
		wt_probe_checks()
	catch(var/exception/e)
		wt_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = wt_checks, "failures" = wt_failures, "runtime_error" = wt_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/wt_poo(turf/T)
	return new /obj/item/weapon/reagent_containers/food/snacks/poo(T)

/datum/fluid_network/wt_test

/proc/wt_probe_checks()
	map.persistence = TRUE

	// A water tower feeds sinks on its network with no pump.
	var/obj/structure/fluid_tank/water_tower/WT = new /obj/structure/fluid_tank/water_tower(locate(2, 2, 1))
	var/obj/structure/sink/S = new /obj/structure/sink(locate(3, 2, 1))
	S.volume = 0
	wt_check(WT.reagents.maximum_volume == 4000 && WT.icon_state == "water_tower_low", "a new water tower holds 4000 and shows low")
	wt_check(WT.fluid_demand("water") == 4000 && WT.fluid_demand("fuel") == 0, "a water tower takes only water")
	WT.reagents.add_reagent("water", 2000)
	WT.update_icon()
	wt_check(WT.icon_state == "water_tower", "a filled tower shows full")
	var/datum/fluid_network/N = new
	N.members = list(WT, S)
	var/moved = N.network_step()
	wt_check(moved == 15 && S.volume == 15 && WT.reagents.get_reagent_amount("water") == 1985, "the tower feeds the sink by gravity with no pump ([moved], [S.volume])")

	// A chlorinator kills germs from an intake.
	var/obj/structure/water_chlorinator/CL = new /obj/structure/water_chlorinator(locate(4, 2, 1))
	N.members = list(CL)
	wt_check(!N.kill_germs(1), "an empty chlorinator kills nothing")
	var/obj/item/weapon/reagent_containers/glass/bucket/B = new /obj/item/weapon/reagent_containers/glass/bucket(CL.loc)
	B.reagents.add_reagent("bleach", 10)
	B.reagents.add_reagent("water", 10)
	CL.attackby(B, null)
	wt_check(CL.charge() == 10 && B.reagents.get_reagent_amount("water") == 10 && CL.icon_state == "chlorinator_on", "bleach charges the chlorinator and the water stays in the bucket")
	wt_check(N.kill_germs(1) && CL.charge() < 10, "a charged chlorinator kills germs and spends bleach ([CL.charge()])")
	var/before = CL.charge()
	wt_check(!CL.dose(before + 1) && CL.charge() == before, "a chlorinator short of a full dose spends nothing ([CL.charge()])")
	wt_check(CL.fluid_demand("chlorine") > 0 && CL.fluid_demand("water") == 0, "a chlorinator takes chlorine from the pipes but no water")

	// A slow sand filter cleans foul water until it chokes.
	var/obj/structure/aqueduct/sand_filter/F = new /obj/structure/aqueduct/sand_filter(locate(6, 6, 1))
	wt_check(!F.treats_water(TRUE) && F.scum == 1, "a sand filter cleans foul water")
	wt_check(!F.treats_water(TRUE) && F.scum == 1, "it counts one minute of scum per flow")
	wt_check(!F.treats_water(FALSE) && F.scum == 1, "clean water adds no scum")
	F.scum = 120
	F.aqueduct_update_icon()
	wt_check(F.treats_water(TRUE) && F.icon_state == "sand_filter_clogged", "a choked filter lets foul water through")
	var/obj/structure/aqueduct/channel/CH = new /obj/structure/aqueduct/channel(locate(6, 7, 1))
	wt_check(CH.treats_water(TRUE) && !CH.treats_water(FALSE), "a plain channel carries water as it came")

	// Leach fields speed a septic tank and foul wells near them.
	var/obj/structure/sewer_piece/cesspit/septic/ST = new /obj/structure/sewer_piece/cesspit/septic(locate(10, 4, 1))
	wt_check(ST.digest_speed() == 1, "a septic tank alone digests at its own pace")
	var/obj/structure/septic_leach_field/L1 = new /obj/structure/septic_leach_field(locate(11, 4, 1))
	new /obj/structure/septic_leach_field(locate(9, 4, 1))
	new /obj/structure/septic_leach_field(locate(10, 5, 1))
	wt_check(ST.digest_speed() == 3, "leach fields beside it speed it up, at most three times ([ST.digest_speed()])")
	ST.waste = 10
	ST.digested_at = world.realtime - 6000 * 3.5 // realtime is a coarse float
	ST.digest()
	wt_check(ST.waste == 7, "with fields it digests three loads in half an hour ([ST.waste])")
	var/obj/structure/sink/well/W = new /obj/structure/sink/well(locate(13, 4, 1))
	wt_check(leach_field_fouls_near(W) && sewer_fouls_near(W), "a well two tiles from a working leach field is fouled")
	ST.waste = 0
	wt_check(!L1.working_tank() && !leach_field_fouls_near(W), "an empty tank's field fouls nothing")

	// A sewage works beside a settling tank digests its sludge and treats its overflow.
	for (var/y in 1 to 12)
		var/turf/R = locate(16, y, 1)
		R.ChangeTurf(/turf/floor/beach/water/deep)
	var/obj/structure/sewer_piece/drain/stone/O = new /obj/structure/sewer_piece/drain/stone(locate(15, 9, 1))
	O.clog_chance = 0
	O.sewer_update_icon()
	var/obj/structure/sewer_settling_tank/SET = new /obj/structure/sewer_settling_tank(O.loc)
	var/obj/structure/toilet/T = new /obj/structure/toilet(locate(14, 9, 1))
	T.water_store = 100000
	SET.sludge = 60
	O.last_waste = -100000
	wt_check(T.flush_waste(wt_poo(T.loc)) && O.recently_fouled(), "a full settling tank alone lets waste foul the river")
	var/obj/structure/sewage_works/trickling_filter/TF = new /obj/structure/sewage_works/trickling_filter(locate(15, 10, 1))
	wt_check(TF.served_tank() == SET && SET.sewage_works() == TF && TF.icon_state == "trickling_filter_on", "a trickling filter beside the tank serves it")
	O.last_waste = -100000
	SET.digested_at = world.realtime
	wt_check(T.flush_waste(wt_poo(T.loc)) && !O.recently_fouled(), "with a trickling filter a full tank's overflow is treated")
	SET.digested_at = world.realtime - 18000 * 2.5
	SET.sewage_digest()
	wt_check(SET.sludge == 58, "a trickling filter digests a load each half hour ([SET.sludge])")
	var/obj/structure/sewage_works/aeration_basin/AB = new /obj/structure/sewage_works/aeration_basin(locate(14, 10, 1))
	wt_check(!AB.working() && SET.sewage_works() == TF, "an unpowered aeration basin does nothing")
