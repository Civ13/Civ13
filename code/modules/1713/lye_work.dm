// Everyday uses for lye. A small pot on a fire boils wood ash into lye (oven.dm).
//
// Lye water is an open vessel holding both lye and water. Hold the thing and
// click the vessel. Each piece uses LYE_PIECE_LYE lye and LYE_PIECE_WATER water:
// - Hides: up to LYE_BATCH pelts or raw hides lose their hair in one soak and
//   become hairless hides, with no knife.
// - Food: corn becomes hominy, olives are cured, dried fish becomes lutefisk and
//   a dough slice becomes a raw pretzel, which an oven bakes (cooked_dishes.dm).
// - Paper: rags, straw, flax tow and wood chips go in as fibre. Boiling the pot
//   over a fire turns the fibre, lye and water into paper pulp. Holding cloth and
//   clicking the pulp presses sheets; the cloth is kept.
// - Cloth: tailored clothes are bleached or dyed blue whole. The indigo vat needs
//   lye, not costly mordants, so weaving alone is enough for every blue here.
//   Strong lye eats wool and silk, so only linen is bleached.
// Lye also clears flax and hemp fibre faster in a retting trough
// (station_water.dm) and washes clothes by hand (laundry.dm).
//
// The input and output of hides, food and fibre are rows in processing_recipes.dm.

#define LYE_PIECE_LYE 0.5
#define LYE_PIECE_WATER 2
#define LYE_BATCH 5
#define LYE_GARMENT_LYE 2
#define LYE_GARMENT_WATER 10
#define LYE_GARMENT_TIME 60
#define LYE_FIBRE_PER_PIECE 4 // fibre and pulp units that one piece's lye and water cook
#define LYE_PULP_PER_SHEET 2
#define LYE_PRESS_TIME 50
#define LYE_TROUGH_CAPACITY 10
#define LYE_TROUGH_SOAK 100
#define LYE_WASH_COST 1
#define LYE_WASH_RESIST 35 // the same finish as lard soap
#define LYE_WASH_TICKS 3600

/datum/reagent/paper_fibre
	name = "Paper Fibre"
	id = "paper_fibre"
	description = "Torn rags, straw or wood chips. Boil it in a small pot with lye and water to make paper pulp."
	taste_description = "straw"
	reagent_state = SOLID
	color = "#B8A47A"

/datum/reagent/paper_pulp
	name = "Paper Pulp"
	id = "paper_pulp"
	description = "Fibre boiled soft in lye. Hold cloth and use it on the vessel to press sheets of paper."
	taste_description = "wet paper"
	reagent_state = LIQUID
	color = "#E4DCC4"

// ---- Shared checks ----

// The wait, as a proc so a test fixture can stand in for do_after.
/// Waits while this mob works at vessel for delay. Returns TRUE if not interrupted.
/mob/proc/lye_work_wait(delay, atom/vessel)
	return do_after(src, delay, vessel)

/// Returns TRUE when user holds W and can work it in this open vessel.
/obj/item/weapon/reagent_containers/glass/proc/lye_work_ready(obj/item/W, mob/living/user)
	if (QDELETED(src) || QDELETED(W) || !istype(user) || QDELETED(user) || user.incapacitated() || !reagents || !is_open_container())
		return FALSE
	if (W.loc != user || !user.item_is_in_hands(W) || !user.canUnEquip(W))
		return FALSE
	return loc == user || (isturf(loc) && within_reach(user, src))

/// Works W in this vessel for delay. Returns TRUE when nothing changed in the meantime.
/obj/item/weapon/reagent_containers/glass/proc/lye_work(obj/item/W, mob/living/user, delay)
	if (persistence_admission_blocked())
		return FALSE
	var/datum/admission = persistence_admission_identity
	var/datum/reagents/holder = reagents
	if (!user.lye_work_wait(delay, src) || persistence_admission_changed(admission))
		return FALSE
	return lye_work_ready(W, user) && reagents == holder

/// Returns how many pieces, up to wanted, the lye water in this vessel can treat.
/obj/item/weapon/reagent_containers/glass/proc/lye_pieces(wanted)
	return min(wanted, round(reagents.get_reagent_amount("lye") / LYE_PIECE_LYE), round(reagents.get_reagent_amount("water") / LYE_PIECE_WATER))

/// Uses up the lye and water for the given number of pieces.
/obj/item/weapon/reagent_containers/glass/proc/lye_spend(pieces)
	reagents.remove_reagent("lye", pieces * LYE_PIECE_LYE)
	reagents.remove_reagent("water", pieces * LYE_PIECE_WATER)

/// Gives user a finished thing, in a free hand or on the ground.
/proc/lye_give(mob/living/user, obj/item/made)
	if (!QDELETED(made))
		user.put_in_any_hand_if_possible(made)

// ---- Clicking a vessel (glass.dm) ----

/// Handles held item W used on this vessel for lye work. Returns TRUE when it was handled.
/obj/item/weapon/reagent_containers/glass/proc/lye_work_attackby(obj/item/W, mob/living/user)
	if (!istype(user) || !reagents || !is_open_container())
		return FALSE
	if (istype(W, /obj/item/stack/material/cloth) && reagents.get_reagent_amount("paper_pulp") >= LYE_PULP_PER_SHEET)
		press_paper(W, user)
		return TRUE
	if (reagents.get_reagent_amount("lye") <= 0 || reagents.get_reagent_amount("water") <= 0)
		return FALSE
	var/datum/processing_recipe/fibre = processing_recipe_for_input("paper pulp", W)
	if (fibre)
		add_paper_fibre(fibre, W, user)
		return TRUE
	var/datum/processing_recipe/row = processing_recipe_for_input("lye water", W)
	if (row)
		lye_soak(row, W, user)
		return TRUE
	var/obj/item/clothing/garment = W
	if (istype(garment) && garment.design_body)
		lye_vat(garment, user)
		return TRUE
	return FALSE

// ---- Hides and food ----

/// Soaks held W in the lye water for user, following row. Returns how many pieces were made.
/obj/item/weapon/reagent_containers/glass/proc/lye_soak(datum/processing_recipe/row, obj/item/W, mob/living/user)
	if (!lye_work_ready(W, user))
		return 0
	var/obj/item/stack/hides = W
	var/is_stack = istype(hides)
	if (is_stack && !user.hide_research_allowed(TRUE))
		return 0
	var/obj/item/weapon/reagent_containers/food/snacks/food = W
	if (istype(food) && (food.rotten || food.roasted))
		to_chat(user, SPAN_WARNING("Use fresh, uncooked food for this."))
		return 0
	if (lye_pieces(1) < 1)
		to_chat(user, SPAN_WARNING("Each piece needs [LYE_PIECE_LYE] units of lye and [LYE_PIECE_WATER] units of water."))
		return 0
	user.visible_message(SPAN_NOTICE("[user] lowers \the [W] into \the [src]."), SPAN_NOTICE("You soak \the [W] in the lye water."))
	if (!lye_work(W, user, row.delay))
		return 0
	var/count = lye_pieces(is_stack ? min(LYE_BATCH, hides.amount) : 1)
	if (count < 1)
		return 0
	var/path = row.output
	if (is_stack)
		if (!user.hide_research_allowed() || !hides.use(count))
			return 0
		lye_spend(count)
		lye_give(user, new path(get_turf(user), count, FALSE))
		to_chat(user, SPAN_NOTICE("The hair slips off [count] hide\s. Wash them next."))
		return count
	if (food.rotten || food.roasted)
		return 0
	lye_spend(1)
	var/obj/item/weapon/reagent_containers/food/snacks/made = new path(get_turf(user))
	lye_carry_over(food, made)
	user.drop_from_inventory(food)
	qdel(food)
	lye_give(user, made)
	to_chat(user, SPAN_NOTICE("You rinse the lye off and have [made]."))
	return 1

// Soaking makes old food no fresher and takes no poison out of it.
/// Copies the age, germs, poisons and radiation of food onto the food made from it.
/proc/lye_carry_over(obj/item/weapon/reagent_containers/food/snacks/food, obj/item/weapon/reagent_containers/food/snacks/made)
	made.radiation = food.radiation
	made.food_toxin_origin = food.food_toxin_origin
	made.salted_meat = food.salted_meat
	if (food.reagents && made.reagents)
		food.reagents.del_reagent("nutriment")
		food.reagents.del_reagent("protein")
		if (food.reagents.total_volume > 0)
			made.reagents.maximum_volume = max(made.reagents.maximum_volume, made.reagents.total_volume + food.reagents.total_volume)
			food.reagents.trans_to_holder(made.reagents, food.reagents.total_volume)
	if (food.decay > 0 && made.decay > 0)
		made.decaytimer = food.food_age() * made.decay / food.decay

/obj/item/weapon/reagent_containers/food/snacks/hominy
	name = "hominy"
	desc = "Corn kernels swollen and hulled in lye water. More filling than raw corn."
	icon = 'icons/obj/food/lye_food.dmi'
	icon_state = "hominy"
	filling_color = "#F0E2A8"
	center_of_mass = list("x"=17, "y"=11)
	nutriment_desc = list("corn" = 2)
	nutriment_amt = 2
	satisfaction = 4
	decay = 12*600

/obj/item/weapon/reagent_containers/food/snacks/cured_olives
	name = "cured olives"
	desc = "Olives with the bitterness drawn out in lye water. They keep for a long time."
	icon = 'icons/obj/food/lye_food.dmi'
	icon_state = "cured_olives"
	filling_color = "#6B7A2C"
	nutriment_desc = list("olives" = 1, "salt" = 1)
	nutriment_amt = 1
	satisfaction = 5
	decay = 180*600

/obj/item/weapon/reagent_containers/food/snacks/lutefisk
	name = "lutefisk"
	desc = "Dried fish soaked in lye water until it turned soft and clear as jelly."
	icon = 'icons/obj/food/lye_food.dmi'
	icon_state = "lutefisk"
	filling_color = "#E8E4C8"
	nutriment_desc = list("fish jelly" = 2)
	nutriment_amt = 3
	non_vegetarian = TRUE
	satisfaction = 6
	decay = 15*600

/obj/item/weapon/reagent_containers/food/snacks/rawpretzel
	name = "raw pretzel"
	desc = "A twist of dough dipped in lye water. Bake it in an oven or wood stove."
	icon = 'icons/obj/food/lye_food.dmi'
	icon_state = "rawpretzel"
	filling_color = "#E8D6A4"
	nutriment_desc = list("dough" = 1)
	nutriment_amt = 1
	satisfaction = -2
	decay = 25*600

/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/pretzel
	name = "pretzel"
	desc = "A twist of bread with a dark, glossy crust from its dip in lye water."
	icon = 'icons/obj/food/lye_food.dmi'
	icon_state = "pretzel"
	filling_color = "#7A3E14"
	nutriment_desc = list("pretzel" = 3)
	decay = 35*600
	rots = FALSE

// ---- Paper ----

/// Returns TRUE when this mob knows how to make paper, telling them when they do not.
/mob/living/proc/lye_paper_known()
	if (crafting_recipe_allowed(src, "/obj/item/weapon/paper"))
		return TRUE
	to_chat(src, SPAN_WARNING("You don't know how to make paper yet."))
	return FALSE

/// Tears up to LYE_BATCH pieces of held stack W into the vessel as paper fibre. Returns how many went in.
/obj/item/weapon/reagent_containers/glass/proc/add_paper_fibre(datum/processing_recipe/row, obj/item/stack/W, mob/living/user)
	if (!istype(W) || !lye_work_ready(W, user) || persistence_admission_blocked() || !user.lye_paper_known())
		return 0
	var/count = min(LYE_BATCH, W.amount, round(reagents.get_free_space() / row.amount))
	if (count < 1)
		to_chat(user, SPAN_WARNING("\The [src] needs room for [row.amount] units of fibre."))
		return 0
	var/what = W.name
	if (!W.use(count))
		return 0
	reagents.add_reagent(row.output, count * row.amount)
	var/fibre = reagents.get_reagent_amount("paper_fibre")
	to_chat(user, SPAN_NOTICE("You put [what] into \the [src]. Boiling all of its fibre takes [fibre * LYE_PIECE_LYE / LYE_FIBRE_PER_PIECE] units of lye and [fibre * LYE_PIECE_WATER / LYE_FIBRE_PER_PIECE] units of water in a small pot over a fire."))
	return count

// Called when a small pot finishes boiling (oven.dm), after its ash became lye.
/// Boils paper fibre, lye and water in these reagents into paper pulp. Returns the amount made.
/datum/reagents/proc/boil_paper_pulp()
	var/made = min(get_reagent_amount("paper_fibre"), get_reagent_amount("lye") * LYE_FIBRE_PER_PIECE / LYE_PIECE_LYE, get_reagent_amount("water") * LYE_FIBRE_PER_PIECE / LYE_PIECE_WATER)
	if (made <= 0)
		return 0
	remove_reagent("paper_fibre", made)
	remove_reagent("lye", made * LYE_PIECE_LYE / LYE_FIBRE_PER_PIECE)
	remove_reagent("water", made * LYE_PIECE_WATER / LYE_FIBRE_PER_PIECE)
	add_reagent("paper_pulp", made)
	return made

/// Tells players near where what became of the paper fibre in holder.
/proc/paper_pulp_notice(datum/reagents/holder, atom/where, made)
	if (!holder || !where)
		return
	if (made > 0)
		where.visible_message(SPAN_NOTICE("The fibre in \the [holder.my_atom] boils down to paper pulp. Use cloth on it to press paper."))
	if (holder.get_reagent_amount("paper_fibre") > 0)
		where.visible_message(SPAN_NOTICE("Some fibre is left in \the [holder.my_atom]. It needs more lye and water to boil."))

/// Presses up to LYE_BATCH sheets of paper from the pulp with held cloth. Returns how many were made.
/obj/item/weapon/reagent_containers/glass/proc/press_paper(obj/item/stack/material/cloth/W, mob/living/user)
	if (!lye_work_ready(W, user) || !user.lye_paper_known())
		return 0
	user.visible_message(SPAN_NOTICE("[user] spreads pulp from \the [src] over \the [W]."), SPAN_NOTICE("You spread the pulp over \the [W] and press it flat."))
	if (!lye_work(W, user, LYE_PRESS_TIME))
		return 0
	var/sheets = min(LYE_BATCH, round(reagents.get_reagent_amount("paper_pulp") / LYE_PULP_PER_SHEET))
	if (sheets < 1)
		return 0
	reagents.remove_reagent("paper_pulp", sheets * LYE_PULP_PER_SHEET)
	var/turf/site = get_turf(user)
	for (var/i = 1, i <= sheets, i++)
		new /obj/item/weapon/paper(site)
		note_craft_practice(user, "/obj/item/weapon/paper")
	to_chat(user, SPAN_NOTICE("You peel off [sheets] sheet\s of paper."))
	return sheets

// ---- Bleaching and the indigo vat ----

/// Returns the blues of the indigo vat, dye name to colour.
/proc/lye_vat_blues()
	return list("pale woad blue" = "#7890a8", "woad blue" = "#3e5a86", "indigo navy" = "#232f58")

/// Returns the fabric kind of garment, treating an older garment with none recorded as linen when it can be.
/proc/lye_garment_fabric(obj/item/clothing/garment)
	if (garment.design_fabric)
		return garment.design_fabric
	return tailoring_body_fits(garment.design_body, "cloth") ? "cloth" : "leather"

/// Returns the garment's colours after bleaching (dye null) or dyeing every part with dye.
/proc/lye_vat_colors(obj/item/clothing/garment, dye)
	var/list/colors = tailoring_colors(garment.design_body, garment.design_colors)
	if (!colors)
		return null
	for (var/i = 1, i <= colors.len, i++)
		colors[i] = dye ? lowertext(tailoring_tint(dye, lowertext(colors[i]))) : "#ffffff"
	return jointext(colors, "|")

/// Lets user bleach or dye held garment in the lye water. Returns TRUE when it was done.
/obj/item/weapon/reagent_containers/glass/proc/lye_vat(obj/item/clothing/garment, mob/living/human/user)
	if (!ishuman(user) || !lye_work_ready(garment, user) || !crafting_node_allowed_or_warn(user, "weaving"))
		return FALSE
	var/fabric = lye_garment_fabric(garment)
	if (fabric == "leather")
		to_chat(user, SPAN_WARNING("Lye would ruin leather."))
		return FALSE
	if (!lye_vat_filled())
		to_chat(user, SPAN_WARNING("Bleaching or dyeing a garment takes [LYE_GARMENT_LYE] units of lye and [LYE_GARMENT_WATER] units of water."))
		return FALSE
	var/list/options = list(picker_option("Bleach", "Takes the dye out of every part.", null, null, fabric == "cloth" ? null : "Lye strong enough to bleach would eat [fabric == "silk" ? "silk" : "wool"].", "bleach", list("#ffffff")))
	var/list/blues = lye_vat_blues()
	for (var/dye in blues)
		options += list(picker_option(capitalize(dye), "Dyes every part. Colours already in the cloth show through.", null, null, null, dye, list(blues[dye])))
	var/choice = pick_option(user, "What do you want to do with \the [garment]?", "Lye vat", options)
	return choice ? lye_vat_apply(garment, user, choice) : FALSE

/// Bleaches held garment (choice "bleach") or dyes it with the blue named by choice. Returns TRUE when it was done.
/obj/item/weapon/reagent_containers/glass/proc/lye_vat_apply(obj/item/clothing/garment, mob/living/user, choice)
	if (!lye_work_ready(garment, user) || !lye_vat_filled())
		return FALSE
	var/fabric = lye_garment_fabric(garment)
	var/list/blues = lye_vat_blues()
	if (choice == "bleach" ? fabric != "cloth" : (fabric == "leather" || !blues[choice]))
		return FALSE
	var/before = garment.design_colors
	var/after = lye_vat_colors(garment, choice == "bleach" ? null : blues[choice])
	if (!after || !tailoring_design_valid(garment.design_body, after, garment.design_pieces))
		return FALSE
	if (after == jointext(tailoring_colors(garment.design_body, before), "|"))
		to_chat(user, SPAN_NOTICE("\The [garment] has no dye to take out."))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] lowers \the [garment] into \the [src]."), SPAN_NOTICE("You work \the [garment] through the vat."))
	if (!lye_work(garment, user, LYE_GARMENT_TIME) || !lye_vat_filled() || garment.design_colors != before)
		return FALSE
	reagents.remove_reagent("lye", LYE_GARMENT_LYE)
	reagents.remove_reagent("water", LYE_GARMENT_WATER)
	garment.design_colors = after
	garment.tailoring_rebuild_after_load() // Redraws the design under any attachments and stains.
	to_chat(user, SPAN_NOTICE(choice == "bleach" ? "\The [garment] comes out white." : "\The [garment] comes out green and turns blue in the air."))
	return TRUE

/// Returns TRUE when the vessel holds enough lye water for one garment.
/obj/item/weapon/reagent_containers/glass/proc/lye_vat_filled()
	return reagents && reagents.get_reagent_amount("lye") >= LYE_GARMENT_LYE && reagents.get_reagent_amount("water") >= LYE_GARMENT_WATER

// ---- Washing clothes by hand (laundry.dm) ----

/// Spends lye from user's open vessel on a hand wash of garment. Returns TRUE when it was used.
/proc/lye_hand_wash(obj/item/clothing/garment, obj/item/vessel, mob/user)
	if (!istype(vessel, /obj/item/weapon/reagent_containers/glass) || !vessel.is_open_container() || !vessel.reagents || vessel.reagents.get_reagent_amount("lye") < LYE_WASH_COST)
		return FALSE
	vessel.reagents.remove_reagent("lye", LYE_WASH_COST)
	garment.apply_laundry_treatment(LYE_WASH_RESIST, LYE_WASH_TICKS)
	to_chat(user, SPAN_NOTICE("You scrub \the [garment] with lye from \the [vessel]. It should stay clean for longer."))
	return TRUE

// ---- Retting trough (station_water.dm) ----

/obj/structure/converter/retting_trough
	var/lye_store = 0 // Units of lye waiting for the next batches.

/// Pours lye from open container O into the trough. Returns TRUE when some went in.
/obj/structure/converter/retting_trough/proc/pour_lye(obj/item/O, mob/user)
	var/obj/item/weapon/reagent_containers/C = O
	if (!istype(C) || !C.is_open_container() || !C.reagents)
		return FALSE
	var/amount = min(C.reagents.get_reagent_amount("lye"), LYE_TROUGH_CAPACITY - lye_store)
	if (amount <= 0)
		return FALSE
	C.reagents.remove_reagent("lye", amount)
	lye_store += amount
	to_chat(user, SPAN_NOTICE("You pour lye into \the [src]. It holds [round(lye_store, 0.1)] units, and each batch uses [LYE_PIECE_LYE]."))
	return TRUE

/// Shortens the soak of the batch just loaded when the trough holds enough lye.
/obj/structure/converter/retting_trough/proc/quicken_with_lye()
	if (!filled || !soak_timer || lye_store < LYE_PIECE_LYE)
		return FALSE
	lye_store -= LYE_PIECE_LYE
	deltimer(soak_timer)
	soak_timer = null
	queue_retting_batch(LYE_TROUGH_SOAK)
	return TRUE

/// Tells user how much lye the trough holds and what it does.
/obj/structure/converter/retting_trough/proc/examine_lye(mob/user)
	if (lye_store >= LYE_PIECE_LYE)
		to_chat(user, SPAN_NOTICE("It holds [round(lye_store, 0.1)] units of lye. A batch uses [LYE_PIECE_LYE] and soaks in [LYE_TROUGH_SOAK / 10] seconds."))
	else
		to_chat(user, SPAN_NOTICE("Lye poured in makes the fibre soak faster."))

#undef LYE_PIECE_LYE
#undef LYE_PIECE_WATER
#undef LYE_BATCH
#undef LYE_GARMENT_LYE
#undef LYE_GARMENT_WATER
#undef LYE_GARMENT_TIME
#undef LYE_FIBRE_PER_PIECE
#undef LYE_PULP_PER_SHEET
#undef LYE_PRESS_TIME
#undef LYE_TROUGH_CAPACITY
#undef LYE_TROUGH_SOAK
#undef LYE_WASH_COST
#undef LYE_WASH_RESIST
#undef LYE_WASH_TICKS
