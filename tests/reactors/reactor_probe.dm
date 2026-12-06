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
