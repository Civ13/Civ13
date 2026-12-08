// Factory automation phase 2b: furnace and powered saw mill ports. Runs the
// production sources through the shared resource-extraction fixture with
// ordinary game startup disabled; machine steps are called directly.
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
/obj/map_metadata/machine_probe/New()
	return
/mob/living/human/machine_probe/New()
	return
/mob/living/human/machine_probe/update_icons()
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
// A probe-only prime mover that always drives its neighbours at half hand time.
/obj/structure/workshop_machine/mover/machine_probe_drive
	anchored = TRUE
	drive_factor = 0.5
	drive_capacity = 10
/obj/structure/workshop_machine/mover/machine_probe_drive/idle_reason()
	return null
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
		map = new /obj/map_metadata/machine_probe
		map.ordinal_age = 8
		for (var/x in 1 to 16)
			for (var/y in 1 to 16)
				belt_floor(x, y)
		machine_check(!world.port, "fixture has no listening port")
		// The smelter now finishes with a timer even in an isolated world.
		Master.start_timer_loop()
		machine_furnace_checks()
		machine_blast_furnace_checks()
		machine_mill_checks()
		machine_hopper_bag_checks()
		machine_bakelizer_collection_checks()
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

/proc/machine_bakelizer_collection_checks()
	machine_collect_plastic(locate(12, 3, 1), 7, 10, "an existing partial pile")
	machine_collect_plastic(locate(12, 6, 1), 7, 49, "a nearly full pile")
	machine_collect_plastic(locate(12, 9, 1), 105, 0, "several stacks of stock")
	machine_collect_plastic(locate(12, 12, 1), 7, 0, "a small batch on a clear tile")

/proc/machine_collect_plastic(turf/site, stored, existing, label)
	var/mob/living/human/machine_probe/operator = new(get_step(site, SOUTH))
	operator.stat = CONSCIOUS
	var/obj/structure/bakelizer/machine = new(site)
	machine.plastic = stored
	if (existing)
		new /obj/item/stack/material/plastic(site, existing, FALSE)

	usr = operator
	machine.empty()
	usr = null
	var/total = belt_count(site, /obj/item/stack/material/plastic)
	machine_check(!machine.plastic && total == existing + stored, "Remove Plastic collects all [stored] sheets with [label] (found [total] on the floor)")
	var/within_capacity = TRUE
	for (var/obj/item/stack/material/plastic/pile in site)
		within_capacity = within_capacity && pile.amount > 0 && pile.amount <= pile.max_amount
	machine_check(total && within_capacity, "Remove Plastic leaves usable stack sizes with [label]")

	usr = operator
	machine.empty()
	usr = null
	machine_check(belt_count(site, /obj/item/stack/material/plastic) == total, "Remove Plastic cannot collect stock twice with [label]")

/proc/machine_furnace_checks()
	var/obj/structure/furnace/F = new(locate(2, 2, 1))
	F.smelt_time = 5 // the probe's daemon has thirty seconds
	var/obj/item/stack/ore/iron/ore = new(locate(1, 2, 1), 60)
	var/obj/item/stack/ore/coal/coal = new(locate(1, 3, 1), 5)
	var/obj/item/stack/ore/charcoal/charcoal = new(locate(1, 6, 1), 30)
	var/obj/item/stack/material/stone/stone = new(locate(1, 4, 1), 5, FALSE)
	machine_check(F.factory_accepts(ore) == 50, "a bloomery takes up to fifty iron ore from automation")
	machine_check(!F.factory_accepts(stone), "a bloomery refuses what it cannot smelt or burn")
	F.anchored = FALSE
	machine_check(!F.factory_accepts(ore), "an unanchored bloomery has no port")
	F.anchored = TRUE
	machine_check(F.factory_insert(ore) == 50 && F.iron == 50 && ore.amount == 10 && !F.on, "ore alone loads without starting a smelt and the rest stays behind")
	machine_check(!F.factory_accepts(ore), "a full bloomery refuses more ore")
	machine_check(!F.factory_accepts(coal) && coal.amount == 5, "a bloomery refuses raw coal from automation")
	machine_check(F.factory_insert(charcoal) == 21 && charcoal.amount == 9 && F.on && F.fuel == 0.5, "charcoal from automation covers a full load's firing, starts the smelt and pays for it")
	machine_check(!F.factory_offer(), "a smelting bloomery offers nothing yet")
	sleep(10)
	var/obj/item/stack/ore/iron_sponge/sponge = locate() in F.loc
	machine_check(!F.on && F.iron == 0 && sponge && sponge.amount == 50, "the smelt leaves sponge iron on the bloomery's tile")
	machine_check(sponge && F.factory_offer() == sponge, "the bloomery offers its sponge iron")
	var/obj/structure/closet/crate/C = belt_closed_crate(locate(3, 2, 1))
	machine_check(sponge && F.factory_take(sponge, C) && sponge.loc == C, "an arm can take the sponge iron away")
	var/obj/item/stack/ore/iron/more = new(locate(1, 7, 1), 5)
	machine_check(F.factory_insert(charcoal) == 9 && QDELETED(charcoal) && !F.on && F.fuel == 23, "fuel alone loads without starting a smelt")
	machine_check(F.factory_insert(more) == 5 && F.on && F.fuel == 16, "a fuelled bloomery restarts when more ore arrives")
	var/obj/structure/furnace/kiln/K = new(locate(5, 2, 1))
	var/obj/item/stack/ore/iron/kiln_ore = new(locate(1, 8, 1), 5)
	machine_check(!K.factory_accepts(kiln_ore) && !K.factory_offer(), "clay kilns stay manual")
	for (var/obj/O in list(ore, coal, charcoal, stone, C, K, kiln_ore))
		qdel(O)
	qdel(F)

	var/obj/structure/furnace/coke_furnace = new(locate(2, 3, 1))
	coke_furnace.smelt_time = 5
	var/obj/item/stack/ore/iron/coke_ore = new(locate(1, 3, 1), 50)
	var/obj/item/stack/ore/coke/coke = new(locate(1, 3, 1), 17)
	var/obj/item/stack/ore/coke/final_coke = new(locate(1, 4, 1), 2)
	machine_check(coke_furnace.factory_insert(coke_ore) == 50 && coke_furnace.factory_insert(coke) == 17 && !coke_furnace.on && coke_furnace.fuel == 51, "a full coke-fired bloomery still waits while short of fuel")
	machine_check(coke_furnace.factory_insert(final_coke) == 1 && final_coke.amount == 1 && coke_furnace.on && coke_furnace.fuel == 2, "automation accepts just the last whole coke piece and preserves the surplus")
	sleep(10)
	machine_check(!coke_furnace.on && !coke_furnace.iron && belt_count(coke_furnace.loc, /obj/item/stack/ore/iron_sponge) == 50, "the full coke-fired batch smelts")
	qdel(coke_furnace)
	qdel(final_coke)

/proc/machine_blast_furnace_checks()
	var/obj/structure/furnace/blast_furnace/B = new(locate(2, 5, 1))
	var/obj/item/stack/ore/iron/ore = new(locate(1, 5, 1), 10)
	var/obj/item/stack/ore/charcoal/charcoal = new(locate(1, 6, 1), 2)
	machine_check(B.factory_insert(ore) == 10 && B.factory_insert(charcoal) == 2 && !B.on && B.fuel == 4, "a blast furnace without a driven bellows loads ore and charcoal but waits")
	var/obj/structure/workshop_machine/mover/machine_probe_drive/drive = new(locate(3, 5, 1))
	var/obj/item/stack/ore/charcoal/more_charcoal = new(locate(1, 7, 1), 4)
	machine_check(B.factory_insert(more_charcoal) == 4 && QDELETED(more_charcoal) && B.on && B.fuel == 0, "a driven blast furnace starts once a firing's fuel is loaded")
	qdel(drive)
	qdel(more_charcoal)
	var/obj/item/stack/ore/iron_sponge/wrong = new(B.loc, 1)
	var/obj/item/stack/ore/iron_pig/pig = new(B.loc, 3)
	machine_check(B.factory_offer() == pig, "a blast furnace offers pig iron, not other stacks on its tile")
	qdel(wrong)
	qdel(pig)

/proc/machine_mill_checks()
	var/obj/structure/sawmill/powered/M = new(locate(2, 9, 1))
	var/obj/item/stack/material/wood/logs = new(locate(1, 9, 1), 25, FALSE)
	machine_check(M.factory_accepts(logs) == 20, "a powered saw mill hopper takes twenty logs")
	machine_check(M.factory_insert(logs) == 20 && M.factory_logs == 20 && logs.amount == 5 && (M in factory_active_mills), "inserted logs fill the hopper and wake the mill")
	factory_mills_step()
	machine_check(M.factory_logs == 20 && !(locate(/obj/item/stack/material/woodplank) in M.loc), "an unpowered mill cuts nothing")
	var/list/power = machine_power(M, 2, 10)
	factory_mills_step()
	var/obj/item/stack/material/woodplank/P = locate() in M.loc
	machine_check(M.factory_logs == 19 && P && P.amount == 12, "a powered mill cuts one log into twelve planks a step")
	factory_mills_step()
	machine_check(M.factory_logs == 18 && P.amount == 24, "planks merge into the stack on the tile")
	machine_check(M.factory_offer() == P, "the mill offers its planks")
	M.anchored = FALSE
	factory_mills_step()
	machine_check(M.factory_logs == 18 && !M.factory_accepts(logs), "an unanchored mill neither cuts nor takes logs")
	M.anchored = TRUE
	M.factory_logs = 99
	M.after_load()
	machine_check(M.factory_logs == 20 && (M in factory_active_mills), "load clamps the hopper and resumes a fed mill")
	machine_check(!M.persistence_runtime_var("factory_logs"), "the hopper is saved")
	var/turf/T = M.loc
	qdel(P)
	qdel(logs)
	qdel(M)
	var/obj/item/stack/material/wood/returned = locate() in T
	machine_check(returned && returned.amount == 20 && !(M in factory_active_mills), "removing a mill returns its hopper logs")
	for (var/obj/O in power)
		qdel(O)

/proc/machine_hopper_bag_checks()
	var/turf/site = locate(10, 4, 1)
	var/mob/living/human/machine_probe/H = new(locate(9, 4, 1))
	var/obj/structure/workshop_machine/hopper/power_loom/M = new(site)
	new /obj/structure/workshop_machine/mover/machine_probe_drive(locate(10, 5, 1))
	var/obj/item/stack/material/cotton/prefill = new(locate(10, 3, 1), M.capacity - 2, FALSE)
	machine_check(M.factory_insert(prefill) == M.capacity - 2, "the power loom has room for two more units")
	var/obj/item/weapon/storage/backpack/bag = new(H.loc)
	var/obj/item/stack/material/cotton/cotton = new(bag, 5, FALSE)
	var/obj/item/stack/material/stone/stone = new(bag, 1, FALSE)
	machine_check(H.put_in_active_hand(bag), "the operator holds their backpack")
	M.attackby(bag, H)
	machine_check(M.hopper_count() == M.capacity, "the hopper takes the two cotton units that fit")
	machine_check(cotton.loc == bag && cotton.amount == 3 && !M.contents.len, "the remaining cotton stays in the backpack")
	machine_check(stone.loc == bag && stone.amount == 1, "the hopper leaves unfamiliar items in the backpack")
	M.work_step()
	M.attackby(bag, H)
	machine_check(QDELETED(cotton) && M.hopper_count() == M.capacity - 1 && !M.contents.len, "the operator can load the rest once the loom makes room")
	machine_check(stone.loc == bag && !QDELETED(stone), "loading the rest still leaves unrelated items alone")

	// Simulate the loose stack left behind by a load on an older version.
	new /obj/item/stack/material/cotton(M, 2, FALSE)
	var/expected_return = M.hopper_count() + 2
	M.dismantled()
	machine_check(!M.hopper_count() && !M.contents.len && belt_count(site, /obj/item/stack/material/cotton) == expected_return, "dismantling returns both counted feed and an old stranded stack")
