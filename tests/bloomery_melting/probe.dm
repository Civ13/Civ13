// Native check of melting in a bloomery: what big things and hand-sized things give back, and that nothing gives more than it costs.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Error(exception/e)
	melt_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/obj/map_metadata/melt_probe/New()
	return

var/melt_probe_failures = 0
var/melt_probe_runtime_error = FALSE

/proc/melt_probe_check(condition, label)
	if (!condition)
		melt_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/melt_probe_person(turf/site)
	var/mob/living/human/P = new(site)
	P.canmove = TRUE
	P.stat = CONSCIOUS
	P.a_intent = I_HELP
	P.stats = list("strength" = list(100, 100), "crafting" = list(100, 100))
	return P

/proc/melt_probe_use(obj/structure/A, mob/living/human/P, obj/item/tool)
	P.l_hand = tool
	P.hand = TRUE
	tool.loc = P
	A.attackby(tool, P)

/proc/melt_probe_metal(turf/T, stack_type)
	. = 0
	for (var/obj/item/stack/S in T)
		if (!QDELETED(S) && S.type == stack_type)
			. += S.amount

/proc/melt_probe_finish(obj/structure/furnace/F)
	var/deadline = world.time + 20 SECONDS
	while (F.on && world.time < deadline)
		sleep(world.tick_lag)
		timer_subsystem().fire()
	sleep(world.tick_lag)

/proc/melt_probe_reload(obj/structure/furnace/A, turf/site)
	var/savefile/F = new("furnace.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, A, 1)
	A.loc = null
	qdel(A)
	map_storage.clear_bookkeeping()
	var/obj/structure/furnace/restored = map_storage.Load_Entry(F, ref, starting_loc = site)
	restored?.after_load()
	return restored

/// Melts S in a fresh bloomery and returns the bars of stack_type that came out.
/proc/melt_probe_big(turf/site, obj/structure/S, stack_type, mob/living/human/P)
	var/obj/structure/furnace/F = new(site)
	F.smelt_time = 1 SECONDS
	F.fuel = 100
	F.MouseDrop_T(S, P)
	if (S.loc != F)
		return -1
	F.attack_hand(P)
	melt_probe_finish(F)
	. = melt_probe_metal(site, stack_type)
	melt_probe_check(QDELETED(S), "[S] is gone after the firing")
	qdel(F)

/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		populate_material_list()
		build_research_tree()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/melt_probe
		map.ordinal_age = 1
		map.persistence = TRUE
		start_timers()
		var/list/rows = list()
		for (var/line in splittext(file2text("config/crafting/material_recipes_global.txt"), "\n"))
			if (findtext(line, "RECIPE: ") == 1)
				rows += list(splittext(copytext(line, 9), ","))
		craftlist_lists = list("global" = rows)
		var/turf/beside = locate(5, 4, 1)
		var/mob/living/human/P = melt_probe_person(beside)

		var/obj/structure/furnace/F = new(locate(5, 5, 1))
		F.smelt_time = 1 SECONDS
		F.fuel = 16
		var/obj/structure/anvil/A = new(locate(6, 4, 1))
		A.wrenched_down = TRUE
		F.MouseDrop_T(A, P)
		melt_probe_check(isturf(A.loc), "a bolted anvil does not go in")
		A.wrenched_down = FALSE
		F.MouseDrop_T(A, P)
		melt_probe_check(A.loc == F && F.firing_fuel_cost() == 17, "an anvil nobody bolted down goes in, and its firing needs 17 fuel")
		F.attack_hand(P)
		melt_probe_check(!F.on, "it does not light on too little fuel")
		var/obj/structure/anvil/second = new(locate(4, 4, 1))
		F.MouseDrop_T(second, P)
		melt_probe_check(isturf(second.loc), "one load at a time")
		F.empty()
		melt_probe_check(A.loc == F.loc && !melt_probe_metal(F.loc, /obj/item/stack/material/iron), "Empty gives the anvil back whole and no bars")
		A.loc = locate(6, 4, 1)
		F.MouseDrop_T(A, P)
		F.fuel = 20
		F = melt_probe_reload(F, locate(5, 5, 1))
		melt_probe_check(F && F.melting_bars() == 15, "a loaded anvil outlasts a save and load")
		F.attack_hand(P)
		melt_probe_check(F.on && F.fuel == 3, "lighting it pays 17 fuel")
		F = melt_probe_reload(F, locate(5, 5, 1))
		melt_probe_finish(F)
		melt_probe_check(melt_probe_metal(F.loc, /obj/item/stack/material/iron) == 15 && !F.melting_bars(), "a firing saved half way gives 15 iron once ([melt_probe_metal(F.loc, /obj/item/stack/material/iron)])")
		F.iron = 3
		F.fuel = 50
		F.attack_hand(P)
		melt_probe_finish(F)
		melt_probe_check(melt_probe_metal(F.loc, /obj/item/stack/ore/iron_sponge) == 3 && melt_probe_metal(F.loc, /obj/item/stack/material/iron) == 15, "ore smelts as before")
		qdel(F)

		// Each in its own corner, next to its own person.
		var/n = 0
		var/list/big = list(
			list(/obj/structure/anvil/steel, null, /obj/item/stack/material/steel, 18),
			list(/obj/structure/anvil/steel_faced, null, /obj/item/stack/material/iron, 15),
			list(/obj/structure/anvil/steel_faced, null, /obj/item/stack/material/steel, 3),
			list(/obj/structure/bell, null, /obj/item/stack/material/bronze, 6),
			list(/obj/structure/cannon, "bronze", /obj/item/stack/material/bronze, 26),
			list(/obj/structure/cannon, "iron", /obj/item/stack/material/iron, 26),
			list(/obj/structure/cannon, "steel", /obj/item/stack/material/steel, 26),
			list(/obj/structure/cannon/hooped, null, /obj/item/stack/material/wood, -1),
			list(/obj/structure/cannon/rocket/war_frame, null, /obj/item/stack/material/iron, -1),
			list(/obj/structure/anvil/stone, null, /obj/item/stack/material/stone, -1))
		for (var/list/row in big)
			n++
			var/turf/T = locate(2 + (n % 5) * 3, 10 + round(n / 5) * 3, 1)
			P.loc = get_step(T, SOUTH)
			var/path = row[1]
			var/obj/structure/S = row[2] ? new path(get_step(T, EAST), row[2]) : new path(get_step(T, EAST))
			if (!S.stands_by_weight)
				S.anchored = FALSE
			var/got = melt_probe_big(T, S, row[3], P)
			melt_probe_check(got == row[4], "[path] [row[2]] gives [got] (expected [row[4]])")
		var/turf/far = locate(18, 5, 1)
		P.loc = get_step(far, SOUTH)
		var/obj/structure/cannon/gun = new(get_step(far, EAST), "iron")
		gun.anchored = FALSE
		gun.loaded += new /obj/item/cannon_ball(gun)
		melt_probe_check(melt_probe_big(far, gun, /obj/item/stack/material/iron, P) == -1, "a loaded cannon is refused")
		var/obj/structure/furnace/broken = new(far)
		var/obj/structure/anvil/spared = new(get_step(far, EAST))
		broken.MouseDrop_T(spared, P)
		qdel(broken)
		melt_probe_check(!QDELETED(spared) && spared.loc == far, "a broken bloomery leaves the anvil that lay in it")

		// Hand-sized things.
		var/turf/hearth = locate(18, 10, 1)
		P.loc = get_step(hearth, SOUTH)
		var/obj/structure/furnace/H = new(hearth)
		H.fuel = 50
		var/obj/item/weapon/material/sword = new /obj/item/weapon/material/sword/longsword(P, "iron")
		melt_probe_use(H, P, sword)
		melt_probe_check(melt_probe_metal(hearth, /obj/item/stack/material/iron) == 13, "a longsword gives 13 of its 18 iron ([melt_probe_metal(hearth, /obj/item/stack/material/iron)])")
		melt_probe_use(H, P, new /obj/item/weapon/material/kitchen/utensil/knife(P, "bronze"))
		melt_probe_check(melt_probe_metal(hearth, /obj/item/stack/material/bronze) == 1, "a knife gives one bar")
		melt_probe_use(H, P, new /obj/item/weapon/material/pickaxe(P, "iron"))
		melt_probe_check(melt_probe_metal(hearth, /obj/item/stack/material/iron) == 15, "a pickaxe gives 2 of the 3 iron in its head")

		// Nothing gives back more than the least it costs in any metal.
		var/dear = 0
		var/checked = 0
		for (var/path in typesof(/obj/item/weapon/material))
			var/cost = metal_cost(path)
			if (!cost)
				if (melted_bars(path) != 1)
					dear++
				continue
			checked++
			if (melted_bars(path) > max(1, cost))
				dear++
		melt_probe_check(!dear && checked > 50, "nothing melts for a profit ([checked] priced kinds, [dear] wrong)")
		var/obj/structure/component_workbench/toolsmith/bench = new(locate(18, 15, 1))
		var/list/tools = bench.toolsmith_recipes()
		for (var/tool in tools)
			var/list/recipe = tools[tool]
			melt_probe_check(metal_cost(recipe["result"]) == recipe["metal"], "[tool] is priced as the toolsmith's bench makes it")
	catch(var/exception/e)
		melt_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = melt_probe_failures, "runtime_error" = melt_probe_runtime_error)), "result.json")
	del(world)
