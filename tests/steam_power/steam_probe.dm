// Native probe for boilers, steam lines and steam stations
// (code/modules/1713/machinery/steam_power.dm, steam_stations.dm, early_steam.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/steam_power/steam_probe.dm 300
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
/obj/map_metadata/sp_probe/New()
	return
var/sp_failures = 0
var/sp_runtime_error = FALSE
/proc/sp_check(condition, label)
	if (!condition)
		sp_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sp_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/sp_probe
		sp_checks()
		sp_station_checks()
		sp_early_checks()
	catch(var/exception/e)
		sp_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sp_failures, "runtime_error" = sp_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/sp_furnace(x, y)
	var/obj/structure/heatsource/HS = new(locate(x, y, 1))
	HS.fuel = 100000
	HS.on = TRUE
	return HS

/proc/sp_checks()
	// Heat and water make steam.
	var/obj/structure/steam_boiler/B = new(locate(5, 5, 1))
	sp_furnace(4, 5)
	sp_check(B.heat_input() == 15, "one lit furnace gives 15 kW of heat")
	sp_furnace(5, 4)
	sp_check(B.heat_input() == 30, "two furnaces give 30 kW")
	B.water = 400
	B.settle(5)
	sp_check(B.steam > 0, "a fired boiler with water raises steam ([B.steam])")
	sp_check(B.water < 400, "boiling uses water ([B.water])")
	sp_check(abs(B.steam - 30 * 5 * 1.3) < 1, "fire-tube yield is 1.3 per unit of heat")

	// The safety valve holds pressure at 90%.
	B.steam = B.steam_max * 0.89
	B.settle(5)
	sp_check(B.pressure_percent() == 90 && B.venting, "safety valve lifts at 90% ([B.pressure_percent()]%)")

	// Tied down, pressure climbs to full and overpressure builds.
	B.valve_tied = TRUE
	B.steam = B.steam_max
	B.settle(5)
	sp_check(B.overpressure >= 5 && !QDELETED(B), "tied valve at full pressure builds overpressure ([B.overpressure])")
	B.valve_tied = FALSE
	B.overpressure = 0

	// Engines beside the boiler draw its steam.
	var/obj/structure/engine/external/steam/E = new(locate(6, 6, 1))
	E.anchored = TRUE
	B.steam = 500
	var/avail = E.external_heat_power(FALSE)
	sp_check(avail == 45, "a steam engine beside a boiler with steam can run at full power ([avail])")
	var/drawn = E.external_heat_power(TRUE)
	sp_check(drawn == 45 && B.steam == 455, "running draws its power as steam ([drawn], [B.steam] left)")

	// Dry firing cracks the shell.
	var/obj/structure/steam_boiler/water_tube/W = new(locate(15, 15, 1))
	sp_furnace(14, 15)
	W.water = 0
	W.settle(30)
	W.settle(30)
	sp_check(W.cracked, "a boiler fired dry cracks")
	sp_check(W.draw_steam(10) == 0, "a cracked boiler gives no steam")

	// Feedwater down the pipes: water only, up to the boiler's room.
	var/obj/structure/steam_boiler/F = new(locate(20, 5, 1))
	sp_check(F.fluid_receive("water", 50) == 50 && F.water == 50, "piped feedwater fills the boiler ([F.water])")
	sp_check(F.fluid_receive("sodiumchloride", 10) == 0, "a boiler refuses anything but water")
	sp_check(F.fluid_receive("water", 1000) == 350, "a boiler takes only what it has room for")

	// A steam line: pipes carry steam to an engine without a pump.
	var/obj/structure/steam_boiler/L = new(locate(5, 20, 1))
	L.steam = 300
	for (var/x in 6 to 9)
		new /obj/structure/fluid_pipe(locate(x, 20, 1))
	var/obj/structure/engine/external/steam/E2 = new(locate(10, 20, 1))
	E2.anchored = TRUE
	fluid_rebuild_networks()
	sp_check(E2.external_heat_power(FALSE) == 45, "an engine at the end of a steam line gets boiler steam")
	var/obj/structure/workshop_machine/mover/steam_engine/M = new(locate(8, 21, 1))
	M.anchored = TRUE
	fluid_mark_dirty()
	fluid_rebuild_networks()
	sp_check(M.idle_reason() == null, "a stationary steam engine runs on boiler steam with a cold firebox")
	L.steam = 0
	sp_check(M.idle_reason() != null, "with no steam and a cold firebox it stands idle")

/proc/sp_station_checks()
	// Turbo-alternator: boiler steam to grid power, better with a condenser.
	var/obj/structure/steam_boiler/water_tube/B = new(locate(5, 10, 1))
	B.steam = 400
	var/obj/structure/civ_generator/steam_turbine/T = new(locate(6, 10, 1))
	sp_check(T.conversion() == 0.6, "a turbine with no condenser gets 60% of the steam's work")
	sp_check(T.rated_output() == 200, "a turbine with plenty of steam is capped at 200 kW ([T.rated_output()])")
	B.steam = 100
	sp_check(T.rated_output() == 60, "output follows the steam available ([T.rated_output()])")
	var/obj/structure/steam_condenser/cooling_tower/C = new(locate(6, 11, 1))
	sp_check(!C.working(), "a dry cooling tower cools nothing")
	sp_check(C.fluid_receive("water", 200) == 200, "a cooling tower takes piped make-up water")
	sp_check(T.conversion() == 1, "a working cooling tower gives the turbine the full steam work")
	B.water = 200
	sp_furnace(4, 10)
	B.settle(5)
	sp_check(C.water < 200, "condensing through a cooling tower uses make-up water ([C.water])")

	// Shaft turbine runs on steam and stops without it.
	var/obj/structure/workshop_machine/mover/steam_turbine/M = new(locate(5, 11, 1))
	M.anchored = TRUE
	B.steam = 50
	sp_check(M.idle_reason() == null, "a shaft turbine beside a boiler with steam turns")
	sp_check(M.current_torque() == 900, "it gives its torque ([M.current_torque()])")
	B.steam = 0
	sp_check(M.idle_reason() != null, "with no steam it stands idle")

	// Boiler firebox: four times the heat and the burn.
	var/obj/structure/steam_boiler/water_tube/W = new(locate(20, 20, 1))
	var/obj/structure/heatsource/boiler_firebox/FB = new(locate(19, 20, 1))
	FB.fuel = 100
	FB.on = TRUE
	sp_check(W.heat_input() == 60, "a firebox gives 60 kW ([W.heat_input()])")
	sp_check(FB.burn_rate == 4, "a firebox burns fuel four times as fast")

	// Geothermal: free heat only on hot ground.
	var/obj/structure/geothermal_well/G = new(locate(25, 5, 1))
	sp_check(G.boiler_heat_output() == 0, "a well head on cold ground gives no heat")
	new /turf/floor/lava(locate(27, 5, 1))
	sp_check(G.boiler_heat_output() == 40, "a well head near lava gives 40 kW")

	// Supercritical boiler shuts its fires out without control power.
	var/obj/structure/steam_boiler/supercritical/S = new(locate(15, 25, 1))
	sp_furnace(14, 25)
	sp_check(S.heat_input() == 0, "an uncabled supercritical boiler takes no heat")

/proc/sp_early_checks()
	// Beam engine: hungry alone, frugal with a condenser.
	var/obj/structure/workshop_machine/mover/steam_engine/beam/E = new(locate(3, 27, 1))
	E.anchored = TRUE
	E.fuel = 30
	E.last_burn = world.time - 600
	E.burn()
	sp_check(abs(E.fuel - 28.5) < 0.01, "a beam engine burns 1.5 minutes of fuel a minute alone ([E.fuel])")
	new /turf/floor/beach/water(locate(3, 29, 1))
	var/obj/structure/steam_condenser/C = new(locate(3, 28, 1))
	sp_check(C.working(), "a condenser beside open water works")
	E.last_burn = world.time - 600
	E.burn()
	sp_check(abs(E.fuel - 28) < 0.01, "with a condenser it burns half a minute a minute ([E.fuel])")
	sp_check(E.current_torque() == 5000, "it gives 5000 Nm ([E.current_torque()])")

	// Atmospheric engine: three minutes of fuel a minute, never a bilge pump.
	var/obj/structure/cellar_pump/steam/atmospheric/A = new(locate(10, 27, 1))
	A.fuel = 10
	A.on = TRUE
	A.cellar_minute()
	sp_check(A.fuel == 7, "an atmospheric engine burns three minutes of fuel a minute ([A.fuel])")
	sp_check(A.bilge_step(null, 60) == 0, "an atmospheric engine never pumps a ship's bilge")
	A.fuel = 0
	A.cellar_minute()
	sp_check(!A.on, "with no fuel and no boiler it stops")
