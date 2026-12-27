/obj/item/weapon/material
	var/chopping_speed = 5
/obj/item/weapon/material/harpoon
	name = "harpoon"
	sharp = TRUE
	edge = TRUE
	desc = "Good for whale hunting."
	slot_flags = SLOT_SHOULDER | SLOT_BELT
	icon_state = "harpoon"
	item_state = "harpoon"
	throw_speed = 3
	throw_range = 7
	allow_spin = FALSE
	default_material = "wood"
	force_divisor = 0.4 // 24 with hardness 60 (steel)
	thrown_force_divisor = 1.1 // 22 with weight 20 (steel)
	attack_verb = list("jabbed","impaled","ripped")
	value = 8
	block_chance = 12
	cooldownw = 7

/obj/item/weapon/material/harpoon/iron
	name = "iron harpoon"
	default_material = "iron"

/obj/item/weapon/material/handle
	name = "handle"
	sharp = FALSE
	edge = FALSE
	desc = "A basic stick with a slot on top to attach something. Can be made into a variety of weapons and tools."
	slot_flags = SLOT_SHOULDER | SLOT_BELT
	// Art: tests/sprites/create_tool_handle.py. Greys, tinted by the material.
	icon = 'icons/obj/tool_handle.dmi'
	icon_state = "handle"
	item_state = "handle"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_tool_handle.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_tool_handle.dmi',
		)
	// Worn: "handle" through the belt, "handle_shoulder" slung on the back.
	icon_override = 'icons/mob/tool_handle_worn.dmi'
	item_state_slots = list(slot_shoulder_str = "handle_shoulder")
	default_material = "wood"
	throw_speed = 7
	throw_range = 7
	force_divisor = 0.2 // 12 with hardness 60 (steel)
	thrown_force_divisor = 0.4 // 8 with weight 20 (steel)
	attack_verb = list("jabbed","hit","bashed")
	value = 3
	block_chance = 10
	cooldownw = 7

/obj/item/weapon/material/handle/crude
	name = "crude wooden handle"
	desc = "A roughly trimmed stick shaped to take a lashed stone or early metal head."
	default_material = "wood"
	value = 1

/obj/item/weapon/material/handle/crude/set_material(var/new_material)
	..()
	if (material)
		name = material.name == "wood" ? "crude wooden handle" : "crude [material.display_name] handle"

/obj/item/stack/material/hardwood
	name = "hardwood"
	singular_name = "hardwood plank"
	default_type = "hardwood"
	icon_state = "sheet-wood"
	desc = "Seasoned hardwood planks suitable for staves and fine tool handles."

/obj/item/weapon/material/trowel
	name = "planting trowel"
	sharp = FALSE
	edge = FALSE
	desc = "A short spade used for gardening activities like emptying or filling plant-pots."
	icon_state = "trowel"
	item_state = "trowel"
	default_material = "iron"
	throw_speed = 4
	throw_range = 4
	force_divisor = 0.2 // 12 with hardness 60 (steel)
	thrown_force_divisor = 0.2 // 8 with weight 20 (steel)
	attack_verb = list("jabbed","hit","bashed")
	cooldownw = 7


/obj/item/weapon/material/bust
	name = "bust"
	sharp = FALSE
	edge = FALSE
	desc = "A stone bust of a person"
	icon_state = "bust"
	item_state = "bust"
	default_material = "stone"
	throw_speed = 3
	throw_range = 3
	allow_spin = FALSE
	force_divisor = 0.35
	thrown_force_divisor = 0.35
	attack_verb = list("bludgeoned","hit","bashed")
	value = 15
	block_chance = 10
	cooldownw = 7

/obj/item/weapon/material/hippocratic
	name = "bust of hippocrates"
	sharp = FALSE
	edge = FALSE
	desc = "A stone bust of hippocrates"
	icon_state = "hippocratic"
	item_state = "hippocratic"
	default_material = "stone"
	throw_speed = 3
	throw_range = 3
	allow_spin = FALSE
	force_divisor = 0.35
	thrown_force_divisor = 0.35
	attack_verb = list("bludgeoned","hit","bashed")
	value = 15
	block_chance = 10
	cooldownw = 7

/obj/item/weapon/material/marx
	name = "bronze bust of karl marx"
	sharp = FALSE
	edge = FALSE
	desc = "A bronze bust of karl marx"
	icon_state = "marx"
	item_state = "marx"
	default_material = "bronze"
	throw_speed = 3
	throw_range = 3
	allow_spin = FALSE
	force_divisor = 0.35
	thrown_force_divisor = 0.35
	attack_verb = list("bludgeoned","hit","bashed")
	value = 50
	block_chance = 10
	cooldownw = 7


/obj/item/weapon/material/pitchfork
	name = "pitchfork"
	sharp = TRUE
	edge = FALSE
	desc = "It's used for removing weeds or scratching your back."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "rake"
	item_state = "rake"
	default_material = "iron"
	force_divisor = 0.35 // 5 with weight 20 (steel)
	thrown_force_divisor = 0.35 // as above
	w_class = ITEM_SIZE_NORMAL
	attack_verb = list("slashed", "clawed", "forked")
	cooldownw = 9

/turf/floor/grass/attackby(obj/item/C as obj, mob/user as mob)
	if (istype(C, /obj/item/weapon/material/pitchfork))
		user.visible_message(SPAN_NOTICE("[user] starts to remove the grass layer."), SPAN_NOTICE("[user] starts to remove the grass layer."), "You hear something being uprooted.")
		if (!do_after(user, clamp(round(600 / max(1, C.force)), 15, 60)))
			return
		user.visible_message(SPAN_NOTICE("[user] removes the grass layer."), SPAN_NOTICE("[user] removes the grass layer."), "You hear something being removed.")
		var/area/AREA = get_area(src)
		if(map.ID == MAP_NOMADS_DESERT)
			ChangeTurf(/turf/floor/dirt/dust)
		else if (AREA.climate == "jungle" || AREA.climate == "savanna")
			ChangeTurf(/turf/floor/dirt/jungledirt)
		else
			ChangeTurf(/turf/floor/dirt)
	..()
/obj/structure/wild/attackby(obj/item/C as obj, mob/user as mob)
	if (istype(src, /obj/structure/wild/junglebush) || istype(src, /obj/structure/wild/smallbush/) || istype(src, /obj/structure/wild/burnedbush/) || istype(src, /obj/structure/wild/tallgrass2) || istype(src, /obj/structure/wild/tallgrass) || istype(src, /obj/structure/wild/flowers) || istype(src, /obj/structure/wild/bush/big) || istype(src, /obj/structure/wild/bush))
		if (istype(C, /obj/item/weapon/material/pitchfork))
			user.visible_message(SPAN_NOTICE("[user] starts to uproot the [src]."), SPAN_NOTICE("[user] starts to uproot the [src]."), "You hear something being uprooted.")
			if (!do_after(user, clamp(round(600 / max(1, C.force)), 15, 60)))
				return
			user.visible_message(SPAN_NOTICE("[user] uproots the [src]."), SPAN_NOTICE("[user] uproots the [src]."), "You hear something being uprooted.")
			qdel(src)
	..()
/obj/item/weapon/material/spear
	name = "spear"
	sharp = TRUE
	edge = TRUE
	desc = "A crude, yet effective weapon."
	slot_flags = SLOT_SHOULDER | SLOT_BELT
	icon_state = "spear"
	item_state = "spear"
	default_material = "wood"
	throw_speed = 6
	throw_range = 11
	allow_spin = FALSE
	force_divisor = 0.7 // 42 with hardness 60 (steel)
	thrown_force_divisor = 2 // 40 with weight 20 (steel)
	attack_verb = list("jabbed","impaled","ripped")
	value = 6
	block_chance = 15
	cooldownw = 9

/obj/item/weapon/material/spear/iron
	name = "iron spear"
	default_material = "iron"
/obj/item/weapon/material/spear/attack(atom/A, mob/living/user, def_zone)
	if (user.holds_back_weapon(A, src))
		return FALSE
	..()
	if (isliving(A) && prob(33))
		var/mob/living/TARGETMOB = A
		visible_message("<span class = 'danger'>[TARGETMOB] is pushed back!")
		for (var/obj/structure/noose/N in storey_contents(get_turf(TARGETMOB), src))
			if (N.hanging == TARGETMOB)
				return

		for (var/obj/structure/bed/B in storey_contents(get_turf(TARGETMOB), src))
			if (B.buckled_mob == TARGETMOB)
				return
		var/turf/behind = get_turf(get_step(TARGETMOB, user.dir))
		if (behind)
			if (behind.density || storey_locate(/obj/structure, behind, src))
				var/turf/slammed_into = behind
				if (!slammed_into.density)
					for (var/obj/structure/S in storey_contents(slammed_into, src))
						if (S.density)
							slammed_into = S
							break
				if (slammed_into.density)
					visible_message("<span class = 'danger'>[TARGETMOB] is pushed back into \the [slammed_into]!</span>")
					TARGETMOB.adjustBruteLoss(rand(3,6))
					for (var/obj/structure/window/W in storey_contents(get_turf(slammed_into), src))
						W.shatter()
			else
				if (!map || !map.check_caribbean_block(TARGETMOB, behind))
					TARGETMOB.knockback_to(behind)
		for (var/obj/structure/ST in storey_contents(get_step(loc, user.dir), src))
			if (ST.density == TRUE)
				return
		for (var/obj/covers/CV in get_step(loc, user.dir))
			if (CV.density == TRUE)
				return
		for (var/turf/wall/TS in storey_contents(get_step(loc, user.dir), src))
			if (TS.density == TRUE)
				return
		for (var/obj/structure/noose/N in storey_contents(get_turf(TARGETMOB), src))
			if (N.hanging == TARGETMOB)
				return
		for (var/obj/structure/bed/B in storey_contents(get_turf(TARGETMOB), src))
			if (B.buckled_mob == TARGETMOB)
				return

/obj/item/weapon/material/spear/assagai
	name = "assagai spear"
	desc = "A long hafted wood spear with a finely sharpened iron point; rewnown for being the weapon of choice of zulu warriors."
	icon_state = "assagai"
	item_state = "assagai"
	force_divisor = 0.8 // 32 with hardness 40 (wood)
	thrown_force_divisor = 1.6 // 29 with weight 18 (wood)

//New batons
/obj/item/weapon/material/classic_baton
	name = "baton"
	desc = "A wooden truncheon for beating criminal scum."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "baton"
	item_state = "classic_baton"
	block_chance = 27
	force_divisor = 1
	thrown_force_divisor = 3
	force = 1
	slot_flags = SLOT_BELT | SLOT_BACK
	value = 0
	cooldownw = 8
	flammable = TRUE
	attack_verb = list("thwacked", "hit", "clonked", "batted", "slammed", "smacked", "poked", "slapped")
	hitsound = 'sound/weapons/pierce.ogg'
	drawsound = 'sound/weapons/hiddenblade_deploy.ogg'
	sharp = FALSE
	edge = FALSE
	default_material = "softwood"



/obj/item/weapon/material/classic_baton/guard
	desc = "A Heavy wooden truncheon for beating criminal scum this one is made of harder wood material."
	default_material = "hardwood"
	force_divisor = 1
	block_chance = 27
	cooldownw = 8

/obj/item/weapon/material/classic_baton/nightstick
	name = "Nightstick"
	desc = "A police officers nightstick used to keep the streets clean."
	default_material = "hardwood"
	icon_state = "nightbaton"
	item_state = "nightbaton"
	force_divisor = 1
	block_chance = 27
	cooldownw = 8

/obj/item/weapon/material/classic_baton/guard/metal
	desc = "A Heavy metal truncheon for beating criminal scum this one is made of iron and likely to injure someone quckily aim anywhere but the head!."
	default_material = "iron"
	force_divisor = 1
	block_chance = 27
	cooldownw = 10

/obj/item/weapon/material/classic_baton/blackjack
	name = "Blackjack"
	desc = "A Heavy leather wrapped truncheon with a hefty lead weight in the tip for making scum comply."
	icon_state = "blackjack"
	item_state = "blackjack"
	default_material = "leather"
	force_divisor = 3
	block_chance = 19
	cooldownw = 10
	applies_material_colour = FALSE


/obj/item/weapon/material/quarterstaff
	name = "quarterstaff"
	sharp = FALSE
	edge = FALSE
	desc = "A simple wood staff, doesn't do too much damage but its fast at blocking and hitting"
	slot_flags = SLOT_SHOULDER | SLOT_BELT
	icon_state = "quarterstaff"
	item_state = "quarterstaff"
	default_material = "wood"
	throw_speed = 6
	throw_range = 10
	allow_spin = TRUE
	force_divisor = 0.5 // 30 with hardness 60 (steel)
	thrown_force_divisor = 0.7 // 16 with weight 20 (steel)
	attack_verb = list("bashed","poked","beaten")
	value = 6
	block_chance = 20
	cooldownw = 6

/obj/item/weapon/material/fancycane
	name = "black cane"
	sharp = FALSE
	edge = FALSE
	desc = "A fancy cane used to walk with. This one looks quite expensive."
	slot_flags = SLOT_SHOULDER | SLOT_BELT
	icon_state = "fancycane"
	item_state = "woodcane1"
	throw_speed = 6
	throw_range = 10
	allow_spin = TRUE
	force_divisor = 0.5 // 30 with hardness 60 (steel)
	thrown_force_divisor = 0.7 // 16 with weight 20 (steel)
	attack_verb = list("bashed","poked","beaten")
	value = 6
	block_chance = 27
	cooldownw = 6
	applies_material_colour = FALSE

/obj/item/weapon/material/naginata
	name = "naginata"
	sharp = TRUE
	edge = TRUE
	desc = "A wood staff with a blade on the end, good for impaling those who insult your lord."
	slot_flags = SLOT_SHOULDER
	icon_state = "naginata"
	item_state = "naginata"
	default_material = "iron"
	throw_speed = 7
	throw_range = 11
	allow_spin = FALSE
	force_divisor = 0.85 // 30 with hardness 60 (steel)
	thrown_force_divisor = 0.95 // 16 with weight 20 (steel)
	attack_verb = list("bashed","impaled","beaten")
	value = 30
	block_chance = 36
	cooldownw = 6
	color = null

/obj/item/weapon/material/naginata/steel
	default_material = "steel"
	value = 35
	block_chance = 40
	cooldownw = 6

// A recovered flint head still uses the existing branch-and-binding recipe.
/obj/item/weapon/flint/var/recovered_hatchet_head_max
/obj/item/weapon/flint/var/recovered_hatchet_head_hp

/obj/item/weapon/material/hatchet
	tool_flags = TOOL_HATCHET
	name = "hatchet"
	desc = "A very sharp axe blade upon a short wood handle. It has a long history of chopping things. This one is intended for chopping wood."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "hatchet"
	force_divisor = 0.5 // 30 with hardness 60 (steel)
	thrown_force_divisor = 0.75 // 15 with weight 20 (steel)
	w_class = ITEM_SIZE_SMALL
	sharp = TRUE
	edge = TRUE
	default_material = "iron"
	material = "iron"
	attack_verb = list("chopped", "torn", "cut")
	applies_material_colour = TRUE
	value = 15
	slot_flags = SLOT_BELT
	block_chance = 15
	cooldownw = 5
	chopping_speed = 1.7
	health = 20
	maxhealth = 20

	// Combat axes and unhafted or differently mounted stone tools opt out.
	var/component_wear = TRUE
	// Null maxima mark old saves; initialize from their combined wear lazily.
	var/hatchet_head_max
	var/hatchet_head_hp
	var/hatchet_handle_max
	var/hatchet_handle_hp

/// Sets up the hatchet's separate head and handle wear values once.
/obj/item/weapon/material/hatchet/proc/init_hatchet_wear()
	if (hatchet_head_max)
		return
	var/condition = max(0, min(1, health / max(1, maxhealth)))
	hatchet_head_max = max(1, min(maxhealth, round(material.integrity / 10)))
	hatchet_handle_max = max(1, maxhealth)
	// An old aggregate value cannot tell which part was worn. Do not give
	// the player back durability that is no longer present in the save.
	hatchet_head_hp = hatchet_head_max * condition
	hatchet_handle_hp = hatchet_handle_max * condition

/// Updates the hatchet's condition and health from its head and handle wear.
/obj/item/weapon/material/hatchet/proc/sync_hatchet_wear()
	tool_head_condition = hatchet_head_hp / hatchet_head_max
	tool_handle_condition = hatchet_handle_hp / hatchet_handle_max
	maxhealth = hatchet_handle_max
	health = maxhealth * min(tool_head_condition, tool_handle_condition, hatchet_lashing()) // tool_part_wear.dm

/obj/item/weapon/material/hatchet/fit_recovered_head(obj/item/weapon/material/part/head_part)
	if (!component_wear)
		return
	hatchet_head_max = head_part.maxhealth
	hatchet_head_hp = head_part.health
	hatchet_handle_max = maxhealth
	hatchet_handle_hp = maxhealth * tool_handle_condition
	hatchet_stock_grade = head_part.hatchet_stock_grade
	forged_grade = hatchet_stock_grade
	sync_hatchet_wear()

/// Returns TRUE when the hatchet head is brittle, as for flint.
/obj/item/weapon/material/hatchet/proc/hatchet_brittle_head()
	// Flint tools are brittle without changing the material globally.
	return material.is_brittle() || material.name == "flint"

/obj/item/weapon/material/hatchet/apply_wear(amount, cause = WEAR_WORK, consumed = FALSE)
	if (!component_wear || !material)
		return ..()
	if (QDELETED(src) || !loc)
		return TRUE
	init_hatchet_wear()
	if (cause == WEAR_BLOW)
		amount = plating_wear(amount)
	amount = finish_wear(amount)
	amount = crafted_wear(amount) // crafting_quality.dm
	hatchet_head_hp = max(0, hatchet_head_hp - amount)
	hatchet_handle_hp = max(0, hatchet_handle_hp - amount)
	wear_hatchet_lashing(amount) // tool_part_wear.dm: a lashed head wears its lashing too
	sync_hatchet_wear()
	if (hatchet_head_hp <= 0 || hatchet_handle_hp <= 0 || hatchet_lashing() <= 0)
		break_hatchet(consumed)
		return TRUE
	return FALSE

/obj/item/weapon/material/hatchet/check_health(consumed)
	if (!component_wear || !material)
		return ..()
	if (health > 0 && maxhealth > 0)
		return FALSE
	if (QDELETED(src) || !loc)
		return TRUE
	// Direct damage (including the brittle combat path) is head failure.
	init_hatchet_wear()
	hatchet_head_hp = 0
	break_hatchet(consumed)
	return TRUE

/// Breaks the hatchet, leaving debris behind unless consumed is set.
/obj/item/weapon/material/hatchet/proc/break_hatchet(consumed)
	var/turf/T = get_turf(src)
	if (!consumed && drops_debris && T)
		var/lashing_gone = hatchet_head_hp > 0 && hatchet_handle_hp > 0 && hatchet_lashing() <= 0
		if (lashing_gone)
			// The lashing gave way: the handle comes back too (tool_part_wear.dm).
			var/obj/item/weapon/material/handle/HANDLE = new(T, tool_handle_material || "wood")
			if (!QDELETED(HANDLE))
				HANDLE.crafting_quality = max(0.5, min(2, tool_handle_quality || 1))
				HANDLE.health = max(1, HANDLE.maxhealth * hatchet_handle_hp / hatchet_handle_max)
		if (hatchet_head_hp > 0 || !hatchet_brittle_head())
			if (lashing_gone)
				T.visible_message(SPAN_WARNING("The lashing of \the [src] gives way and the head falls off its handle. Lash them together again with sinew, rope or crude twine."))
			else
				T.visible_message(SPAN_WARNING(hatchet_head_hp > 0 ? "The [src] loses its handle, leaving the head intact." : "The [src]'s head needs sharpening before it can be used again."))
			if (istype(src, /obj/item/weapon/material/hatchet/tribal/flint))
				var/obj/item/weapon/flint/sharpened/F = new(T)
				F.recovered_hatchet_head_max = hatchet_head_max
				F.recovered_hatchet_head_hp = hatchet_head_hp
			else
				var/obj/item/weapon/material/part/axehead/hatchet/P = new(T, material.name)
				P.maxhealth = hatchet_head_max
				P.health = hatchet_head_hp
				P.crafting_quality = tool_head_quality || crafting_quality
				P.hatchet_stock_grade = hatchet_stock_grade
				P.forged_grade = hatchet_stock_grade
				P.update_force()
		else
			T.visible_message(SPAN_WARNING("The [src]'s head splinters!"))
			material.place_shard(T)
	if (isliving(loc))
		var/mob/living/M = loc
		M.drop_from_inventory(src)
	qdel(src)

// Taken apart at the tool assembly workbench: the head keeps its own wear and
// stock grade, as when the handle breaks (break_hatchet).
/obj/item/weapon/material/hatchet/recover_tool_head(atom/T, part_type)
	if (!component_wear || !material)
		return ..()
	init_hatchet_wear()
	if (hatchet_head_hp <= 0)
		return null
	var/obj/item/weapon/material/part/P = new part_type(T, material.name)
	if (QDELETED(P))
		return null
	P.maxhealth = hatchet_head_max
	P.health = hatchet_head_hp
	P.crafting_quality = max(0.5, min(2, tool_head_quality || crafting_quality))
	P.maker_quality = maker_quality
	P.masterwork = masterwork
	P.hatchet_stock_grade = hatchet_stock_grade
	P.forged_grade = hatchet_stock_grade
	P.update_force()
	return P

/obj/item/weapon/material/hatchet/wear_fraction()
	if (!component_wear || !material)
		return ..()
	init_hatchet_wear()
	return min(hatchet_head_hp / hatchet_head_max, hatchet_handle_hp / hatchet_handle_max, hatchet_lashing())

/obj/item/weapon/material/hatchet/repair_wear(amount, strain = 0)
	if (!component_wear || !material)
		return ..()
	init_hatchet_wear()
	if (too_worn_to_repair(strain) || hatchet_head_hp >= hatchet_head_max)
		return FALSE
	hatchet_head_max -= min(strain, hatchet_head_max * 0.1)
	hatchet_head_hp = min(hatchet_head_hp + amount, hatchet_head_max)
	sync_hatchet_wear()
	return TRUE

/obj/item/weapon/material/hatchet/too_worn_to_repair(strain = 0)
	if (!component_wear || !material)
		return ..()
	init_hatchet_wear()
	return hatchet_head_max - min(strain, hatchet_head_max * 0.1) < 1

/obj/item/weapon/material/hatchet/examine(mob/user)
	..()
	if (component_wear && material)
		init_hatchet_wear()
		var/lashing = tool_head_lashed() ? " <b>Lashing:</b> [round(100 * hatchet_lashing())]%." : ""
		to_chat(user, "<b>Head condition:</b> [round(100 * hatchet_head_hp / hatchet_head_max)]%. <b>Handle condition:</b> [round(100 * hatchet_handle_hp / hatchet_handle_max)]%.[lashing]")

/obj/item/weapon/material/hatchet/steel
	chopping_speed = 1.4
	health = 40
	maxhealth = 40
	material = "steel"
	default_material = "steel"
	applies_material_colour = FALSE

/obj/item/weapon/material/hatchet/bronze
	chopping_speed = 1.9
	health = 12
	maxhealth = 12
	material = "bronze"
	default_material = "bronze"

/obj/item/weapon/material/machete
	name = "machete"
	desc = "A small sized machete used by wood cutters."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "machete"
	force_divisor = 0.7 // 30 with hardness 60 (steel)
	thrown_force_divisor = 0.75 // 15 with weight 20 (steel)
	w_class = ITEM_SIZE_SMALL
	sharp = TRUE
	edge = TRUE
	material = "iron"
	attack_verb = list("chopped", "torn", "cut")
	applies_material_colour = FALSE
	value = 15
	slot_flags = SLOT_BELT | SLOT_BACK
	block_chance = 15
	cooldownw = 5
	chopping_speed = 1.6
	health = 15
	maxhealth = 15

/obj/item/weapon/material/machete1
	name = "machete"
	desc = "A small sized machete used by wood cutters."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "machete1"
	force_divisor = 0.7 // 30 with hardness 60 (steel)
	thrown_force_divisor = 0.75 // 15 with weight 20 (steel)
	w_class = ITEM_SIZE_SMALL
	sharp = TRUE
	edge = TRUE
	material = "iron"
	attack_verb = list("chopped", "torn", "cut")
	applies_material_colour = FALSE
	value = 15
	slot_flags = SLOT_BELT | SLOT_BACK
	block_chance = 15
	cooldownw = 5
	chopping_speed = 1.6

/obj/item/weapon/material/hatchet/tribal
	name = "hatchet"
	desc = "A crude hatchet, made with wood and stone."
	icon = 'icons/misc/tribal.dmi'
	icon_state = "tribalaxe"
	material = "stone"
	default_material = "stone"
	item_state = "stonehatchet"
	force_divisor = 0.5 // 30 with hardness 60 (steel)
	thrown_force_divisor = 0.75 // 13 with weight 20 (steel)
	value = 12
	block_chance = 15
	cooldownw = 5
	chopping_speed = 3.3
	health = 10
	maxhealth = 10
	applies_material_colour = FALSE

/obj/item/weapon/material/hatchet/tribal/bone
	material = "bone"
	default_material = "stone"
	desc = "A crude hatchet, made with wood and bone."
	icon_state = "bonehatchet"
	item_state = "bonehatchet"
	chopping_speed = 4
	health = 7.5
	maxhealth = 7.5

/obj/item/weapon/material/hatchet/tribal/flint
	material = "flint"
	desc = "A very crude hatchet, made with wood and flint."
	icon = 'icons/obj/old_weapons.dmi'
	icon_state = "flint_axe"
	item_state = "flinthatchet"
	chopping_speed = 3.5

/obj/item/weapon/material/boarding_axe
	name = "boarding axe"
	desc = "A short axe, useful for breaking wood and boarding enemy ships."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "combat_axe"
	default_material = "steel"
	force_divisor = 0.6 // 12 with hardness 60 (steel)
	thrown_force_divisor = 0.75 // 15 with weight 20 (steel)
	w_class = ITEM_SIZE_SMALL
	sharp = TRUE
	edge = TRUE
	attack_verb = list("chopped", "torn", "cut")
	slot_flags = SLOT_BELT
	applies_material_colour = FALSE
	value = 20
	block_chance = 12
	cooldownw = 6
	chopping_speed = 2.7

/obj/item/weapon/material/minihoe // -- Numbers
	name = "mini hoe"
	desc = "It's used for removing weeds or scratching your back."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "hoe"
	item_state = "hoe"
	force_divisor = 0.25 // 5 with weight 20 (steel)
	thrown_force_divisor = 0.25 // as above
	w_class = ITEM_SIZE_SMALL
	attack_verb = list("slashed", "sliced", "cut", "clawed")
	cooldownw = 5

/obj/item/weapon/material/scythe
	icon_state = "scythe0"
	name = "scythe"
	desc = "A sharp and curved blade on a long fibremetal handle, this tool makes it easy to reap what you sow."
	force_divisor = 0.275 // 16 with hardness 60 (steel)
	thrown_force_divisor = 0.25 // 5 with weight 20 (steel)
	sharp = TRUE
	edge = TRUE
	throw_speed = TRUE
	throw_range = 3
	w_class = ITEM_SIZE_LARGE
	slot_flags = SLOT_SHOULDER
	attack_verb = list("chopped", "sliced", "cut", "reaped")
	cooldownw = 5

/obj/item/weapon/material/scythe/old
	icon_state = "scythe"
	name = "scythe"
	desc = "A sharp and curved blade on a long wooden handle, this tool makes it easy to reap what you sow."
	force_divisor = 0.275 // 16 with hardness 60 (steel)
	thrown_force_divisor = 0.25 // 5 with weight 20 (steel)
	sharp = TRUE
	edge = TRUE
	throw_speed = TRUE
	throw_range = 3
	w_class = ITEM_SIZE_LARGE
	slot_flags = SLOT_SHOULDER
	attack_verb = list("chopped", "sliced", "cut", "reaped")
	cooldownw = 5

/obj/item/weapon/material/pilum
	name = "pilum"
	sharp = TRUE
	edge = TRUE
	desc = "A 2-meter long javelin with an iron tip, used by the Roman Army."
	slot_flags = SLOT_SHOULDER | SLOT_BELT
	icon_state = "pilum"
	item_state = "pilum"
	default_material = "wood"
	throw_speed = 6
	throw_range = 14
	allow_spin = FALSE
	force_divisor = 0.7 // 28 with hardness 40 (wood)
	thrown_force_divisor = 2.5 // 45 with weight 18 (wood)
	attack_verb = list("jabbed","impaled","ripped")
	value = 10
	block_chance = 10
	cooldownw = 7

/*/obj/item/weapon/material/javelin
	name = "javelin"
	sharp = TRUE
	edge = TRUE
	desc = "A meter long short spear that can be used as a hand launched missile or for close combat." */

/obj/item/weapon/material/roman_standard
	name = "roman standard"
	sharp = TRUE
	edge = TRUE
	desc = "A standard of a roman legion, with the aquila on top."
	slot_flags = SLOT_SHOULDER
	icon_state = "roman_standard"
	item_state = "roman_standard"
	default_material = "wood"
	throw_speed = 3
	throw_range = 5
	allow_spin = FALSE
	force_divisor = 0.4 // 42 with hardness 60 (steel)
	thrown_force_divisor = 0.7 // 24 with weight 20 (steel)
	attack_verb = list("jabbed","impaled","ripped")
	value = 0
	block_chance = 15
	cooldownw = 10

/obj/item/weapon/material/roman_standard/New()
	..()
	name = "roman standard"

/obj/item/weapon/material/greek_standard
	name = "greek standard"
	sharp = TRUE
	edge = TRUE
	desc = "A standard of the hellenic armies. It is laquered in red carrying red feathers."
	slot_flags = SLOT_SHOULDER
	icon_state = "greek_standard"
	item_state = "greek_standard"
	default_material = "wood"
	throw_speed = 3
	throw_range = 5
	allow_spin = FALSE
	force_divisor = 0.4 // 42 with hardness 60 (steel)
	thrown_force_divisor = 0.7 // 24 with weight 20 (steel)
	attack_verb = list("jabbed","impaled","ripped")
	value = 0
	block_chance = 15
	cooldownw = 10

/obj/item/weapon/material/greek_standard/New()
	..()
	name = "greek standard"

/obj/item/weapon/material/egyptian_standard
	name = "egyptian standard"
	sharp = TRUE
	edge = TRUE
	desc = "A standard of the phaoroic armies with a mighty lion in gold attached upon it."
	slot_flags = SLOT_SHOULDER
	icon_state = "egyptian_standard"
	item_state = "egyptian_standard"
	default_material = "wood"
	throw_speed = 3
	throw_range = 5
	allow_spin = FALSE
	force_divisor = 0.4 // 42 with hardness 60 (steel)
	thrown_force_divisor = 0.7 // 24 with weight 20 (steel)
	attack_verb = list("jabbed","impaled","ripped")
	value = 0
	block_chance = 15
	cooldownw = 10

/obj/item/weapon/material/egyptian_standard/New()
	..()
	name = "egyptian standard"

/obj/item/weapon/material/spear/dory
	name = "dory"
	sharp = TRUE
	edge = TRUE
	desc = "A 2 meter long spear, used by soldiers of the Hellenic culture."
	slot_flags = SLOT_SHOULDER | SLOT_BELT
	icon_state = "dory"
	item_state = "dory"
	default_material = "wood"
	throw_speed = 4
	throw_range = 8
	allow_spin = FALSE
	force_divisor = 0.85 // 42 with hardness 60 (steel)
	thrown_force_divisor = 1.5 // 24 with weight 20 (steel)
	attack_verb = list("jabbed","impaled","ripped")
	value = 10
	block_chance = 15
	cooldownw = 10

/obj/item/weapon/material/spear/dory/bronze
	name = "bronze spear"
	default_material = "bronze"

/obj/item/weapon/material/spear/sarissa
	name = "sarissa"
	sharp = TRUE
	edge = TRUE
	desc = "A 5 meter long spear, used by phalanx soldiers."
	slot_flags = SLOT_SHOULDER
	icon_state = "sarissa"
	item_state = "sarissa"
	default_material = "wood"
	throw_speed = 1
	throw_range = 1
	nothrow = TRUE
	allow_spin = FALSE
	force_divisor = 0.85
	thrown_force_divisor = 0.1
	attack_verb = list("jabbed","impaled","ripped")
	value = 18
	var/image/standing
	var/ownerdir = NORTH
	var/deployed = FALSE
	block_chance = 5

/obj/item/weapon/material/spear/sarissa/attack_self(mob/user)
	if (do_after(user, 15, src, can_move = TRUE))
		if (deployed)
			deployed = FALSE
			to_chat(user, "<span class='notice'>You lift your [name] up, falling out of formation.</span>")
			return
		else
			deployed = TRUE
			to_chat(user, "<span class='notice'>You turn your [name] down, forming a spear wall!</span>")
			update_icon()
			check_dmg()
			return

/// Repeatedly checks whether the deployed sarissa is still held and damages it as needed.
/obj/item/weapon/material/spear/sarissa/proc/check_dmg()
	if (deployed)
		spawn(3)
			check_dmg()
		if (ismob(loc))
			var/mob/living/H = loc
			if (H.stat == DEAD || H.stat == UNCONSCIOUS)
				deployed = FALSE
				return
			if (!H.item_is_in_hands(src))
				deployed = FALSE
				update_icon()
				return
		for (var/mob/living/TARGETMOB in storey_contents(get_step(loc, ownerdir), src))
			for (var/obj/structure/noose/N in storey_contents(get_turf(TARGETMOB), src))
				if (N.hanging == TARGETMOB)
					return

			for (var/obj/structure/bed/B in storey_contents(get_turf(TARGETMOB), src))
				if (B.buckled_mob == TARGETMOB)
					return
			if (prob(60))
				var/turf/behind = get_turf(get_step(TARGETMOB, ownerdir))
				if (behind)
					if (behind.density || storey_locate(/obj/structure, behind, src))
						var/turf/slammed_into = behind
						if (!slammed_into.density)
							for (var/obj/structure/S in storey_contents(slammed_into, src))
								if (S.density)
									slammed_into = S
									break
						if (slammed_into.density)
							visible_message("<span class = 'danger'>[TARGETMOB] is pushed back into \the [slammed_into]!</span>")
							TARGETMOB.adjustBruteLoss(rand(3,6))
							for (var/obj/structure/window/W in storey_contents(get_turf(slammed_into), src))
								W.shatter()
					else
						if (!map || !map.check_caribbean_block(TARGETMOB, behind))
							TARGETMOB.knockback_to(behind)

		for (var/mob/living/TARGETMOB in storey_contents(get_step(get_step(loc, ownerdir),ownerdir), src))
			for (var/obj/structure/ST in storey_contents(get_step(loc, ownerdir), src))
				if (ST.density == TRUE)
					return
			for (var/obj/covers/CV in get_step(loc, ownerdir))
				if (CV.density == TRUE)
					return
			for (var/turf/wall/TS in storey_contents(get_step(loc, ownerdir), src))
				if (TS.density == TRUE)
					return
			for (var/obj/structure/noose/N in storey_contents(get_turf(TARGETMOB), src))
				if (N.hanging == TARGETMOB)
					return
			for (var/obj/structure/bed/B in storey_contents(get_turf(TARGETMOB), src))
				if (B.buckled_mob == TARGETMOB)
					return
			if (prob(80))
				var/turf/behind = get_turf(get_step(TARGETMOB, ownerdir))
				if (behind)
					if (behind.density || storey_locate(/obj/structure, behind, src))
						var/turf/slammed_into = behind
						if (!slammed_into.density)
							for (var/obj/structure/S in storey_contents(slammed_into, src))
								if (S.density)
									slammed_into = S
									break
						if (slammed_into.density)
							visible_message("<span class = 'danger'>[TARGETMOB] is pushed back into \the [slammed_into]!</span>")
							TARGETMOB.adjustBruteLoss(rand(3,6))
							for (var/obj/structure/window/W in storey_contents(get_turf(slammed_into), src))
								W.shatter()
					else
						if (!map || !map.check_caribbean_block(TARGETMOB, behind))
							TARGETMOB.knockback_to(behind)
							TARGETMOB.adjustBruteLoss(rand(2,4))

/obj/item/weapon/material/spear/sarissa/update_icon()
// yes, i know this is horrible shitcode. Pls no bully
	if (!istype(loc, /mob/living/human))
		deployed = FALSE
		item_state = initial(item_state)
	else
		var/mob/living/human/US = loc
		if (deployed)
			item_state = ""
			var/img_state
			US.overlays -= standing
			if (US.dir == NORTH)
				img_state = 'icons/obj/weapons_2t_v.dmi'
				standing = image(icon = img_state, icon_state = "sarissa")
				standing.pixel_x = 0
				standing.pixel_y = 0
				ownerdir = NORTH
			else if (US.dir == SOUTH)
				img_state = 'icons/obj/weapons_2t_v.dmi'
				standing = image(icon = img_state, icon_state = "sarissa")
				standing.pixel_x = 0
				standing.pixel_y = -32
				ownerdir = SOUTH
			else if (US.dir == EAST)
				img_state = 'icons/obj/weapons_2t.dmi'
				standing = image(icon = img_state, icon_state = "sarissa")
				standing.pixel_x = 0
				standing.pixel_y = 0
				ownerdir = EAST
			else if (US.dir == WEST)
				img_state = 'icons/obj/weapons_2t.dmi'
				standing = image(icon = img_state, icon_state = "sarissa")
				standing.pixel_x = -32
				standing.pixel_y = 0
				ownerdir = WEST
			//apply img
			US.overlays += standing
		else if (!deployed)
			US.overlays -= standing
			item_state = initial(item_state)
		spawn(1)
			update_icon()

/obj/item/weapon/material/spear/sarissa/bronze
	name = "bronze spear"
	default_material = "bronze"

/obj/item/weapon/material/spear/sarissa/dja
	name = "bronze dja"
	default_material = "bronze"

/obj/item/weapon/material/spear/sarissa/pike
	name = "pike"
	desc = "A long spear."
	slot_flags = SLOT_SHOULDER
//	icon_state = "pike"
//	item_state = "pike"
	default_material = "iron"
	allow_spin = FALSE
	force_divisor = 0.85 // 42 with hardness 60 (steel)
	thrown_force_divisor = 0.1 // 20 with weight 20 (steel)
	value = 18
	cooldownw = 13
	block_chance = 18

/obj/item/weapon/material/spear/sarissa/pike/steel
	default_material = "steel"
	value = 38
	force_divisor = 0.87
	cooldownw = 11
	block_chance = 21

/obj/item/weapon/material/spear/naginata
	name = "naginata"
	sharp = TRUE
	edge = TRUE
	desc = "A wood staff with a blade on the end, good for impaling those who insult your lord."
	slot_flags = SLOT_SHOULDER
	icon_state = "naginata"
	item_state = "naginata"
	default_material = "iron"
	throw_speed = 7
	throw_range = 11
	allow_spin = FALSE
	force_divisor = 0.85 // 30 with hardness 60 (steel)
	thrown_force_divisor = 0.95 // 16 with weight 20 (steel)
	attack_verb = list("bashed","impaled","beaten")
	value = 30
	block_chance = 36
	cooldownw = 6
	color = null

/obj/item/weapon/material/spear/naginata/steel
	default_material = "steel"
	value = 35
	block_chance = 40
	cooldownw = 6

/obj/item/weapon/material/halberd
	name = "halberd"
	sharp = TRUE
	edge = TRUE
	desc = "A spear topped by an axe blade."
	slot_flags = SLOT_SHOULDER | SLOT_BELT
	icon_state = "halberd"
	item_state = "halberd"
	default_material = "iron"
	throw_speed = 3
	throw_range = 4
	allow_spin = FALSE
	block_chance = 18
	force_divisor = 0.8 // 42 with hardness 60 (steel)
	thrown_force_divisor = 0.7 // 24 with weight 20 (steel)
	attack_verb = list("jabbed","impaled","ripped")
	value = 15
	cooldownw = 12

/obj/item/weapon/material/halberd/steel
	default_material = "steel"
	value = 20

/obj/item/weapon/material/spear/halberd
	name = "halberd"
	sharp = TRUE
	edge = TRUE
	desc = "A spear topped by an axe blade."
	slot_flags = SLOT_SHOULDER | SLOT_BELT
	icon_state = "halberd"
	item_state = "halberd"
	default_material = "iron"
	throw_speed = 3
	throw_range = 4
	allow_spin = FALSE
	block_chance = 18
	force_divisor = 0.8 // 42 with hardness 60 (steel)
	thrown_force_divisor = 0.7 // 24 with weight 20 (steel)
	attack_verb = list("jabbed","impaled","ripped")
	value = 15
	cooldownw = 12

/obj/item/weapon/material/spear/halberd/steel
	default_material = "steel"
	value = 20

/obj/item/weapon/material/pike
	name = "pike"
	sharp = TRUE
	edge = TRUE
	desc = "A long spear."
	slot_flags = SLOT_SHOULDER | SLOT_BELT
	icon_state = "pike"
	item_state = "pike"
	default_material = "iron"
	throw_speed = 4
	throw_range = 5
	allow_spin = FALSE
	block_chance = 12
	force_divisor = 0.85 // 42 with hardness 60 (steel)
	thrown_force_divisor = 1 // 20 with weight 20 (steel)
	attack_verb = list("jabbed","impaled","ripped")
	value = 18
	cooldownw = 13


/obj/item/weapon/material/pike/steel
	default_material = "steel"
	value = 23
	health = 30
	maxhealth = 30

/obj/item/weapon/material/hatchet/battleaxe
	component_wear = FALSE
	name = "battle axe"
	desc = "A very sharp axe blade upon a long wood handle. Great at chopping most things."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "battleaxe"
	item_state = "battleaxe"
	default_material = "iron"
	material = "iron"
	force_divisor = 0.6 // 30 with hardness 60 (steel)
	thrown_force_divisor = 0.55 // 15 with weight 20 (steel)
	w_class = ITEM_SIZE_NORMAL
	sharp = TRUE
	edge = TRUE
	attack_verb = list("chopped", "torn", "cut")
	applies_material_colour = TRUE
	value = 20
	slot_flags = SLOT_BELT
	block_chance = 15
	cooldownw = 11
	chopping_speed = 1.4
	health = 25
	maxhealth = 25

/obj/item/weapon/material/hatchet/battleaxe/steel
	default_material = "steel"
	material = "steel"
	chopping_speed = 1.2
	health = 50
	maxhealth = 50
	applies_material_colour = FALSE

/obj/item/weapon/material/hatchet/battleaxe/bronze
	default_material = "bronze"
	material = "bronze"
	chopping_speed = 1.75
	health = 15
	maxhealth = 15
	applies_material_colour = TRUE

/obj/item/weapon/material/hatchet/bone_battleaxe
	component_wear = FALSE
	name = "battle axe"
	material = "bone"
	desc = "A very sharp bone axe blade upon a long wood handle. Not great at chopping wood but excellent at chopping limbs."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "bone_battleaxe"
	item_state = "bone_battleaxe"
	default_material = "bone"
	material = "bone"
	force_divisor = 0.6 // 30 with hardness 60 (steel)
	thrown_force_divisor = 0.55 // 15 with weight 20 (steel)
	w_class = ITEM_SIZE_NORMAL
	sharp = TRUE
	edge = TRUE
	attack_verb = list("chopped", "torn", "cut")
	applies_material_colour = TRUE
	value = 20
	slot_flags = SLOT_BELT
	block_chance = 15
	cooldownw = 11
	health = 15
	maxhealth = 15
	chopping_speed = 2

/obj/item/weapon/material/hatchet/bone_battleaxe/stone
	default_material = "stone"
	material = "stone"
	chopping_speed = 1.9
	health = 25
	maxhealth = 25
	desc = "A very sharp stone axe blade upon a long wood handle. Not great at chopping wood but excellent at chopping limbs."

/obj/item/weapon/material/scepter
	name = "scepter" // corrects to gold scepter because of the default_material
	sharp = FALSE
	edge = FALSE
	desc = "An old golden staff, doesn't do too much damage but its fast at blocking and hitting"
	slot_flags = SLOT_SHOULDER | SLOT_BELT
	icon_state = "scepter"
	item_state = "scepter"
	default_material = "gold"
	throw_speed = 6
	throw_range = 10
	allow_spin = TRUE
	force_divisor = 0.5 // 30 with hardness 60 (steel)
	thrown_force_divisor = 0.7 // 16 with weight 20 (steel)
	attack_verb = list("bashed","poked","beaten")
	value = 6
	block_chance = 20
	cooldownw = 5

/obj/item/weapon/lungemine
	name = "lunge mine"
	desc = "A long pole with an anti tank mine at the end, results in the users death."
	slot_flags = SLOT_SHOULDER
	icon_state = "lungemine"
	item_state = "lungemine"
	throw_speed = 7
	throw_range = 11
	allow_spin = FALSE

/obj/structure/vehicleparts/frame/attackby(var/obj/item/I, var/mob/living/human/H)
	if (istype(I, /obj/item/weapon/lungemine))
		visible_message(SPAN_DANGER("<big>[H] jabs \the [src] with a [I] causing it to explode!</big>"))
		message_admins("[H] used a lunge mine on a vehicle at [x], [y], [z].")
		log_admin("[H] used a lunge mine on a vehicle at [x], [y], [z].")
		var/penloc = CheckPenLoc(get_turf(H))
		explosion(H.loc, 1, 3, 2, 0)

		for (var/mob/M in axis.transporting)
			shake_camera(M, 4, 4)

		switch(penloc)
			if ("left")
				if (w_left[5] > 0)
					w_left[5] -= heavy_armor_penetration
					visible_message("<span class = 'danger'><big>The left hull gets damaged!</big></span>")
			if ("right")
				if (w_right[5] > 0)
					w_right[5] -= heavy_armor_penetration
					visible_message("<span class = 'danger'><big>The right hull gets damaged!</big></span>")
			if ("front")
				if (w_front[5] > 0)
					w_front[5] -= heavy_armor_penetration
					visible_message("<span class = 'danger'><big>The front hull gets damaged!</big></span>")
			if ("back")
				if (w_back[5] > 0)
					w_back[5] -= heavy_armor_penetration
					visible_message("<span class = 'danger'><big>The rear hull gets damaged!</big></span>")
			if ("frontleft")
				if (w_left[5] > 0 && w_front[5] > 0)
					if (w_left[4] > w_front[4] && w_left[5]>0)
						w_left[5] -= heavy_armor_penetration
						visible_message("<span class = 'danger'><big>The left hull gets damaged!</big></span>")
					else
						w_front[5] -= heavy_armor_penetration
						visible_message("<span class = 'danger'><big>The front hull gets damaged!</big></span>")
			if ("frontright")
				if (w_right[5] > 0 && w_front[5] > 0)
					if (w_right[4] > w_front[4] && w_right[5]>0)
						w_right[5] -= heavy_armor_penetration
						visible_message("<span class = 'danger'><big>The right hull gets damaged!</big></span>")
					else
						w_front[5] -= heavy_armor_penetration
						visible_message("<span class = 'danger'><big>The front hull gets damaged!</big></span>")
			if ("backleft")
				if (w_left[5] > 0 && w_back[5] > 0)
					if (w_left[4] > w_back[4] && w_left[5]>0)
						w_left[5] -= heavy_armor_penetration
						visible_message("<span class = 'danger'><big>The left hull gets damaged!</big></span>")
					else
						w_back[5] -= heavy_armor_penetration
						visible_message("<span class = 'danger'><big>The rear hull gets damaged!</big></span>")
			if ("backright")
				if (w_right[5] > 0 && w_back[5] > 0)
					if (w_right[4] > w_back[4] && w_right[5]>0)
						w_right[5] -= heavy_armor_penetration
						visible_message("<span class = 'danger'><big>The right hull gets damaged!</big></span>")
					else
						w_back[5] -= heavy_armor_penetration
						visible_message("<span class = 'danger'><big>The rear hull gets damaged!</big></span>")
		if (H)
			H.awards["tank"]+=(heavy_armor_penetration/200)
	else
		..()

////////////////////////////////////////SKYRIM//////////////////////////////////////
/obj/item/weapon/material/tes13/mace
	name = "mace"
	sharp = TRUE
	edge = FALSE
	desc = "A steel mace, with 5 large spikes on it."
	slot_flags = SLOT_BELT
	icon_state = "steel_mace"
	item_state = "mace"
	default_material = "steel"
	throw_speed = 7
	throw_range = 11
	allow_spin = FALSE
	force_divisor = 0.85 // 30 with hardness 60 (steel)
	thrown_force_divisor = 0.95 // 16 with weight 20 (steel)
	attack_verb = list("bashed","struck","beaten")
	value = 30
	block_chance = 15
	cooldownw = 6

/obj/item/weapon/material/hatchet/battleaxe/tes13
	name = "war axe"
	desc = "A very sharp axe blade upon a steel handle. Not practical for chopping wood, but practical for chopping limbs."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "waraxe_tes13"
	item_state = "battleaxe"
	default_material = "steel"
	material = "steel"
	force_divisor = 0.5 // 30 with hardness 60 (steel)
	thrown_force_divisor = 0.55 // 15 with weight 20 (steel)
	w_class = ITEM_SIZE_NORMAL
	sharp = TRUE
	edge = TRUE
	attack_verb = list("chopped", "torn", "cut")
	applies_material_colour = FALSE
	value = 20
	slot_flags = SLOT_BELT
	block_chance = 15
	cooldownw = 7
	health = 35
	maxhealth = 35
	chopping_speed = 2.5

/obj/item/weapon/material/hatchet/battleaxe/tes13/battleaxe
	name = "battle axe"
	desc = "A very sharp double axe blade upon a twohanded steel handle. Not practical for felling trees but perhaps felling people."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "battleaxe_tes13"
	force_divisor = 0.8 // 30 with hardness 60 (steel)
	slot_flags = SLOT_SHOULDER | SLOT_BACK
	block_chance = 15
	cooldownw = 7
	health = 35
	maxhealth = 35
	chopping_speed = 2.3

/obj/item/weapon/material/hatchet/battleaxe/tes13/ulfric
	name = "ulfric's war axe"
	desc = "A very sharp axe blade upon a steel handle. Not practical for chopping wood, but practical for chopping limbs. This one belongs to the Jarl of Windhelm, Ulfric Stormcloak."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "waraxe_tes13"
	item_state = "battleaxe"
	default_material = "steel"
	material = "steel"
	force = 100
	force_divisor = 1 // 30 with hardness 60 (steel)
	thrown_force_divisor = 1 // 15 with weight 20 (steel)
	w_class = ITEM_SIZE_NORMAL
	sharp = TRUE
	edge = TRUE
	attack_verb = list("chopped", "torn", "cut")
	applies_material_colour = FALSE
	value = 200
	slot_flags = SLOT_BELT
	block_chance = 20
	cooldownw = 4
	health = 200
	maxhealth = 200
	chopping_speed = 5