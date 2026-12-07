// Native probe for fission reactors and their fuel cycle
// (code/modules/1713/machinery/reactors.dm, reactor_fuel.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/reactors/reactor_probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/rx_probe/New()
	return
var/rx_failures = 0
var/rx_runtime_error = FALSE
/proc/rx_check(condition, label)
	if (!condition)
		rx_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	rx_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/rx_probe
		rx_checks()
		rx_types_checks()
		rx_lwr_checks()
		rx_research_checks()
		rx_compact_checks()
	catch(var/exception/e)
		rx_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = rx_failures, "runtime_error" = rx_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/rx_load(obj/structure/reactor_core/R, count)
	for (var/i in 1 to count)
		var/obj/item/reactor_fuel_element/natural_slug/F = new(R)
		F.forceMove(R)

/proc/rx_checks()
	// A pile with no fuel makes nothing; a full load at rods out climbs to full power.
	var/obj/structure/reactor_core/graphite_pile/P = new(locate(5, 5, 1))
	P.rods = 0
	P.settle(5)
	rx_check(P.power == 0, "an empty pile makes no heat")
	rx_load(P, 8)
	rx_check(P.fresh_fraction() == 1, "eight slugs fill the pile")
	rx_check(P.target_power() == 60, "rods out and a full load aim at 60 kW")
	P.settle(5)
	rx_check(P.power == 15, "power climbs 5% of rating a second ([P.power])")
	P.rods = 50
	P.settle(5)
	rx_check(P.power == 30, "half rods hold half power ([P.power])")

	// Its own air cooling (10 kW) cannot carry 30 kW: the core heats up.
	var/start = P.core_temp
	P.settle(5)
	rx_check(P.core_temp > start, "uncooled heat warms the core ([P.core_temp])")

	// A boiler beside it carries the heat away and raises steam.
	var/obj/structure/steam_boiler/water_tube/B = new(locate(6, 5, 1))
	B.water = 200
	P.core_temp = 0
	P.settle(5)
	rx_check(P.core_temp == 0, "a boiler with water keeps the core cool")
	rx_check(B.heat_input() > 25, "the boiler takes the pile's heat ([B.heat_input()])")
	B.settle(5)
	rx_check(B.steam > 0, "a pile-fired boiler raises steam ([B.steam])")

	// Fuel burns by full-power seconds.
	var/obj/item/reactor_fuel_element/F = P.loaded_fuel()[1]
	var/before = F.fuel_left
	P.settle(4)
	rx_check(abs((before - F.fuel_left) - 2) < 0.01, "at half power each slug burns half a second a second ([before - F.fuel_left])")

	// Overheating scrams it, decay heat lingers.
	B.water = 0
	P.rods = 0
	P.power = 60
	P.core_temp = 59
	P.settle(1)
	rx_check(P.rods == 100, "a hot core scrams itself")
	rx_check(P.decay_heat > 0, "decay heat lingers after a scram ([P.decay_heat])")

	// Online refuelling pushes the most burned slug into a pool beside it.
	var/obj/structure/spent_fuel_pool/Pool = new(locate(5, 6, 1))
	var/obj/item/reactor_fuel_element/natural_slug/Old = P.loaded_fuel()[1]
	Old.burn(Old.fuel_left)
	rx_check(Old.fuel_left == 0 && Old.cooling_left == 3600, "a burned-out slug is spent and must cool an hour")
	var/obj/item/reactor_fuel_element/natural_slug/New = new(locate(4, 5, 1))
	P.discharge(Old)
	rx_check(Old.loc == Pool, "a discharged slug drops into the pool beside the pile")
	New.forceMove(P)
	rx_check(P.loaded_fuel().len == 8, "the pile holds eight again")
	Pool.last_cool = world.time - 100
	Pool.process()
	rx_check(Old.cooling_left < 3600, "the pool cools spent fuel ([Old.cooling_left])")
	rx_check(radiation_shielded(Old), "fuel in the pool is shielded")

	// Meltdown ruins the core and leaves debris.
	var/obj/structure/reactor_core/graphite_pile/M = new(locate(20, 20, 1))
	rx_load(M, 8)
	M.core_temp = 99
	M.air_cooling = 0
	M.power = 60
	M.rods = 0
	M.settle(1)
	rx_check(M.melted, "a core at 100% melts down")
	var/debris = 0
	for (var/obj/structure/radioactive_debris/D in range(2, M))
		debris++
	rx_check(debris > 0, "a meltdown scatters radioactive debris ([debris])")
	rx_check(M.target_power() == 0, "a melted core makes no power")

	// The fuel cycle: ore to yellowcake to slugs.
	var/obj/structure/fuel_fabrication_bench/Bench = new(locate(25, 25, 1))
	Bench.cake = 2
	rx_check(Bench.cake == 2, "the bench holds yellowcake")
	var/obj/structure/closet/crate/lead/dry_cask/Cask = new(locate(26, 25, 1))
	var/obj/item/radioactive_waste/W = new(Cask)
	rx_check(radiation_shielded(W), "waste in a dry cask is shielded")

/proc/rx_load_type(obj/structure/reactor_core/R, count, fuel)
	for (var/i in 1 to count)
		var/obj/item/reactor_fuel_element/F = new fuel(R)
		F.forceMove(R)

/proc/rx_types_checks()
	// Gas-cooled reactor: heat reaches boilers only while its circulators run.
	var/obj/structure/reactor_core/gas_cooled/G = new(locate(5, 25, 1))
	rx_load_type(G, 8, /obj/item/reactor_fuel_element/magnox)
	G.rods = 0
	rx_check(G.target_power() == 400, "a full gas-cooled core aims at 400 kW")
	var/obj/structure/steam_boiler/water_tube/GB = new(locate(6, 25, 1))
	GB.water = GB.water_max
	G.settle(1)
	rx_check(!G.circulating && !length(G.heat_sinks()), "unpowered circulators carry no heat to the boilers")
	rx_check(G.boiler_heat_output() == 0, "so the boiler gets nothing")
	var/obj/item/reactor_fuel_element/magnox/ME = new
	rx_check(ME.life == 2419200, "a magnox element lasts four weeks of full power")

	// Heavy water reactor: runs at the share of heavy water in its calandria.
	var/obj/structure/reactor_core/heavy_water/H = new(locate(15, 25, 1))
	rx_load_type(H, 12, /obj/item/reactor_fuel_element/candu)
	H.rods = 0
	rx_check(H.target_power() == 0, "a dry calandria makes no power")
	H.heavy_water = 5
	rx_check(H.target_power() == 300, "half a calandria aims at half of 600 kW ([H.target_power()])")
	H.heavy_water = 10
	rx_check(H.target_power() == 600, "a full calandria aims at 600 kW")
	var/obj/item/reactor_fuel_element/candu/CB = new
	rx_check(CB.life == 864000, "a fuel bundle lasts ten days of full power")

	// Heavy water plant: stopped without water or power.
	var/obj/structure/heavy_water_plant/W = new(locate(25, 25, 1))
	W.settle(600)
	rx_check(!W.running && W.stored == 0, "a plant with no water or power makes nothing")

	// The fuel bench cans the fuel it is set to.
	var/obj/structure/fuel_fabrication_bench/B = new(locate(25, 5, 1))
	rx_check(B.set_product(/obj/item/reactor_fuel_element/magnox), "the bench can be set to magnox elements")
	rx_check(B.cake_needed() == 3, "a magnox element takes three bags of yellowcake")
	rx_check(B.set_product(/obj/item/reactor_fuel_element/candu) && B.cake_needed() == 4, "a fuel bundle takes four")

/proc/rx_lwr_checks()
	// Light water reactor: 1000 kW, refuelled only shut down, cooled by a steam generator.
	var/obj/structure/reactor_core/light_water/L = new(locate(10, 15, 1))
	rx_load_type(L, 9, /obj/item/reactor_fuel_element/light_water)
	L.rods = 0
	rx_check(L.target_power() == 1000, "a full light water core aims at 1000 kW")
	rx_check(!L.online_refuel, "a light water reactor refuels only shut down")
	var/obj/structure/steam_boiler/steam_generator/SG = new(locate(11, 15, 1))
	SG.water = SG.water_max
	L.power = 1000
	L.settle(1)
	rx_check(L.last_removed >= 1000 && L.core_temp == 0, "one steam generator takes the whole core's heat ([L.last_removed])")
	SG.settle(1)
	rx_check(SG.steam > 1000, "the steam generator raises a great flow of steam ([SG.steam])")
	rx_check(SG.scale < 0.05, "treated feedwater scales slowly ([SG.scale])")
	var/obj/item/reactor_fuel_element/light_water/A = new
	rx_check(A.life == 23328000, "an assembly lasts three three-month cycles")
	rx_check(L.meltdown_reach > 2 && L.meltdown_blast, "a light water meltdown reaches further and bursts the vessel")

	// Loss of coolant: a dry steam generator and no pumps heat the core and scram it.
	SG.water = 0
	L.settle(5)
	rx_check(L.core_temp > 0, "with the steam generator dry the core heats up ([L.core_temp])")

	// Enrichment: a cascade with no power makes nothing.
	var/obj/structure/centrifuge_cascade/C = new(locate(20, 15, 1))
	C.cylinders = 2
	C.settle(600)
	rx_check(!C.running && C.cylinders == 2, "an unpowered cascade does not spin")

	// The bench makes assemblies from enriched uranium, not yellowcake.
	var/obj/structure/fuel_fabrication_bench/B = new(locate(25, 15, 1))
	B.cake = 10
	rx_check(B.set_product(/obj/item/reactor_fuel_element/light_water) && B.uses_enriched() && B.feed_held() == 0, "an assembly takes enriched uranium, not yellowcake")
	B.enriched = 3
	rx_check(B.feed_held() == 3 && B.cake_needed() == 3, "three measures make an assembly")

/proc/rx_research_checks()
	// Research reactor: its pool carries its heat away, so it never overheats.
	var/obj/structure/reactor_core/research/R = new(locate(5, 10, 1))
	rx_load_type(R, 4, /obj/item/reactor_fuel_element/research)
	R.rods = 0
	R.power = 20
	R.settle(5)
	rx_check(R.core_temp == 0 && R.power == 20, "a research reactor at full power stays cool on its pool alone")
	var/obj/item/reactor_fuel_element/research/E = new
	rx_check(E.life == 46656000, "a research fuel element lasts eighteen months")
	var/obj/item/irradiation_capsule/C = new(R)
	C.forceMove(R)
	R.settle(900)
	rx_check(C.exposure == 18000, "a capsule takes the core's power as exposure ([C.exposure])")
	R.settle(900)
	rx_check(C.progress_text() == "done", "half an hour at full power finishes a capsule")
	C.release(get_turf(R))
	var/obj/item/isotope_heat_source/S = locate() in get_turf(R)
	rx_check(S, "a finished capsule comes out as an isotope heat source")
	var/obj/structure/civ_generator/isotope/G = new(locate(7, 10, 1))
	var/before = G.rated_output()
	G.heat_sources = 2
	rx_check(G.rated_output() == before + 20, "each heat source adds 10 kW to a radioisotope generator")

/proc/rx_compact_checks()
	// Compact reactor: one sealed core, 150 kW of heat for a remote base.
	var/obj/structure/reactor_core/compact/K = new(locate(15, 5, 1))
	rx_load_type(K, 1, /obj/item/reactor_fuel_element/sealed_core)
	K.rods = 0
	rx_check(K.target_power() == 150 * compact_reactor_factor(), "a loaded compact reactor aims at its rating ([K.target_power()])")
	var/obj/item/reactor_fuel_element/sealed_core/SC = new
	rx_check(SC.life == 31104000, "a sealed core lasts twelve months of full power")

	// Naval reactor plant: an engine with its heat inside.
	var/obj/structure/engine/external/steam/nuclear/N = new(locate(15, 8, 1))
	rx_check(N.external_heat_power(FALSE) == 0, "with no core the plant gives no power")
	N.core_loaded = TRUE
	N.core_left = 100
	rx_check(N.external_heat_power(FALSE) == N.defaultmaxpower && N.defaultmaxpower >= 150, "a loaded plant gives its full rating ([N.defaultmaxpower])")
	rx_check(!N.uses_boiler_steam(), "the plant needs no boiler")
	N.currentpower = N.defaultmaxpower / 2
	N.external_heat_power(TRUE)
	rx_check(N.core_left == 99.5, "at half power the core burns half a second a second ([N.core_left])")
	N.currentpower = 0
	N.external_heat_power(TRUE)
	rx_check(N.core_left == 99.4, "idling burns a tenth ([N.core_left])")
	var/list/piece = ship_draught_pieces()["EN"]
	rx_check(piece && piece["path"] == /obj/structure/engine/external/steam/nuclear && piece["drive"] == "engine", "ship designs can carry a naval reactor plant")
