// ============================================================
// Raw chemical feedstocks from real resources (docs/chemical-feedstocks.md)
// ------------------------------------------------------------
// Ways to make the elements and base chemicals the reaction bench and the
// factory reaction vessel need, from things players gather:
// - a gasbag pours its hydrogen or oxygen (from the gas works, such as the
//   electrolysis tank) into a reaction bench's secured beaker;
// - a chlor-alkali brine cell (Electricity) splits salt water into hydrogen,
//   chlorine and sodium hydroxide;
// - an extraction kit splits a lump of quicklime into calcium and oxygen,
//   once the character knows Galvanic Cells;
// - an extraction kit chars a bone into bone ash, and a heated reaction bench
//   turns bone ash, sulphuric acid and carbon into phosphorus;
// - a reaction bench frees bromine, and with sulphuric acid iodine, from
//   salt brine with chlorine (Pharmacology);
// - an extraction kit reduces sand with carbon to silicon (Electricity).
// Nothing here is sold to anyone. These are simplified game conversions.
// ============================================================

#define FEEDSTOCK_GAS_POUR 10
#define BRINE_CELL_SALT_CAPACITY 120

// ---- Gasbag into a reaction bench ----

// Pours up to FEEDSTOCK_GAS_POUR units of the bag's gas into the bench's
// secured beaker. TRUE when the bag was handled.
/obj/structure/reaction_bench/proc/pour_gas_vessel(obj/item/weapon/reagent_containers/gas_vessel/V, mob/user)
	if (!istype(V) || !V.reagents)
		return FALSE
	if (!collector || collector.loc != src || !collector.reagents)
		to_chat(user, SPAN_WARNING("Secure a beaker in \the [src] first."))
		return TRUE
	var/id = gas_held(V.reagents)
	if (!id)
		to_chat(user, SPAN_WARNING("\The [V] is empty."))
		return TRUE
	var/moved = gas_move(V.reagents, collector.reagents, id, FEEDSTOCK_GAS_POUR)
	if (moved <= 0)
		to_chat(user, SPAN_WARNING("The secured beaker is full."))
		return TRUE
	to_chat(user, SPAN_NOTICE("You bubble [round(moved, 0.1)] units of [gas_name(id)] into the secured beaker."))
	return TRUE

// ---- Chlor-alkali brine cell ----

// Salt water split by electric current: hydrogen at one electrode, chlorine
// at the other, and sodium hydroxide left in the cell. Two salt and two water
// make one hydrogen, one chlorine and two sodium hydroxide.
/obj/structure/gas_works/brine_cell
	name = "chlor-alkali brine cell"
	desc = "A tank of salt water with a porous divider between two electrodes. Cabled to power and given salt water or seawater, it gives off hydrogen and chlorine and leaves sodium hydroxide in the cell. Fill a gasbag with the hydrogen, draw the chlorine and the sodium hydroxide into a glass container, or pipe them away."
	base_state = "electrolysis_tank"
	icon_state = "electrolysis_tank"
	powerneeded = 6
	water_capacity = 120
	var/salt = 0

/obj/structure/gas_works/brine_cell/work()
	if (salt < 2 || reagents.get_free_space() < 4 || !station_has_water(2) || !powered_now())
		return FALSE
	station_take_water(null, 2)
	salt -= 2
	make("hydrogen", 1)
	make("chlorine", 1)
	make("sodium_hydroxide", 2)
	return TRUE

// Takes the salt and the water from an open container. TRUE when it took any.
/obj/structure/gas_works/brine_cell/proc/pour_brine(obj/item/weapon/reagent_containers/C, mob/user)
	if (!istype(C) || !C.is_open_container() || !C.reagents)
		return FALSE
	var/took_salt = min(C.reagents.get_reagent_amount("sodiumchloride"), BRINE_CELL_SALT_CAPACITY - salt)
	var/had_water = C.reagents.get_reagent_amount("water") > 0
	if (took_salt <= 0 && !had_water)
		return FALSE
	if (took_salt > 0)
		C.reagents.remove_reagent("sodiumchloride", took_salt)
		salt += took_salt
		to_chat(user, SPAN_NOTICE("You pour [round(took_salt, 0.1)] units of salt into \the [src]."))
	if (had_water)
		station_water_pour(C, user)
	else
		playsound(src, 'sound/effects/slosh.ogg', 25, TRUE)
	return TRUE

// Draws chlorine or sodium hydroxide into an open glass container.
/obj/structure/gas_works/brine_cell/proc/draw_product(obj/item/weapon/reagent_containers/glass/G, mob/user)
	if (!istype(G) || !G.is_open_container() || !G.reagents)
		return FALSE
	var/list/choices = list()
	for (var/id in list("chlorine", "sodium_hydroxide"))
		if (reagents.get_reagent_amount(id) >= 1)
			choices[capitalize(gas_name(id))] = id
	if (!choices.len)
		to_chat(user, SPAN_WARNING("\The [src] has no chlorine or sodium hydroxide to give yet."))
		return TRUE
	var/id = choices[choices[1]]
	if (choices.len > 1)
		var/pick = WWinput(user, "Draw which?", name, choices[1], choices)
		id = choices[pick]
		if (!id || get_dist(user, src) > 1 || G.loc != user)
			return TRUE
	var/moved = reagents.trans_id_to(G, id, min(G.amount_per_transfer_from_this, G.reagents.get_free_space()))
	if (moved <= 0)
		to_chat(user, SPAN_WARNING("\The [G] is full."))
		return TRUE
	to_chat(user, SPAN_NOTICE("You draw [round(moved, 0.1)] units of [gas_name(id)] into \the [G]."))
	return TRUE

/obj/structure/gas_works/brine_cell/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/reagent_containers) && !istype(W, /obj/item/weapon/reagent_containers/gas_vessel))
		if (pour_brine(W, user))
			return TRUE
		if (draw_product(W, user))
			return TRUE
	return ..()

/obj/structure/gas_works/brine_cell/examine(mob/user, distance)
	..(user, distance)
	station_water_examine(user)
	to_chat(user, SPAN_NOTICE("It holds [round(salt)] of [BRINE_CELL_SALT_CAPACITY] units of salt, [round(reagents.get_reagent_amount("chlorine"))] units of chlorine and [round(reagents.get_reagent_amount("sodium_hydroxide"))] units of sodium hydroxide."))

// Pipes carry its chlorine and sodium hydroxide away too, and bring salt in.
/obj/structure/gas_works/brine_cell/fluid_supplies(id)
	return (id in stored_gases) || id == "chlorine" || id == "sodium_hydroxide"

/obj/structure/gas_works/brine_cell/fluid_demand(id)
	if (anchored && id == "sodiumchloride")
		return max(0, BRINE_CELL_SALT_CAPACITY - salt)
	return ..()

/obj/structure/gas_works/brine_cell/fluid_receive(id, amount, data)
	if (id != "sodiumchloride")
		return ..()
	var/taken = min(amount, fluid_demand(id))
	if (taken > 0)
		salt += taken
	return taken

// ---- Calcium from quicklime ----

/obj/item/stack/ore/quicklime/attackby(obj/item/W, mob/living/human/H)
	if (!istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit) || !istype(H))
		return ..()
	var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
	if (ET.reagents.total_volume > 0)
		to_chat(H, SPAN_NOTICE("Empty \the [ET] first."))
		return TRUE
	if (!crafting_node_allowed_or_warn(H, "galvanic_cells"))
		return TRUE
	visible_message(SPAN_NOTICE("[H] starts to reduce \the [src] with \the [ET]..."), SPAN_NOTICE("You start to reduce \the [src] with \the [ET]."))
	playsound(src, 'sound/effects/pickaxe.ogg', 100, 1)
	if (kit_wait(H, 110 / H.getStatCoeff("dexterity")))
		// One lump per use: the kit holds 5 units, so the rest of the stack stays.
		if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
			ET.reagents.add_reagent("calcium", 3)
			ET.reagents.add_reagent("oxygen", 2)
			ET.update_icon()
			if (!QDELETED(src))
				update_icon()
	return TRUE

// ---- Research gates on bench and vessel recipes ----

// Whether user knows what this recipe needs. Recipes without a node are open.
/datum/chemical_reaction/var/required_node = null

/datum/chemical_reaction/proc/known_by(mob/user)
	if (!required_node)
		return TRUE
	return crafting_node_allowed(user, required_node)

// ---- Phosphorus from bone ash ----

/datum/reagent/bone_ash
	name = "Bone Ash"
	id = "bone_ash"
	description = "Charred, ground bone: a phosphate feedstock for the game's phosphorus recipe."
	reagent_state = SOLID
	color = "#E8E2D0"

// Called by /obj/item/stack/material/bone/attackby (biochemistry.dm).
/obj/item/stack/material/bone/proc/bone_ash_attackby(obj/item/W, mob/living/human/H)
	if (!istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit) || !istype(H))
		return FALSE
	var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
	if (ET.reagents.total_volume > 0)
		to_chat(H, SPAN_NOTICE("Empty \the [ET] first."))
		return TRUE
	visible_message(SPAN_NOTICE("[H] starts to char and grind a bone with \the [ET]..."), SPAN_NOTICE("You start to char and grind a bone with \the [ET]."))
	if (do_after(H, 110 / H.getStatCoeff("dexterity"), src))
		if (ET.reagents.total_volume <= 0 && !QDELETED(src) && use(1))
			ET.reagents.add_reagent("bone_ash", 5)
			ET.update_icon()
	return TRUE

/datum/chemical_reaction/phosphorus_from_bone_ash
	name = "Phosphorus (bone ash, sulphuric acid, carbon)"
	id = "phosphorus_from_bone_ash"
	result = "phosphorus"
	required_reagents = list("bone_ash" = 4, "sacid" = 2, "carbon" = 2)
	result_amount = 2

/datum/chemical_reaction/phosphorus_from_bone_ash/can_happen(datum/reagents/holder)
	return ..() && controlled_reaction_site(holder, TRUE)

// ---- Bromine and iodine from brine ----

/datum/chemical_reaction/bromine_from_brine
	name = "Bromine (salt brine, chlorine)"
	id = "bromine_from_brine"
	result = "bromine"
	required_reagents = list("sodiumchloride" = 20, "chlorine" = 1)
	result_amount = 1
	required_node = "pharmacology"

/datum/chemical_reaction/bromine_from_brine/can_happen(datum/reagents/holder)
	return ..() && controlled_reaction_site(holder)

/datum/chemical_reaction/iodine_from_brine
	name = "Iodine (salt brine, chlorine, sulphuric acid)"
	id = "iodine_from_brine"
	result = "iodine"
	required_reagents = list("sodiumchloride" = 20, "chlorine" = 1, "sacid" = 1)
	result_amount = 1
	required_node = "pharmacology"

/datum/chemical_reaction/iodine_from_brine/can_happen(datum/reagents/holder)
	return ..() && controlled_reaction_site(holder)

// ---- Silicon from sand ----

/obj/item/stack/ore/glass/attackby(obj/item/W, mob/living/human/H)
	if (!istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit) || !istype(H))
		return ..()
	var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = W
	if (ET.reagents.total_volume > 0)
		to_chat(H, SPAN_NOTICE("Empty \the [ET] first."))
		return TRUE
	if (!crafting_node_allowed_or_warn(H, "electricity"))
		return TRUE
	var/obj/item/stack/carbon = H.get_inactive_hand()
	if (!istype(carbon, /obj/item/stack/ore/coal) && !istype(carbon, /obj/item/stack/ore/charcoal))
		to_chat(H, SPAN_WARNING("Hold coal or charcoal in your other hand to reduce the sand."))
		return TRUE
	visible_message(SPAN_NOTICE("[H] starts to reduce \the [src] with \the [ET]..."), SPAN_NOTICE("You start to reduce \the [src] with \the [carbon] in \the [ET]."))
	if (kit_wait(H, 110 / H.getStatCoeff("dexterity")))
		if (ET.reagents.total_volume <= 0 && !QDELETED(src) && !QDELETED(carbon) && carbon.loc == H && carbon.can_use(1) && use(1))
			carbon.use(1)
			ET.reagents.add_reagent("silicon", 5)
			ET.update_icon()
			if (!QDELETED(src))
				update_icon()
	return TRUE

#undef FEEDSTOCK_GAS_POUR
#undef BRINE_CELL_SALT_CAPACITY
