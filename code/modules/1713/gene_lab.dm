// Genetic engineering and gene editing (docs/genetics-plan.md phase 6).
//
// Genetic Engineering (Agriculture, era 8) gives the gene lab bench, the gene
// gun, gene cartridges, broad-spectrum herbicide and the DNA analyzer:
// - Load empty gene cartridges into a cabled gene lab bench, then use a donor
//   on it: compost (soil bacteria) for the pest toxin or herbicide tolerance,
//   agave or peyote seed for drought tolerance, seed of a tundra crop for cold
//   tolerance, carrot or pumpkin seed for vitamin enrichment, raw fish for
//   fast-growing fish. The bench uses up one donor and fills one cartridge.
// - Load a cartridge into the gene gun and fire it at a seed pile: one seed of
//   the pile takes the trait (code/__defines/crop_genetics.dm GM_*), or fire a
//   fast-fish cartridge at a stocked fish pen. A miss wastes the cartridge,
//   never the seed. Farming skill steadies the aim.
// - Engineered seed keeps its traits when its own seed is saved; crossed by
//   the pollinating brush, each trait passes to the cross half the time.
// - Broad-spectrum herbicide (glyphosate) kills the wild growth on a tile and
//   every sown crop there too, except crops with herbicide tolerance.
// Gene Editing (era 9): use a seed pile on the bench to raise one trait of one
// seed by 1, up to 5, with no donor and no cartridge.
//
// Nothing ticks: the bench works only while someone stands at it.

#define GENE_LAB_POWER 8
#define GENE_LAB_TIME 150
#define GENE_EDIT_TIME 100
#define GENE_LAB_CARTRIDGES 5
#define GENE_GUN_BASE_CHANCE 50
#define GENE_GUN_SKILL_CHANCE 40
#define GLYPHOSATE_DOSE 2
#define GENE_TRAIT_FISH "fast-growing fish"
#define CROP_GENE_EDIT_MAX 5

/// Returns the gene flag bit for the named trait, or null for an unknown trait.
/proc/gene_trait_flag(trait)
	switch (trait)
		if ("pest toxin")
			return GM_BT
		if ("herbicide tolerance")
			return GM_HERBICIDE
		if ("drought tolerance")
			return GM_DROUGHT
		if ("cold tolerance")
			return GM_COLD
		if ("vitamin enrichment")
			return GM_VITAMIN
	return 0

// Short words added to the strain's name for each trait.
/// Returns the short tag text shown for the named gene trait.
/proc/gene_trait_tag(trait)
	switch (trait)
		if ("pest toxin")
			return "Bt"
		if ("herbicide tolerance")
			return "HT"
		if ("drought tolerance")
			return "DT"
		if ("cold tolerance")
			return "CT"
		if ("vitamin enrichment")
			return "VE"
	return "GM"

// The traits a donor item can give. A list: a compost donor offers two.
/// Returns the list of gene traits a donor item can supply, or an empty list if it is not a valid donor.
/proc/gene_donor_traits(obj/item/I)
	. = list()
	if (istype(I, /obj/item/weapon/reagent_containers/food/snacks/poo/fertilizer))
		return list("pest toxin", "herbicide tolerance")
	if (istype(I, /obj/item/weapon/reagent_containers/food/snacks/rawfish))
		return fish_pen_stock_ok(I) ? list(GENE_TRAIT_FISH) : list()
	if (!istype(I, /obj/item/stack/farming/seeds))
		return
	if (istype(I, /obj/item/stack/farming/seeds/agave) || istype(I, /obj/item/stack/farming/seeds/peyote))
		return list("drought tolerance")
	if (istype(I, /obj/item/stack/farming/seeds/carrot) || istype(I, /obj/item/stack/farming/seeds/pumpkin))
		return list("vitamin enrichment")
	var/obj/item/stack/farming/seeds/S = I
	var/plantpath = text2path("/obj/structure/farming/plant/[S.plant]")
	if (ispath(plantpath, /obj/structure/farming/plant) && !ispath(plantpath, /obj/structure/farming/plant/tree))
		var/obj/structure/farming/plant/probe = plantpath
		var/list/plant_biomes = initial(probe.biomes)
		if (islist(plant_biomes) && ("tundra" in plant_biomes))
			return list("cold tolerance")

// ---- gene lab bench ----------------------------------------------------------

/obj/structure/gene_lab
	name = "gene lab bench"
	desc = "A laboratory bench with a thermal cycler, a tube rack and pipettes. Cabled to power, it reads a donor's DNA into gene cartridges for the gene gun, and in skilled hands edits seed directly. Load it with empty gene cartridges, then use a donor on it."
	icon = 'icons/obj/genetics.dmi'
	icon_state = "gene_lab"
	density = TRUE
	anchored = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	flammable = TRUE
	powerneeded = GENE_LAB_POWER
	var/cartridges = 0 // empty cartridges loaded
	var/tmp/busy = FALSE

/obj/structure/gene_lab/examine(mob/user, distance)
	..()
	to_chat(user, SPAN_NOTICE("It holds [cartridges] empty gene cartridge[cartridges == 1 ? "" : "s"] (room for [GENE_LAB_CARTRIDGES])."))
	if (!anchored)
		to_chat(user, SPAN_NOTICE("Fix it in place with a wrench and cable it to power to use it."))

/obj/structure/gene_lab/update_icon()
	icon_state = busy ? "gene_lab_on" : "gene_lab"

/// Returns TRUE when the gene lab draws power from its cable.
/obj/structure/gene_lab/proc/gene_lab_power_on()
	return draw_cable_power() ? TRUE : FALSE

/// Releases the power the gene lab was drawing.
/obj/structure/gene_lab/proc/release_power()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)

/// Returns TRUE when the lab can start work for user, checking it is idle, anchored, unlocked by node and powered.
/obj/structure/gene_lab/proc/ready(mob/user, node)
	if (busy)
		to_chat(user, SPAN_WARNING("\The [src] is already running."))
		return FALSE
	if (!anchored)
		to_chat(user, SPAN_WARNING("Fix \the [src] in place with a wrench first."))
		return FALSE
	if (ishuman(user) && !crafting_node_allowed_or_warn(user, node))
		return FALSE
	if (!gene_lab_power_on())
		to_chat(user, SPAN_WARNING("\The [src] has no power. Cable it to a working grid."))
		return FALSE
	return TRUE

// One timed run with the bench lit. TRUE when it finished.
/// Runs the bench for delay while user works, marking it busy. Returns TRUE when not interrupted.
/obj/structure/gene_lab/proc/run_bench(mob/user, delay)
	busy = TRUE
	update_icon()
	. = do_after(user, delay, src) && gene_lab_power_on()
	busy = FALSE
	update_icon()
	release_power()

/obj/structure/gene_lab/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/gene_cartridge))
		var/obj/item/gene_cartridge/C = W
		if (C.trait)
			to_chat(user, SPAN_WARNING("That cartridge is already filled. Load it into a gene gun."))
			return TRUE
		if (cartridges >= GENE_LAB_CARTRIDGES)
			to_chat(user, SPAN_WARNING("\The [src] holds no more cartridges."))
			return TRUE
		cartridges++
		qdel(C)
		to_chat(user, SPAN_NOTICE("You load an empty gene cartridge into \the [src]."))
		return TRUE
	if (istype(W, /obj/item/stack/farming/seeds) && user.a_intent == I_HELP && ishuman(user) && crafting_node_allowed(user, "gene_editing"))
		gene_edit(W, user)
		return TRUE
	var/list/traits = gene_donor_traits(W)
	if (traits.len)
		make_cartridge(W, user, traits)
		return TRUE
	return ..()

// Reads a donor into a cartridge. Returns the cartridge or null.
/// Reads a gene from donor into a cartridge for user, choosing from traits. Returns the cartridge, or null.
/obj/structure/gene_lab/proc/make_cartridge(obj/item/donor, mob/user, list/traits)
	if (!ready(user, "genetic_engineering"))
		return null
	if (cartridges <= 0)
		to_chat(user, SPAN_WARNING("Load an empty gene cartridge into \the [src] first."))
		return null
	var/trait = traits[1]
	if (traits.len > 1)
		trait = player_input(user, "Which gene do you take from \the [donor]?", "Gene lab", traits[1], "anything", traits, TRUE)
		if (!trait || !(trait in traits))
			return null
	to_chat(user, SPAN_NOTICE("You start reading the [trait] gene from \the [donor]."))
	if (!run_bench(user, GENE_LAB_TIME) || QDELETED(donor) || cartridges <= 0)
		return null
	return finish_cartridge(donor, trait, user)

// The bench's result: one donor used, one cartridge filled.
/// Consumes donor and creates a gene cartridge holding trait. Returns the cartridge.
/obj/structure/gene_lab/proc/finish_cartridge(obj/item/donor, trait, mob/user)
	if (istype(donor, /obj/item/stack))
		var/obj/item/stack/S = donor
		S.use(1)
	else
		qdel(donor)
	cartridges--
	var/obj/item/gene_cartridge/C = new(get_turf(src))
	C.fill(trait)
	if (user)
		to_chat(user, SPAN_NOTICE("\The [src] chimes: a [trait] gene cartridge is ready."))
	return C

// Gene editing: one seed of the pile gains a point in a chosen trait.
/// Lets user choose a trait to edit on seed stack S. Returns the edited seeds, or null.
/obj/structure/gene_lab/proc/gene_edit(obj/item/stack/farming/seeds/S, mob/user)
	if (!ready(user, "gene_editing"))
		return null
	var/list/traits = crop_gene_traits()
	var/list/open = list()
	for (var/trait in traits)
		if (S.vars[traits[trait]] < CROP_GENE_EDIT_MAX)
			open += trait
	if (!open.len)
		to_chat(user, SPAN_WARNING("Every trait of that seed is already at its best."))
		return null
	var/trait = player_input(user, "Which trait do you edit?", "Gene editing", open[1], "anything", open, TRUE)
	if (!trait || !(trait in open))
		return null
	if (!run_bench(user, GENE_EDIT_TIME) || QDELETED(S))
		return null
	return finish_edit(S, trait, user)

/// Raises the trait of one seed from S by a step. Returns the edited seeds, or null.
/obj/structure/gene_lab/proc/finish_edit(obj/item/stack/farming/seeds/S, trait, mob/user)
	var/obj/item/stack/farming/seeds/one = S.amount > 1 ? S.split(1) : S
	if (!one)
		return null
	var/field = crop_gene_traits()[trait]
	if (!field || one.vars[field] >= CROP_GENE_EDIT_MAX)
		return null
	one.vars[field]++
	one.strain_purity = 0
	if (!one.strain_name)
		one.strain_name = "edited [one.plant]"
	one.update_strain_name()
	one.forceMove(get_turf(src))
	if (user)
		to_chat(user, SPAN_NOTICE("You edit one seed: its [trait] is better by one."))
	return one

// ---- cartridges and the gene gun ---------------------------------------------

/obj/item/gene_cartridge
	name = "empty gene cartridge"
	desc = "A short plastic tube for the gene gun. Load it into a gene lab bench, then read a donor's DNA into it."
	icon = 'icons/obj/genetics.dmi'
	icon_state = "gene_cartridge_empty"
	w_class = ITEM_SIZE_TINY
	var/trait = null

/// Fills the cartridge with new_trait and renames it.
/obj/item/gene_cartridge/proc/fill(new_trait)
	trait = new_trait
	name = "gene cartridge ([trait])"
	desc = "A short plastic tube coated inside with gold dust carrying the [trait] gene. Load it into a gene gun."
	icon_state = "gene_cartridge"

/obj/item/gene_cartridge/after_load()
	..()
	if (trait)
		fill(trait)

/obj/item/gene_gun
	name = "gene gun"
	desc = "A hand-held biolistic gun. A puff of helium drives gold dust carrying a gene into living cells. Load a gene cartridge, then fire it at a seed pile, or a fast-fish cartridge at a stocked fish pen."
	icon = 'icons/obj/genetics.dmi'
	icon_state = "gene_gun"
	w_class = ITEM_SIZE_SMALL
	var/obj/item/gene_cartridge/loaded = null // carried

/obj/item/gene_gun/examine(mob/user, distance)
	..()
	to_chat(user, SPAN_NOTICE(loaded ? "It is loaded with \a [loaded]." : "It is not loaded."))

/obj/item/gene_gun/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/gene_cartridge))
		var/obj/item/gene_cartridge/C = W
		if (!C.trait)
			to_chat(user, SPAN_WARNING("That cartridge is empty. Fill it at a gene lab bench."))
			return TRUE
		if (loaded)
			to_chat(user, SPAN_WARNING("\The [src] is already loaded."))
			return TRUE
		if (!user.drop_from_inventory(C, src))
			return TRUE
		loaded = C
		to_chat(user, SPAN_NOTICE("You load \the [C] into \the [src]."))
		return TRUE
	return ..()

/obj/item/gene_gun/attack_self(mob/user)
	if (!loaded)
		return
	loaded.forceMove(get_turf(user))
	user.put_in_hands(loaded)
	to_chat(user, SPAN_NOTICE("You take \the [loaded] out of \the [src]."))
	loaded = null

/obj/item/gene_gun/afterattack(atom/A, mob/user, proximity)
	if (!proximity)
		return
	if (istype(A, /obj/item/stack/farming/seeds) || istype(A, /obj/structure/fish_pen))
		fire_at(A, user)

/// Returns the chance that user hits their aim with the gene gun, improved by farming skill.
/obj/item/gene_gun/proc/aim_chance(mob/user)
	return GENE_GUN_BASE_CHANCE + GENE_GUN_SKILL_CHANCE * clamp(harvest_skill_user_bonus(user, "farming"), 0, 1)

// Fires the loaded cartridge at A. Returns the changed seed or pen, or null.
/// Fires the loaded cartridge at A for user. Returns the result, or null when it cannot fire.
/obj/item/gene_gun/proc/fire_at(atom/A, mob/user, hit = null)
	if (!loaded)
		to_chat(user, SPAN_WARNING("\The [src] is not loaded."))
		return null
	if (ishuman(user) && !crafting_node_allowed_or_warn(user, "genetic_engineering"))
		return null
	var/trait = loaded.trait
	var/is_fish = trait == GENE_TRAIT_FISH
	if (is_fish != istype(A, /obj/structure/fish_pen))
		to_chat(user, SPAN_WARNING(is_fish ? "A fish gene is for a fish pen's brood." : "That gene is for seed."))
		return null
	if (is_fish)
		var/obj/structure/fish_pen/P = A
		if (P.stock <= 0)
			to_chat(user, SPAN_WARNING("\The [P] has no fish to take the gene."))
			return null
	if (isnull(hit))
		hit = prob(aim_chance(user))
	QDEL_NULL(loaded)
	playsound(get_turf(src), 'sound/effects/smoke.ogg', 20, TRUE)
	if (!hit)
		to_chat(user, SPAN_WARNING("The shot misses the cells. The cartridge is spent."))
		return null
	if (is_fish)
		var/obj/structure/fish_pen/P = A
		P.fast_fish = TRUE
		to_chat(user, SPAN_NOTICE("The gene takes in the brood of \the [P]. Its fish will breed faster."))
		return P
	var/obj/item/stack/farming/seeds/S = A
	return gene_insert(S, trait, user)

// One seed of S takes trait. Returns that seed.
/// Inserts the named trait gene into one seed from stack S and returns the modified seed, or null on failure. Messages user if the seed already has it.
/proc/gene_insert(obj/item/stack/farming/seeds/S, trait, mob/user)
	var/flag = gene_trait_flag(trait)
	if (!istype(S) || !flag)
		return null
	if (S.gene_flags & flag)
		if (user)
			to_chat(user, SPAN_NOTICE("That seed already carries the gene. The cartridge is spent."))
		return S
	var/obj/item/stack/farming/seeds/one = S.amount > 1 ? S.split(1) : S
	if (!one)
		return null
	one.gene_flags |= flag
	one.strain_purity = 0
	one.strain_named = FALSE
	var/base = one.strain_name ? one.strain_name : "common [one.plant]"
	one.strain_name = copytext("[base] [gene_trait_tag(trait)]", 1, 65)
	one.update_strain_name()
	if (one != S)
		one.forceMove(get_turf(S))
	if (user)
		to_chat(user, SPAN_NOTICE("The gene takes in one seed: [one.strain_name]. Sow it and save its seed."))
	return one

// ---- fish pen ----------------------------------------------------------------

/obj/structure/fish_pen
	var/fast_fish = FALSE // engineered brood: breeds twice as fast (fish_pen.dm)

/// Returns how many breeding steps the pen takes per cycle.
/obj/structure/fish_pen/proc/fish_breed_step()
	return fast_fish ? 2 : 1

// ---- broad-spectrum herbicide ------------------------------------------------

/datum/reagent/toxin/glyphosate
	name = "Glyphosate"
	id = "glyphosate"
	description = "A broad-spectrum weed killer. Sprayed on a tile it kills everything green there, sown crops too, except crops engineered to tolerate it."
	taste_description = "bitter chemicals"
	color = "#9CB4A0"
	strength = 2

/datum/chemical_reaction/glyphosate
	name = "Glyphosate"
	id = "glyphosate"
	result = "glyphosate"
	required_reagents = list("phosphorus" = 1, "ammonia" = 1, "ethanoic_acid" = 1)
	result_amount = 2
	required_node = "genetic_engineering"

/datum/chemical_reaction/glyphosate/can_happen(datum/reagents/holder)
	return ..() && controlled_reaction_site(holder)

/obj/item/weapon/reagent_containers/glass/farm_chemical/glyphosate
	name = "broad-spectrum herbicide jug"
	desc = "A metal can for glyphosate. Fill it from the chemistry bench and use it on a tile to kill everything growing there, except crops engineered to tolerate it."
	icon_state = "herbicide_jug"

// Kills the wild growth and every sown crop without herbicide tolerance on T.
/// Kills wild plants on turf T that lack herbicide tolerance. Returns the number removed.
/proc/glyphosate_turf(turf/T)
	. = 0
	if (!T)
		return
	for (var/atom/movable/A in storey_contents_at(T, 0))
		if (istype(A, /obj/structure/farming/plant))
			var/obj/structure/farming/plant/P = A
			if (P.vstatic || (P.gene_flags & GM_HERBICIDE))
				continue
			if (P.wild)
				qdel(P)
				.++
			else if (P.stage <= P.readyStageMax)
				P.set_dead("withered")
				.++
		else if (herbicide_target(A))
			qdel(A)
			.++

// green_revolution.dm farm_chemical_treat_turf. Returns the units used.
/// Applies glyphosate from reagents R to turf T if it kills anything. Returns the dose used, or 0.
/proc/glyphosate_treat_turf(turf/T, datum/reagents/R)
	if (!T || !R || !R.has_reagent("glyphosate", GLYPHOSATE_DOSE) || !glyphosate_turf(T))
		return 0
	R.remove_reagent("glyphosate", GLYPHOSATE_DOSE)
	return GLYPHOSATE_DOSE

/// Returns TRUE when reagents R hold at least one dose of glyphosate.
/proc/holds_glyphosate(datum/reagents/R)
	return R && R.has_reagent("glyphosate", GLYPHOSATE_DOSE)

#undef GENE_LAB_POWER
#undef GENE_LAB_TIME
#undef GENE_EDIT_TIME
#undef GENE_LAB_CARTRIDGES
#undef GENE_GUN_BASE_CHANCE
#undef GENE_GUN_SKILL_CHANCE
#undef GLYPHOSATE_DOSE
#undef GENE_TRAIT_FISH
#undef CROP_GENE_EDIT_MAX
