// Industrial lights (code/modules/1713/industrial_lights.dm), headless. Run with
// python3 tests/ecology_spawning/run_linux.py . tests/industrial_lights/probe.dm 300
/world
	maxx = 24
	maxy = 24
	maxz = 1
	turf = /turf/floor/plating
	area = /area/caribbean
	hub = ""
	hub_password = ""

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/il_test_map/New()
	ordinal_age = 3
	return


var/global/il_failures = 0
/proc/il_check(label, actual, expected)
	world.log << "INDUSTRIAL LIGHT CHECK [label]: [actual] expected [expected] [actual == expected ? "PASS" : "FAIL"]"
	if (actual != expected)
		il_failures++

/world/New()
	OpenPort("none")
	sleep(1)
	try
		if (!GLOB.moved_event)
			GLOB.all_observable_events = list()
			GLOB.moved_event = new
			GLOB.dir_set_event = new
			GLOB.destroyed_event = new
		map = new /obj/map_metadata/il_test_map()
		Master.start_timer_loop()

		// Kerosene pendant: an oil fixture that prefers kerosene.
		var/obj/structure/light_fixture/kerosene_pendant/KP = new(locate(3, 3, 1))
		il_check("pendant hangs above people", KP.layer > MOB_LAYER ? 1 : 0, 1)
		il_check("dry pendant does not light", KP.light_up() ? 1 : 0, 0)
		var/obj/item/weapon/reagent_containers/glass/beaker/B = new(locate(3, 3, 1))
		B.reagents.add_reagent("kerosene", 5)
		il_check("kerosene fills 480 s a unit", KP.refuel_from(B, null), 2400)
		il_check("lights on kerosene", KP.light_up() ? 1 : 0, 1)
		il_check("lit pendant sprite", KP.icon_state, "kerosene_pendant_on")
		il_check("pendant range", KP.light_range, 7)
		KP.put_out()
		var/obj/structure/light_fixture/kerosene_wall_lamp/KW = new(locate(4, 3, 1))
		il_check("reflector lamp takes plant oil", ("olive_oil" in KW.refuel_reagents) ? 1 : 0, 1)
		il_check("wall lamp hangs fixed", KW.not_movable ? 1 : 0, 1)
		var/obj/item/flashlight/lantern/kerosene_table_lamp/TL = new(locate(5, 3, 1))
		il_check("table lamp burns kerosene longest", TL.refuel_reagents["kerosene"], 480)

		// Gas fixtures: no gas holder, no light.
		var/obj/structure/light_fixture/gas/gasolier/GS = new(locate(3, 6, 1))
		il_check("no holder, no gas", GS.has_fuel() ? 1 : 0, 0)
		il_check("gasolier does not light dry", GS.light_up() ? 1 : 0, 0)
		var/obj/structure/gas_holder/H = new(locate(10, 10, 1))
		H.reagents.add_reagent("hydrogen", 3)
		il_check("holder in reach feeds it", GS.has_fuel() ? 1 : 0, 1)
		il_check("gasolier lights", GS.light_up() ? 1 : 0, 1)
		il_check("lighting draws gas", H.reagents.get_reagent_amount("hydrogen"), 2)
		il_check("gasolier range", GS.light_range, 8)
		il_check("lit gasolier sprite", GS.icon_state, "gasolier_on")
		GS.burn_tick()
		il_check("a minute burns a unit", H.reagents.get_reagent_amount("hydrogen"), 1)
		var/obj/structure/light_fixture/gas/gas_bracket/GB = new(locate(4, 6, 1))
		il_check("bracket lights from the same holder", GB.light_up() ? 1 : 0, 1)
		il_check("bracket draws half a unit", H.reagents.get_reagent_amount("hydrogen"), 0.5)
		GS.burn_tick()
		il_check("gasolier goes out when the holder runs dry", GS.lit ? 1 : 0, 0)
		il_check("out sprite", GS.icon_state, "gasolier")
		il_check("burn timer stopped", GS.burn_timer ? 1 : 0, 0)
		qdel(H)
		var/obj/structure/light_fixture/gas/gas_standard/ST = new(locate(5, 6, 1))
		il_check("standard lamp stands on the floor", ST.not_movable ? 1 : 0, 0)
		il_check("standard lamp sprite", ("gas_standard_on" in icon_states(ST.icon)) ? 1 : 0, 1)
		var/obj/structure/gas_holder/far = new(locate(5, 6 + 13, 1))
		il_check("holder out of reach does not feed", ST.has_fuel() ? 1 : 0, 0)
		qdel(far)

		// The street gas lamp still burns through the shared mains code.
		var/obj/structure/gas_lamp/SL = new(locate(8, 3, 1))
		var/obj/structure/gas_holder/H2 = new(locate(9, 3, 1))
		H2.reagents.add_reagent("methane", 2)
		il_check("street lamp lights on natural gas", SL.light_up() ? 1 : 0, 1)
		il_check("street lamp drew one unit", H2.reagents.get_reagent_amount("methane"), 1)
	catch (var/exception/ex)
		world.log << "INDUSTRIAL LIGHT EXCEPTION: [ex.name] [ex.file]:[ex.line]"
		il_failures++
	world.log << "failures=[il_failures]"
	text2file(il_failures ? "FAIL [il_failures] failures" : "PASS", "result.txt")
	shutdown()
