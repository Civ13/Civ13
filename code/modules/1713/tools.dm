/*****************************Shovel********************************/
/obj/item/weapon/plough
	name = "plough"
	tool_material = "wood"
	desc = "A simple wood plough. Use it on dirt to plough farming areas."
	icon = 'icons/obj/items.dmi'
	icon_state = "plough"
	flags = CONDUCT
	force = 4.0
	throwforce = 3.0
	item_state = "plough"
	w_class = ITEM_SIZE_NORMAL
	flags = FALSE

	attack_verb = list("bashed", "bludgeoned", "whacked")
	sharp = FALSE
	edge = FALSE
	slot_flags = SLOT_BELT
	flammable = TRUE
	var/usespeed = 1.5

/obj/item/weapon/plough/attack_self(var/mob/living/L)
	var/turf/T = get_turf(L)
	T.attackby(src,L)
	return

/obj/item/weapon/plough/iron
	name = "iron plough"
	tool_material = "iron"
	desc = "A sturdy iron plough. Use it on dirt to plough the land."
	icon = 'icons/obj/items.dmi'
	icon_state = "iplough"
	item_state = "iplough"
	attack_verb = list("bashed", "bludgeoned", "whacked")
	sharp = TRUE
	usespeed = 2.1
	flags = CONDUCT

/obj/item/weapon/foldable
	force = 12
	nothrow = TRUE
	w_class = ITEM_SIZE_GARGANTUAN
	sharp = FALSE
	edge = FALSE
	slot_flags = null
	attack_verb = list("bashed", "bludgeoned")
	var/path

/obj/item/weapon/foldable/attack_self(var/mob/user as mob)
	var/target = get_step(user, user.dir)
	if (target)
		user.visible_message("<span class='warning'>[user] starts to deploy the [src].</span>", "<span class='notice'>You start to deploy the [src].</span>", "<span class='warning'>You feel something being deployed nearby.</span>")
		if (do_after(user, 25, get_turf(user)))
			user.visible_message("<span class='warning'>[user] deploys the [src].</span>", "<span class='notice'>You deploy the [src].</span>", "<span class='warning'>You hear the sound of something being deployed nearby.</span>")
			var/atom/A = new path(get_turf(src))
			A.dir = user.dir
			user.remove_from_mob(src)
			qdel(src)

/obj/item/weapon/foldable/generic
	name = "Foldable Mortar"
	desc = "A light-weight portable mortar."
	icon_state = "mortar"
	item_state = "type89"
	path = /obj/structure/cannon/mortar/foldable/generic

/obj/item/weapon/foldable/type89_mortar
	name = "Type 89 Mortar"
	desc = "A light-weight portable mortar."
	icon_state = "type89"
	item_state = "type89"
	path = /obj/structure/cannon/mortar/foldable/type89

/obj/item/weapon/foldable/atgm
	name = "Anti-Tank Guided Missile system"
	desc = "A light-weight portable ATGM."
	icon_state = "atgm"
	item_state = "atgm"
	path = /obj/item/weapon/gun/projectile/automatic/stationary/atgm/foldable

/obj/item/weapon/foldable/atgm/kornet
	name = "Foldable 9K135 Kornet"
	desc = "A highly accurate, Russian laser-guided anti-tank missile system with long-range capabilities and advanced armor penetration, designed for modern battlefield engagements."
	icon_state = "kornet_atgm"
	item_state = "kornet_atgm"
	path = /obj/item/weapon/gun/projectile/automatic/stationary/atgm/foldable/kornet

/obj/item/weapon/foldable/atgm/bgm_tow
	name = "Foldable BGM-71 TOW"
	desc = "A wire-guided anti-tank missile, known for its effectiveness against armored vehicles at long distances."
	icon_state = "bgm71_tow_atgm"
	item_state = "bgm71_tow_atgm"
	path = /obj/item/weapon/gun/projectile/automatic/stationary/atgm/foldable/bgm_tow

/obj/item/weapon/foldable/pkm
	name = "Foldable PKM machine gun"
	desc = "A soviet machinegun chambered in 7.62x54mmR rounds."
	icon_state = "foldable_pkm"
	item_state = "foldable_pkm"
	force = 20
	throwforce = 30
	weight = 9.5
	w_class = ITEM_SIZE_HUGE
	slowdown = 0.3
	slot_flags = SLOT_SHOULDER|SLOT_BACK
	path = /obj/item/weapon/gun/projectile/automatic/stationary/foldable/pkm

/obj/item/weapon/foldable/hescokit
	name = "HESCO bastion kit"
	desc = "A collapsible wire mesh container filled with locally sourced materials. Very sturdy, also can't be removed after being deployed."
	icon_state = "bastionkit"
	item_state = "ammo_can"
	force = 20
	throwforce = 30
	weight = 9.5
	w_class = ITEM_SIZE_HUGE
	slowdown = 0.1
	slot_flags = SLOT_BACK
	path = /obj/structure/barricade/hescobastion
	value = 55

/obj/item/weapon/material/shovel
	var/shifting_mult = 1 // speed at moving loose earth against breaking ground (work_speed.dm)
	tool_flags = TOOL_SHOVEL
	name = "shovel"
	desc = "A long tool for digging and moving dirt. Use it on exposed soil with Help intent to dig a dirt pile."
	icon = 'icons/obj/items.dmi'
	icon_state = "shovel"
	flags = CONDUCT
	force = 8.0
	throwforce = 4.0
	item_state = "shovel"
	w_class = ITEM_SIZE_NORMAL
	attack_verb = list("bashed", "bludgeoned", "thrashed", "whacked")
	sharp = FALSE
	edge = TRUE
	slot_flags = SLOT_BACK|SLOT_BELT
	var/usespeed = 1.5
	default_material = "iron"
	force_divisor = 0.25
	thrown_force_divisor = 0.15
	health = 25
	maxhealth = 25

/obj/item/weapon/material/shovel/steel
	material = "steel"
	usespeed = 2
	default_material = "steel"
	health = 50
	maxhealth = 50

// A navvy's shovel (Val, 2026-11-19): the broad, long-handled steel shovel
// railway and canal gangs dug with. The fastest hand shovel, from Machined Tools.
/obj/item/weapon/material/shovel/navvy
	name = "navvy shovel"
	desc = "A broad steel shovel on a long handle, made for shifting a lot of earth fast."
	material = "steel"
	default_material = "steel"
	usespeed = 2.5
	health = 50
	maxhealth = 50

/obj/item/weapon/material/shovel/bone
	icon_state = "shovel_bone"
	desc = "A shovel made out of some bone."
	usespeed = 0.6
	default_material = "bone"
	health = 7.5
	maxhealth = 7.5

// Foldable shovels
/obj/item/weapon/material/shovel/spade/foldable
	name = "foldable shovel"
	icon_state = "trench_shovel"
	item_state = "lopata"
	usespeed = 0.9
	var/path = /obj/item/weapon/foldable_shovel
	secondary_action = TRUE

/obj/item/weapon/material/shovel/spade/foldable/secondary_attack_self(mob/living/human/user)
	if (secondary_action && istype(user))
		if (do_after(user, 10, src, can_move = TRUE) && !QDELETED(src) && loc == user)
			user.visible_message("<span class='warning'>[user] folds their [src] closed.</span>", "<span class='notice'>You fold your [src] closed.</span>", "<span class='warning'>You hear something being folded nearby.</span>")
			var/obj/item/weapon/foldable_shovel/F = new path(get_turf(user))
			F.store_unfolded_state(src)
			user.drop_from_inventory(src)
			qdel(src)
			user.put_in_any_hand_if_possible(F, prioritize_active_hand = TRUE)

/obj/item/weapon/material/shovel/trench
	name = "entrenching tool"
	desc = "A compact shovel used specifically for digging and moving dirt."
	icon_state = "trench_shovel"
	force = 35
	usespeed = 0.8

/obj/item/weapon/material/shovel/trench/foldable
	name = "foldable entrenching tool"
	desc = "A foldable shovel used specifically for digging and moving dirt."
	icon_state = "trench_shovel"
	usespeed = 0.8
	var/path = /obj/item/weapon/foldable_shovel/trench
	secondary_action = TRUE

/obj/item/weapon/material/shovel/trench/foldable/etool
	name = "foldable entrenching tool"
	desc = "A foldable shovel used for digging dirt and moving dirt. It can be also as an improvised hatchet."
	icon_state = "etool"
	usespeed = 0.8
	chopping_speed = 3.1
	path = /obj/item/weapon/foldable_shovel/trench/etool

/obj/item/weapon/material/shovel/trench/foldable/secondary_attack_self(mob/living/human/user)
	if (secondary_action && istype(user))
		if (do_after(user, 10, src) && !QDELETED(src) && loc == user)
			to_chat(user, SPAN_NOTICE("You fold your [src] closed."))
			var/obj/item/weapon/foldable_shovel/F = new path(get_turf(user))
			F.store_unfolded_state(src)
			user.drop_from_inventory(src)
			qdel(src)
			user.put_in_any_hand_if_possible(F, prioritize_active_hand = TRUE)

/obj/item/weapon/material/shovel/trench/foldable/etool/german
	name = "german entrenching tool"
	desc = "A foldable shovel used specifically for digging and moving dirt."
	icon_state = "etool"
	usespeed = 0.8
	path = /obj/item/weapon/foldable_shovel/trench/german

/obj/item/weapon/material/shovel/spade
	name = "spade"
	desc = "A small tool for digging and moving dirt."
	icon_state = "spade"
	item_state = "spade"
	force = 15.0
	throwforce = 20.0
	w_class = ITEM_SIZE_SMALL
	weight = 1.18
	usespeed = 0.8

/obj/item/weapon/material/shovel/spade/wood
	usespeed = 0.4
	default_material = "wood"
	material = "wood"
	icon = 'icons/obj/flint_mining.dmi'
	icon_state = "wooden_spade"
	applies_material_colour = FALSE

// Foldable shovel items
/obj/item/weapon/foldable_shovel
	name = "foldable shovel"
	icon = 'icons/obj/items.dmi'
	desc = "A foldable shovel which is currently, folded."
	icon_state = "trench_shovel_folded"
	item_state = "lopata"
	edge = FALSE
	sharp = FALSE
	force = 1.0
	var/path = /obj/item/weapon/material/shovel/spade/foldable
	secondary_action = TRUE
	w_class = ITEM_SIZE_SMALL
	// Saved wear, quality and material from the unfolded shovel so folding never repairs it.
	var/saved_state_set = FALSE
	var/saved_material_name = null
	var/saved_head_material = null
	var/saved_head_quality = null
	var/saved_head_condition = null
	var/saved_handle_condition = null
	var/saved_binding_condition = null
	var/saved_handle_material = null
	var/saved_handle_quality = null
	var/saved_head_max = null
	var/saved_usespeed = null

/// Copies wear, quality and component state from unfolded shovel S onto this folded shovel.
/obj/item/weapon/foldable_shovel/proc/store_unfolded_state(obj/item/weapon/material/shovel/S)
	if (!istype(S))
		return
	if (!isnull(S.tool_binding_condition))
		S.sync_tool_parts()
	saved_state_set = TRUE
	health = S.health
	maxhealth = S.maxhealth
	crafting_quality = S.crafting_quality
	maker_quality = S.maker_quality
	masterwork = S.masterwork
	saved_material_name = S.material ? S.material.name : S.default_material
	saved_head_material = S.tool_head_material
	saved_head_quality = S.tool_head_quality
	saved_head_condition = S.tool_head_condition
	saved_handle_condition = S.tool_handle_condition
	saved_binding_condition = S.tool_binding_condition
	saved_handle_material = S.tool_handle_material
	saved_handle_quality = S.tool_handle_quality
	saved_head_max = S.tool_head_max
	saved_usespeed = S.usespeed

/// Restores saved wear, quality and component state onto unfolded shovel S.
/obj/item/weapon/foldable_shovel/proc/restore_unfolded_state(obj/item/weapon/material/shovel/S)
	if (!saved_state_set || !istype(S))
		return
	S.crafting_quality = crafting_quality
	S.maker_quality = maker_quality
	S.masterwork = masterwork
	if (isnum(maxhealth) && maxhealth > 0)
		S.maxhealth = maxhealth
	if (isnum(health))
		S.health = min(S.maxhealth, health)
	S.tool_head_material = saved_head_material
	S.tool_head_quality = saved_head_quality
	S.tool_head_condition = saved_head_condition
	S.tool_handle_condition = saved_handle_condition
	S.tool_binding_condition = saved_binding_condition
	S.tool_handle_material = saved_handle_material
	S.tool_handle_quality = saved_handle_quality
	S.tool_head_max = saved_head_max
	if (isnum(saved_usespeed) && saved_usespeed > 0)
		S.usespeed = saved_usespeed
	S.update_force()

/obj/item/weapon/foldable_shovel/trench
	name = "foldable entrenching tool"
	desc = "A foldable entrenching tool which is currently, folded."
	icon_state = "trench_shovel_folded"
	item_state = "lopata"
	path = /obj/item/weapon/material/shovel/trench/foldable

/obj/item/weapon/foldable_shovel/trench/etool
	name = "foldable entrenching tool"
	desc = "A foldable entrenching tool which is currently, folded."
	icon_state = "etool_folded"
	item_state = "lopata"
	path = /obj/item/weapon/material/shovel/trench/foldable/etool

/obj/item/weapon/foldable_shovel/trench/german
	name = "german entrenching tool"
	desc = "A foldable entrenching tool which is currently, folded."
	icon_state = "german_shovel_folded"
	item_state = "lopata"
	path = /obj/item/weapon/material/shovel/trench/foldable/etool/german

/obj/item/weapon/foldable_shovel/secondary_attack_self(mob/living/human/user)
	if (secondary_action && istype(user))
		if (do_after(user, 5, src, can_move = TRUE) && !QDELETED(src) && loc == user)
			to_chat(user, SPAN_NOTICE("You quickly snap your [src] open."))
			var/obj/item/weapon/material/shovel/S = saved_material_name ? new path(get_turf(user), saved_material_name) : new path(get_turf(user))
			restore_unfolded_state(S)
			user.drop_from_inventory(src)
			qdel(src)
			user.put_in_any_hand_if_possible(S, prioritize_active_hand = TRUE)

/obj/item/weapon/material/shovel/spade/small
	name = "small shovel"
	icon_state = "lopata"
	item_state = "lopata"
	usespeed = 0.9

/obj/item/weapon/material/pickaxe
	tool_flags = TOOL_PICKAXE
	name = "pickaxe"
	desc = "Miner's favorite."
	icon = 'icons/obj/items.dmi'
	icon_state = "pickaxe"
	flags = CONDUCT
	w_class = ITEM_SIZE_NORMAL
	item_state = "pickaxe"
	attack_verb = list("bashed", "bludgeoned", "thrashed", "whacked")
	sharp = FALSE
	edge = TRUE
	slot_flags = SLOT_BACK|SLOT_BELT
	default_material = "iron"
	var/usespeed = 2
	force_divisor = 0.35
	thrown_force_divisor = 0.25
	health = 25
	maxhealth = 25

/obj/item/weapon/material/pickaxe/steel
	material = "steel"
	usespeed = 3
	default_material = "steel"
	health = 50
	maxhealth = 50

/obj/item/weapon/material/pickaxe/bone
	icon_state = "pickaxe_bone"
	usespeed = 1
	default_material = "bone"
	health = 7.50
	maxhealth = 7.50


/obj/item/weapon/material/pickaxe/stone
	usespeed = 1.5
	icon_state = "spickaxe"
	default_material = "stone"
	health = 15
	maxhealth = 15

/obj/item/weapon/material/pickaxe/jackhammer
	name = "jackhammer"
	desc = "An efficient mining tool."
	icon = 'icons/obj/items.dmi'
	icon_state = "jackhammer"
	force = 12.0
	flags = CONDUCT
	throwforce = 1.0
	w_class = ITEM_SIZE_GARGANTUAN
	item_state = "jackhammer"
	attack_verb = list("drilled", "bludgeoned", "stabbed", "whacked")
	sharp = FALSE
	edge = TRUE
	slot_flags = SLOT_BACK
	usespeed = 5
	health = 350
	maxhealth = 350

//Needs two hands to use.
/// Returns FALSE and warns user if they do not have both hands free to use the jackhammer.
/obj/item/weapon/material/pickaxe/jackhammer/proc/special_check(mob/user)
	if (!(user.has_empty_hand(both = FALSE)))
		to_chat(user, "<span class='warning'>You need both hands to use the [src]!</span>")
		return FALSE

// The jackhammer's counterpart for trees: a heavy steel power tool that fells
// trees far faster than any axe. It is a hatchet subtype so every tree,
// woodworking and repair check that accepts hatchets accepts it too.
/obj/item/weapon/material/hatchet/chainsaw
	name = "chainsaw"
	desc = "An efficient tree-felling tool."
	icon = 'icons/obj/chainsaw.dmi'
	icon_state = "chainsaw"
	item_state = "chainsaw"
	item_icons = list(
		slot_l_hand_str = 'icons/obj/chainsaw.dmi',
		slot_r_hand_str = 'icons/obj/chainsaw.dmi',
		slot_back_str = 'icons/obj/chainsaw.dmi',
		)
	item_state_slots = list(
		slot_l_hand_str = "chainsaw_l",
		slot_r_hand_str = "chainsaw_r",
		slot_back_str = "chainsaw_back",
		)
	flags = CONDUCT
	throwforce = 1.0
	w_class = ITEM_SIZE_GARGANTUAN
	attack_verb = list("sawed", "torn", "cut", "ripped")
	slot_flags = SLOT_BACK
	default_material = "steel"
	material = "steel"
	applies_material_colour = FALSE
	value = 60
	chopping_speed = 0.6
	health = 350
	maxhealth = 350
	// Use the whole power tool's wear, not the hatchet head-and-handle model.
	component_wear = FALSE

/obj/item/weapon/wirecutters/boltcutters
	name = "boltcutters"
	desc = "This cuts bolts and other things."
	icon_state = "boltcutters"

/obj/item/weapon/crowbar/prybar
	name = "prybar"
	icon_state = "prybar"

/obj/item/weapon/berriesgatherer
	name = "berries gatherer"
	desc = "A basic berry gatherer tool. Utilize it on berry bushes for efficient berry harvesting."
	icon = 'icons/obj/flora/berries.dmi'
	icon_state = "berriesgatherer"
	force = 2.0
	throwforce = 1.0
	item_state = "berriesgatherer"
	w_class = ITEM_SIZE_TINY
	attack_verb = list("bashed", "bludgeoned", "whacked")
	sharp = FALSE
	edge = FALSE
	flammable = TRUE
	flags = FALSE

/obj/item/weapon/chisel
	tool_flags = TOOL_CHISEL
	name = "stone chisel"
	tool_material = "stone"
	desc = "A stone chisel, for carving stone walls."
	icon = 'icons/obj/items.dmi'
	icon_state = "chisel"
	force = 2.0
	throwforce = 1.0
	w_class = ITEM_SIZE_TINY
	attack_verb = list("bashed", "bludgeoned", "whacked")
	sharp = FALSE
	edge = FALSE
	flammable = FALSE
	//Designs possible are "smooth", "cave", "brick", "cobbled", "tiled"
	var/design = "smooth"

/obj/item/weapon/chisel/attack_self(mob/user)
	var/display = list("Smooth", "Cave", "Brick", "Cobbled", "Tiled", "Cancel")
	var/input =  WWinput(user, "What design do you want to carve?", "Carving", "Cancel", display)
	if (input == "Cancel")
		return
	else if (input == "Smooth")
		to_chat(user, SPAN_NOTICE("You will now carve the smooth design!"))
		design = "smooth"
	else if (input == "Cave")
		to_chat(user, SPAN_NOTICE("You will now carve the cave design!"))
		design = "cave"
	else if (input == "Brick")
		to_chat(user, SPAN_NOTICE("You will now carve the brick design!"))
		design = "brick"
	else if (input == "Cobbled")
		to_chat(user, SPAN_NOTICE("You will now carve the cobbled design!"))
		design = "cobbled"
	else if (input == "Tiled")
		to_chat(user, SPAN_NOTICE("You will now carve the tiled design!"))
		design = "tiled"

/obj/item/weapon/chisel/metal
	name = "iron chisel"
	tool_material = "iron"
	desc = "An iron chisel, for carving stone walls."
	icon = 'icons/obj/items.dmi'
	icon_state = "chisel_metal"
	force = 2.25
	throwforce = 1.25
	w_class = ITEM_SIZE_TINY
	attack_verb = list("bashed", "bludgeoned", "whacked")
	sharp = FALSE
	edge = FALSE
	flammable = FALSE
	//Designs possible are "smooth", "cave", "brick", "cobbled", "tiled"
	design = "smooth"

// Why the Digging picker greys a choice on this tile. It mirrors the checks each
// branch of attack_self() and its helpers make before any digging starts; those
// checks still run when the choice is picked.
/// Returns why user cannot dig choice on TB with this shovel, or null.
/obj/item/weapon/material/shovel/proc/dig_refusal(mob/user, turf/floor/TB, choice)
	// These dig the ground of the tile, so only someone standing on it can (storey_of: 0 the ground).
	if (storey_of(user))
		return "Only on the ground"
	var/hard_floor = !istype(TB) || istype(TB, /turf/floor/wood) || istype(TB, /turf/floor/wood_broken) || istype(TB, /turf/floor/ship) || istype(TB, /turf/floor/carpet) || istype(TB, /turf/floor/broken_floor) || istype(TB, /turf/floor/plating/cobblestone) || istype(TB, /turf/floor/plating/concrete) || istype(TB, /turf/floor/plating/stone_old)
	switch (choice)
		if ("Grave", "Pit Latrine", "Drain Ditch", "Cesspit")
			if (hard_floor)
				return "This floor can't be dug"
			if (locate(/obj/structure/multiz) in TB) // any storey: a tunnel entrance holds the whole tile
				return "There is a tunnel entrance here"
			if (choice != "Grave" && choice != "Pit Latrine" && sewer_piece_at(TB))
				return "There is already a drain or a cesspit here"
		if ("Irrigation Channel")
			if (!istype(TB))
				return "This floor can't be dug"
			if (TB.irrigation)
				return "There is already a channel here"
			if (map && ishuman(user) && !research_node_known(user, "irrigation"))
				return "Needs Irrigation research"
		if ("Well")
			if (istype(TB) && !well_dug_at(TB))
				var/problem = well_site_problem(TB)
				if (problem)
					return problem
	return null

/obj/item/weapon/material/shovel/attack_self(mob/user)
	var/turf/floor/TB = get_turf(user)
	if (istype(TB, /turf/floor/beach/water))
		return
	var/steps_instead = dug_underground_steps_instead(user)
	var/list/cellar_steps = picker_option("Cellar Steps", "Steps down into a cellar, dug where you stand toward the way you face.[steps_instead ? " Under the earth, cut on into the rock with a pickaxe." : ""]", /obj/structure/loft_stairs/cellar, null, storey_cellar_steps_refusal(user))
	var/list/display = list()
	if (steps_instead)
		// A land digs down by cellar steps (dug_underground.dm): they come first, and a pit head stands in for the tunnel.
		display[++display.len] = cellar_steps
		if (mine_head_offer_here(user))
			display[++display.len] = picker_option("Mine Head", "The timbered head of a mine, dug where you stand. Takes 10 wood planks in hand.", /obj/structure/region_gate/mine_head)
	else
		display[++display.len] = picker_option("Tunnel", "A shaft to the level below. Underground with open ground above, it digs up instead.", /obj/structure/multiz/ladder/ww2/tunneltop/pit)
	display += list(
		picker_option("Grave", "An open grave to bury the dead in.", /obj/structure/religious/grave, null, dig_refusal(user, TB, "Grave")),
		picker_option("Irrigation Channel", "A channel that carries water past your crops once it connects to water.", list('icons/turf/trench.dmi', "irrigation0"), null, dig_refusal(user, TB, "Irrigation Channel")),
		picker_option("Pit Latrine", null, /obj/structure/toilet/pit_latrine, null, dig_refusal(user, TB, "Pit Latrine")),
		picker_option("Drain Ditch", null, /obj/structure/sewer_piece/drain/ditch, null, dig_refusal(user, TB, "Drain Ditch")),
		picker_option("Cesspit", null, /obj/structure/sewer_piece/cesspit, null, dig_refusal(user, TB, "Cesspit")),
		picker_option("Well", "A waterhole dug down toward groundwater. Dig again on it to go deeper until it strikes water.", /obj/structure/sink/well, null, dig_refusal(user, TB, "Well")))
	if (!steps_instead)
		display[++display.len] = cellar_steps
	display[++display.len] = picker_option("Widen Cellar", "Dig the cellar you stand in out to the tile you face.", /obj/structure/loft/cellar, null, storey_cellar_widen_refusal(user))
	var/input = pick_option(user, "What do you want to dig?", "Digging", display, steps_instead ? "Cellar Steps" : null)
	if (!input)
		return
	// Up on a loft or down in a cellar, the ground of this tile is out of reach.
	// A tunnel goes from the lowest storey, so the cellar floor may dig one (storey_cellars.dm).
	if (storey_of(user))
		var/storey_refusal = null
		if (input == "Tunnel")
			storey_refusal = storey_tunnel_refusal(user, get_turf(user))
		else if (input in list("Grave", "Irrigation Channel", "Pit Latrine", "Drain Ditch", "Cesspit", "Well"))
			storey_refusal = "You need to stand on the ground to dig that."
		if (storey_refusal)
			to_chat(user, SPAN_WARNING(storey_refusal))
			return
	// The choices are carried out apart from the storey check above, so a cellar
	// can still widen, dig steps, sink a mine head or tunnel from its lowest floor.
	if (input == "Mine Head")
		mine_head_dig_offer(user, null) // persistence/mine_heads.dm
		return
	else if (input == "Cellar Steps")
		storey_dig_cellar_steps(user) // multiz/storey_cellars.dm
		return
	else if (input == "Widen Cellar")
		storey_dig_cellar_wider(user)
		return
	else if (input == "Tunnel")
		if (dug_underground_tunnel(user))
			return
		/*if (!(locate(/obj/roof/, (user.x,user.y,user.z-1)))
			to_chat(user, "<span class='notice'>You try to dig, but something hard is underneath!</span>")
			return*/ //TO DO TO STOP PEOPLE FROM DIGGING ITNO BUNKERS LATER, TAISLIN PLZ FIX K THX!
		// Levels come from the vertical column, so a retired cave or the
		// map's floor is never dug into (multiz/dug_underground.dm).
		var/below_z = multiz_level_below(user.z)
		if (!(locate(/obj/structure/multiz/) in user.loc) && !below_z) // any storey: a tunnel or ladder between levels takes the whole tile
			var/above_z = multiz_level_above(user.z)
			if (!above_z)
				to_chat(user, SPAN_NOTICE(dug_underground_no_level_below_text()))
				return
			TB = locate(user.x,user.y,above_z)
			for (var/obj/OB in TB) // any storey: the tile on the level above
				if (istype(OB, /obj/covers) || OB.density == TRUE || istype(OB, /obj/structure/multiz) || istype(OB, /obj/structure/rails))
					to_chat(user, SPAN_NOTICE("You can't dig up here, there is something blocking the way!"))
					return
			if ((istype(TB, /turf/floor/beach) && !istype(TB, /turf/floor/beach/sand)) || istype(TB, /turf/floor/plating) || istype(TB, /turf/floor/broken_floor) ||istype(TB, /turf/floor/mining) ||istype(TB, /turf/floor/ship) ||istype(TB, /turf/floor/wood) ||istype(TB, /turf/floor/wood_broken) ||!istype(TB, /turf/floor))
				to_chat(user, SPAN_NOTICE("You can't dig up on that type of floor!"))
				return
			var/digging_tunnel_time = dug_underground_dig_time(user, 400)
			user.visible_message("<span class='danger'>[user] starts digging up!</span>", "<span class='notice'>You start digging up.</span>")
			if (do_after(user, digging_tunnel_time, user.loc))
				if (!TB.is_diggable)
					return
				new/obj/structure/multiz/ladder/ww2/tunneltop/pit(TB)
				user.visible_message("<span class='danger'>[user] finishes digging up!</span>", "<span class='notice'>You finish digging up.</span>")
				excavation_shaft_spoil(user)
				if (ishuman(user))
					var/mob/living/human/H = user
					H.adaptStat("crafting", 1)
					H.adaptStat("strength", 1)
			return
		if ((TB.is_diggable) && !(locate(/obj/structure/multiz/) in user.loc)) // any storey: a tunnel or ladder between levels takes the whole tile
			if (!below_z)
				to_chat(user, SPAN_NOTICE(dug_underground_no_level_below_text()))
				return
			if (turf_is_above_ground(get_turf(user)))
				to_chat(user, SPAN_NOTICE("You can't dig a tunnel here, there is no earth below."))
				return
			else
				var/digging_tunnel_time = dug_underground_dig_time(user, 200)
				user.visible_message("<span class='danger'>[user] starts digging a tunnel entrance!</span>", "<span class='danger'>You start digging a tunnel entrance.</span>")
				if (do_after(user, digging_tunnel_time, user.loc))
					if (!TB.is_diggable)
						return
					// Unformed rock below (dug_underground.dm) forms first;
					// solid stone stops the shaft.
					var/turf/BL = dug_underground_form(get_turf(locate(user.x, user.y, below_z)))
					if (BL?.quarry_hardness())
						to_chat(user, SPAN_WARNING("A hard quarry band blocks the shaft. Try a nearby tile."))
						return
					if (istype(BL, /turf/wall) || istype(BL, /turf/floor/dirt/underground/hot))
						to_chat(user, SPAN_WARNING(istype(BL, /turf/wall) ? "You hit solid stone. You cannot dig down here." : "The rock below is searing hot. You cannot dig down here."))
						return
					new/obj/structure/multiz/ladder/ww2/tunneltop/pit(user.loc)
					if (istype(BL, /turf/floor/dirt/underground) || dug_underground_unformed(BL))
						BL.ChangeTurf(/turf/floor/dirt)
					dug_underground_form_around(locate(user.x, user.y, below_z))
					user.visible_message("<span class='danger'>[user] finishes digging the tunnel entrance.</span>", "<span class='danger'>You finish digging the tunnel entrance.</span>")
					excavation_shaft_spoil(user)
					if (ishuman(user))
						var/mob/living/human/H = user
						H.adaptStat("crafting", 1)
						H.adaptStat("strength", 1)
				return
		else if (locate(/obj/structure/multiz/) in user.loc) // any storey: a tunnel or ladder between levels takes the whole tile
			to_chat(user, SPAN_WARNING("There already is something here."))
			return
		else if (!TB.is_diggable)
			to_chat(user, SPAN_WARNING("You cannot dig a hole here!"))
			return
	else if (input == "Irrigation Channel")
		if (TB.irrigation)
			to_chat(user, SPAN_NOTICE("There is already an irrigation channel here."))
			return
		var/mob/living/human/HU = user
		if (map && !research_node_known(HU, "irrigation"))
			to_chat(user, SPAN_WARNING("Your people haven't researched Irrigation yet."))
			return
		user.visible_message("<span class='notice'>[user] starts to dig an irrigation channel.</span>", "<span class='notice'>You start to dig an irrigation channel.</span>", "<span class='notice'>You hear the ground being dug nearby.</span>")
		if (do_after(user, work_delay(user, 25, WORK_DIG, src), src))
			if (TB.irrigation)
				to_chat(user, SPAN_NOTICE("There is already an irrigation channel here."))
				return
			user.visible_message("<span class='notice'>[user] makes an irrigation channel.</span>", "<span class='notice'>You make an irrigation channel.</span>", "<span class='notice'>You finish and the sounds cease.</span>")
			TB.irrigate("empty")
			return
		return
	else if  (input == "Grave")
		if (istype(TB, /turf/floor/broken_floor) || istype(TB, /turf/wall) || istype(TB, /turf/floor/wood) || istype(TB, /turf/floor/wood_broken) || istype(TB, /turf/floor/ship) || istype(TB, /turf/floor/carpet) || istype(TB, /turf/floor/plating/cobblestone) || istype(TB, /turf/floor/plating/concrete) || istype(TB, /turf/floor/plating/stone_old))
			return
		else
			if (locate(/obj/structure/multiz) in user.loc) // any storey: a tunnel or ladder between levels takes the whole tile
				to_chat(user, "<span class='notice'>There is a tunnel entrance here!</span>")
				return
			user.visible_message("[user] starts digging up a grave...", "<span class='notice'>You start digging up a grave...</span>", "<span class='notice'>You hear the ground being dug nearby.</span>")
			playsound(src,'sound/effects/shovelling.ogg',100,1)
			if (do_after(user, work_delay(user, 100, WORK_DIG, src), src))
				to_chat(user, SPAN_NOTICE("You finish digging the grave."))
				new/obj/structure/religious/grave(user.loc)
				return
			else
				return
	else if (input == "Well")
		shovel_dig_well(user, TB)
		return
	else if (input == "Drain Ditch" || input == "Cesspit")
		shovel_dig_sewer(user, TB, input == "Cesspit")
		return
	else if  (input == "Pit Latrine")
		if (istype(TB, /turf/wall) || istype(TB, /turf/floor/wood) || istype(TB, /turf/floor/wood_broken) || istype(TB, /turf/floor/ship) || istype(TB, /turf/floor/carpet) || istype(TB, /turf/floor/broken_floor) || istype(TB, /turf/floor/plating/cobblestone) || istype(TB, /turf/floor/plating/concrete) || istype(TB, /turf/floor/plating/stone_old))
			return
		else
			if (locate(/obj/structure/multiz) in user.loc) // any storey: a tunnel or ladder between levels takes the whole tile
				to_chat(user, SPAN_NOTICE("There is a tunnel entrance here!"))
				return
			user.visible_message("[user] starts digging up a pit latrine...", "<span class='notice'>You start digging up a pit latrine...</span>", "<span class='notice'>You hear the sound of dirt being excavated nearby.</span>")
			playsound(src,'sound/effects/shovelling.ogg',100,1)
			if (do_after(user, work_delay(user, 150, WORK_DIG, src), src))
				to_chat(user, SPAN_NOTICE("You finish digging the pit latrine."))
				new/obj/structure/toilet/pit_latrine(user.loc)
				return
			else
				return


/obj/structure/grapplehook
	name = "grappling hook"
	icon = 'icons/obj/objects.dmi'
	desc = "A grappling hook attached to a long hemp rope."
	icon_state = "grapplehook"
	opacity = FALSE
	density = FALSE
	var/deployed = FALSE
	var/owner = null

/obj/structure/grapplehook/auto
	dir = SOUTH
	anchored = TRUE
	New()
		..()
		spawn(rand(200,350))
		if (!deployed)
			deployed = TRUE
			deploy()
			update_icon()
			return
/obj/structure/grapplehook/attack_hand(mob/living/human/user)
	if (!map.faction1_can_cross_blocks() && !map.faction2_can_cross_blocks())
		to_chat(user, SPAN_DANGER("You can't use this yet."))
		return
	if (!deployed)
		var/turf/nT = get_step(loc,user.dir)
		var/turf/nTT = get_step(nT,user.dir)
		if (!istype(nTT, /turf/floor/beach/water) && !istype(nTT, /turf/floor/broken_floor))
			to_chat(user, SPAN_WARNING("You cannot deploy in this direction!"))
			return
		to_chat(user, SPAN_NOTICE("You start deploying the [src]..."))
		if (do_after(user, 80, target = src))
			dir = user.dir
			if (dir == SOUTHWEST || dir == SOUTHEAST)
				dir = SOUTH
			if (dir == NORTHWEST || dir == NORTHEAST)
				dir = NORTH
			deployed = TRUE
			deploy()
			update_icon()
			to_chat(user, SPAN_NOTICE("You deployed the [src]."))
			return
	else
		to_chat(user, SPAN_NOTICE("You start packing the [src]..."))
		if (do_after(user, 80, target = src))
			dir = user.dir
			deployed = FALSE
			undeploy()
			update_icon()
			to_chat(user, SPAN_NOTICE("You packed the [src]."))
			return

/obj/structure/grapplehook/update_icon()
	if (deployed)
		icon_state = "grapplehook_bridge_deployed"
	else
		icon_state = "grapplehook"

/obj/structure/grapplehook/attackby(obj/item/I, mob/living/human/H)
	if (deployed && is_tool(I, TOOL_WRENCH))
		return
	..()

/// Deploys the grapple hook line along its facing direction until it reaches an end point.
/obj/structure/grapplehook/proc/deploy()
	anchored = TRUE
	var/turf/last_turf = loc
	for(var/i = 1, i <= 21, i++)
		var/turf/nT = get_step(last_turf,dir)
		last_turf = nT
		if (i>=2)
			for (var/obj/structure/barricade/ship/Ship in storey_contents(nT, src))
				var/obj/covers/repairedfloor/rope/end/endpart = new/obj/covers/repairedfloor/rope/end(nT)
				endpart.develop(src)
				return
			for (var/obj/structure/window/barrier/Ship in storey_contents(nT, src))
				var/obj/covers/repairedfloor/rope/end/endpart = new/obj/covers/repairedfloor/rope/end(nT)
				endpart.develop(src)
				return
			if (istype(nT, /turf/floor/beach/sand) || istype(nT, /turf/floor/dirt) || istype(nT, /turf/floor/grass))
				var/obj/covers/repairedfloor/rope/end/endpart = new/obj/covers/repairedfloor/rope/end(nT)
				endpart.develop(src)
				return
			if(map.ID == MAP_BATTLE_SHIPS && istype(nT, /turf/floor/broken_floor))
				var/obj/covers/repairedfloor/rope/end/endpart = new/obj/covers/repairedfloor/rope/end(nT)
				endpart.develop(src)
				return
		var/obj/covers/repairedfloor/rope/part = new/obj/covers/repairedfloor/rope(nT)
		part.develop(src)
	visible_message("<span class='warning'>The [src] failed to attach to anything!</span>")
	src.undeploy()
	deployed = FALSE
	update_icon()
	return
/// Removes the rope line of this grapple hook and resets it.
/obj/structure/grapplehook/proc/undeploy()
	for(var/obj/covers/repairedfloor/rope/R in world)
		if (R.origin == src)
			R.Destroy()
	deployed = FALSE
	update_icon()
	return
