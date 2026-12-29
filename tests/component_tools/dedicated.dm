// Dedicated benches: one-step retargeting, weapon assembly and batch fletching.
/proc/run_dedicated_checks(mob/living/human/component_ci/H, turf/T)
	H.may_do_after = TRUE
	H.l_hand = null
	H.r_hand = null
	// Retargeting a loaded tool bench returns the stored items and switches.
	var/obj/structure/component_workbench/W = new(T)
	var/obj/item/weapon/material/part/pickaxe/P = new(H, "iron")
	H.r_hand = P
	component_check(W.insert(P, H), "retarget staging")
	component_check(W.select_recipe(H, "Shovel") && W.selected_tool == "Shovel" && P.loc == T && !W.contents.len, "retarget returns stored items")
	component_check(!W.select_recipe(H, "Sword") && W.selected_tool == "Shovel", "retarget unknown recipe")
	W.busy = TRUE
	component_check(!W.select_recipe(H, "Hatchet") && W.selected_tool == "Shovel", "retarget while busy")
	W.busy = FALSE
	qdel(P)
	qdel(W)

	// Weapon bench: anvil weapon heads only, material and condition kept.
	var/obj/structure/component_workbench/weapon/WB = new(T)
	WB.assembly_time = 1
	var/obj/item/weapon/material/part/axehead/hatchet/hatchet_head = new(H, "iron")
	H.r_hand = hatchet_head
	component_check(!WB.insert(hatchet_head, H), "weapon bench accepted a tool head")
	H.r_hand = null
	qdel(hatchet_head)
	var/obj/item/weapon/material/part/spearhead/S = new(H, "bronze")
	S.health = S.maxhealth * 0.5
	H.r_hand = S
	var/obj/item/weapon/material/handle/B = component_handle(H)
	component_check(WB.insert(S, H) && WB.insert(B, H), "weapon bench staging")
	var/obj/item/weapon/material/spear/spear = WB.assemble(H)
	component_check(istype(spear) && spear.loc == WB && !S.loc && !B.loc, "weapon bench exact assembly")
	component_check(spear && spear.tool_head_material == "bronze" && abs(spear.health / spear.maxhealth - 0.5) < 0.001, "weapon bench keeps head stats")
	component_check(WB.select_recipe(H, "Battle axe") && spear && spear.loc == T, "weapon bench retarget returns output")
	var/obj/item/weapon/material/part/axehead/battleaxe/BA = new(H, "iron")
	H.r_hand = BA
	B = component_handle(H)
	component_check(WB.insert(BA, H) && WB.insert(B, H) && istype(WB.assemble(H), /obj/item/weapon/material/hatchet/battleaxe), "weapon bench battle axe")
	qdel(spear)
	qdel(WB)

	// Fletcher's bench: every shaft with a head is fitted in one action.
	var/obj/structure/component_workbench/fletching/F = new(T)
	F.assembly_time = 1
	var/list/shafts = list()
	for (var/i in 1 to 3)
		shafts += new /obj/item/ammo_casing/arrow(T)
	var/obj/item/ammo_casing/bolt/stray_bolt = new(T)
	component_check(F.load_from_floor(H) == 3 && stray_bolt.loc == T, "fletching floor load")
	var/obj/item/stack/arrowhead/iron/heads = new(H, 5, FALSE)
	H.r_hand = heads
	component_check(F.insert(heads, H), "fletching head staging")
	var/obj/item/stack/arrowhead/stone/other = new(H, 2, FALSE)
	H.r_hand = other
	component_check(!F.insert(other, H), "fletching mixed head kinds")
	H.r_hand = null
	component_check(F.ready_count() == 3, "fletching ready count")
	component_check(F.assemble(H) == 3, "fletching batch")
	var/made = 0
	for (var/obj/item/ammo_casing/arrow/iron/A in T)
		made++
	component_check(made == 3 && heads.amount == 2 && !F.stored_shafts().len, "fletching exact costs")
	for (var/obj/item/ammo_casing/arrow/shaft in shafts)
		component_check(QDELETED(shaft) || !shaft.loc, "fletching shaft not consumed")
	component_check(!F.assemble(H), "fletching without shafts")
	// Cancellation keeps inputs.
	new /obj/item/ammo_casing/arrow(T)
	F.load_from_floor(H)
	F.assembly_time = 5
	spawn(1)
		F.retrieve(H)
	component_check(!F.assemble(H) && heads.loc == T, "fletching cancellation consumed inputs")
	// Bolts and sharpened flint.
	F.assembly_time = 1
	component_check(F.select_recipe(H, "Crossbow bolts"), "fletching retarget")
	component_check(F.load_from_floor(H) == 1, "fletching bolt load")
	var/obj/item/weapon/flint/sharpened/flint = new(H)
	H.r_hand = flint
	component_check(F.insert(flint, H) && F.assemble(H) == 1 && QDELETED(flint), "fletching flint bolt")
	var/found = FALSE
	for (var/obj/item/ammo_casing/bolt/flint/FB in T)
		found = TRUE
	component_check(found, "fletching flint bolt output")
	H.r_hand = null
	qdel(other)
	qdel(F)

/mob/living/human/component_ci
	var/ci_crafting = 2

/mob/living/human/component_ci/getStatCoeff(statname)
	return statname == "crafting" ? ci_crafting : ..()

// Toolsmith's bench: smelted metal and wood straight to tools beside an anvil.
/proc/run_toolsmith_checks(mob/living/human/component_ci/H, turf/T)
	map.civilizations = TRUE
	map.ordinal_age = 2
	H.l_hand = null
	H.r_hand = null
	var/obj/structure/component_workbench/toolsmith/W = new(T)
	W.assembly_time = 1
	var/obj/item/stack/material/iron/iron = new(H, 7, FALSE)
	H.r_hand = iron
	component_check(W.insert(iron, H), "toolsmith metal staging")
	var/obj/item/stack/material/wood/wood = new(H, 5, FALSE)
	H.r_hand = wood
	component_check(W.insert(wood, H), "toolsmith wood staging")
	var/obj/item/stack/ore/iron_pig/pig = new(H, 3)
	H.r_hand = pig
	component_check(!W.insert(pig, H), "toolsmith accepted unsmelted iron")
	H.r_hand = null
	qdel(pig)
	component_check(!W.ready_count("Hatchet") && !W.assemble(H), "toolsmith worked without an anvil")
	var/obj/structure/anvil/stone/stone_anvil = new(locate(2,1,1))
	component_check(!W.ready_count("Hatchet"), "toolsmith stone anvil accepted iron")
	// With both beside it the bench works the metal on the one that takes it.
	var/obj/structure/anvil/A = new(locate(2,1,1))
	component_check(W.find_anvil("iron") == A && W.find_anvil("bronze") == stone_anvil && W.ready_count("Hatchet") == 2, "toolsmith overlooked the iron anvil behind a stone one")
	qdel(stone_anvil)
	component_check(W.ready_count("Hatchet") == 2, "toolsmith ready count")
	H.ci_crafting = 1.1
	component_check(!W.assemble(H) && iron.amount == 7, "toolsmith skill gate")
	H.ci_crafting = 2
	component_check(W.assemble(H) == 2, "toolsmith batch")
	var/made = 0
	for (var/obj/item/weapon/material/hatchet/hatchet in T)
		if (hatchet.type == /obj/item/weapon/material/hatchet && hatchet.material && hatchet.material.name == "iron") made++
	component_check(made == 2 && iron.amount == 1 && wood.amount == 3, "toolsmith exact costs")
	component_check(W.select_recipe(H, "Shovel") && iron.loc == T && wood.loc == T, "toolsmith retarget returns stock")
	// Battle axes retire after the age cap, like the anvil head.
	map.ordinal_age = 4
	component_check(!W.recipe_available("Battle axe") && W.recipe_available("Hatchet"), "toolsmith battle axe age cap")
	// Cancellation keeps stock.
	map.ordinal_age = 2
	var/obj/item/stack/material/steel/steel = new(H, 6, FALSE)
	H.r_hand = steel
	W.insert(steel, H)
	H.r_hand = wood
	wood.loc = H
	W.insert(wood, H)
	component_check(!W.ready_count("Shovel"), "toolsmith iron anvil accepted steel")
	qdel(A)
	// A steel-faced iron anvil works steel in the Middle Ages; kevlar stays on solid steel.
	A = new /obj/structure/anvil/steel_faced(locate(2,1,1))
	component_check(W.ready_count("Shovel") == 3, "toolsmith steel-faced anvil steel ready count")
	component_check(!("kevlar" in A.accepted_materials), "steel-faced anvil accepted kevlar")
	qdel(A)
	// Solid steel anvils are cast only from the Industrial Age.
	var/datum/craft_guard/skill_gate/cast_steel_anvil/G = new
	component_check(!G.allowed(H, /obj/structure/anvil/steel) && G.allowed(H, /obj/structure/anvil/steel_faced) && G.allowed(H, /obj/structure/anvil), "steel anvil craftable before the Industrial Age")
	map.ordinal_age = 4
	component_check(G.allowed(H, /obj/structure/anvil/steel), "steel anvil refused in the Industrial Age")
	map.ordinal_age = 2
	qdel(G)
	A = new /obj/structure/anvil/steel(locate(2,1,1))
	component_check(W.ready_count("Shovel") == 3, "toolsmith steel ready count")
	W.assembly_time = 10
	spawn(2)
		W.retrieve(H)
	component_check(!W.assemble(H) && steel.amount == 6, "toolsmith cancellation consumed stock")
	H.r_hand = null
	qdel(A)
	qdel(W)

// A toolsmith on loft boards can use only an anvil on those boards.
/proc/run_toolsmith_storey_checks(mob/living/human/component_ci/H, turf/T)
	map.civilizations = TRUE
	map.ordinal_age = 2
	H.ci_crafting = 2
	H.may_do_after = TRUE
	H.l_hand = null
	H.r_hand = null
	var/turf/next = locate(2, 1, 1)
	var/obj/structure/loft/bench_floor = new(T)
	var/obj/structure/loft/anvil_floor = new(next)
	H.loft_floor = bench_floor
	var/obj/structure/component_workbench/toolsmith/W = new(T)
	W.storey_fitting_put(1)
	W.assembly_time = 1
	var/obj/item/stack/material/iron/iron = new(W, 4, FALSE)
	var/obj/item/stack/material/wood/wood = new(W, 2, FALSE)
	var/obj/structure/anvil/ground = new(next)
	component_check(!W.find_anvil() && !W.ready_count("Hatchet"), "loft toolsmith cannot select the anvil downstairs")
	if (!W.ready_count("Hatchet"))
		component_check(!W.assemble(H) && iron.amount == 4 && wood.amount == 2, "no local anvil leaves stock untouched")
	else
		component_check(FALSE, "downstairs anvil incorrectly makes a loft batch ready")
	var/obj/structure/anvil/upper = new(next)
	upper.storey_fitting_put(1)
	component_check(W.find_anvil() == upper && W.ready_count("Hatchet") == 1, "same-storey anvil wins over one directly below")
	component_check(W.assemble(H) == 1 && iron.amount == 1 && wood.amount == 1, "same-storey assembly charges each input once")
	var/obj/item/weapon/material/hatchet/output
	for (var/obj/item/weapon/material/hatchet/M in T)
		if (storey_of(M) == 1)
			output = M
	component_check(output && output.loc == T, "completed tool lands on the bench's floor")
	if (output)
		qdel(output)
	H.loft_floor = null
	for (var/atom/movable/A in list(upper, ground, W, bench_floor, anvil_floor))
		qdel(A)

// Casting foundry: molten metal from a kiln pot, gated by age and research.
/proc/run_foundry_checks(mob/living/human/component_ci/H, turf/T)
	map.civilizations = TRUE
	map.ordinal_age = 3
	H.l_hand = null
	H.r_hand = null
	H.ci_crafting = 0.5 // casting needs no smithing skill
	var/obj/structure/component_workbench/toolsmith/foundry/F = new(T)
	F.assembly_time = 1
	var/obj/item/weapon/clay/mold/claypot/fired/gold_pot = new(H)
	gold_pot.capacity = 9
	gold_pot.current_material = "gold"
	H.r_hand = gold_pot
	component_check(!F.insert(gold_pot, H), "foundry accepted molten gold")
	var/obj/item/weapon/clay/mold/claypot/fired/cold_pot = new(H)
	H.r_hand = cold_pot
	component_check(!F.insert(cold_pot, H), "foundry accepted an empty pot")
	var/obj/item/weapon/clay/mold/claypot/fired/pot = new(H)
	pot.capacity = 10
	pot.current_material = "iron"
	H.r_hand = pot
	component_check(F.insert(pot, H), "foundry pot staging")
	var/obj/item/stack/material/wood/wood = new(H, 5, FALSE)
	H.r_hand = wood
	component_check(F.insert(wood, H), "foundry wood staging")
	H.r_hand = null
	component_check(F.ready_count("Hatchet") == 3, "foundry ready count without an anvil")
	component_check(!F.assemble(H) && pot.capacity == 10, "foundry pre-industrial bypass")
	map.ordinal_age = 4
	H.civilization = "foundry_ci"
	// Machined Tools is a main-tree node, so the industrial era baseline grants it.
	map.complete_node(H.civilization, "machined_tools")
	var/made = 0
	for (var/obj/item/weapon/material/hatchet/hatchet in T)
		if (hatchet.type == /obj/item/weapon/material/hatchet) made--
	component_check(F.assemble(H) == 3, "foundry batch")
	for (var/obj/item/weapon/material/hatchet/hatchet in T)
		if (hatchet.type == /obj/item/weapon/material/hatchet && hatchet.material && hatchet.material.name == "iron") made++
	component_check(made == 3 && pot.capacity == 1 && pot.current_material == "iron" && wood.amount == 2, "foundry exact pour")
	component_check(!F.ready_count("Hatchet") && F.select_recipe(H, "Shovel") && pot.loc == T, "foundry retarget returns the pot")
	H.ci_crafting = 2
	qdel(gold_pot)
	qdel(cold_pot)
	qdel(F)
