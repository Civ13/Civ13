// ores
/obj/item/stack/ore
	name = "ore"
	icon = 'icons/obj/mining.dmi'
	icon_state = "ore2"
	w_class = ITEM_SIZE_SMALL
	amount = 1
	max_amount = 50
	can_stack = TRUE
	value = 1
	var/radioactive = FALSE
	var/radioactive_amt = 0

/obj/item/stack/ore/New()
	pixel_x = rand(0,16)-8
	pixel_y = rand(0,8)-8
	process_radioactivity()
	..()
	if (!QDELETED(src))
		update_icon()

// The extraction kit's wait. Each use purifies one ore from the stack.
/// Waits delay for H to finish using a kit on the ore. Returns TRUE if not interrupted.
/obj/item/stack/ore/proc/kit_wait(mob/living/human/H, delay)
	return do_after(H, delay)

/// Emits radiation pulses from the ore every ten seconds unless it is inside a lead crate.
/obj/item/stack/ore/proc/process_radioactivity()
	if (!src || !radioactive || radioactive_amt <= 0)
		return
	if (!istype(loc, /obj/structure/closet/crate/lead)) //lead containers block radioactivity
		radiation_pulse(get_turf(src), 3, radioactive_amt, 10, FALSE) // 0.16 rads per second, should take 10 mins to reach 1 gray

	spawn(100)
		process_radioactivity()

/obj/item/stack/ore/update_icon()
	icon_state = "[initial(icon_state)][pile_suffix(amount, list(13, 25, 37))]"
	// Ores drawn with one sprite keep it at every stack size.
	if (!ore_sheet_has_state(icon, icon_state))
		icon_state = initial(icon_state)

// Sprite names in each ore sheet, read the first time a stack of it is drawn.
var/global/list/ore_sheet_states

/// Returns TRUE if the sheet has a sprite called state.
/proc/ore_sheet_has_state(sheet, state)
	if (!sheet)
		return TRUE
	if (!ore_sheet_states)
		ore_sheet_states = list()
	var/key = "\ref[sheet]"
	var/list/states = ore_sheet_states[key]
	if (!states)
		states = list()
		for (var/name in icon_states(sheet))
			states[name] = TRUE
		ore_sheet_states[key] = states
	return states[state] ? TRUE : FALSE

/obj/item/stack/ore/iron
	name = "iron ore"
	icon_state = "ore_iron"
	flags = CONDUCT
	attackby(var/obj/W as obj, var/mob/living/human/H as mob)
		if (istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
			var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
			if (ET.reagents.total_volume > 0)
				to_chat(H, "<span class = 'notice'>Empty \the [ET] first.</span>")
				return
			if (istype(H))
				visible_message("<span class = 'notice'>[H] starts to purify \the [src] with \the [W.name]...</span>", "<span class = 'notice'>You start to purify \the [src] with \the [W.name].</span>")
				playsound(src,'sound/effects/pickaxe.ogg',100,1)
				var/timera = 110/(H.getStatCoeff("dexterity"))
				if (kit_wait(H, timera))
					// One ore per use: the kit holds 5 units, so the rest of the stack stays.
					if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
						ET.reagents.add_reagent("iron",5)
						ET.update_icon()
						if (!QDELETED(src))
							update_icon()
		else
			..()

/obj/item/stack/ore/iron_sponge //crude refined iron from a bloomery. Use on anvil for wrought iron
	name = "sponge iron"
	desc = "Very crude iron, can be further refined into wrought iron in an anvil."
	icon_state = "ore_sponge_iron"
	flags = CONDUCT
	attackby(var/obj/W as obj, var/mob/living/human/H as mob)
		if (istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
			var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
			if (ET.reagents.total_volume > 0)
				to_chat(H, "<span class = 'notice'>Empty \the [ET] first.</span>")
				return
			if (istype(H))
				visible_message("<span class = 'notice'>[H] starts to purify \the [src] with \the [W.name]...</span>", "<span class = 'notice'>You start to purify \the [src] with \the [W.name].</span>")
				playsound(src,'sound/effects/pickaxe.ogg',100,1)
				var/timera = 110/(H.getStatCoeff("dexterity"))
				if (kit_wait(H, timera))
					// One ore per use: the kit holds 5 units, so the rest of the stack stays.
					if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
						ET.reagents.add_reagent("iron",5)
						ET.update_icon()
						if (!QDELETED(src))
							update_icon()
		else
			..()
/obj/item/stack/ore/iron_pig //slightly better iron from a blast furnace.
	name = "pig iron"
	desc = "A soft iron with a high carbon content. Used to make steel using an anvil."
	icon_state = "ore_pig_iron"
	flags = CONDUCT
	attackby(var/obj/W as obj, var/mob/living/human/H as mob)
		if (istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
			var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
			if (ET.reagents.total_volume > 0)
				to_chat(H, "<span class = 'notice'>Empty \the [ET] first.</span>")
				return
			if (istype(H))
				visible_message("<span class = 'notice'>[H] starts to purify \the [src] with \the [W.name]...</span>", "<span class = 'notice'>You start to purify \the [src] with \the [W.name].</span>")
				playsound(src,'sound/effects/pickaxe.ogg',100,1)
				var/timera = 110/(H.getStatCoeff("dexterity"))
				if (kit_wait(H, timera))
					// One ore per use: the kit holds 5 units, so the rest of the stack stays.
					if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
						ET.reagents.add_reagent("iron",5)
						ET.update_icon()
						if (!QDELETED(src))
							update_icon()
		else
			..()
/obj/item/stack/ore/glass
	name = "sand"
	icon_state = "ore_glass"
	slot_flags = SLOT_HOLSTER

/obj/item/stack/ore/silver
	name = "silver ore"
	icon_state = "ore_silver"
	value = 5
	flags = CONDUCT
	attackby(var/obj/W as obj, var/mob/living/human/H as mob)
		if (istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
			var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
			if (ET.reagents.total_volume > 0)
				to_chat(H, "<span class = 'notice'>Empty \the [ET] first.</span>")
				return
			if (istype(H))
				visible_message("<span class = 'notice'>[H] starts to purify \the [src] with \the [W.name]...</span>", "<span class = 'notice'>You start to purify \the [src] with \the [W.name].</span>")
				playsound(src,'sound/effects/pickaxe.ogg',100,1)
				var/timera = 110/(H.getStatCoeff("dexterity"))
				if (kit_wait(H, timera))
					// One ore per use: the kit holds 5 units, so the rest of the stack stays.
					if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
						ET.reagents.add_reagent("silver",5)
						ET.update_icon()
						if (!QDELETED(src))
							update_icon()
		else
			..()
/obj/item/stack/ore/gold
	name = "gold ore"
	value = 10
	icon_state = "ore_gold"
	flags = CONDUCT
	attackby(var/obj/W as obj, var/mob/living/human/H as mob)
		if (istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
			var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
			if (ET.reagents.total_volume > 0)
				to_chat(H, "<span class = 'notice'>Empty \the [ET] first.</span>")
				return
			if (istype(H))
				visible_message("<span class = 'notice'>[H] starts to purify \the [src] with \the [W.name]...</span>", "<span class = 'notice'>You start to purify \the [src] with \the [W.name].</span>")
				playsound(src,'sound/effects/pickaxe.ogg',100,1)
				var/timera = 110/(H.getStatCoeff("dexterity"))
				if (kit_wait(H, timera))
					// One ore per use: the kit holds 5 units, so the rest of the stack stays.
					if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
						ET.reagents.add_reagent("gold",5)
						ET.update_icon()
						if (!QDELETED(src))
							update_icon()
		else
			..()
/obj/item/stack/ore/copper
	name = "copper ore"
	icon_state = "ore_copper"
	flags = CONDUCT
	attackby(var/obj/W as obj, var/mob/living/human/H as mob)
		if (istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
			var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
			if (ET.reagents.total_volume > 0)
				to_chat(H, "<span class = 'notice'>Empty \the [ET] first.</span>")
				return
			if (istype(H))
				visible_message("<span class = 'notice'>[H] starts to purify \the [src] with \the [W.name]...</span>", "<span class = 'notice'>You start to purify \the [src] with \the [W.name].</span>")
				playsound(src,'sound/effects/pickaxe.ogg',100,1)
				var/timera = 110/(H.getStatCoeff("dexterity"))
				if (kit_wait(H, timera))
					// One ore per use: the kit holds 5 units, so the rest of the stack stays.
					if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
						ET.reagents.add_reagent("copper",5)
						ET.update_icon()
						if (!QDELETED(src))
							update_icon()
		else
			..()
/obj/item/stack/ore/tin
	name = "tin ore"
	desc = "Cassiterite: heavy brown-black crystals with a glassy shine."
	icon_state = "ore_tin"
	flags = CONDUCT
	attackby(var/obj/W as obj, var/mob/living/human/H as mob)
		if (istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
			var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
			if (ET.reagents.total_volume > 0)
				to_chat(H, "<span class = 'notice'>Empty \the [ET] first.</span>")
				return
			if (istype(H))
				visible_message("<span class = 'notice'>[H] starts to purify \the [src] with \the [W.name]...</span>", "<span class = 'notice'>You start to purify \the [src] with \the [W.name].</span>")
				playsound(src,'sound/effects/pickaxe.ogg',100,1)
				var/timera = 110/(H.getStatCoeff("dexterity"))
				if (kit_wait(H, timera))
					// One ore per use: the kit holds 5 units, so the rest of the stack stays.
					if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
						ET.reagents.add_reagent("tin",5)
						ET.update_icon()
						if (!QDELETED(src))
							update_icon()
		else
			..()
// Calamine (zinc carbonate): pale, rounded crusts with their own art (tests/sprites/create_tin_calamine.py).
/obj/item/stack/ore/zinc
	name = "calamine"
	desc = "Zinc ore: pale, rounded crusts, white to blue-green. Melt it with copper ore in a fired clay pot or jug to make brass, or alone to cast zinc ingots."
	icon_state = "ore_calamine"
	flags = CONDUCT
	attackby(var/obj/W as obj, var/mob/living/human/H as mob)
		if (istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
			var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
			if (ET.reagents.total_volume > 0)
				to_chat(H, "<span class = 'notice'>Empty \the [ET] first.</span>")
				return
			if (istype(H))
				visible_message("<span class = 'notice'>[H] starts to purify \the [src] with \the [W.name]...</span>", "<span class = 'notice'>You start to purify \the [src] with \the [W.name].</span>")
				playsound(src,'sound/effects/pickaxe.ogg',100,1)
				var/timera = 110/(H.getStatCoeff("dexterity"))
				if (kit_wait(H, timera))
					// One ore per use: the kit holds 5 units, so the rest of the stack stays.
					if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
						ET.reagents.add_reagent("zinc",5)
						ET.update_icon()
						if (!QDELETED(src))
							update_icon()
		else
			..()
/obj/item/stack/ore/diamond
	name = "diamonds"
	icon_state = "ore_diamond"
	value = 10

/obj/item/stack/ore/diamond/update_icon()
	icon_state = initial(icon_state) // Rough diamonds use one sprite for every stack size.
/obj/item/stack/ore/obsidian
	name = "obsidian"
	desc = "A sort of volcanic glass."
	icon_state = "ore_obsidian"
	value = 3
	attackby(var/obj/W as obj, mob/user as mob)
		if (is_tool(W, TOOL_CHISEL))
			var/mob/living/human/H = user
			if (!is_tool(H.l_hand, TOOL_HAMMER) && !is_tool(H.r_hand, TOOL_HAMMER))
				to_chat(user, "<span class = 'warning'>You need to have a hammer in one of your hands to use a chisel.</span>")
			else
				visible_message("<span class='danger'>[user] starts to cut the obsidian!</span>", "<span class='danger'>You start cutting the obsidian.</span>")
				if (do_after(H, min(src.amount*10, 200), H.loc))
					visible_message("<span class='danger'>[user] finishes cutting the obsidian!</span>", "<span class='danger'>You finish cutting the obsidian.</span>")
					var/obj/item/stack/material/obsidian/cut_obsidian = new/obj/item/stack/material/obsidian(src.loc)
					cut_obsidian.amount = src.amount
					qdel(src)
		else
			..()
			return
/obj/item/stack/ore/heavy_black_ore
	name = "heavy black ore"
	desc = "A dense, dull black mineral lump with a greasy lustre."
	icon_state = "ore_uranium"
	singular_name = "lump"
	radioactive = FALSE
	radioactive_amt = 0
	flammable = FALSE
	value = 1

/// Returns TRUE when P is a steel-tier or stronger mining pickaxe or jackhammer.
/proc/is_steel_or_better_pickaxe(obj/item/P)
	if (!istype(P, /obj/item/weapon/material/pickaxe))
		return FALSE
	if (istype(P, /obj/item/weapon/material/pickaxe/jackhammer) || istype(P, /obj/item/weapon/material/pickaxe/steel))
		return TRUE
	var/obj/item/weapon/material/pickaxe/PK = P
	var/mat_name = PK.get_material_name()
	if (mat_name in list("steel", "titanium", "tungsten", "diamond", "adamantine", "platinum", "mythril", "high_carbon_steel", "damascus", "alloy_steel", "chrome_steel", "nickel_steel", "cobalt_steel", "tungsten_steel"))
		return TRUE
	return PK.material && PK.material.hardness >= 60

/// Returns TRUE when miner H recognizes uranium ore (knows Atomic Piles or world is Era 6+).
/proc/uranium_miner_recognizes(mob/living/human/H)
	if (map && map.ordinal_age >= 6)
		return TRUE
	return istype(H) && crafting_node_allowed(H, "atomic_piles")

/obj/item/stack/ore/uranium
	name = "uranium ore"
	icon_state = "ore_uranium"
	radioactive = TRUE
	radioactive_amt = 7
	flammable = FALSE
	value = 5
	flags = CONDUCT
	var/tmp/uranium_emitting = FALSE
	var/tmp/uranium_retired = FALSE
	var/tmp/uranium_extracting = FALSE
	attackby(var/obj/W as obj, var/mob/living/human/H as mob)
		if (istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
			var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
			if (!ET.reagents || ET.gc_destroyed || ET.gcDestroyed)
				return
			if (ET.reagents.total_volume > 0)
				to_chat(H, "<span class = 'notice'>Empty \the [ET] first.</span>")
				return
			if (istype(H))
				if (uranium_extracting || !uranium_extraction_valid(H, ET))
					return
				uranium_extracting = TRUE
				var/atom/start_loc = loc
				var/atom/kit_loc = ET.loc
				visible_message("<span class = 'notice'>[H] starts to purify \the [src] with \the [W.name]...</span>", "<span class = 'notice'>You start to purify \the [src] with \the [W.name].</span>")
				playsound(src,'sound/effects/pickaxe.ogg',100,1)
				var/timera = 110/(H.getStatCoeff("dexterity"))
				if (uranium_extraction_wait(H, ET, timera))
					if (uranium_extraction_valid(H, ET) && loc == start_loc && ET.loc == kit_loc)
						if (use(1))
							ET.reagents.add_reagent("uranium",5)
							ET.update_icon()
							if (!QDELETED(src))
								update_icon()
				uranium_extracting = FALSE
		else
			..()
/// Returns TRUE when the uranium, H and the extraction kit ET are all in place for an extraction.
/obj/item/stack/ore/uranium/proc/uranium_extraction_valid(mob/living/human/H, obj/item/weapon/reagent_containers/glass/extraction_kit/ET)
	if (!H || !ET || !ET.reagents || uranium_retired || gc_destroyed || gcDestroyed || H.gc_destroyed || H.gcDestroyed || ET.gc_destroyed || ET.gcDestroyed || amount < 1 || H.stat != CONSCIOUS || ET.reagents.total_volume > 0)
		return FALSE
	var/turf/source_turf = get_turf(src)
	var/turf/actor_turf = get_turf(H)
	var/turf/kit_turf = get_turf(ET)
	return source_turf && actor_turf && kit_turf && source_turf.z == actor_turf.z && source_turf.z == kit_turf.z && get_dist(source_turf, actor_turf) <= 1 && get_dist(source_turf, kit_turf) <= 1 && !storey_out_of_reach(H, src) && !storey_out_of_reach(H, ET)

/// Waits delay for H to finish a uranium extraction with ET. Returns TRUE if not interrupted.
/obj/item/stack/ore/uranium/proc/uranium_extraction_wait(mob/living/human/H, obj/item/weapon/reagent_containers/glass/extraction_kit/ET, delay)
	return do_after(H, delay, ET)

/obj/item/stack/ore/uranium/process_radioactivity()
	if (uranium_emitting || uranium_retired)
		return
	uranium_emitting = TRUE
	uranium_emission_tick()

/// Emits one radiation pulse from the uranium, shielded by lead crates, and schedules the next.
/obj/item/stack/ore/uranium/proc/uranium_emission_tick()
	if (uranium_retired || gc_destroyed || gcDestroyed || !loc || amount < 1 || !radioactive || radioactive_amt <= 0)
		uranium_emitting = FALSE
		return
	// One pulse per second, ten pulses per 100 ticks, with no recursive burst.
	var/atom/container = loc
	var/shielded = FALSE
	while (container && !isturf(container))
		if (istype(container, /obj/structure/closet/crate/lead))
			shielded = TRUE
			break
		container = container.loc
	if (!shielded)
		radiation_pulse(get_turf(src), 3, radioactive_amt, 1, FALSE, TRUE)
	spawn(10)
		uranium_emission_tick()

/obj/item/stack/ore/uranium/Destroy()
	uranium_retired = TRUE
	return ..()

/obj/item/stack/ore/uranium/Del()
	uranium_retired = TRUE
	..()

/obj/item/stack/ore/uranium/persistence_runtime_var(key)
	return (key in list("uranium_emitting", "uranium_retired", "uranium_extracting")) || ..()

/obj/item/stack/ore/uranium/after_load()
	..()
	process_radioactivity()
/obj/item/stack/ore/uranium/random
// First spawn only: a restored pile keeps its saved amount (restore_contract.dm).
/obj/item/stack/ore/uranium/random/on_runtime_spawn()
	..()
	amount = rand(1,25)
	if (!QDELETED(src))
		update_icon()
/obj/item/stack/ore/saltpeter
	name = "saltpeter rock"
	desc = "A yellowish cristal, consisting of potassium nitrate. A common precursor to many explosives, including gunpowder."
	icon_state = "ore_saltpeter"
	// Carried art: tests/sprites/create_chemistry_held.py.
	item_state = "saltpeter"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_chemistry.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_chemistry.dmi',
		)
	singular_name = "rock"
	flammable = TRUE
	attackby(var/obj/W as obj, var/mob/living/human/H as mob)
		if (istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
			var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
			if (ET.reagents.total_volume > 0)
				to_chat(H, "<span class = 'notice'>Empty \the [ET] first.</span>")
				return
			if (istype(H))
				visible_message("<span class = 'notice'>[H] starts to purify \the [src] with \the [W.name]...</span>", "<span class = 'notice'>You start to purify \the [src] with \the [W.name].</span>")
				playsound(src,'sound/effects/pickaxe.ogg',100,1)
				var/timera = 110/(H.getStatCoeff("dexterity"))
				if (kit_wait(H, timera))
					// One ore per use: the kit holds 5 units, so the rest of the stack stays.
					if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
						ET.reagents.add_reagent("saltpeter",5)
						ET.update_icon()
						if (!QDELETED(src))
							update_icon()
		else
			..()
/obj/item/stack/ore/coal
	name = "mineral coal"
	desc = "A bunch of mineral coal. Very dense."
	icon_state = "ore_coal"
	singular_name = "rock"
	flammable = TRUE
	attackby(var/obj/W as obj, var/mob/living/human/H as mob)
		if (istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
			var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
			if (ET.reagents.total_volume > 0)
				to_chat(H, "<span class = 'notice'>Empty \the [ET] first.</span>")
				return
			if (istype(H))
				visible_message("<span class = 'notice'>[H] starts to purify \the [src] with \the [W.name]...</span>", "<span class = 'notice'>You start to purify \the [src] with \the [W.name].</span>")
				playsound(src,'sound/effects/pickaxe.ogg',100,1)
				var/timera = 110/(H.getStatCoeff("dexterity"))
				if (kit_wait(H, timera))
					// One ore per use: the kit holds 5 units, so the rest of the stack stays.
					if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
						ET.reagents.add_reagent("carbon",5)
						ET.update_icon()
						if (!QDELETED(src))
							update_icon()

		else
			..()
/obj/item/stack/ore/coal/twentyfive
	amount = 25

/obj/item/stack/ore/charcoal
	name = "charcoal"
	desc = "Wood fuel left after a controlled burn. Use a charcoal clamp for a repeatable supply."
	icon_state = "ore_charcoal"
	singular_name = "rock"
	flammable = FALSE
	attackby(var/obj/W as obj, var/mob/living/human/H as mob)
		if (istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
			var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
			if (ET.reagents.total_volume > 0)
				to_chat(H, "<span class = 'notice'>Empty \the [ET] first.</span>")
				return
			if (istype(H))
				visible_message("<span class = 'notice'>[H] starts to crumble \the [src] into  \the [W.name]...</span>", "<span class = 'notice'>You start to crumble \the [src] into \the [W.name].</span>")
				playsound(src,'sound/effects/pickaxe.ogg',100,1)
				var/timera = 110/(H.getStatCoeff("dexterity"))
				if (kit_wait(H, timera))
					// One ore per use: the kit holds 5 units, so the rest of the stack stays.
					if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
						ET.reagents.add_reagent("charcoal",5)
						ET.update_icon()
						if (!QDELETED(src))
							update_icon()
		else
			..()
/obj/item/stack/ore/sulphur
	name = "sulphur rock"
	desc = "Yellow and smelly."
	icon_state = "ore_sulphur"
	singular_name = "rock"
	flammable = TRUE
	attackby(var/obj/W as obj, var/mob/living/human/H as mob)
		if (rubber_cure_attackby(src, W, H)) // rubber_tapping.dm
			return
		if (resin_vulcanize_attackby(src, W, H)) // resin.dm
			return
		if (istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
			var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
			if (ET.reagents.total_volume > 0)
				to_chat(H, "<span class = 'notice'>Empty \the [ET] first.</span>")
				return
			if (istype(H))
				visible_message("<span class = 'notice'>[H] starts to purify \the [src] with \the [W.name]...</span>", "<span class = 'notice'>You start to purify \the [src] with \the [W.name].</span>")
				playsound(src,'sound/effects/pickaxe.ogg',100,1)
				var/timera = 110/(H.getStatCoeff("dexterity"))
				if (kit_wait(H, timera))
					// One ore per use: the kit holds 5 units, so the rest of the stack stays.
					if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
						ET.reagents.add_reagent("sulfur",5)
						ET.update_icon()
						if (!QDELETED(src))
							update_icon()
		else
			..()
/obj/item/stack/ore/lead
	name = "lead ore"
	desc = "Galena: grey cubes with a metallic shine. A very dense lead ore."
	icon_state = "ore_lead"
	singular_name = "rock"
	flags = CONDUCT
	flammable = FALSE
	attackby(var/obj/W as obj, var/mob/living/human/H as mob)
		if (istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
			var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
			if (ET.reagents.total_volume > 0)
				to_chat(H, "<span class = 'notice'>Empty \the [ET] first.</span>")
				return
			if (istype(H))
				visible_message("<span class = 'notice'>[H] starts to purify \the [src] with \the [W.name]...</span>", "<span class = 'notice'>You start to purify \the [src] with \the [W.name].</span>")
				playsound(src,'sound/effects/pickaxe.ogg',100,1)
				var/timera = 110/(H.getStatCoeff("dexterity"))
				if (kit_wait(H, timera))
					// One ore per use: the kit holds 5 units, so the rest of the stack stays.
					if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
						ET.reagents.add_reagent("lead",5)
						ET.update_icon()
						if (!QDELETED(src))
							update_icon()
		else
			..()
/obj/item/stack/ore/mercury
	name = "cinnabar ore"
	desc = "A bright red rock of mercury sulfide. Roasted over a fire it sweats out quicksilver, and poisonous fumes with it; a retort with a condenser catches far more of it. Ground fine it is vermilion paint."
	icon_state = "ore_mercury"
	singular_name = "rock"
	flammable = FALSE
	flags = CONDUCT
	// Quicksilver comes out by roasting it, not the extraction kit (mercury.dm).
/obj/item/stack/ore/fossilskull1
	name = "Fossils"
	desc = "An ancient fossil... must be from ages ago!"
	icon_state = "fossil_skull1"
	singular_name = "fossil"
	flammable = FALSE

/obj/item/stack/ore/fossilskull2
	name = "Fossils"
	desc = "An ancient fossil... must be from ages ago!"
	icon_state = "fossil_skulll2"
	singular_name = "fossil"
	flammable = FALSE

/obj/item/stack/ore/fossilskull3
	name = "Fossils"
	desc = "An ancient fossil... must be from ages ago!"
	icon_state = "fossil_skull3"
	singular_name = "fossil"
	flammable = FALSE

/obj/item/stack/ore/fossilleaf1
	name = "Fossils"
	desc = "An ancient fossil... must be from ages ago!"
	icon_state = "fossil_leaf1"
	singular_name = "fossil"
	flammable = FALSE


/obj/item/stack/ore/fossilleaf2
	name = "Fossils"
	desc = "An ancient fossil... must be from ages ago!"
	icon_state = "fossil_leaf2"
	singular_name = "fossil"
	flammable = FALSE

/obj/item/stack/ore/fossilleaf3
	name = "Fossils"
	desc = "An ancient fossil... must be from ages ago!"
	icon_state = "fossil_leaf3"
	singular_name = "fossil"
	flammable = FALSE

/obj/item/stack/ore/fossilshell1
	name = "Fossils"
	desc = "An ancient fossil... must be from ages ago!"
	icon_state = "fossil_shell1"
	singular_name = "fossil"
	flammable = FALSE

/obj/item/stack/ore/fossilshell2
	name = "Fossils"
	desc = "An ancient fossil... must be from ages ago!"
	icon_state = "fossil_shell2"
	singular_name = "fossil"
	flammable = FALSE

/obj/item/stack/ore/fossilshell3
	name = "Fossils"
	desc = "An ancient fossil... must be from ages ago!"
	icon_state = "fossil_shell3"
	singular_name = "fossil"
	flammable = FALSE

/obj/item/stack/ore/fossilbone1
	name = "Fossils"
	desc = "An ancient fossil... must be from ages ago!"
	icon_state = "fossil_bone1"
	singular_name = "fossil"
	flammable = FALSE
