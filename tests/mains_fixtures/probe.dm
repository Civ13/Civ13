// Native probe for household fixtures on the water mains (code/modules/1713/mains_fixtures.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/mains_fixtures/probe.dm 300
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
/obj/map_metadata/mains_probe/New()
	return
var/mains_failures = 0
var/mains_checks = 0
var/mains_runtime_error = FALSE
/proc/mains_check(condition, label)
	mains_checks++
	if (!condition)
		mains_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	mains_runtime_error = TRUE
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
		map = new /obj/map_metadata/mains_probe
		Master.start_timer_loop()
		mains_probe_checks()
	catch(var/exception/e)
		mains_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = mains_checks, "failures" = mains_failures, "runtime_error" = mains_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/mains_poo(turf/T)
	return new /obj/item/weapon/reagent_containers/food/snacks/poo(T)

/proc/mains_probe_checks()
	// Off settlement maps nothing changes.
	map.persistence = FALSE
	var/obj/structure/sink/S0 = new /obj/structure/sink(locate(1, 1, 1))
	var/obj/structure/toilet/T0 = new /obj/structure/toilet(locate(2, 1, 1))
	mains_check(!S0.on_mains() && !T0.on_mains(), "fixtures are not on the mains off settlement maps")
	mains_check(T0.flush_waste(mains_poo(T0.loc)), "a toilet flushes with no water off settlement maps")
	S0.volume = 10
	S0.mains_sink_wash()
	mains_check(S0.volume == 10, "washing at a sink costs nothing off settlement maps")
	qdel(S0)
	qdel(T0)

	map.persistence = TRUE
	// Which fixtures are on the mains.
	var/obj/structure/sink/S = new /obj/structure/sink(locate(4, 4, 1))
	var/obj/structure/sink/well/W = new /obj/structure/sink/well(locate(12, 10, 1))
	var/obj/structure/toilet/pit_latrine/PL = new /obj/structure/toilet/pit_latrine(locate(14, 10, 1))
	var/obj/structure/toilet/pit_latrine/floorgrate/FG = new /obj/structure/toilet/pit_latrine/floorgrate(locate(15, 10, 1))
	var/obj/structure/shower/piped/PS = new /obj/structure/shower/piped(locate(16, 10, 1))
	mains_check(S.on_mains() && !W.on_mains() && !PL.on_mains() && !FG.on_mains() && !PS.on_mains(), "sinks are on the mains; wells, pits, grates and piped showers are not")
	mains_check(S.aqueduct_joins() && !W.aqueduct_joins(), "aqueduct channels draw their branch to a sink on the mains")

	// A sink fills only from its pipes and holds at most a basin.
	S.volume = 2000
	S.refill()
	mains_check(S.volume == 200, "a saved sink full of spring water is cut to what a mains sink holds ([S.volume])")
	S.volume = 0
	S.refill()
	mains_check(S.volume == 0, "a sink on the mains does not refill by itself")
	var/obj/structure/aqueduct/channel/C = new /obj/structure/aqueduct/channel(locate(4, 5, 1))
	C.wet = TRUE
	mains_check(aqueduct_feed(S, C) && S.volume == 200 && !S.dirty, "a wet aqueduct beside a sink fills it")
	mains_check(!aqueduct_feed(S, C), "a full sink takes no more from the aqueduct")
	S.volume = 0
	C.foul = TRUE
	aqueduct_feed(S, C)
	mains_check(S.dirty, "foul aqueduct water leaves the sink dirty")
	C.foul = FALSE
	mains_check(!S.feeds_station_water(), "a sink on the mains is not a running water feed for stations")
	mains_check(S.fluid_demand_tier() == FLUID_TIER_SINK && S.fluid_demand("water") == 0, "a full sink is a pipe sink that wants nothing")
	S.volume = 150
	S.dirty = FALSE
	mains_check(S.fluid_demand("water") == 50 && S.fluid_receive("water", 80, null) == 50 && S.volume == 200 && !S.dirty, "a pumped pipe tops a sink up with clean water")

	mains_check(S.fluid_demand("cholera") == 1 && S.fluid_receive("cholera", 3, null) == 1 && S.dirty, "germs piped from a dirty river leave the sink dirty")
	S.volume = 0
	mains_check(S.fluid_receive("water", 50, null) == 50 && !S.dirty && S.fluid_demand("cholera") == 1, "clean piped water into an empty basin starts it clean")
	// Using it drains the water; without a drain it runs onto the floor.
	S.volume = 200
	for (var/i in 1 to 6)
		S.mains_sink_wash()
	mains_check(S.volume == 170, "six washes use 30 units ([S.volume])")
	mains_check(locate(/obj/effect/flooding) in S.loc, "a sink with no drain spills onto the floor")

	// With a drain the used water goes to a septic tank, a load per 100 units.
	var/obj/structure/sewer_piece/drain/stone/D1 = new /obj/structure/sewer_piece/drain/stone(locate(5, 4, 1))
	D1.clog_chance = 0
	var/obj/structure/sewer_piece/cesspit/septic/ST = new /obj/structure/sewer_piece/cesspit/septic(locate(6, 4, 1))
	for (var/obj/effect/flooding/F in S.loc)
		qdel(F)
	S.greywater = 0
	S.volume = 200
	S.mains_discharge(100)
	mains_check(ST.waste == 1 && S.greywater == 0 && !(locate(/obj/effect/flooding) in S.loc), "100 units of washing water make one load in the septic tank ([ST.waste])")
	S.mains_discharge(60)
	mains_check(ST.waste == 1 && S.greywater == 60, "part of a load waits in the trap")
	ST.waste = ST.capacity
	ST.digested_at = world.realtime
	S.mains_discharge(60)
	mains_check(locate(/obj/effect/flooding) in S.loc, "a sink backs up onto the floor when its septic tank is full")
	ST.waste = 0
	ST.sewer_update_icon()

	// Washing water down an outfall fouls nothing.
	for (var/y in 1 to 12)
		var/turf/R = locate(16, y, 1)
		R.ChangeTurf(/turf/floor/beach/water/deep)
	var/obj/structure/sink/S2 = new /obj/structure/sink(locate(14, 2, 1))
	var/obj/structure/sewer_piece/drain/stone/O = new /obj/structure/sewer_piece/drain/stone(locate(15, 2, 1))
	O.clog_chance = 0
	O.sewer_update_icon()
	O.last_waste = -100000
	mains_check(O.outfall_dir() == EAST, "the probe drain spills into the river")
	S2.mains_discharge(100)
	mains_check(!O.recently_fouled(), "washing water down an outfall does not foul the river")

	// A toilet needs water in its cistern to flush.
	var/obj/structure/toilet/T = new /obj/structure/toilet(locate(7, 4, 1))
	mains_check(T.on_mains() && T.aqueduct_joins() && T.water_store == 0, "a new toilet on the mains has a dry cistern")
	var/obj/item/V = mains_poo(T.loc)
	mains_check(!T.flush_waste(V) && !QDELETED(V) && V.loc == T.loc && ST.waste == 0, "a dry toilet will not flush")
	qdel(V)
	var/obj/item/weapon/reagent_containers/glass/bucket/B = new /obj/item/weapon/reagent_containers/glass/bucket(T.loc)
	B.reagents.add_reagent("water", 25)
	mains_check(T.station_water_pour(B, null) && T.water_store == 25, "a bucket fills the cistern")
	mains_check(T.flush_waste(mains_poo(T.loc)) && T.water_store == 15 && ST.waste == 1, "a filled toilet flushes into the septic tank and uses its water")
	T.mains_half_flush(6)
	mains_check(T.water_store == 11 && T.greywater == 10, "urine takes a half flush ([T.water_store], [T.greywater])")
	T.water_store = 0
	var/obj/structure/aqueduct/channel/C2 = new /obj/structure/aqueduct/channel(locate(7, 5, 1))
	C2.wet = TRUE
	mains_check(aqueduct_feed(T, C2) && T.water_store == 30, "an aqueduct fills the cistern")

	// A urinal flushes into its drain, or runs onto the floor.
	var/obj/structure/urinal/U = new /obj/structure/urinal(locate(9, 9, 1))
	U.urinal_used(8)
	mains_check(locate(/obj/effect/decal/cleanable/urine) in U.loc, "a urinal with no drain runs onto the floor")
	var/obj/structure/urinal/U2 = new /obj/structure/urinal(locate(6, 5, 1))
	U2.water_store = 12
	U2.urinal_used(8)
	mains_check(U2.water_store == 9 && U2.greywater == 11 && !(locate(/obj/effect/decal/cleanable/urine) in U2.loc), "a urinal by a drain flushes into it")

	// A shower runs only while it has water.
	var/obj/structure/shower/SH = new /obj/structure/shower(locate(10, 6, 1))
	var/mob/living/human/H = new /mob/living/human(locate(11, 6, 1))
	sleep(2)
	mains_check(!SH.shower_start_water(H), "a dry shower will not turn on")
	SH.water_store = 12
	mains_check(SH.shower_start_water(H) && SH.water_store == 12, "a shower with water turns on without taking a tubful")
	SH.on = TRUE
	mains_check(SH.shower_mains_tick() && SH.water_store == 7, "a running shower uses water each tick")
	SH.shower_mains_tick()
	mains_check(!SH.shower_mains_tick() && !SH.on, "a shower that runs dry turns itself off")
	SH.water_store = 0
	var/obj/structure/aqueduct/channel/C3 = new /obj/structure/aqueduct/channel(locate(10, 7, 1))
	C3.wet = TRUE
	mains_check(aqueduct_feed(SH, C3) && SH.water_store == SH.water_capacity && !SH.station_water_feed(), "an aqueduct fills the shower's tank instead of counting it full")

	// A river beside a fixture no longer feeds it.
	var/obj/structure/shower/SH2 = new /obj/structure/shower(locate(15, 6, 1))
	mains_check(!SH2.station_water_feed() && !SH2.station_take_water(null), "a river beside a shower on the mains does not feed it")

	// A tub drained by a floor drain sends its tubful down the sewer.
	var/obj/structure/shower/bathtub/BT = new /obj/structure/shower/bathtub/wooden(locate(4, 9, 1))
	var/obj/structure/sewer_piece/drain/floor/FD = new /obj/structure/sewer_piece/drain/floor(locate(5, 9, 1))
	FD.clog_chance = 0
	var/obj/structure/sewer_piece/cesspit/septic/ST2 = new /obj/structure/sewer_piece/cesspit/septic(locate(6, 9, 1))
	BT.on = TRUE
	BT.bath_water_turned_off()
	mains_check(ST2.waste == 1, "a drained tub sends a load to the septic tank ([ST2.waste])")
