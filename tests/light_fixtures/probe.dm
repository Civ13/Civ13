// Light fixtures (code/modules/1713/light_fixtures.dm), headless. Run with
// python3 tests/ecology_spawning/run_linux.py . tests/light_fixtures/probe.dm 300
/world
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/plating
	area = /area/caribbean
	hub = ""
	hub_password = ""

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/lf_test_map/New()
	ordinal_age = 3
	return

/mob/lf_builder

var/global/lf_failures = 0
/proc/lf_check(label, actual, expected)
	world.log << "LIGHT FIXTURE CHECK [label]: [actual] expected [expected] [actual == expected ? "PASS" : "FAIL"]"
	if (actual != expected)
		lf_failures++

/proc/lf_candle(atom/holder, wax = 1000)
	var/obj/item/weapon/flame/candle/C = new(get_turf(holder))
	C.wax = wax
	light_holder_insert_candle(holder, C, null, 99, FALSE)
	return C

/world/New()
	OpenPort("none")
	sleep(1)
	try
		if (!GLOB.moved_event)
			GLOB.all_observable_events = list()
			GLOB.moved_event = new
			GLOB.dir_set_event = new
			GLOB.destroyed_event = new
		map = new /obj/map_metadata/lf_test_map()
		Master.start_timer_loop()

		// Candle fixture: candles go in, light up, burn down and leave stubs.
		var/obj/structure/light_fixture/crystal_chandelier/CH = new(locate(3, 3, 1))
		lf_check("ceiling light draws above people", CH.layer > MOB_LAYER ? 1 : 0, 1)
		lf_check("ceiling light is see-through", CH.alpha, LIGHT_FIXTURE_CEILING_ALPHA)
		lf_check("ceiling layer is set on the type, not only at run time", initial(CH.layer) > MOB_LAYER ? 1 : 0, 1)
		var/obj/structure/light_fixture/electric/led/panel/LP = new(locate(9, 9, 1))
		lf_check("electric ceiling light is see-through", LP.alpha, LIGHT_FIXTURE_CEILING_ALPHA)
		var/obj/structure/light_fixture/electric/wall_sconce/WS = new(locate(9, 8, 1))
		lf_check("wall light stays solid", WS.alpha, 255)
		lf_check("ceiling light cannot be wrenched loose", CH.not_movable ? 1 : 0, 1)
		lf_check("empty chandelier sprite", CH.icon_state, "crystal_chandelier_empty")
		lf_check("no candles, no light", CH.light_up() ? 1 : 0, 0)
		var/obj/item/weapon/flame/candle/c1 = lf_candle(CH, 20)
		lf_candle(CH, 1000)
		lf_candle(CH, 1000)
		lf_check("candles held", light_holder_candles(CH), 3)
		lf_check("unlit sprite", CH.icon_state, "crystal_chandelier")
		lf_check("lights with candles", CH.light_up() ? 1 : 0, 1)
		lf_check("lit sprite", CH.icon_state, "crystal_chandelier_on")
		lf_check("burn timer running", CH.burn_timer ? 1 : 0, 1)
		lf_check("candles are lit", c1.lit ? 1 : 0, 1)
		lf_check("candles do not tick themselves", (c1 in processing_objects) ? 1 : 0, 0)
		lf_check("open flame for lighting other things", CH.is_open_flame() ? 1 : 0, 1)
		lf_check("three of twelve candles give the candle minimum", CH.light_range, CANDLE_LUM)
		CH.burn_tick()
		lf_check("short candle burnt out", QDELETED(c1) ? 1 : 0, 1)
		lf_check("two candles left", light_holder_candles(CH), 2)
		lf_check("stub left on the floor", (locate(/obj/item/trash/candle) in locate(3, 3, 1)) ? 1 : 0, 1)
		var/obj/item/weapon/flame/candle/c2 = locate(/obj/item/weapon/flame/candle) in CH
		lf_check("a minute takes 30 wax", c2.wax, 970)
		CH.put_out()
		lf_check("put out stops the timer", CH.burn_timer ? 1 : 0, 0)
		lf_check("put out candles", c2.lit ? 1 : 0, 0)
		lf_check("dark gives no light", CH.light_range, 0)
		for (var/i in 1 to 10)
			lf_candle(CH)
		lf_check("full chandelier lights its whole range", CH.light_up() && CH.light_range == 9 ? 1 : 0, 1)
		CH.put_out()
		// Taking a candle out returns it to its own burning when lit.
		var/obj/item/weapon/flame/candle/out = light_holder_remove_candle(CH, null)
		lf_check("candle comes out", out && out.loc == CH.loc ? 1 : 0, 1)
		qdel(CH)
		lf_check("destroying the fixture drops its candles", length(locate(3, 3, 1).contents.Copy()) >= 12 ? 1 : 0, 1)

		// Oil fixture: needs oil, burns a minute a tick, goes out dry.
		var/obj/structure/light_fixture/bronze_lampstand/LS = new(locate(6, 3, 1))
		lf_check("floor light can be wrenched", LS.not_movable ? 1 : 0, 0)
		lf_check("dry lamp does not light", LS.light_up() ? 1 : 0, 0)
		var/obj/item/weapon/reagent_containers/glass/beaker/B = new(locate(6, 3, 1))
		B.reagents.add_reagent("olive_oil", 30)
		lf_check("fills from oil", LS.refuel_from(B, null) > 0 ? 1 : 0, 1)
		lf_check("reservoir full", LS.fuel, LS.max_fuel)
		lf_check("lights with oil", LS.light_up() ? 1 : 0, 1)
		lf_check("oil light range", LS.light_range, 5)
		LS.fuel = 60
		LS.burn_tick()
		lf_check("runs dry and goes out", LS.lit ? 1 : 0, 0)
		lf_check("dry sprite", LS.icon_state, "bronze_lampstand")

		// Table candlestick item.
		var/obj/item/candle_holder/CS = new(locate(8, 3, 1))
		lf_check("empty candlestick sprite", CS.icon_state, "candlestick_empty")
		lf_candle(CS)
		lf_check("candlestick lights", CS.light_up() ? 1 : 0, 1)
		lf_check("candlestick gives candle light", CS.light_range, CANDLE_LUM)
		CS.burn_tick()
		lf_check("candlestick still lit", CS.lit ? 1 : 0, 1)
		CS.put_out()

		// Rushlight: a cheap early light fatted with lard or plant oil.
		var/obj/item/flashlight/lantern/rushlight/RL = new(locate(9, 3, 1))
		lf_check("rushlight takes plant oil", RL.refuel_reagents["olive_oil"], 180)
		lf_check("rushlight takes lard", RL.refuel_reagents["lard"], 120)

		// Build guards: ceiling needs a roof, wall needs a wall in front.
		var/mob/lf_builder/H = new(locate(5, 8, 1))
		H.dir = NORTH
		var/datum/craft_guard/light_fixture_mount/G = new
		var/datum/stack_recipe/ceiling = new("wheel", /obj/structure/light_fixture/candle_wheel, 1)
		var/datum/stack_recipe/wall = new("sconce", /obj/structure/light_fixture/candle_sconce, 1)
		var/datum/stack_recipe/floor = new("stand", /obj/structure/light_fixture/pricket_stand, 1)
		lf_check("ceiling light refused in the open", isnull(G.refusal(H, ceiling, CRAFT_GUARD_START)) ? 1 : 0, 0)
		new /obj/roof(locate(5, 8, 1))
		lf_check("ceiling light allowed under a roof", isnull(G.refusal(H, ceiling, CRAFT_GUARD_START)) ? 1 : 0, 1)
		lf_check("wall light refused with no wall", isnull(G.refusal(H, wall, CRAFT_GUARD_START)) ? 1 : 0, 0)
		locate(5, 9, 1).density = TRUE
		lf_check("wall light allowed facing a wall", isnull(G.refusal(H, wall, CRAFT_GUARD_START)) ? 1 : 0, 1)
		lf_check("floor light needs nothing", isnull(G.refusal(H, floor, CRAFT_GUARD_START)) ? 1 : 0, 1)
		var/obj/structure/light_fixture/candle_sconce/SC = new(locate(5, 8, 1))
		lf_check("wall light does not block", SC.density ? 1 : 0, 0)
		lf_check("wall light has a sprite per wall side", ("candle_sconce_empty" in icon_states(SC.icon)) ? 1 : 0, 1)
	catch (var/exception/ex)
		world.log << "LIGHT FIXTURE EXCEPTION: [ex.name] [ex.file]:[ex.line]"
		lf_failures++
	world.log << "failures=[lf_failures]"
	text2file(lf_failures ? "FAIL [lf_failures] failures" : "PASS", "result.txt")
	shutdown()
