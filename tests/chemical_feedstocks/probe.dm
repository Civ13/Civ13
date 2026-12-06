// Native probe for raw chemical feedstocks (code/modules/reagents/feedstock_routes.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/chemical_feedstocks/probe.dm 300
// Production code runs unchanged; the probe cell stands in for cable power.
// The quicklime split needs a character and a timed action, so
// tests/chemical_feedstocks/test_feedstocks.py covers it from source.
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/feedstock_probe/New()
	return
var/fs_failures = 0
var/fs_runtime_error = FALSE
/proc/fs_check(condition, label)
	if (!condition)
		fs_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	fs_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/feedstock_probe
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		build_research_tree()
		GLOB.nanomanager = new /datum/nanomanager // globals are skipped in this harness
		Master.start_timer_loop()
		fs_checks()
	catch(var/exception/e)
		fs_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = fs_failures, "runtime_error" = fs_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/obj/structure/gas_works/brine_cell/probe/powered_now()
	return TRUE

/obj/structure/gas_works/air_separation/probe/powered_now()
	return TRUE

/proc/fs_checks()
	var/turf/T = locate(5, 5, 1)
	// Seawater: a 100-unit beaker holds 4 salt and 96 water.
	var/obj/structure/gas_works/brine_cell/probe/cell = new(T)
	var/obj/item/weapon/reagent_containers/glass/beaker/large/sea = new(T)
	sea.reagents.add_reagent("sodiumchloride", 20)
	sea.reagents.add_reagent("water", 80)
	fs_check(cell.attackby(sea, null), "the cell takes salt water")
	fs_check(cell.salt == 20 && cell.water_store == 80 && !sea.reagents.total_volume, "salt [cell.salt], water [cell.water_store], left [sea.reagents.total_volume]")
	for (var/i = 1 to 5)
		gas_works_step()
	fs_check(cell.reagents.get_reagent_amount("hydrogen") == 5 && cell.reagents.get_reagent_amount("chlorine") == 5 && cell.reagents.get_reagent_amount("sodium_hydroxide") == 10, "five steps gave [cell.reagents.get_reagent_amount("hydrogen")] H, [cell.reagents.get_reagent_amount("chlorine")] Cl, [cell.reagents.get_reagent_amount("sodium_hydroxide")] NaOH")
	fs_check(cell.salt == 10 && cell.water_store == 70, "five steps used salt to [cell.salt], water to [cell.water_store]")
	fs_check(cell.fluid_supplies("chlorine") && cell.fluid_supplies("sodium_hydroxide") && cell.fluid_supplies("hydrogen") && !cell.fluid_supplies("water"), "pipes carry the cell's products and not its water")
	fs_check(cell.fluid_demand("sodiumchloride") == 110 && cell.fluid_receive("sodiumchloride", 5) == 5 && cell.salt == 15, "pipes bring salt in")
	// Drawing a product into an empty beaker (only one kind left to draw).
	cell.reagents.remove_reagent("chlorine", 5)
	var/obj/item/weapon/reagent_containers/glass/beaker/draw = new(T)
	fs_check(cell.attackby(draw, null), "an empty beaker draws from the cell")
	fs_check(draw.reagents.get_reagent_amount("sodium_hydroxide") == min(10, draw.amount_per_transfer_from_this) && !draw.reagents.get_reagent_amount("chlorine"), "drew [draw.reagents.get_reagent_amount("sodium_hydroxide")] NaOH")
	// No salt, no work.
	cell.salt = 0
	var/h = cell.reagents.get_reagent_amount("hydrogen")
	gas_works_step()
	fs_check(cell.reagents.get_reagent_amount("hydrogen") == h, "a cell without salt makes nothing")
	// A gasbag bubbles hydrogen into a reaction bench's secured beaker.
	var/obj/structure/reaction_bench/bench = new(locate(6, 5, 1))
	var/obj/item/weapon/reagent_containers/gas_vessel/bag = new(T)
	bag.reagents.add_reagent("hydrogen", 25)
	bench.attackby(bag, null)
	fs_check(bag.reagents.get_reagent_amount("hydrogen") == 25, "no beaker, no pour")
	var/obj/item/weapon/reagent_containers/glass/beaker/large/col = new(T)
	bench.install_beaker(col, null)
	bench.attackby(bag, null)
	fs_check(col.reagents.get_reagent_amount("hydrogen") == 10 && bag.reagents.get_reagent_amount("hydrogen") == 15, "one pour moves ten units: beaker [col.reagents.get_reagent_amount("hydrogen")], bag [bag.reagents.get_reagent_amount("hydrogen")]")
	// Hydrogen and chlorine at the bench make hydrogen chloride.
	col.reagents.add_reagent("chlorine", 10)
	fs_check(col.reagents.get_reagent_amount("hydrogen") == 10, "the secured beaker holds the mixture inert")
	fs_check(bench.synthesize("hydrogen_chloride") && col.reagents.get_reagent_amount("hydrogen_chloride") > 0, "bench makes hydrogen chloride from cell products")
	fs_phase_two(bench)
	fs_phase_three()

/proc/fs_phase_two(obj/structure/reaction_bench/bench)
	var/turf/T = locate(5, 6, 1)
	var/obj/item/weapon/reagent_containers/glass/old = bench.remove_beaker()
	if (old)
		qdel(old)
	var/obj/item/weapon/reagent_containers/glass/beaker/large/col = new(T)
	bench.install_beaker(col, null)
	// Phosphorus needs heat.
	col.reagents.add_reagent("bone_ash", 8)
	col.reagents.add_reagent("sacid", 4)
	col.reagents.add_reagent("carbon", 4)
	fs_check(!bench.synthesize("phosphorus_from_bone_ash"), "phosphorus needs a heated bench")
	bench.heated_until = world.time + 600
	fs_check(bench.synthesize("phosphorus_from_bone_ash") && col.reagents.get_reagent_amount("phosphorus") == 4 && !col.reagents.get_reagent_amount("bone_ash"), "heated bench made [col.reagents.get_reagent_amount("phosphorus")] phosphorus")
	col.reagents.clear_reagents()
	col.reagents.add_reagent("sodiumchloride", 40)
	col.reagents.add_reagent("chlorine", 2)
	fs_check(bench.synthesize("bromine_from_brine") && col.reagents.get_reagent_amount("bromine") == 2, "brine and chlorine gave [col.reagents.get_reagent_amount("bromine")] bromine")
	col.reagents.clear_reagents()
	col.reagents.add_reagent("sodiumchloride", 20)
	col.reagents.add_reagent("chlorine", 1)
	col.reagents.add_reagent("sacid", 1)
	fs_check(bench.synthesize("iodine_from_brine") && col.reagents.get_reagent_amount("iodine") == 1, "brine, chlorine and acid gave [col.reagents.get_reagent_amount("iodine")] iodine")
	// Outside a bench nothing happens: a plain beaker keeps its brine.
	var/obj/item/weapon/reagent_containers/glass/beaker/large/plain = new(T)
	plain.reagents.add_reagent("sodiumchloride", 20)
	plain.reagents.add_reagent("chlorine", 1)
	fs_check(!plain.reagents.get_reagent_amount("bromine") && plain.reagents.get_reagent_amount("sodiumchloride") == 20, "brine does not turn to bromine in an ordinary beaker")
	// Recipe gates: a recipe with a node is hidden from someone without the knowledge.
	var/datum/chemical_reaction/R = controlled_reaction("iodine_from_brine")
	fs_check(R && R.required_node == "pharmacology" && !R.known_by(null), "iodine is gated by Pharmacology")
	R = controlled_reaction("phosphorus_from_bone_ash")
	fs_check(R && R.known_by(null), "phosphorus is open at the bench")

/proc/fs_phase_three()
	var/turf/T = locate(8, 8, 1)
	var/obj/structure/gas_works/air_separation/probe/plant = new(T)
	for (var/i = 1 to 4)
		gas_works_step()
	fs_check(plant.reagents.get_reagent_amount("nitrogen") == 12 && plant.reagents.get_reagent_amount("oxygen") == 4, "air separation gave [plant.reagents.get_reagent_amount("nitrogen")] N, [plant.reagents.get_reagent_amount("oxygen")] O")
	fs_check(plant.fluid_supplies("nitrogen") && plant.fluid_supplies("oxygen"), "pipes carry nitrogen and oxygen from the plant")
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(T)
	plant.attackby(B, null)
	fs_check(B.reagents.get_reagent_amount("nitrogen") == min(12, B.amount_per_transfer_from_this) && !B.reagents.get_reagent_amount("oxygen"), "a beaker drew [B.reagents.get_reagent_amount("nitrogen")] nitrogen")
	var/obj/item/weapon/reagent_containers/gas_vessel/bag = new(T)
	plant.attackby(bag, null)
	fs_check(bag.reagents.get_reagent_amount("oxygen") == 4, "a gasbag took [bag.reagents.get_reagent_amount("oxygen")] oxygen")
	var/obj/structure/gas_works/air_separation/unpowered = new(locate(9, 8, 1))
	gas_works_step()
	fs_check(!unpowered.reagents.total_volume, "an uncabled plant makes nothing")
	// Ores carry their element, and each element is a registered reagent.
	for (var/path in feedstock_ore_types())
		var/obj/item/stack/ore/feedstock/O = new path(T)
		fs_check(O.element && chemical_reagents_list[O.element] && O.element_node && get_research_node(O.element_node) && (O.icon_state in icon_states(O.icon)), "[O.name] gives [O.element] with [O.element_node]")
	// A crafted laboratory dispenser starts empty and stores what is poured in.
	var/obj/structure/chemical_dispenser/full/laboratory/D = new(T)
	fs_check(!D.dispensable_reagents.len, "a new laboratory dispenser starts empty")
	D.beaker = new /obj/item/weapon/reagent_containers/glass/beaker(D)
	fs_check(!D.dispense_into_beaker("hydrogen", 5), "an empty dispenser gives nothing")
	var/obj/item/weapon/reagent_containers/glass/beaker/pour = new(T)
	pour.reagents.add_reagent("boron", 20)
	D.attackby(pour, null)
	fs_check(D.dispense_into_beaker("boron", 5) == 5, "a dispenser gives back what was poured in")

	var/obj/structure/chemical_dispenser/full/laboratory/gas_stock = new(T)
	var/obj/item/weapon/reagent_containers/gas_vessel/hydrogen_bag = new(T)
	hydrogen_bag.reagents.add_reagent("hydrogen", 15)
	gas_stock.attackby(hydrogen_bag, null)
	fs_check(!gas_stock.beaker && hydrogen_bag.reagents.total_volume == 0 && hydrogen_bag.loc == T, "a closed gasbag fills stock without a dispensing beaker or losing the bag")
	gas_stock.attackby(hydrogen_bag, null)
	hydrogen_bag.reagents.add_reagent("hydrogen", 8)
	gas_stock.attackby(hydrogen_bag, null)
	var/obj/item/weapon/reagent_containers/gas_vessel/cylinder/oxygen_cylinder = new(T)
	oxygen_cylinder.reagents.add_reagent("oxygen", 11)
	gas_stock.beaker = new /obj/item/weapon/reagent_containers/glass/beaker(gas_stock)
	var/obj/item/weapon/reagent_containers/glass/beaker/output_beaker = gas_stock.beaker
	gas_stock.attackby(oxygen_cylinder, null)
	fs_check(gas_stock.beaker == output_beaker && output_beaker.reagents.total_volume == 0 && oxygen_cylinder.reagents.total_volume == 0, "a cylinder fills stock without adding anything to the installed beaker")
	fs_check(gas_stock.dispense_into_beaker("hydrogen", 50) == 23 && gas_stock.dispense_into_beaker("hydrogen", 1) == 0, "hydrogen refills add exactly once, while an empty bag adds nothing")
	// Use a fresh beaker so different reagents never mix during the test.
	output_beaker.loc = T
	gas_stock.beaker = new /obj/item/weapon/reagent_containers/glass/beaker(gas_stock)
	fs_check(gas_stock.dispense_into_beaker("oxygen", 50) == 11 && gas_stock.dispense_into_beaker("oxygen", 1) == 0, "the cylinder's exact oxygen charge can be dispensed once")
	var/obj/item/pressure_tank/diving/air_bottle = new(T)
	var/air_before = air_bottle.air_seconds
	gas_stock.attackby(air_bottle, null)
	fs_check(air_bottle.air_seconds == air_before && air_bottle.loc == T && !gas_stock.dispensable_reagents.len, "a diving bottle is not a source of chemical reagent stock")
	var/obj/structure/chemical_dispenser/soda/soda = new(T)
	soda.beaker = new /obj/item/weapon/reagent_containers/glass/beaker(soda)
	var/obj/item/weapon/reagent_containers/gas_vessel/drinks_bag = new(T)
	drinks_bag.reagents.add_reagent("hydrogen", 3)
	soda.attackby(drinks_bag, null)
	fs_check(drinks_bag.reagents.get_reagent_amount("hydrogen") == 3, "a drinks dispenser still refuses sealed gasbags")
