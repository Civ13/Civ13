// Factory automation phase 3: fabricators and the curated factory recipe list.
// Runs the production sources through the shared resource-extraction fixture
// with ordinary game startup disabled; fabricator steps are called directly.
/world
	hub = ""
	hub_password = ""
	maxx = 16
	maxy = 16
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/fabricator_probe/New()
	return
/mob/living/human/fabricator_probe/New()
	return
/mob/living/human/fabricator_probe/update_icons()
	return
var/machine_failures = 0
var/machine_runtime_error = FALSE
/proc/machine_check(condition, label)
	if (!condition)
		machine_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	machine_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/proc/belt_floor(x, y)
	var/turf/T = locate(x, y, 1)
	return T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)
/proc/belt_run(steps)
	for (var/i in 1 to steps)
		factory_belts_step()
/proc/belt_count(atom/A, type)
	var/total = 0
	for (var/obj/item/stack/S in A)
		if (S.type == type)
			total += S.amount
	return total
/proc/belt_closed_crate(turf/T, capacity = 20)
	var/obj/structure/closet/crate/C = new(T)
	C.opened = FALSE
	C.storage_capacity = capacity
	for (var/obj/item/I in C)
		qdel(I)
	return C
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		populate_material_list()
		build_research_tree()
		map = new /obj/map_metadata/fabricator_probe
		map.ordinal_age = 8
		for (var/x in 1 to 16)
			for (var/y in 1 to 16)
				belt_floor(x, y)
		machine_check(!world.port, "fixture has no listening port")
		machine_recipe_checks()
		machine_fabricator_checks()
		machine_fabricator_lifecycle_checks()
		machine_plastics_checks()
		machine_blocked_power_checks()
		machine_reagent_input_checks()
		machine_stack_arm_checks()
	catch(var/exception/e)
		machine_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = machine_failures, "runtime_error" = machine_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/machine_power(obj/O, x, y)
	var/obj/structure/cable/C = new(locate(x, y, 1))
	var/obj/structure/engine/E = new(locate(x, y, 1))
	E.on = TRUE
	E.maxpower = 50
	E.connections = list(C)
	C.connections = list(O, E)
	O.powersource = C
	return list(C, E)


/proc/machine_blocked_power_checks()
	var/turf/site = locate(14, 11, 1)
	var/obj/structure/factory_fabricator/plastic_molder/M = new(site)
	var/list/grid = machine_power(M, 14, 12)
	var/obj/structure/cable/C = grid[1]
	var/obj/structure/engine/E = grid[2]
	E.maxpower = M.powerneeded
	var/obj/structure/factory_fabricator/load = new(locate(15, 12, 1))
	load.powerneeded = M.powerneeded
	load.powersource = C
	C.connections |= load
	var/obj/item/stack/polymer_pellets/feedstock = new(locate(13, 11, 1), 2, FALSE)
	machine_check(M.set_recipe("Injection - plastic tool handle") && M.factory_insert(feedstock) == 2, "the operator loads a plastic handle batch")
	M.fab_step()
	var/progress_before = M.progress
	machine_check(progress_before > 0 && M.powered && C.power_consumers[M] == M.powerneeded, "the running molder reserves the grid capacity")
	var/list/blockers = list()
	for (var/i in 1 to 14)
		blockers += new /obj/item/stack/material/woodplank(site, 1, FALSE)
	M.fab_step()
	machine_check(M.fab_status == "blocked" && M.fab_active && M.progress == progress_before && M.buffered(/obj/item/stack/polymer_pellets) == 2, "a blocked output pauses the original batch without spending feedstock")
	machine_check(!M.powered && !C.power_consumers[M] && M.icon_state == M.base_state, "a blocked fabricator releases its grid draw and shows its idle sprite")
	machine_check(load.draw_cable_power(), "another machine can draw the released power")
	C.update_power(-load.powerneeded, 1, load)
	for (var/obj/item/I in blockers)
		qdel(I)
	for (var/i in 1 to 8)
		M.fab_step()
		if (M.factory_offer())
			break
	var/obj/item/weapon/material/handle/molded/H = M.factory_offer()
	machine_check(istype(H) && !M.buffered(/obj/item/stack/polymer_pellets), "clearing the output lets the original batch finish once")
	for (var/obj/O in grid + list(M, load))
		qdel(O)

/proc/machine_recipe_checks()
	var/rows = 0
	for (var/line in splittext(file2text("config/crafting/factory_recipes.txt"), "\n"))
		if (findtext(line, "FACTORY:") == 1)
			rows++
	var/list/recipes = factory_load_recipes()
	machine_check(rows > 700 && recipes.len == rows && !factory_recipe_errors.len, "the curated factory list loads all [rows] recipes without errors ([english_list(factory_recipe_errors)])")
	var/datum/factory_recipe/flak = recipes["40mm flak clip"]
	var/datum/factory_recipe/missile = recipes["anti-aircraft missile"]
	machine_check(flak && flak.output_type == /obj/item/ammo_magazine/a40mm_flak && missile && missile.output_type == /obj/item/guided_missile, "both later recipe additions load with their configured products")
	var/datum/factory_recipe/R = recipes["electronic circuits"]
	machine_check(R && R.output_type == /obj/item/stack/material/electronics && R.output_amount == 3 && R.inputs[/obj/item/stack/material/copper] == 2 && R.inputs[/obj/item/stack/material/plastic] == 1 && R.tier == 2 && R.node == "automation", "recipe rows parse output, inputs, tier and node")
	for (var/name in recipes)
		var/datum/factory_recipe/F = recipes[name]
		machine_check(get_research_node(F.node), "recipe [name] names a real research node")
	text2file("FACTORY: ok|/obj/item/stack/material/steel|1|/obj/item/stack/material/iron=1|10|1|automation\nFACTORY: bad output|/obj/nothing|1|/obj/item/stack/material/iron=1|10|1|automation\nFACTORY: bad input|/obj/item/stack/material/steel|1|/obj/item/stack/material/iron=0|10|1|automation\nFACTORY: short|/obj/item/stack/material/steel|1\nFACTORY: ok|/obj/item/stack/material/steel|1|/obj/item/stack/material/iron=1|10|1|automation\n", "bad_recipes.txt")
	var/list/bad = factory_load_recipes("bad_recipes.txt")
	machine_check(bad.len == 1 && factory_recipe_errors.len == 4, "invalid and duplicate rows are reported and skipped")
	factory_load_recipes()
	machine_check(factory_get_recipes().len == rows && !factory_recipe_errors.len, "all [rows] configured recipes reload without errors")
	var/datum/factory_recipe/SL = factory_get_recipes()["synthetic leather"]
	machine_check(SL && SL.output_type == /obj/item/stack/material/leather/synthetic && SL.output_amount == 2 && SL.inputs[/obj/item/stack/material/cloth] == 1 && SL.inputs[/obj/item/stack/material/plastic] == 1 && SL.tier == 1 && SL.node == "synthetics", "synthetic leather is two sheets from one cloth and one plastic, with Synthetic Fabrics")
	var/obj/item/stack/material/leather/synthetic/fake = new(locate(16, 16, 1), 2, FALSE)
	var/obj/item/stack/material/leather/real = new(locate(16, 16, 1), 2, FALSE)
	machine_check(fake.material && fake.material == real.material && fake.default_type == "leather" && fake.name == "synthetic leather sheets" && fake.icon_state == "sheet-synthleather" && (fake.icon_state in icon_states(fake.icon)) && !factory_stack_matches(fake, real), "synthetic leather crafts as leather but keeps its own name, sprite and stack")
	fake.amount = 40
	fake.update_icon()
	machine_check(fake.icon_state == "sheet-synthleather_3" && (fake.icon_state in icon_states(fake.icon)), "a big synthetic leather stack shows its big-stack sprite")
	qdel(fake)
	qdel(real)
	var/list/node_map = recipe_node_requirements
	var/list/tiers = list("/obj/structure/factory_arm/stack" = "digital_computing", "/obj/structure/factory_fabricator" = "assembly_line", "/obj/structure/factory_fabricator/automated" = "automation", "/obj/structure/factory_fabricator/computerized" = "digital_computing", "/obj/structure/factory_fabricator/printer" = "additive_manufacturing")
	var/node_ok = TRUE
	for (var/path in tiers)
		if (node_map[path] != tiers[path])
			node_ok = FALSE
	machine_check(node_ok, "each fabricator tier is gated behind its research node")

/proc/machine_done(faction, node)
	var/list/entry = map.ensure_node_entry(faction, node)
	entry[RNODE_ENTRY_STATUS] = RNODE_DONE

/proc/machine_fabricator_checks()
	var/obj/structure/factory_fabricator/F = new(locate(2, 2, 1))
	var/obj/structure/factory_fabricator/computerized/C = new(locate(8, 2, 1))
	map.faction_baseline_era["probe_civ"] = 1 // founded before industry, so research is earned
	machine_check(!F.available_recipes("probe_civ").len, "a faction without the research gets no recipes")
	machine_done("probe_civ", "assembly_line")
	machine_done("probe_civ", "automation")
	machine_done("probe_civ", "digital_computing")
	var/list/basic = F.available_recipes("probe_civ")
	machine_check(basic.len == 16 && ("brass" in basic) && ("barbwire" in basic) && ("bronze" in basic) && ("wrench" in basic) && !("ammo belt" in basic) && !("electronic circuits" in basic), "a tier 1 fabricator lists only tier 1 recipes")
	machine_check(C.available_recipes("probe_civ").len == 19, "a tier 3 fabricator lists every researched non-printing recipe")
	machine_printer_checks()
	machine_check(!F.set_recipe("no such recipe") && !F.recipe_name, "unknown recipes are refused")
	var/obj/item/stack/material/iron/iron = new(locate(1, 2, 1), 10, FALSE)
	machine_check(!F.factory_accepts(iron), "a fabricator without a recipe takes nothing")
	machine_check(F.set_recipe("barbwire") && F.fab_active, "setting a recipe wakes the fabricator")
	var/obj/item/stack/material/copper/copper = new(locate(1, 3, 1), 5, FALSE)
	machine_check(!F.factory_accepts(copper), "a fabricator refuses what its recipe does not use")
	machine_check(F.factory_accepts(iron) == 4, "a fabricator buffers two cycles of each input")
	machine_check(F.factory_insert(iron) == 4 && F.buffered(/obj/item/stack/material/iron) == 4 && iron.amount == 6, "inserted inputs fill the buffer and the rest stays behind")
	machine_check(!F.factory_accepts(iron), "a full buffer refuses more")
	F.fab_step()
	machine_check(F.progress == 0 && !F.powered && F.fab_active, "no progress without power")
	var/list/power = machine_power(F, 2, 3)
	for (var/i in 1 to 3)
		F.fab_step()
	machine_check(F.progress == 30 && F.powered && F.buffered(/obj/item/stack/material/iron) == 4, "powered steps add progress without spending inputs early")
	F.fab_step()
	var/obj/item/stack/material/barbwire/wire = locate() in F.loc
	machine_check(F.progress == 0 && wire && wire.amount == 3 && F.buffered(/obj/item/stack/material/iron) == 2, "a finished cycle spends one cycle of inputs and leaves output on the tile")
	machine_check(F.factory_offer() == wire && !F.factory_offer(0, /obj/item/stack/material/steel), "the fabricator offers its output and honours arm filters")
	var/obj/structure/closet/crate/crate = belt_closed_crate(locate(3, 2, 1))
	machine_check(F.factory_take(wire, crate) && wire.loc == crate, "an arm can take the output away")
	F.fab_step()
	F.fab_step()
	var/obj/structure/engine/E = power[2]
	E.on = FALSE
	F.fab_step()
	machine_check(!F.powered && F.progress == 20 && F.buffered(/obj/item/stack/material/iron) == 2, "a power cut pauses the cycle without losing progress or inputs")
	E.on = TRUE
	F.fab_step()
	F.fab_step()
	var/obj/item/stack/material/barbwire/second = locate() in F.loc
	machine_check(second && second.amount == 3 && !F.buffered(/obj/item/stack/material/iron), "restored power finishes the paused cycle")
	F.fab_step()
	machine_check(!F.fab_active && !(F in factory_active_fabricators), "a fabricator without inputs sleeps")
	machine_check(F.factory_insert(iron) == 4 && F.fab_active, "new inputs wake it")
	for (var/i in 1 to 12)
		new /obj/item/stack/material/stone(F.loc, 1, FALSE)
	F.fab_step()
	machine_check(F.progress == 0, "a crowded output tile makes the fabricator wait")
	for (var/obj/item/stack/material/stone/S in F.loc)
		qdel(S)
	machine_item_output_checks()
	machine_check(C.cycle_time(factory_get_recipes()["electronic components"]) == 75, "a computerized fabricator runs at half the tier 1 time")
	for (var/obj/O in power + list(iron, copper, crate, second, C))
		qdel(O)
	qdel(F)

/proc/machine_fabricator_lifecycle_checks()
	var/obj/structure/factory_fabricator/automated/F = new(locate(2, 8, 1))
	F.set_recipe("electronic circuits")
	var/obj/item/stack/material/copper/copper = new(locate(1, 8, 1), 3, FALSE)
	var/obj/item/stack/material/plastic/plastic = new(locate(1, 9, 1), 3, FALSE)
	F.factory_insert(copper)
	F.factory_insert(plastic)
	machine_check(F.buffered(/obj/item/stack/material/copper) == 3 && F.buffered(/obj/item/stack/material/plastic) == 2, "every input of a recipe buffers on its own")
	F.progress = 999
	F.fab_active = FALSE
	F.after_load()
	machine_check(F.progress == 45 && F.fab_active && !F.powered, "load clamps progress to the cycle and resumes the fabricator unpowered")
	machine_check(!F.persistence_runtime_var("recipe_name") && !F.persistence_runtime_var("progress") && F.persistence_runtime_var("fab_active"), "the recipe and progress are saved; the active flag is not")
	F.recipe_name = "removed recipe"
	F.after_load()
	machine_check(!F.recipe_name && !F.progress, "load clears a recipe the list no longer has")
	F.recipe_name = "electronic circuits"
	var/turf/T = F.loc
	F.set_recipe("cable coil")
	var/ejected = 0
	for (var/obj/item/stack/material/copper/S in T)
		ejected += S.amount
	machine_check(!F.contents.len && ejected == 3, "changing the recipe returns the old buffer to the floor")
	F.factory_insert(locate(/obj/item/stack/material/copper) in T)
	qdel(F)
	var/left = 0
	for (var/obj/item/stack/material/copper/S in T)
		left += S.amount
	machine_check(left == 3 && !(F in factory_active_fabricators), "removing a fabricator drops its buffer")

/proc/machine_arm_swing(obj/structure/factory_arm/A)
	A.next_swing = 0
	A.arm_step()

/proc/machine_stack_arm_checks()
	var/obj/structure/closet/crate/source = belt_closed_crate(locate(1, 13, 1), 40)
	var/obj/structure/closet/crate/dest = belt_closed_crate(locate(3, 13, 1), 40)
	for (var/i in 1 to 12)
		new /obj/item/stack/material/steel(source, 1, FALSE)
	for (var/i in 1 to 2)
		new /obj/item/stack/material/copper(source, 1, FALSE)
	var/obj/structure/factory_arm/stack/A = new(locate(2, 13, 1))
	A.set_dir(EAST)
	var/list/power = machine_power(A, 2, 14)
	A.on = TRUE
	machine_check(A.powerneeded == 10 && A.batch == 10, "a stack arm draws ten power units and lifts ten items")
	machine_arm_swing(A)
	machine_check(belt_count(dest, /obj/item/stack/material/steel) == 10 && belt_count(source, /obj/item/stack/material/steel) == 2 && belt_count(source, /obj/item/stack/material/copper) == 2 && !A.contents.len, "with no filter a stack arm moves ten items of the first kind in one swing")
	machine_arm_swing(A)
	machine_check(belt_count(dest, /obj/item/stack/material/steel) == 12 && belt_count(dest, /obj/item/stack/material/copper) == 0, "a batch never mixes kinds")
	for (var/i in 1 to 3)
		new /obj/item/stack/material/steel(source, 1, FALSE)
	A.filter_type = /obj/item/stack/material/copper
	machine_arm_swing(A)
	machine_check(belt_count(dest, /obj/item/stack/material/copper) == 2 && belt_count(source, /obj/item/stack/material/steel) == 3, "a filter limits a stack arm to one kind")
	var/obj/structure/factory_arm/sorting/S = new(locate(2, 15, 1))
	machine_check(!S.wanted(new /obj/item/stack/material/steel(locate(5, 15, 1), 1, FALSE)), "a sorting arm with no filter still moves nothing")
	var/obj/structure/factory_arm/F = new(locate(5, 13, 1))
	F.set_dir(EAST)
	var/obj/structure/closet/crate/fsource = belt_closed_crate(locate(4, 13, 1), 40)
	var/obj/structure/closet/crate/fdest = belt_closed_crate(locate(6, 13, 1), 40)
	for (var/i in 1 to 3)
		new /obj/item/stack/material/steel(fsource, 1, FALSE)
	var/list/fpower = machine_power(F, 5, 14)
	F.on = TRUE
	machine_arm_swing(F)
	machine_check(belt_count(fdest, /obj/item/stack/material/steel) == 1, "a feeder arm still moves one item a swing")
	for (var/obj/O in power + fpower + list(A, F, S, source, dest, fsource, fdest))
		qdel(O)

// Recipes whose output is a plain item make one item per unit of output.
/proc/machine_item_output_checks()
	var/obj/structure/factory_fabricator/T = new(locate(10, 2, 1))
	var/list/power = machine_power(T, 10, 3)
	T.set_recipe("screwdriver")
	var/obj/item/stack/material/iron/iron = new(locate(11, 2, 1), 4, FALSE)
	machine_check(T.factory_insert(iron) == 4, "a tool recipe buffers its iron")
	for (var/i in 1 to 4)
		T.fab_step()
	var/obj/item/weapon/screwdriver/S = locate() in T.loc
	machine_check(S && T.buffered(/obj/item/stack/material/iron) == 2 && T.factory_offer() == S, "a fabricator makes a screwdriver from two iron and offers it")
	T.set_recipe("rifle casings")
	var/obj/item/stack/material/copper/copper = new(locate(11, 2, 1), 2, FALSE)
	T.factory_insert(copper)
	T.fab_step()
	T.fab_step()
	var/obj/item/stack/ammopart/casing/rifle/casings = locate() in T.loc
	machine_check(casings && casings.amount == 3, "a fabricator makes three rifle casings from one copper")
	for (var/obj/O in power + list(T, S, casings))
		qdel(O)

// Digital Age 3D printer: prints only the tier 4 rows, from plastic.
/proc/machine_printer_checks()
	var/obj/structure/factory_fabricator/printer/P = new(locate(12, 5, 1))
	machine_check(!P.available_recipes("probe_civ").len, "a 3D printer lists nothing before 3D Printing is researched")
	machine_done("probe_civ", "additive_manufacturing")
	var/list/prints = P.available_recipes("probe_civ")
	var/only_prints = prints.len == 12
	for (var/name in prints)
		var/datum/factory_recipe/R = factory_recipes[name]
		if (R.tier != 4 || R.node != "additive_manufacturing")
			only_prints = FALSE
	machine_check(only_prints && !("barbwire" in prints), "a 3D printer lists only the twelve printing recipes")
	var/obj/structure/factory_fabricator/computerized/C = new(locate(14, 5, 1))
	machine_check(!("printed hardhat" in C.available_recipes("probe_civ")), "older fabricators cannot run printing recipes")
	machine_check(P.set_recipe("printed hardhat"), "a 3D printer takes a printing recipe")
	var/obj/item/stack/material/plastic/plastic = new(locate(13, 5, 1), 10, FALSE)
	machine_check(P.factory_insert(plastic) == 6 && plastic.amount == 4, "a 3D printer buffers two cycles of plastic")
	var/list/power = machine_power(P, 12, 6)
	for (var/i in 1 to 3)
		P.fab_step()
	var/obj/item/clothing/head/helmet/modern/hardhat/H = locate() in P.loc
	machine_check(H && P.buffered(/obj/item/stack/material/plastic) == 3 && P.icon_state == "autoclaveb", "a powered 3D printer prints a hardhat from three plastic in three seconds")
	for (var/obj/O in power + list(P, C, plastic, H))
		qdel(O)
	// Resin 3D printer (resin_printer.dm): only the photopolymer rows.
	var/obj/structure/factory_fabricator/printer/resin/RP = new(locate(12, 5, 1))
	var/list/resin_prints = RP.available_recipes("probe_civ")
	var/only_resin = resin_prints.len == 5
	for (var/name in resin_prints)
		if (!factory_resin_print(factory_recipes[name]))
			only_resin = FALSE
	machine_check(only_resin, "a resin 3D printer lists only the five resin printing recipes")
	machine_check(RP.set_recipe("resin printed gear set"), "a resin 3D printer takes a resin printing recipe")
	var/obj/item/stack/photopolymer/bottles = new(locate(13, 5, 1), 5)
	machine_check(RP.factory_insert(bottles) == 2 && bottles.amount == 3, "a resin 3D printer buffers two cycles of resin")
	var/list/rpower = machine_power(RP, 12, 6)
	for (var/i in 1 to 2)
		RP.fab_step()
	var/obj/item/machine_part/gear/printed/G = locate() in RP.loc
	machine_check(G && G.precise && RP.buffered(/obj/item/stack/photopolymer) == 1 && RP.icon_state == "resin_printer_on", "a powered resin 3D printer prints a precise gear set from one bottle")
	for (var/obj/O in rpower + list(RP, bottles, G))
		qdel(O)

// Keep real production logic and omit only the 60-second wall-time
// timer. The probe calls that same callback at each simulated due batch.
/obj/structure/bakelizer/plastics_probe/queue_refine(epoch)
	return

/proc/machine_plastics_checks()
	var/turf/pellet_site = locate(4, 15, 1)
	var/turf/mold_site = locate(7, 15, 1)
	var/obj/structure/bakelizer/plastics_probe/K = new(pellet_site)
	var/obj/structure/factory_fabricator/plastic_molder/M = new(mold_site)
	var/obj/structure/factory_fabricator/F = new(locate(9, 15, 1))
	var/obj/structure/factory_fabricator/printer/P = new(locate(11, 15, 1))
	var/obj/structure/factory_fabricator/printer/resin/RP = new(locate(12, 15, 1))
	var/recipe = "Injection - plastic tool handle"
	var/pellets = /obj/item/stack/polymer_pellets
	var/handle = /obj/item/weapon/material/handle/molded
	map.faction_baseline_era["plastics_probe"] = 1
	machine_check(!M.available_recipes("plastics_probe").len, "the molder does not list products before Industrial Plastics")
	machine_done("plastics_probe", "industrial_plastics")
	var/list/modes = M.available_recipes("plastics_probe")
	machine_check(modes.len == 6 && ("Extrusion - plastic sheet" in modes) && ("Blow molding - empty plastic bottle" in modes) && ("Film forming - plastic bag" in modes) && (recipe in modes), "all six products at the dedicated molder use Industrial Plastics")
	machine_check(recipe_node_requirements["/obj/structure/factory_fabricator/plastic_molder"] == "industrial_plastics", "construction shares the new knowledge gate")
	machine_check(!F.set_recipe(recipe) && !P.set_recipe(recipe) && !RP.set_recipe(recipe) && !M.set_recipe("printed screwdriver"), "ordinary fabricators and both printers refuse molding, and the molder refuses old recipes")
	F.recipe_name = recipe
	F.after_load()
	machine_check(!F.current_recipe() && !F.recipe_name, "load cannot admit a molding recipe on an ordinary fabricator")

	K.setting = "polymer_pellets"
	K.volume = 4
	machine_check(!K.bakelizer_refine_batch() && K.volume == 4 && !K.polymer_pellets, "short crude stock makes no pellets and pays nothing")
	K.volume = 0
	var/turf/well_site = locate(3, 15, 1)
	var/obj/structure/oil_spring/spring = new(well_site)
	var/obj/item/weapon/reagent_containers/glass/barrel/barrel = new(well_site)
	var/obj/structure/oilwell/well = new(well_site)
	spring.counter = 2
	well.load_barrel()
	well.pump_batch()
	well.unload_barrel()
	machine_check(!well.work_barrel && barrel.loc == well_site && barrel.reagents.get_reagent_amount("petroleum") == 20 && spring.counter == 1, "one land oil-well batch fills and releases a barrel containing twenty petroleum")
	machine_check(K.bakelizer_load_petroleum(barrel) == 20 && K.volume == 20 && !barrel.reagents.total_volume, "the same oil-well barrel transfers exactly twenty crude units to the Bakelizer")
	K.active = TRUE
	K.refine(K.refine_epoch - 1)
	machine_check(K.volume == 20 && !K.polymer_pellets, "a stale timed run cannot take petroleum")
	K.refine(K.refine_epoch)
	machine_check(!K.active && !K.powered && K.volume == 20 && !K.polymer_pellets, "uncabled timed run stops without consumption")
	machine_power(K, 4, 16)
	K.active = TRUE
	K.refine(K.refine_epoch)
	K.refine(K.refine_epoch)
	machine_check(K.active && K.volume == 10 && K.polymer_pellets == 2 && !K.plastic && !K.stock, "two powered batches spend exactly ten crude on two pellet measures and leave ten crude in the Bakelizer")
	well.load_barrel()
	well.pump_batch()
	well.unload_barrel()
	machine_check(K.bakelizer_load_petroleum(barrel) == 20 && K.volume == 30 && !barrel.reagents.total_volume, "the second full pump batch adds exactly twenty crude")
	K.active = TRUE
	K.after_load()
	machine_check(!K.active && !K.powered && K.polymer_pellets == 2 && K.volume == 30 && K.persistence_runtime_var("refine_epoch") && !K.persistence_runtime_var("polymer_pellets"), "load stops the Bakelizer and preserves thirty crude and two paid pellets")
	K.setting = "plastic"
	machine_check(K.bakelizer_refine_batch() && K.plastic == 1 && K.volume == 25 && K.polymer_pellets == 2, "old sheet output still yields one sheet for five crude and leaves the pellets untouched")
	K.active = TRUE
	for (var/i in 1 to 5)
		K.refine(K.refine_epoch)
	machine_check(!K.active && !K.powered && !K.volume && K.plastic == 6 && K.polymer_pellets == 2, "five more powered sheet batches exhaust the crude, stop the Bakelizer and preserve the paid pellets")
	machine_check(K.bakelizer_eject_pellets(null) && !K.bakelizer_eject_pellets(null), "paid pellet stock is ejected once")
	var/obj/item/stack/polymer_pellets/feed = locate() in pellet_site
	machine_check(feed && feed.amount == 2 && M.set_recipe(recipe) && M.factory_insert(feed) == 2 && M.buffered(pellets) == 2, "the same two paid pellets enter the injection machine")
	var/obj/item/stack/material/plastic/wrong = new(locate(6, 15, 1), 1, FALSE)
	machine_check(!M.factory_insert(wrong) && wrong.amount == 1, "plastic sheets cannot be mistaken for feedstock")
	M.fab_step()
	machine_check(!M.progress && M.buffered(pellets) == 2 && isnull(locate(handle) in mold_site), "unpowered molder makes nothing and keeps the feed")
	var/list/power = machine_power(M, 7, 16)
	M.fab_step()
	M.fab_step()
	var/obj/structure/engine/E = power[2]
	E.on = FALSE
	M.fab_step()
	machine_check(M.progress == 20 && M.buffered(pellets) == 2, "power loss pauses molding before any debit")
	E.on = TRUE
	M.fab_step()
	M.fab_step()
	var/obj/item/weapon/material/handle/molded/H = locate() in mold_site
	machine_check(H && H.get_material_name() == "plastic" && !M.buffered(pellets) && M.factory_offer() == H, "two paid pellets yield one functional plastic handle, available to automation")

	var/obj/structure/reaction_bench/B = new(locate(13, 15, 1))
	var/obj/item/weapon/reagent_containers/glass/beaker/glass = new(locate(13, 15, 1))
	machine_check(B.install_beaker(glass, null), "the old chemistry bench accepts a beaker for the alternate pellet batch")
	glass.reagents.add_reagent("polyethylene", 3)
	glass.reagents.add_reagent("polypropylene", 4)
	machine_check(!B.finish_polymer_product("polyethylene_pellets") && glass.reagents.get_reagent_amount("polyethylene") == 3, "the bench will not spend a short or wrong polymer batch")
	machine_check(B.finish_polymer_product("polypropylene_pellets") && !glass.reagents.has_reagent("polypropylene", 1) && glass.reagents.get_reagent_amount("polyethylene") == 3, "the bench granulates only the selected polymer")
	var/obj/item/stack/polymer_pellets/bench_stock = locate() in get_turf(B)
	var/bottle = /obj/item/weapon/reagent_containers/food/drinks/bottle/plastic
	machine_check(bench_stock && bench_stock.amount == 1 && M.set_recipe("Blow molding - empty plastic bottle") && M.factory_insert(bench_stock) == 1, "bench pellets are interchangeable with the bulk feed")
	for (var/i in 1 to 3)
		M.fab_step()
	var/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/bottle_out = locate(bottle) in mold_site
	machine_check(bottle_out && !bottle_out.reagents.total_volume && !M.buffered(pellets), "blow molding makes an empty bottle, not free drink contents")

// Piped reagents as fabricator inputs: recipe rows, the tank as a pipe sink,
// hand pouring, consumption on completion and draining on a recipe change.
/proc/machine_reagent_input_checks()
	var/datum/factory_recipe/R = factory_get_recipes()["7.62x39mm cartridges"]
	machine_check(R && R.output_type == /obj/item/ammo_casing/a762x39 && R.output_amount == 4 && R.inputs[/obj/item/stack/ammopart/casing/rifle] == 4 && R.inputs[/obj/item/stack/ammopart/bullet] == 4 && R.reagent_inputs["gunpowder"] == 6, "a cartridge row parses casings, bullets and a gunpowder reagent input")
	var/datum/factory_recipe/B = factory_get_recipes()["stoppered plastic bottle"]
	machine_check(B && !B.inputs.len && B.reagent_inputs["polyethylene"] == 4 && B.reagent_inputs["butylrubber"] == 1, "a row may take only reagents")
	text2file("FACTORY: ok|/obj/item/stack/material/plastic|1|reagent:polyethylene=4|10|1|automation\nFACTORY: unknown reagent|/obj/item/stack/material/plastic|1|reagent:no_such_reagent=4|10|1|automation\nFACTORY: zero reagent|/obj/item/stack/material/plastic|1|reagent:polyethylene=0|10|1|automation\nFACTORY: too much|/obj/item/stack/material/plastic|1|reagent:polyethylene=101|10|1|automation\nFACTORY: repeated|/obj/item/stack/material/plastic|1|reagent:polyethylene=1;reagent:polyethylene=1|10|1|automation\n", "bad_reagent_recipes.txt")
	var/list/bad = factory_load_recipes("bad_reagent_recipes.txt")
	machine_check(bad.len == 1 && factory_recipe_errors.len == 4, "unknown, empty, oversized and repeated reagent inputs are rejected")
	factory_load_recipes()
	machine_done("probe_civ", "selfloading_firearms")
	machine_done("probe_civ", "industrial_plastics")
	var/obj/structure/factory_fabricator/F = new(locate(12, 8, 1))
	machine_check(!F.reagents && !F.fluid_demand_tier(), "an item-only fabricator has no tank and no pipe role")
	machine_check(("7.62x39mm cartridges" in F.available_recipes("probe_civ")) && F.set_recipe("7.62x39mm cartridges"), "a researched cartridge row can be set")
	machine_check(F.fluid_demand_tier() == FLUID_TIER_SINK && F.fluid_demand("gunpowder") == 12 && !F.fluid_demand("water"), "with a reagent recipe the fabricator is a pipe sink for two cycles of that reagent only")
	machine_check(F.fluid_receive("gunpowder", 20) == 12 && F.tank_amount("gunpowder") == 12 && !F.fluid_demand("gunpowder"), "piped gunpowder fills the tank up to two cycles")
	machine_check(F.flags & NOREACT, "the tank never reacts its contents")
	var/obj/item/stack/ammopart/casing/rifle/casings = new(locate(11, 8, 1), 8)
	var/obj/item/stack/ammopart/bullet/bullets = new(locate(11, 8, 1), 8)
	F.factory_insert(casings)
	F.factory_insert(bullets)
	machine_check(F.inputs_ready(R), "casings, bullets and gunpowder make the inputs ready")
	F.reagents.remove_reagent("gunpowder", 7)
	machine_check(!F.inputs_ready(R), "too little gunpowder holds the cycle")
	var/obj/item/weapon/reagent_containers/glass/beaker/large/jar = new(locate(11, 8, 1))
	jar.reagents.add_reagent("gunpowder", 30)
	jar.reagents.add_reagent("water", 10)
	var/mob/living/human/fabricator_probe/H = new(locate(11, 8, 1))
	machine_check(F.fab_pour(jar, H) == 7 && F.tank_amount("gunpowder") == 12 && jar.reagents.get_reagent_amount("gunpowder") == 23 && jar.reagents.get_reagent_amount("water") == 10 && !F.tank_amount("water"), "pouring by hand tops up only the recipe's reagents")
	var/list/power = machine_power(F, 12, 9)
	var/turf/T = get_turf(F)
	for (var/i in 1 to 6)
		F.fab_step()
	var/rounds = 0
	for (var/obj/item/ammo_casing/a762x39/C in T)
		rounds++
	machine_check(rounds == 4 && F.tank_amount("gunpowder") == 6 && F.buffered(/obj/item/stack/ammopart/casing/rifle) == 4 && F.buffered(/obj/item/stack/ammopart/bullet) == 4, "a finished cycle makes four cartridges and spends one cycle of every input")
	machine_check(F.set_recipe("butyl gasket") && !F.tank_amount("gunpowder") && F.fluid_demand("butylrubber") == 2, "a new recipe drains reagents it does not use")
	F.fluid_receive("butylrubber", 2)
	F.fab_step()
	F.fab_step()
	machine_check(locate(/obj/item/butyl_stopper/gasket) in T, "a reagent-only recipe runs from its tank alone")
	for (var/obj/O in power)
		qdel(O)
	qdel(H)
	qdel(jar)
	qdel(F)
