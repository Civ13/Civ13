// Native check of casting in sand: every stage by hand, saves in between, flaws, and that nothing is cast and melted for a profit.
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
	cast_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/obj/map_metadata/cast_probe/New()
	return

var/cast_probe_failures = 0
var/cast_probe_runtime_error = FALSE

/proc/cast_probe_check(condition, label)
	if (!condition)
		cast_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/cast_probe_person(turf/site)
	var/mob/living/human/P = new(site)
	P.canmove = TRUE
	P.stat = CONSCIOUS
	P.a_intent = I_HELP
	P.stats = list("strength" = list(100, 100), "crafting" = list(100, 100))
	return P

/proc/cast_probe_use(obj/structure/A, mob/living/human/P, obj/item/tool)
	P.l_hand = tool
	P.hand = TRUE
	tool.loc = P
	A.attackby(tool, P)

/proc/cast_probe_metal(turf/T, stack_type)
	. = 0
	for (var/obj/item/stack/S in T)
		if (!QDELETED(S) && S.type == stack_type)
			. += S.amount

/// Lets the mold's time run without waiting for it.
/proc/cast_probe_pass(obj/structure/molding_box/B, deciseconds)
	for (var/i in 1 to deciseconds / 50)
		B.mold_step(B.step_epoch)

/proc/cast_probe_pot(units, metal, turf/T)
	var/obj/item/weapon/clay/mold/clayjug/fired/M = new(T)
	M.capacity = units
	M.current_material = metal
	return M

/proc/cast_probe_reload(obj/structure/molding_box/A, turf/site)
	var/savefile/F = new("mold.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, A, 1)
	A.loc = null
	qdel(A)
	map_storage.clear_bookkeeping()
	var/obj/structure/molding_box/restored = map_storage.Load_Entry(F, ref, starting_loc = site)
	restored?.after_load()
	return restored

/proc/cast_probe_clear(turf/T)
	for (var/obj/O in T)
		if (!istype(O, /obj/structure/molding_box))
			qdel(O)

/proc/cast_probe_free(mob/living/human/P)
	P.l_hand = null
	P.r_hand = null
	P.hand = TRUE

/// Lays a pattern in B, rams the sand and pours in the metal.
/proc/cast_probe_mold(obj/structure/molding_box/B, mob/living/human/P, path, units, metal)
	cast_probe_use(B, P, new path(P.loc))
	var/obj/item/stack/ore/glass/S = new(P.loc, 50, FALSE)
	cast_probe_use(B, P, S)
	qdel(S)
	cast_probe_free(P)
	B.attack_hand(P)
	cast_probe_free(P)
	var/obj/item/M = cast_probe_pot(units, metal, P.loc)
	cast_probe_use(B, P, M)
	qdel(M)
	cast_probe_free(P)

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
		map = new /obj/map_metadata/cast_probe
		map.ordinal_age = 1
		map.persistence = TRUE
		start_timers()
		var/list/rows = list()
		for (var/line in splittext(file2text("config/crafting/material_recipes_global.txt"), "\n"))
			if (findtext(line, "RECIPE: ") == 1)
				rows += list(splittext(copytext(line, 9), ","))
		craftlist_lists = list("global" = rows)
		basic_crafting_recipes |= list("/obj/structure/bell", "/obj/structure/cannon", "/obj/structure/anvil/cast", "/obj/item/machine_frame") // research is tested elsewhere
		var/turf/spot = locate(8, 8, 1)
		var/turf/beside = locate(8, 9, 1)
		var/turf/front = locate(8, 7, 1)
		var/mob/living/human/P = cast_probe_person(beside)
		var/obj/structure/molding_box/B = new(spot)

		// Recipes.
		var/datum/stack_recipe/bell = new("bell", /obj/structure/bell, 8)
		var/datum/stack_recipe/bronze = new("bronze cannon", /obj/structure/cannon, 35, _supplied_material = "bronze")
		var/datum/stack_recipe/steel = new("cannon", /obj/structure/cannon, 35)
		var/datum/craft_guard/must_be_cast/G = new
		cast_probe_check(istext(G.refusal(P, bell, CRAFT_GUARD_START)) && istext(G.refusal(P, bronze, CRAFT_GUARD_MENU)), "in a lasting world bells and bronze cannons must be cast")
		cast_probe_check(isnull(G.refusal(P, steel, CRAFT_GUARD_START)), "steel cannons are still built")
		var/datum/stack_recipe/iron = new("iron cannon", /obj/structure/cannon, 35, _supplied_material = "iron")
		var/datum/stack_recipe/forged = new("iron anvil", /obj/structure/anvil, 20)
		var/datum/stack_recipe/bed = new("machine frame", /obj/item/machine_frame, 8)
		cast_probe_check(istext(G.refusal(P, iron, CRAFT_GUARD_START)), "in a lasting world iron cannons must be cast")
		cast_probe_check(isnull(G.refusal(P, forged, CRAFT_GUARD_START)) && isnull(G.refusal(P, bed, CRAFT_GUARD_START)), "forged anvils and machine frames stay")
		map.persistence = FALSE
		cast_probe_check(isnull(G.refusal(P, bell, CRAFT_GUARD_START)) && isnull(G.refusal(P, bronze, CRAFT_GUARD_START)), "rounds keep the bar recipes")
		map.persistence = TRUE
		for (var/key in sand_castings())
			var/list/row = sand_castings()[key]
			if (row["metal"] != "bronze")
				continue
			var/cost = metal_cost(row["result"], row["metal"])
			cast_probe_check(cost > 0 && cost <= row["units"], "a [key] melts for less than it takes to cast ([cost] of [row["units"]])")

		// By hand, step by step.
		cast_probe_free(P)
		B.attack_hand(P)
		cast_probe_check(!B.casting && !B.poured, "an empty box can't be rammed")
		var/obj/item/pattern = new /obj/item/weapon/casting_pattern/bell(beside)
		cast_probe_use(B, P, pattern)
		cast_probe_check(pattern.loc == B, "the pattern lies in the box")
		var/obj/item/stack/ore/glass/S = new(beside, 3, FALSE)
		cast_probe_use(B, P, S)
		cast_probe_free(P)
		B.attack_hand(P)
		cast_probe_check(B.sand == 3 && !B.casting, "three sand is too little")
		S = new(beside, 10, FALSE)
		cast_probe_use(B, P, S)
		cast_probe_check(B.sand == 5 && S.amount == 8, "it takes only the sand it needs")
		B = cast_probe_reload(B, spot)
		pattern = B.pattern()
		cast_probe_check(B.sand == 5 && pattern, "pattern and sand outlast a save")
		cast_probe_free(P)
		B.attack_hand(P)
		cast_probe_check(B.casting == "bell" && pattern.loc != B && !QDELETED(pattern), "ramming frees the pattern")
		var/obj/item/weapon/clay/mold/M = cast_probe_pot(20, "copper", beside)
		cast_probe_use(B, P, M)
		cast_probe_check(M.capacity == 20 && !B.poured, "copper is refused")
		M.current_material = "bronze"
		M.capacity = 5
		cast_probe_use(B, P, M)
		cast_probe_check(B.poured == 5 && !M.capacity && !M.current_material, "a small pot half fills it")
		B = cast_probe_reload(B, spot)
		cast_probe_check(B.poured == 5 && B.casting == "bell" && B.wait_left > 0, "a half-poured mold outlasts a save")
		cast_probe_check(!B.may_shift(P), "nobody drags it off with metal in it")
		M.capacity = 20
		M.current_material = "bronze"
		cast_probe_use(B, P, M)
		cast_probe_check(B.poured == 8 && M.capacity == 17, "the second pot fills it and keeps the rest")
		var/obj/item/weapon/hammer/HM = new(beside)
		cast_probe_use(B, P, HM)
		cast_probe_check(B.poured == 8, "a hot mold is not broken")
		cast_probe_pass(B, 600)
		B = cast_probe_reload(B, spot)
		cast_probe_check(B.wait_left == 600, "cooling goes on after a save ([B.wait_left])")
		cast_probe_pass(B, 600)
		var/obj/structure/bell/made
		for (var/i in 1 to 9) // even a master's mold fails now and then
			B.packer_skill = 1.8
			cast_probe_use(B, P, HM)
			made = locate() in front
			if (made)
				break
			cast_probe_mold(B, P, /obj/item/weapon/casting_pattern/bell, 8, "bronze")
			cast_probe_pass(B, 1200)
		cast_probe_check(made && !made.anchored && !B.poured && B.sand == 5, "the bell stands loose beside the box, and the sand stays")
		cast_probe_check(made && (/obj/structure/proc/set_in_place in made.verbs), "it can be set in place")

		// Left half full.
		for (var/turf/T in list(front, spot, beside))
			cast_probe_clear(T)
		cast_probe_mold(B, P, /obj/item/weapon/casting_pattern/cannon, 20, "bronze")
		cast_probe_check(B.poured == 20 && B.sand == 15, "a cannon mold takes 15 sand")
		cast_probe_pass(B, 600)
		cast_probe_use(B, P, new /obj/item/weapon/hammer(beside))
		var/pieces = cast_probe_metal(spot, /obj/item/stack/ore/casting_scrap)
		cast_probe_check(pieces == 20 && !(locate(/obj/structure/cannon) in front), "a mold left half full gives back 20 broken bronze ([pieces])")
		var/obj/item/weapon/clay/mold/clayjug/fired/jug = new(beside)
		cast_probe_check(jug.vessel_metal_key(locate(/obj/item/stack/ore/casting_scrap) in spot) == "bronze", "the pieces melt in a jug")

		// A whole cannon.
		var/obj/structure/cannon/gun
		for (var/i in 1 to 9)
			cast_probe_clear(spot)
			cast_probe_clear(beside)
			cast_probe_mold(B, P, /obj/item/weapon/casting_pattern/cannon, 35, "bronze")
			cast_probe_pass(B, 3000)
			B.packer_skill = 1.8
			cast_probe_use(B, P, new /obj/item/weapon/hammer(beside))
			gun = locate() in front
			if (gun)
				break
		cast_probe_check(gun && gun.barrel_material == "bronze" && !gun.anchored, "a cast cannon has a bronze barrel")
		cast_probe_check(casting_flaw_chance(1) == 15 && casting_flaw_chance(0.5) == 15 && casting_flaw_chance(1.8) == 2 && casting_flaw_chance(2.5) == 2, "15 percent flawed for a beginner, 2 for a master")

		// Iron from a blast furnace beside the box.
		for (var/turf/T in list(front, spot, beside))
			cast_probe_clear(T)
		var/obj/structure/furnace/blast_furnace/BF = new(locate(9, 8, 1))
		var/list/iron_made = list("anvil" = /obj/item/weapon/casting_pattern/anvil, "machine frame" = /obj/item/weapon/casting_pattern/machine_frame, "iron cannon" = /obj/item/weapon/casting_pattern/cannon)
		for (var/key in iron_made)
			var/list/row = sand_castings()[key]
			var/atom/movable/piece
			for (var/i in 1 to 9)
				cast_probe_clear(spot)
				cast_probe_clear(beside)
				cast_probe_mold(B, P, iron_made[key], 0, null)
				BF.iron = row["units"] + 3
				BF.process()
				if (B.poured != row["units"] || B.casting != key || cast_probe_metal(BF.loc, /obj/item/stack/ore/iron_pig) != 3)
					cast_probe_check(FALSE, "[key]: [B.poured] units of [B.casting], [cast_probe_metal(BF.loc, /obj/item/stack/ore/iron_pig)] left")
				for (var/obj/item/stack/ore/iron_pig/left in BF.loc)
					qdel(left)
				cast_probe_pass(B, row["cool"])
				B.packer_skill = 1.8
				cast_probe_use(B, P, new /obj/item/weapon/hammer(beside))
				piece = locate(row["result"]) in front
				if (piece)
					break
			cast_probe_check(piece && !piece.anchored, "the blast furnace fills a mold for the [key] and keeps the rest")
			if (istype(piece, /obj/structure))
				var/obj/structure/solid = piece
				var/list/bars = solid.melts_into()
				cast_probe_check(bars.len == 1 && bars["pig iron"] == round(row["units"] * 0.75), "it melts into [bars["pig iron"]] pig iron, never wrought iron")
			qdel(piece)
		cast_probe_clear(spot)
		cast_probe_clear(beside)
		cast_probe_mold(B, P, /obj/item/weapon/casting_pattern/anvil, 20, "bronze")
		cast_probe_check(!B.poured, "an anvil mold refuses bronze")
		BF.iron = 10
		BF.process()
		cast_probe_check(B.poured == 10, "too little iron half fills it")
		cast_probe_pass(B, 600)
		cast_probe_use(B, P, new /obj/item/weapon/hammer(beside))
		var/obj/item/stack/ore/casting_scrap/iron/broken = locate() in spot
		cast_probe_check(broken && broken.amount == 10 && isnull(jug.vessel_metal_key(broken)), "broken iron does not melt in a jug")
		P.drop_from_inventory(P.l_hand)
		cast_probe_use(BF, P, broken)
		cast_probe_check(BF.iron == 10, "a blast furnace takes it back ([BF.iron])")
		qdel(BF)
		var/obj/structure/anvil/cast/block = new(locate(9, 8, 1))
		var/obj/item/stack/material/steel/face = new(beside, 10, FALSE)
		cast_probe_use(block, P, face)
		cast_probe_check(!QDELETED(block) && face.amount == 10 && ("iron" in block.accepted_materials) && !("steel" in block.accepted_materials), "a cast anvil works iron and takes no steel face")
		qdel(block)
		for (var/path in list("/obj/structure/workshop_machine/rolling_mill", "/obj/structure/workshop_machine/lathe/engine", "/obj/structure/hot_press", "/obj/structure/engine/external/steam"))
			cast_probe_check(craft_needs_for(path)["inputs"]["/obj/item/machine_frame"] == 1, "[path] is built on a machine frame")

		// Broken with metal in it.
		cast_probe_clear(spot)
		cast_probe_clear(beside)
		cast_probe_mold(B, P, /obj/item/weapon/casting_pattern/bell, 5, "bronze")
		qdel(B)
		cast_probe_check(cast_probe_metal(spot, /obj/item/stack/ore/casting_scrap) == 5 && cast_probe_metal(spot, /obj/item/stack/ore/glass) == 15, "a box that is destroyed leaves its metal and sand")
	catch(var/exception/e)
		cast_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = cast_probe_failures, "runtime_error" = cast_probe_runtime_error)), "result.json")
	del(world)
