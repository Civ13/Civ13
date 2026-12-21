// Thorium molten-salt reactor (code/modules/1713/machinery/reactor_molten_salt.dm)
// in a running world: fill, run, follow the load, drain, freeze, thaw, xenon,
// thorium and a cracked vessel. Steps are settled directly, not by the clock.
/obj/map_metadata/msr_fixture/New()
	return

/proc/msr_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "msr_result.txt")
		del(world)
		sleep(1)

/world
	hub = ""
	hub_password = ""
	maxx = 6
	maxy = 6
	maxz = 1
	fps = 20
	turf = /turf

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Reactor fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "msr_result.txt")
	del(world)
	sleep(1)
/world/New()
	OpenPort("none")
	generate_gameid()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	map = new /obj/map_metadata/msr_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	for (var/turf/T in world)
		T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)

	var/obj/structure/reactor_core/molten_salt/probe/R = new(locate(3, 3, 1))
	msr_check(!R.salt_in_core && !R.msr_frozen() && !R.msr_plug_open() && R.power == 0, "a new reactor waits hot in its drain tank")
	msr_check(R.msr_order("Fill core") == "The drain tank holds no salt. Add fuel salt canisters first.", "an empty reactor has nothing to fill")
	msr_check(R.can_refuel(), "an empty reactor takes its first salt into the drain tank")
	for (var/i in 1 to 6)
		msr_check(R.can_refuel(), "the drain tank takes canister [i] of 6")
		new /obj/item/reactor_fuel_element/fuel_salt(R)
	msr_check(!R.can_refuel(), "a full drain tank takes no more")
	R.probe_grid = FALSE
	msr_check(R.msr_order("Fill core") == "The fill pump needs grid power.", "filling needs grid power")
	R.probe_grid = TRUE
	R.grid_on = TRUE
	msr_check(isnull(R.msr_order("Fill core")) && R.salt_in_core && R.fill_left, "the core fills from the drain tank")
	R.settle(60)
	msr_check(R.salt_in_core && !R.fill_left, "the salt reaches the core")
	var/list/desk_keys = R.crewed_reactor_controls()
	msr_check(R.crewed_reactor() && (("Fill core" in desk_keys) || ("Thaw freeze plug" in desk_keys)) && (("Sparge on" in desk_keys) || ("Sparge off" in desk_keys)), "the reactor desk shows the salt keys")
	msr_check(length(R.crewed_reactor_gauges()) == length(R.msr_gauges()), "the reactor desk reads the salt gauges")
	var/sparge_was = R.sparge
	msr_check(isnull(R.crewed_reactor_order(sparge_was ? "Sparge off" : "Sparge on")) && R.sparge != sparge_was, "a desk key works the salt reactor")
	R.crewed_reactor_order(sparge_was ? "Sparge on" : "Sparge off")

	var/list/panels = list()
	for (var/turf/T in list(locate(2, 3, 1), locate(4, 3, 1), locate(3, 2, 1), locate(3, 4, 1)))
		panels += new /obj/structure/heat_radiator(T)
	R.rods = 0
	for (var/i in 1 to 200)
		R.settle(5)
	var/full_power = R.power
	msr_check(full_power > 200 && R.salt_temp > 600 && R.salt_temp < 690, "it runs near 650 C with its heat carried away ([round(full_power)] kW, [round(R.salt_temp)] C)")
	var/obj/item/reactor_fuel_element/fuel_salt/F = locate() in R
	msr_check(F.fuel_left < F.life, "running burns the fuel salt")
	var/obj/structure/heat_radiator/P = panels[1]
	msr_check(P.glowing, "radiator panels glow while they shed heat")

	var/before = F.fuel_left
	R.thorium_left = 1000000
	for (var/i in 1 to 20)
		R.settle(5)
	var/with_thorium = before - F.fuel_left
	before = F.fuel_left
	R.thorium_left = 0
	for (var/i in 1 to 20)
		R.settle(5)
	var/without_thorium = before - F.fuel_left
	msr_check(with_thorium < without_thorium * 0.95, "thorium in the salt stretches the uranium")

	R.sparge = FALSE
	for (var/i in 1 to 120)
		R.settle(5)
	msr_check(R.xenon > 0.1 && R.target_power() < full_power, "xenon builds up without the sparge and chokes the power")
	R.sparge = TRUE
	for (var/i in 1 to 120)
		R.settle(5)
	msr_check(R.xenon == 0, "the sparge carries the xenon away")

	R.coolant_pump = FALSE
	var/temp_before = R.salt_temp
	var/power_before = R.power
	for (var/i in 1 to 12)
		R.settle(5)
	msr_check(R.salt_temp > temp_before && R.power < power_before, "power falls as the salt heats")
	for (var/i in 1 to 200)
		R.settle(5)
	msr_check(!R.salt_in_core, "an overheated core drains through its freeze plug")
	msr_check(!R.melted && R.rods == 100, "a drain leaves the vessel whole and the rods in")
	msr_check(R.msr_order("Fill core") == "The freeze plug is not frozen yet. Run the plug fan until it is.", "a thawed plug refuses a refill")

	R.probe_grid = FALSE
	for (var/i in 1 to 600)
		R.settle(60)
	msr_check(R.msr_frozen() && R.msr_plug_open(), "without grid power the salt freezes and the plug thaws")
	msr_check(findtext(R.msr_order("Fill core"), "frozen"), "frozen salt cannot be pumped")
	R.probe_grid = TRUE
	for (var/i in 1 to 120)
		R.settle(60)
	msr_check(!R.msr_frozen() && !R.msr_plug_open() && R.plug_heat == 0, "the trace heaters thaw the salt and the fan freezes the plug again")

	msr_check(isnull(R.msr_order("Fill core")), "a thawed reactor fills again")
	R.settle(60)
	R.salt_temp = 760
	R.vessel_wear = 99.9
	R.settle(5)
	msr_check(R.melted && !R.salt_in_core && (locate(/obj/structure/radioactive_debris) in range(1, R)), "a vessel worn through cracks and spills salt")

	msr_salt_chain_checks()

	text2file("PASS: the molten-salt reactor runs, drains, freezes and thaws, and its salts are made from ore", "msr_result.txt")
	del(world)

/obj/structure/reactor_core/molten_salt/probe
	var/probe_grid = TRUE

/obj/structure/reactor_core/molten_salt/probe/msr_grid_power()
	return probe_grid

// The fuel chain: elements mix into FLiBe and thorium fluoride in a beaker, the
// fuel bench pots them and cans fuel salt and blanket salt.
/proc/msr_salt_chain_checks()
	initialize_chemical_reactions()
	var/obj/item/weapon/reagent_containers/glass/beaker/large/G = new(locate(1, 1, 1))
	G.reagents.add_reagent("lithium", 20)
	G.reagents.add_reagent("beryllium", 10)
	G.reagents.add_reagent("fluorine", 40)
	G.reagents.process_reactions()
	msr_check(G.reagents.get_reagent_amount("flibe") == 30, "lithium, beryllium and fluorine make FLiBe ([G.reagents.get_reagent_amount("flibe")])")
	var/obj/item/weapon/reagent_containers/glass/beaker/large/T = new(locate(1, 1, 1))
	T.reagents.add_reagent("thorium", 10)
	T.reagents.add_reagent("fluorine", 40)
	T.reagents.process_reactions()
	msr_check(T.reagents.get_reagent_amount("thorium_fluoride") == 10, "thorium and fluorine make thorium fluoride")

	var/obj/structure/fuel_fabrication_bench/B = new(locate(5, 5, 1))
	msr_check(B.set_product(/obj/item/thorium_salt) && B.salts_missing(), "blanket salt waits for its salts")
	msr_check(B.pour_salts(G) == 30 && B.pour_salts(T) == 10, "the bench pots FLiBe and thorium fluoride from a beaker")
	msr_check(findtext(B.salts_missing(), "thorium fluoride") && !findtext(B.salts_missing(), "FLiBe"), "the bench names the salt still short")
	T.reagents.add_reagent("thorium", 20)
	T.reagents.add_reagent("fluorine", 80)
	T.reagents.process_reactions()
	B.pour_salts(T)
	msr_check(!B.salts_missing(), "with both pots full enough the bench can can blanket salt")
	var/obj/item/thorium_salt/S = B.press(/obj/item/thorium_salt)
	msr_check(istype(S) && B.salts["flibe"] == 0 && B.salts["thorium_fluoride"] == 0, "canning blanket salt uses the potted salts")

	msr_check(B.set_product(/obj/item/reactor_fuel_element/fuel_salt), "the bench can be set to fuel salt")
	B.enriched = 4
	msr_check(findtext(B.salts_missing(), "FLiBe"), "fuel salt needs FLiBe as well as enriched uranium")
	G.reagents.add_reagent("lithium", 20)
	G.reagents.add_reagent("beryllium", 10)
	G.reagents.add_reagent("fluorine", 40)
	G.reagents.process_reactions()
	B.pour_salts(G)
	var/obj/item/reactor_fuel_element/fuel_salt/F = B.press(/obj/item/reactor_fuel_element/fuel_salt)
	msr_check(istype(F) && B.enriched == 0 && B.salts["flibe"] == 0, "fuel salt uses four measures of enriched uranium and the FLiBe")
