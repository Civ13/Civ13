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

/proc/cast_probe_reload(obj/A, turf/site)
	var/savefile/F = new("mold.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, A, 1)
	A.loc = null
	qdel(A)
	map_storage.clear_bookkeeping()
	var/obj/restored = map_storage.Load_Entry(F, ref, starting_loc = site)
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

/obj/structure/workshop_machine/mover/cast_probe
	drive_factor = 0.5
	drive_capacity = 4
	drive_torque = 5000

/obj/structure/workshop_machine/mover/cast_probe/idle_reason()
	return null

/// Rolls units of stock into the product label. Returns the units of stock left over.
/proc/cast_probe_roll(obj/structure/workshop_machine/rolling_mill/M, mob/living/human/P, stock, units, label)
	var/obj/item/stack/material/S = new stock(P.loc, units, FALSE)
	cast_probe_free(P)
	P.l_hand = S
	S.loc = P
	M.roll_stock(P, S, label)
	. = QDELETED(S) ? 0 : S.amount
	qdel(S)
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
		basic_crafting_recipes |= list("/obj/item/weapon/material/hatchet", "/obj/structure/oven/woodstove/cast", "/obj/structure/gas_lamp", "/obj/item/stack/pipe_lengths", "/obj/item/cannon_ball", "/obj/item/machine_part/gear", "/obj/item/machine_part/wheel", "/obj/structure/bell", "/obj/structure/cannon", "/obj/structure/anvil/cast", "/obj/item/machine_frame") // research is tested elsewhere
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

		// The cupola and its ladle.
		var/turf/shaft = locate(9, 9, 1)
		var/obj/structure/steel_works/cupola/C = new(shaft)
		var/obj/item/stack/ore/iron_pig/pigs = new(beside, 9, FALSE)
		cast_probe_use(C, P, pigs)
		var/obj/item/stack/ore/coke/coke = new(beside, 30, FALSE)
		cast_probe_use(C, P, coke)
		cast_probe_check(C.charge == 9 && C.fuel == 30 && findtext(C.start_problem(), "at least 10"), "nine pig iron are too little to fire")
		var/obj/item/stack/ore/casting_scrap/iron/bits = new(beside, 31, FALSE)
		cast_probe_use(C, P, bits)
		cast_probe_check(C.charge == 40 && C.fuel_needed() == 14, "40 iron take 14 coke ([C.fuel_needed()])")
		cast_probe_free(P)
		C.attack_hand(P)
		cast_probe_check(!C.burning, "it does not fire without a blast")
		C.take_blast()
		C.attack_hand(P)
		cast_probe_check(C.burning && C.fuel == 16 && C.burn_left == 1800, "bellows give it one: it burns for three minutes")
		var/obj/item/weapon/foundry_ladle/L = new(beside)
		cast_probe_use(C, P, L)
		cast_probe_check(!L.held, "nothing runs out while it burns")
		while (C.burning)
			C.burn_step(C.burn_epoch)
		cast_probe_check(C.molten == 38 && !C.charge, "40 iron give 38 molten ([C.molten])")
		cast_probe_check(findtext(C.start_problem(), "Tap"), "it is tapped before the next firing")
		C = cast_probe_reload(C, shaft)
		cast_probe_check(C.molten == 38 && C.hold_left > 0, "molten iron outlasts a save")
		cast_probe_use(C, P, L)
		cast_probe_check(L.held == 20 && C.molten == 18, "a ladle takes 20")
		L = cast_probe_reload(L, beside)
		cast_probe_check(L.held == 20 && L.hold_left > 0, "and so does the iron in the ladle")
		var/list/cast_iron_made = list("stove" = /obj/item/weapon/casting_pattern/stove, "lamp post" = /obj/item/weapon/casting_pattern/lamp_post, "pipes" = /obj/item/weapon/casting_pattern/pipe, "cannon balls" = /obj/item/weapon/casting_pattern/cannon_ball, "gear sets" = /obj/item/weapon/casting_pattern/gear, "wheels" = /obj/item/weapon/casting_pattern/wheel)
		for (var/key in cast_iron_made)
			var/list/row = sand_castings()[key]
			var/want = row["count"] || 1
			var/made_count = 0
			var/worth = 0
			for (var/i in 1 to 9)
				for (var/turf/T in list(front, spot, beside))
					cast_probe_clear(T)
				L = new(beside)
				L.fill(20)
				cast_probe_mold(B, P, cast_iron_made[key], 0, null)
				cast_probe_use(B, P, L)
				if (B.poured != row["units"] || L.held != 20 - row["units"])
					cast_probe_check(FALSE, "[key]: [B.poured] poured, [L.held] left")
				cast_probe_pass(B, row["cool"])
				B.packer_skill = 1.8
				cast_probe_use(B, P, new /obj/item/weapon/hammer(beside))
				for (var/atom/movable/A in front)
					if (!istype(A, row["result"]))
						continue
					var/obj/item/stack/pile = A
					made_count += istype(pile) ? pile.amount : 1
					if (istype(A, /obj/item))
						worth += cast_iron_units(A)
					else
						var/obj/structure/solid = A
						var/list/bars = solid.melts_into()
						worth += bars ? bars["pig iron"] : 0
				if (made_count)
					break
			cast_probe_check(made_count == want && worth < row["units"], "a ladle casts [made_count] [key], worth [worth] of [row["units"]] pig iron")
		var/obj/item/machine_part/wheel/W = locate() in front
		cast_probe_check(W && W.part_material == "cast iron" && W.part_is_metal(), "the wheels are cast iron")
		var/list/iron_life = part_rating(ROLE_GEAR, "cast iron")
		cast_probe_check(iron_life && iron_life[2] < part_rating(ROLE_GEAR, "iron")[2] && iron_life[2] < part_rating(ROLE_GEAR, "steel")[2], "cast gears wear out before iron and steel ones ([iron_life ? iron_life[2] : 0])")
		cast_probe_use(C, P, W)
		cast_probe_check(C.charge == 1 && QDELETED(W), "a cast wheel melts again")
		var/obj/item/stack/pipe_lengths/tubes = new(beside, 10, FALSE)
		cast_probe_check(isnull(tubes.lay_problem(locate(6, 6, 1), P)), "a pipe can be laid on open ground")
		var/obj/structure/fluid_pipe/plain/laid = new(locate(6, 6, 1), "cast iron")
		cast_probe_check(laid.name == "cast iron pipe" && istext(tubes.lay_problem(laid.loc, P)) && pipe_pressure("cast iron") < pipe_pressure("iron"), "one pipe to a tile, and it holds less than wrought iron")
		// The casting foundry: a ladle, a cupola beside it, and working by itself.
		var/turf/works = locate(12, 9, 1)
		var/obj/structure/component_workbench/toolsmith/foundry/F = new(works)
		cast_probe_free(P)
		P.forceMove(locate(12, 8, 1))
		P.known_recipe_nodes = (P.known_recipe_nodes || list()) + "machined_tools"
		L = new(works)
		L.fill(20)
		cast_probe_use(F, P, L)
		cast_probe_check(F.iron == 20 && !L.held, "a ladle pours into the foundry")
		cast_probe_free(P)
		cast_probe_check(F.select_recipe(P, "Cast iron gear set") && F.ready_count(F.selected_tool) == 10, "20 iron are ten gear sets")
		F.assembly_time = 1
		var/made_gears = F.assemble(P)
		var/gear_count = 0
		for (var/obj/item/machine_part/gear/cog in works)
			if (cog.part_material == "cast iron")
				gear_count++
			qdel(cog)
		cast_probe_check(made_gears == 10 && gear_count == 10 && !F.iron, "it casts them by hand ([made_gears], [gear_count], [F.iron])")
		F.select_recipe(P, "Cast iron pipes")
		F.take_iron(17)
		cast_probe_check(F.start_line(P) && findtext(F.line_problem(), "no engine"), "it can be set to cast by itself, and waits for an engine or a wheel")
		var/obj/structure/workshop_machine/mover/treadwheel/wheel = new(locate(13, 9, 1))
		wheel.anchored = TRUE
		var/mob/living/human/walker = new(wheel.loc)
		cast_probe_check(walker && isnull(F.line_problem()), "a turning wheel beside it lets it work ([F.line_problem()])")
		F = cast_probe_reload(F, works)
		cast_probe_check(F.iron == 17 && F.by_itself && F.selected_tool == "Cast iron pipes" && F.iron_left > 0, "its iron and its setting outlast a save")
		F.line_step(F.line_epoch, TRUE)
		F.line_step(F.line_epoch, TRUE)
		F.line_step(F.line_epoch, TRUE)
		var/obj/item/stack/pipe_lengths/lengths = locate() in works
		cast_probe_check(lengths && lengths.amount == 20 && F.iron == 1, "16 iron are 20 pipes ([lengths?.amount], [F.iron] left)")
		cast_probe_check(F.factory_offer() == lengths && F.factory_take(lengths, beside) && lengths.loc == beside, "an arm takes them away")
		var/obj/structure/steel_works/cupola/feeder = new(locate(11, 9, 1))
		feeder.charge = 40
		feeder.produce(feeder.loc)
		cast_probe_check(F.iron == 39 && !feeder.molten, "a cupola beside it runs its iron in ([F.iron], [feeder.molten])")
		cast_probe_check(!F.factory_accepts(new /obj/item/stack/material/wood(beside, 5, FALSE)), "iron castings take no wood")
		F.select_recipe(P, "Hatchet")
		cast_probe_check(!F.by_itself && F.iron == 39, "another choice stops it and keeps the iron")
		var/obj/item/stack/material/wood/handles = new(beside, 30, FALSE)
		var/obj/item/weapon/clay/mold/clayjug/fired/vessel = cast_probe_pot(7, "iron", beside)
		cast_probe_check(F.factory_insert(handles) == 30 && F.factory_insert(vessel) == 1 && vessel.loc == F, "arms load wood and a pot of metal")
		cast_probe_check(F.start_line(P) && isnull(F.line_problem()), "hatchets can be cast by itself too ([F.line_problem()])")
		for (var/i in 1 to 4)
			F.line_step(F.line_epoch, TRUE)
		var/hatchets = 0
		for (var/obj/item/weapon/material/hatchet/axe in works)
			hatchets++
		cast_probe_check(hatchets == 2 && vessel.capacity == 1, "7 iron are two hatchets ([hatchets], [vessel.capacity] left)")
		vessel.capacity = 0
		vessel.current_material = null
		cast_probe_check(F.factory_offer() == vessel && F.factory_take(vessel, beside) && vessel.loc == beside, "an arm takes the empty pot back")
		F.iron_left = 50
		F.iron_step(F.iron_epoch)
		cast_probe_check(!F.iron && cast_probe_metal(works, /obj/item/stack/ore/iron_pig) == 39, "iron left in it sets as pig iron")
		qdel(F)
		qdel(feeder)
		qdel(wheel)

		// Beams, sheets and pipes from the rolling mill (rolled_metal.dm).
		basic_crafting_recipes |= list("/obj/item/stack/material/metal_beam", "/obj/item/stack/material/sheet_metal", "/obj/item/stack/pipe_lengths/steel")
		var/turf/rolls = locate(5, 9, 1)
		P.loc = locate(5, 10, 1)
		var/obj/structure/workshop_machine/rolling_mill/mill = new(rolls)
		mill.anchored = TRUE
		cast_probe_check(length(mill.roll_choices(P, new /obj/item/stack/material/iron(P.loc, 5, FALSE))) >= 2, "iron can be rolled into beams and sheets")
		for (var/label in rolling_mill_products)
			rolling_mill_products[label][5] = 1
		cast_probe_check(cast_probe_roll(mill, P, /obj/item/stack/material/iron, 8, "beam from iron") == 8, "a mill that nothing turns rolls nothing")
		var/obj/structure/workshop_machine/mover/cast_probe/engine = new(locate(4, 9, 1))
		engine.anchored = TRUE
		cast_probe_check(cast_probe_roll(mill, P, /obj/item/stack/material/iron, 11, "beam from iron") == 3 && cast_probe_metal(rolls, /obj/item/stack/material/metal_beam) == 2, "8 iron are 2 beams, and 3 stay in the hand")
		cast_probe_check(!cast_probe_roll(mill, P, /obj/item/stack/material/steel, 3, "sheets from steel") && cast_probe_metal(rolls, /obj/item/stack/material/sheet_metal) == 6, "3 steel are 6 sheets")
		cast_probe_check(!cast_probe_roll(mill, P, /obj/item/stack/material/steel, 2, "pipes from steel") && cast_probe_metal(rolls, /obj/item/stack/pipe_lengths/steel) == 6, "2 steel are 6 pipes")
		cast_probe_check(!cast_probe_roll(mill, P, /obj/item/stack/material/iron, 2, "sheets from iron") && cast_probe_metal(rolls, /obj/item/stack/material/sheet_metal) == 10, "more sheets join the pile, and none are lost ([cast_probe_metal(rolls, /obj/item/stack/material/sheet_metal)])")
		var/obj/item/stack/material/metal_beam/beams = locate() in rolls
		var/obj/item/stack/material/sheet_metal/plates = locate() in rolls
		cast_probe_check(beams.name == "metal beams" && plates.name == "metal sheets" && beams.stack_compatible(new /obj/item/stack/material/metal_beam(rolls, 1)), "they pile up under their own names ([beams.name], [plates.name])")

		// Whatever a beam or a sheet makes can be made by hand too, from more metal,
		// and gives back no more than was rolled into it.
		var/list/hand = list()
		for (var/list/row in rows)
			if (row[1] == "/material/iron/" || row[1] == "/material/steel/")
				hand[row[3]] = text2num(row[4])
		var/rolled_rows = 0
		for (var/list/row in rows)
			var/holds = row[1] == "/material/metal_beam/" ? 4 : row[1] == "/material/sheet_metal/" ? 0.5 : 0
			if (!holds)
				continue
			rolled_rows++
			var/metal = holds * text2num(row[4])
			var/share = metal / hand[row[3]]
			cast_probe_check(ispath(text2path(row[3])) && share >= 0.6 && share <= 0.75, "[row[2]] takes [metal] rolled metal for [hand[row[3]]] by hand")
			var/back = crafted_refund_stack(row[3])
			cast_probe_check((back == /obj/item/stack/material/iron || back == /obj/item/stack/material/steel) && crafted_refund_units(row[3]) <= metal, "[row[2]] gives back at most [crafted_refund_units(row[3])] of [metal]")
		cast_probe_check(rolled_rows >= 18, "[rolled_rows] things are made from beams and sheets")
		map.ordinal_age = 8
		var/material/beam_material = get_material_by_name("metal_beam")
		beam_material.generate_recipes_civs(user = P)
		cast_probe_check(length(beam_material.recipes), "a beam in the hand has things to build")
		map.ordinal_age = 1

		// Rolled pipe comes up as a pipe, a hand-made one as its bar.
		var/turf/run = locate(6, 11, 1)
		var/obj/item/stack/pipe_lengths/steel/piping = locate() in rolls
		piping.loc = P
		piping.lay_pipe(run, P)
		var/obj/structure/fluid_pipe/piped = locate() in run
		cast_probe_check(istype(piped, /obj/structure/fluid_pipe/rolled) && piped.pipe_material == "steel" && piping.amount == 5, "a rolled pipe is laid as steel pipe")
		piped = cast_probe_reload(piped, run)
		cast_probe_check(istype(piped, /obj/structure/fluid_pipe/rolled) && piped.pipe_material == "steel", "it outlasts a save")
		var/obj/item/weapon/hammer/mallet = new(P.loc)
		cast_probe_use(piped, P, mallet)
		cast_probe_check(cast_probe_metal(run, /obj/item/stack/pipe_lengths/steel) == 1 && !cast_probe_metal(run, /obj/item/stack/material/steel), "a hammer takes it up as one pipe")
		cast_probe_check(crafted_refund_stack(/obj/structure/fluid_pipe) == /obj/item/stack/material/steel, "a hand-made pipe still gives its bar back")

		// The pillar and the roof.
		var/obj/structure/mine_support/stone/metal/pillar = new(locate(3, 4, 1))
		cast_probe_check(pillar.building_support_tier() == BUILDING_TIER_STEEL && building_support_reach(pillar) == 2, "a metal pillar carries as many storeys as a metal wall")
		var/list/pillar_back = pillar_refund(pillar)
		cast_probe_check(pillar_back[1] == /obj/item/stack/material/iron && pillar_back[2] <= 4, "taken down it gives back less than its beam")
		qdel(pillar)
		var/obj/roof/sheet_metal/top = new(locate(3, 4, 1))
		cast_probe_check(top.roof_overlay.icon == 'icons/obj/rolled_metal.dmi' && top.roof_overlay.icon_state == "roof_0" && !top.flammable, "a sheet metal roof is drawn as one and doesn't burn")
		qdel(top)
		qdel(walker)
		P.forceMove(beside)
		C.hold_left = 50
		C.hold_step(C.hold_epoch)
		cast_probe_check(!C.molten && cast_probe_metal(shaft, /obj/item/stack/ore/iron_pig) == 18, "untapped iron sets as pig iron")
		L = new(beside)
		L.fill(7)
		cast_probe_clear(beside)
		L = new(beside)
		L.fill(7)
		L.hold_left = 50
		L.hold_step(L.hold_epoch)
		cast_probe_check(!L.held && cast_probe_metal(beside, /obj/item/stack/ore/iron_pig) == 7, "iron left in a ladle sets as pig iron")
		qdel(C)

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
