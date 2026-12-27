// Crop genetics (docs/genetics-plan.md): seed selection (phase 1), the
// landraces of the lands (phase 2), Mendel's crosses with blight (phase 3) and
// hybrid seed and mutation breeding (phase 5), and the engineered traits
// of the gene lab (phase 6, gene_lab.dm: gene_flags).
//
// A seed stack, the crop grown from it and a hydroponics tray may carry a
// strain: a name and four traits from 0 to 5. Seed with no strain is a
// landrace with every trait 0 and behaves exactly as before.
//
// - Yield: each point is a 16% chance of one more unit of crop at harvest
//   (about 8% more crop per point on an ordinary harvest).
// - Vigour: each point counts as 10 more soil nutrition when the crop rolls to
//   grow, so it grows on poorer soil as if it were fed.
// - Hardiness: each point saves 8% of the water the crop loses to the weather.
// - Resistance: each point is a 15% chance that mice pass the ripe crop by.
//
// Nothing ticks. Traits are read on steps the crop already takes (sowing,
// growth, harvest, a mouse's visit). Seed of different strains never merges
// (stack_compatible) and a split stack keeps its strain on both halves.
//
// Selection: when a farmer harvests a crop that grew on fed soil and was kept
// watered, there is a chance, better with farming skill, that the seed they
// keep is improved by one point in a trait. A starved crop can lose a point.
// Selection alone raises a trait to 2, or to 3 with Advanced Agriculture.
// The first improvement names the strain after the farmer; a pen can rename a
// strain's seed once.
//
// Landraces: on each Earth land, seed found wild (foraging, a bush) and the
// wild crops that grow there carry that land's own strain, named for the land
// with one trait at 1. Gaia and the older maps have none, so a farmer who wants
// a hardier wheat or a tougher potato has to bring the seed home.
//
// Mendelian Genetics (Agriculture, era 4) gives the pollinating brush, the
// breeder's notebook and Bordeaux mixture:
// - Brush a flowering crop to gather its pollen, then a flowering crop of the
//   same kind and another strain: that crop's seed is a cross, each trait from
//   one parent at random, sometimes one better where both parents share it,
//   up to 4.
// - The notebook used on a crop or seed reads its strain exactly.
// - A crop bred to hardiness 4 or more grows one season more (frost-hardy).
// - Blight: a crop with resistance 0 or 1 can rarely catch blight as it grows.
//   A blighted crop stops growing, dies after a few minutes and passes the
//   blight to the crops beside it of the very same strain; other strains stop
//   it, and resistance can shake it off. Bordeaux mixture sprayed on a crop
//   cures it and keeps blight off for the rest of its life.
//
// Hybrid Seed (Agriculture, era 6): a strain kept pure (its own seed, no cross)
// for 3 harvests is an inbred line. A farmer who knows Hybrid Seed crossing two
// inbred lines gets F1 hybrid seed: every trait 1 better than the better parent,
// up to 5. Seed saved from an F1 crop does not breed true: every trait falls by
// 1 or 2. Fresh hybrid seed comes only from whoever keeps the two lines.
// Mutation Breeding (Agriculture, era 7): a crop grown on irradiated ground (or
// from seed left beside a radioactive source) and harvested by a farmer who knows it gives mutant
// seed: each trait shifts by up to 2 either way, and now and then the seed is
// sterile and none is kept.

#define CROP_GENE_MAX 5
#define CROP_SELECTION_CAP 2
#define CROP_SELECTION_CAP_ADVANCED 3
#define CROP_SELECTION_BASE_CHANCE 15
#define CROP_SELECTION_SKILL_CHANCE 30
#define CROP_SELECTION_FED 80
#define CROP_DRIFT_STARVED 40
#define CROP_DRIFT_CHANCE 10
#define CROP_YIELD_EXTRA_CHANCE 16
#define CROP_VIGOUR_NUTRITION 10
#define CROP_HARDINESS_WATER_SAVING 0.08
#define CROP_RESISTANCE_CHANCE 15
#define CROP_STRAIN_NAME_MAX 32
#define CROP_CROSS_CAP 4
#define CROP_CROSS_BOOST_CHANCE 20
#define CROP_HARDY_SEASON 4
#define CROP_BLIGHT_CHANCE 0.02 // percent per growth step, resistance 0
#define CROP_BLIGHT_STEPS 3
#define CROP_BLIGHT_COLOR "#a89a6a"
#define BORDEAUX_DOSE 2
#define CROP_PURE_LINE 3
#define CROP_MUTATION_RADIATION 5
#define CROP_MUTATION_STERILE 15

/obj/item/stack/farming/seeds
	var/strain_name = null
	var/strain_named = FALSE // renamed with a pen; a strain is renamed once
	var/gene_yield = 0
	var/gene_vigour = 0
	var/gene_hardiness = 0
	var/gene_resistance = 0
	var/strain_purity = 0 // harvests kept pure since the last cross, up to 3
	var/strain_hybrid = FALSE // F1 hybrid seed: it does not breed true
	var/gene_flags = 0 // engineered traits, GM_* (code/__defines/crop_genetics.dm)

/obj/structure/farming/plant
	var/strain_name = null
	var/strain_named = FALSE
	var/gene_yield = 0
	var/gene_vigour = 0
	var/gene_hardiness = 0
	var/gene_resistance = 0
	var/strain_purity = 0 // harvests kept pure since the last cross, up to 3
	var/strain_hybrid = FALSE // F1 hybrid seed: it does not breed true
	var/gene_flags = 0 // engineered traits, GM_* (code/__defines/crop_genetics.dm)
	var/list/pollen = null // list(crop, strain name, yield, vigour, hardiness, resistance) brushed on
	var/blighted = FALSE
	var/blight_steps = 0
	var/blight_proof = FALSE // sprayed with Bordeaux mixture
	var/tmp/mutant_sterile = FALSE // an irradiated harvest that set no seed
	var/tmp/list/produce_before = null // vitamin enrichment: produce already here at harvest

/obj/structure/hydroponics_tray
	var/strain_name = null
	var/strain_named = FALSE
	var/gene_yield = 0
	var/gene_vigour = 0
	var/gene_hardiness = 0
	var/gene_resistance = 0
	var/strain_purity = 0 // harvests kept pure since the last cross, up to 3
	var/strain_hybrid = FALSE // F1 hybrid seed: it does not breed true
	var/gene_flags = 0 // engineered traits, GM_* (code/__defines/crop_genetics.dm)

// ---- shared helpers ----------------------------------------------------------

// Trait name -> var. A proc, not a global, so nothing is added to the world's
// global initialiser.
/// Returns the crop gene traits with the variable that holds each.
/proc/crop_gene_traits()
	return list("yield" = "gene_yield", "vigour" = "gene_vigour", "hardiness" = "gene_hardiness", "resistance" = "gene_resistance")

/// Returns the names of the variables that make up a crop strain.
/proc/crop_gene_fields()
	return list("strain_name", "strain_named", "gene_yield", "gene_vigour", "gene_hardiness", "gene_resistance", "strain_purity", "strain_hybrid", "gene_flags")

/// Copies the crop strain from one object to another.
/proc/crop_genes_copy(datum/from, datum/to_thing)
	if (!from || !to_thing)
		return
	for (var/field in crop_gene_fields())
		to_thing.vars[field] = from.vars[field]

/// Clears the crop strain information on D.
/proc/crop_genes_clear(datum/D)
	if (!D)
		return
	D.vars["strain_name"] = null
	D.vars["strain_named"] = FALSE
	D.vars["strain_purity"] = 0
	D.vars["strain_hybrid"] = FALSE
	D.vars["gene_flags"] = 0
	for (var/trait in crop_gene_traits())
		D.vars[crop_gene_traits()[trait]] = 0

/// Returns TRUE when A and B carry the same crop strain.
/proc/crop_genes_same(datum/A, datum/B)
	if (!A || !B)
		return FALSE
	for (var/field in crop_gene_fields())
		if (A.vars[field] != B.vars[field])
			return FALSE
	return TRUE

/// Returns the total of all gene trait points on D.
/proc/crop_gene_total(datum/D)
	. = 0
	var/list/traits = crop_gene_traits()
	for (var/trait in traits)
		. += D.vars[traits[trait]]

// Raises one random trait that is below cap. Returns the trait's name or null.
/// Raises one gene trait on D that is below cap by a point.
/proc/crop_gene_raise(datum/D, cap)
	var/list/traits = crop_gene_traits()
	var/list/open = list()
	for (var/trait in traits)
		if (D.vars[traits[trait]] < min(cap, CROP_GENE_MAX))
			open += trait
	if (!open.len)
		return null
	var/trait = pick(open)
	D.vars[traits[trait]]++
	return trait

// Lowers one random trait above 0. Returns the trait's name or null.
/// Lowers one gene trait on D that is above zero by a point.
/proc/crop_gene_lower(datum/D)
	var/list/traits = crop_gene_traits()
	var/list/held = list()
	for (var/trait in traits)
		if (D.vars[traits[trait]] > 0)
			held += trait
	if (!held.len)
		return null
	var/trait = pick(held)
	D.vars[traits[trait]]--
	return trait

// How far selection alone can raise a trait for this farmer.
/// Returns the selection cap for user, higher with advanced agriculture.
/proc/crop_selection_cap(mob/user)
	if (user && crafting_node_allowed(user, "advanced_agriculture"))
		return CROP_SELECTION_CAP_ADVANCED
	return CROP_SELECTION_CAP

/// Returns a default strain name for cropname, based on user's name.
/proc/crop_default_strain_name(mob/user, cropname)
	var/who = "Common"
	if (user && user.real_name)
		var/list/parts = splittext(user.real_name, " ")
		if (parts.len && parts[1])
			who = "[parts[1]]'s"
	return "[who] [cropname]"

// Seed selection at harvest. well_grown: fed and watered; starved: poor soil.
// Changes D's own genes, which the harvest's seed then copies.
/// Selects seed from D for user, possibly improving a trait, depending on bonus and how well the crop grew. Returns the result.
/proc/crop_select_seed(datum/D, mob/user, bonus, well_grown, starved, cropname)
	if (!D)
		return null
	if (well_grown)
		if (!prob(CROP_SELECTION_BASE_CHANCE + CROP_SELECTION_SKILL_CHANCE * clamp(bonus, 0, 1)))
			return null
		var/trait = crop_gene_raise(D, crop_selection_cap(user))
		if (!trait)
			return null
		if (!D.vars["strain_name"])
			D.vars["strain_name"] = crop_default_strain_name(user, cropname)
		if (user)
			to_chat(user, SPAN_NOTICE("You keep back the seed of the best plants. This seed should do better for its [trait]."))
		return trait
	if (starved && prob(CROP_DRIFT_CHANCE))
		var/lost = crop_gene_lower(D)
		if (lost && user)
			to_chat(user, SPAN_WARNING("The starved crop gives poor seed. Its [lost] has slipped."))
		return lost
	return null

// Seed from a harvest, carrying source's strain, topping up matching piles.
/// Creates amount seeds of seedpath at target carrying source's strain, unless the source is sterile.
/proc/crop_spawn_seeds(seedpath, atom/target, amount, datum/source = null)
	if (!seedpath || !target || amount <= 0)
		return null
	if (source && ("mutant_sterile" in source.vars) && source.vars["mutant_sterile"])
		return null
	var/obj/item/stack/farming/seeds/S = new seedpath(target, amount, FALSE)
	if (source)
		crop_genes_copy(source, S)
	S.update_strain_name()
	if (!S.can_stack)
		return S
	for (var/obj/item/stack/farming/seeds/other in target)
		if (other == S || QDELETED(other) || other.type != S.type)
			continue
		S.merge(other)
		if (QDELETED(S))
			return other
	return S

/// Returns a descriptive word for a gene value.
/proc/crop_gene_word(value)
	switch (value)
		if (0)
			return "ordinary"
		if (1 to 2)
			return "good"
		if (3 to 4)
			return "excellent"
	return "outstanding"

// What a farmer can tell about a strain, by farming skill.
/// Returns lines describing D's strain, detail depending on skill.
/proc/crop_strain_lines(datum/D, skill)
	. = list()
	if (!D)
		return
	if (istype(D, /obj/structure/farming/plant))
		var/obj/structure/farming/plant/P = D
		if (P.blighted)
			. += "<span class='warning'>Its leaves are spotted brown with blight.</span>"
		else if (P.blight_proof)
			. += "It has been sprayed with Bordeaux mixture against blight."
		if (P.pollen)
			. += "Its flowers have been dusted with pollen from another strain."
	var/strain = D.vars["strain_name"]
	var/total = crop_gene_total(D)
	if (!strain && !total && !D.vars["gene_flags"])
		if (skill >= 1.6)
			. += "It is a common, unimproved strain."
		return
	. += "Strain: <b>[strain ? strain : "unnamed"]</b>."
	var/list/engineered = crop_gm_names(D.vars["gene_flags"])
	if (engineered.len)
		. += "Engineered: [jointext(engineered, ", ")]."
	if (skill < 1.6)
		return
	var/list/traits = crop_gene_traits()
	var/list/parts = list()
	for (var/trait in traits)
		var/value = D.vars[traits[trait]]
		if (skill >= 2.2)
			parts += "[trait] [value]"
		else if (value > 0)
			parts += "[crop_gene_word(value)] [trait]"
	if (skill >= 2.2)
		. += "Bred for [jointext(parts, ", ")] (of [CROP_GENE_MAX])."
	else if (parts.len)
		. += "It looks bred for [jointext(parts, ", ")]."

// ---- landraces of the lands -----------------------------------------------------

// map.ID -> list(name prefix, trait). A proc, not a global list.
/// Returns the table of landrace crop strains by map.
/proc/crop_land_landrace_table()
	return list(
		MAP_NOMADS_EARTH_EUROPE = list("European", "yield"),
		MAP_NOMADS_EARTH_MEDITERRANEAN = list("Mediterranean", "hardiness"),
		MAP_NOMADS_EARTH_AFRICA = list("African", "resistance"),
		MAP_NOMADS_EARTH_ASIA = list("Asian", "vigour"),
		MAP_NOMADS_EARTH_OCEANIA = list("Oceanian", "resistance"),
		MAP_NOMADS_EARTH_GREENLAND = list("Greenland", "hardiness"),
		MAP_NOMADS_EARTH_ANTARCTICA = list("Antarctic", "hardiness"),
		MAP_NOMADS_AMERICAS_NORTH = list("North American", "vigour"),
		MAP_NOMADS_AMERICAS_SOUTH = list("Andean", "yield"),
	)

// Gives D (wild seed or a wild crop) this land's landrace if it has no strain.
/// Gives D its map's landrace strain when it has none. Returns TRUE if it did.
/proc/crop_land_landrace(datum/D)
	if (!D || !map || !(istype(D, /obj/item/stack/farming/seeds) || istype(D, /obj/structure/farming/plant)))
		return FALSE
	var/list/entry = crop_land_landrace_table()[map.ID]
	if (!entry || D.vars["strain_name"] || crop_gene_total(D))
		return FALSE
	var/cropname = D.vars["plant"]
	if (!cropname || istype(D, /obj/item/stack/farming/seeds/herbs) || istype(D, /obj/structure/farming/plant/herbs))
		return FALSE
	D.vars["strain_name"] = "[entry[1]] [cropname]"
	D.vars[crop_gene_traits()[entry[2]]] = 1
	if (istype(D, /obj/item/stack/farming/seeds))
		var/obj/item/stack/farming/seeds/S = D
		S.update_strain_name()
	return TRUE

// ---- seeds -------------------------------------------------------------------

/obj/item/stack/farming/seeds/stack_compatible(obj/item/stack/S)
	return istype(S, /obj/item/stack/farming/seeds) && crop_genes_same(src, S) && (radiation >= CROP_MUTATION_RADIATION) == (S.radiation >= CROP_MUTATION_RADIATION) && ..()

/obj/item/stack/farming/seeds/split(var/_amount)
	var/obj/item/stack/farming/seeds/S = ..()
	if (istype(S))
		crop_genes_copy(src, S)
		S.radiation = radiation
		S.update_strain_name()
	return S

// Mutation breeding: seed left beside a radioactive source (uranium ore out of
// its lead crate, fallout) soaks up a dose and carries it into the crop.
/obj/item/stack/farming/seeds/rad_act(amount)
	if (amount > 0)
		radiation = min(radiation + amount, CROP_MUTATION_RADIATION + 2) // below the 8 that burns a crop

/// Updates the seed stack's name to include its strain name.
/obj/item/stack/farming/seeds/proc/update_strain_name()
	name = strain_name ? "[initial(name)] ([strain_name])" : initial(name)

/obj/item/stack/farming/seeds/after_load()
	..()
	update_strain_name()

/obj/item/stack/farming/seeds/examine(mob/user, distance)
	..()
	if (ishuman(user))
		var/mob/living/human/H = user
		for (var/line in crop_strain_lines(src, H.getStatCoeff("farming")))
			to_chat(user, SPAN_NOTICE(line))

/obj/item/stack/farming/seeds/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/pen))
		name_strain(user)
		return
	if (istype(W, /obj/item/breeders_notebook))
		var/obj/item/breeders_notebook/N = W
		N.read_strain(src, user)
		return
	return ..()

/// Lets user name this seed strain. Returns FALSE if it cannot be named.
/obj/item/stack/farming/seeds/proc/name_strain(mob/user)
	if (!strain_name)
		to_chat(user, SPAN_WARNING("These are common seeds. Improve them by selection before you name their strain."))
		return FALSE
	if (strain_named)
		to_chat(user, SPAN_WARNING("This strain already has its name, [strain_name]."))
		return FALSE
	var/new_name = player_input(user, "Name this strain of [initial(name)].", "Name the strain", strain_name, "text", null, TRUE)
	if (!new_name || QDELETED(src) || !user.Adjacent(src))
		return FALSE
	new_name = trim(sanitize(copytext(new_name, 1, CROP_STRAIN_NAME_MAX + 1)))
	if (!length(new_name) || strain_named)
		return FALSE
	strain_name = new_name
	strain_named = TRUE
	update_strain_name()
	to_chat(user, SPAN_NOTICE("You mark the seed as [strain_name]."))
	return TRUE

// Sowing carries the strain into the crop (farming.dm spawn_plant).
/// Copies this seed's traits onto the sown plant P.
/obj/item/stack/farming/seeds/proc/sow_genes(obj/structure/farming/plant/P)
	if (istype(P))
		crop_genes_copy(src, P)
		P.crop_hardy_seasons()
		P.crop_cold_biome()
		if (radiation >= CROP_MUTATION_RADIATION)
			P.radiation = max(P.radiation, radiation) // irradiated seed (mutation breeding)

// ---- crops -------------------------------------------------------------------

// Seed selection, called by the harvest in farming.dm before the seed is made.
/// Handles the genetics part of a harvest by user, with the given bonus.
/obj/structure/farming/plant/proc/crop_genetics_harvest(mob/user, bonus)
	if (gene_flags & GM_VITAMIN)
		produce_before = list()
		for (var/obj/item/weapon/reagent_containers/food/snacks/grown/G in storey_contents(loc, src))
			produce_before += G
	if (pollen)
		return crop_cross(user)
	if (strain_hybrid)
		return crop_segregate(src, user)
	if (radiation >= CROP_MUTATION_RADIATION && user && crafting_node_allowed(user, "mutation_breeding"))
		return crop_mutate(user)
	var/well_grown = plant_nutrition >= CROP_SELECTION_FED && (!max_water || water >= max_water / 3)
	. = crop_select_seed(src, user, bonus, well_grown, plant_nutrition < CROP_DRIFT_STARVED, plant)
	crop_keep_pure(src)

// Mutation breeding: each trait shifts by up to 2; sometimes no seed at all.
/// Applies a mutation to the plant for user, or leaves it sterile. Returns the outcome.
/obj/structure/farming/plant/proc/crop_mutate(mob/user)
	if (prob(CROP_MUTATION_STERILE))
		mutant_sterile = TRUE
		if (user)
			to_chat(user, SPAN_WARNING("The irradiated crop has set no good seed."))
		return "sterile"
	var/list/traits = crop_gene_traits()
	for (var/trait in traits)
		vars[traits[trait]] = clamp(vars[traits[trait]] + rand(-2, 2), 0, CROP_GENE_MAX)
	strain_name = copytext("[strain_name ? strain_name : "common [plant]"] mutant", 1, CROP_STRAIN_NAME_MAX * 2)
	strain_named = FALSE
	strain_purity = 0
	strain_hybrid = FALSE
	if (user)
		to_chat(user, SPAN_NOTICE("The irradiated crop's seed has changed. Grow it out to see how."))
	return "mutant"

// Bred yield: 1 when a crop with this yield trait gives one more unit.
/// Returns 1 or 0 extra units depending on a chance based on yield points.
/proc/crop_gene_bonus_unit(yield_points)
	return (yield_points > 0 && prob(yield_points * CROP_YIELD_EXTRA_CHANCE)) ? 1 : 0

// Bred yield: one more unit of crop, after the normal produce.
/// Spawns extra produce when the yield trait triggers.
/obj/structure/farming/plant/proc/crop_gene_extra_yield(list/excluded_piles = null)
	. = crop_gene_bonus_unit(gene_yield) ? spawn_pollinated_extra(get_turf(src), excluded_piles) : null
	crop_gm_enrich_produce()

// Vitamin enrichment: this harvest's produce also counts as vegetables.
/// Enriches newly grown produce with the plant's vitamin trait. Returns the number enriched.
/obj/structure/farming/plant/proc/crop_gm_enrich_produce()
	if (!(gene_flags & GM_VITAMIN) || !islist(produce_before))
		return 0
	. = 0
	for (var/obj/item/weapon/reagent_containers/food/snacks/grown/G in storey_contents(loc, src))
		if ((G in produce_before) || !G.reagents)
			continue
		G.reagents.add_reagent("nutriment", 1, list("vegetables" = 1))
		.++
	produce_before = null

/// Returns the plant's nutrition level for the given soil, raised by its vigour trait.
/obj/structure/farming/plant/proc/crop_gene_nutrition(soil)
	return min(max_plant_nutrition, soil + gene_vigour * CROP_VIGOUR_NUTRITION)

/// Returns how much water loss the plant's hardiness saves, given the amount lost.
/obj/structure/farming/plant/proc/crop_gene_water_saved(lost)
	var/hardiness = (gene_flags & GM_DROUGHT) ? CROP_GENE_MAX : gene_hardiness
	if (lost <= 0 || hardiness <= 0)
		return 0
	return round(lost * hardiness * CROP_HARDINESS_WATER_SAVING, 0.01)

/// Returns TRUE when the plant resists a pest or blight attack, by trait or by chance.
/obj/structure/farming/plant/proc/crop_gene_resists_pests()
	if (gene_flags & GM_BT)
		return TRUE
	return gene_resistance > 0 && prob(gene_resistance * CROP_RESISTANCE_CHANCE)

// ---- Mendel: crosses -----------------------------------------------------------

/// Returns the pollen record of plant P with its genes.
/proc/crop_pollen_of(obj/structure/farming/plant/P)
	return list(P.plant, P.strain_name, P.gene_yield, P.gene_vigour, P.gene_hardiness, P.gene_resistance)

/// Returns TRUE when pollen matches the strain of plant P.
/proc/crop_pollen_same(list/pollen, obj/structure/farming/plant/P)
	return pollen && pollen.len >= 6 && pollen[2] == P.strain_name && pollen[3] == P.gene_yield && pollen[4] == P.gene_vigour && pollen[5] == P.gene_hardiness && pollen[6] == P.gene_resistance

// Turns this crop's genes into a cross with the pollen brushed on it.
/// Crosses this plant with the pollen it carries, returning the resulting seed outcome, or null if the pollen does not match.
/obj/structure/farming/plant/proc/crop_cross(mob/user)
	var/list/father = pollen
	pollen = null
	if (!islist(father) || father.len < 6 || father[1] != plant)
		return null
	// Two inbred lines crossed by someone who knows Hybrid Seed: an F1 hybrid.
	var/hybrid = father.len >= 8 && father[8] && father[7] >= CROP_PURE_LINE && strain_purity >= CROP_PURE_LINE
	var/list/traits = crop_gene_traits()
	var/i = 3
	for (var/trait in traits)
		var/mine = vars[traits[trait]]
		var/theirs = father[i++]
		var/value = pick(mine, theirs)
		if (hybrid)
			value = min(max(mine, theirs) + 1, CROP_GENE_MAX)
		else
			if (mine > 0 && theirs > 0 && prob(CROP_CROSS_BOOST_CHANCE))
				value = max(mine, theirs) + 1
			value = clamp(value, 0, CROP_CROSS_CAP)
		vars[traits[trait]] = value
	strain_purity = 0
	strain_hybrid = hybrid
	// Gene flow: each engineered trait of the pollen parent passes half the time.
	if (father.len >= 9 && isnum(father[9]))
		for (var/flag in list(GM_BT, GM_HERBICIDE, GM_DROUGHT, GM_COLD, GM_VITAMIN))
			if ((father[9] & flag) && prob(50))
				gene_flags |= flag
	var/mother_name = strain_name ? strain_name : "common [plant]"
	var/father_name = father[2] ? father[2] : "common [plant]"
	strain_name = copytext("[mother_name] x [father_name][hybrid ? " F1" : ""]", 1, CROP_STRAIN_NAME_MAX * 2)
	strain_named = FALSE
	if (user)
		if (hybrid)
			to_chat(user, SPAN_NOTICE("The seed is an F1 hybrid of [mother_name] and [father_name]: strong, but its own seed will not breed true."))
		else
			to_chat(user, SPAN_NOTICE("The seed is a cross of [mother_name] and [father_name]. Name it with a pen."))
	return hybrid ? "hybrid" : "cross"

// The pollinating brush and the notebook on a crop (farming.dm attackby).
/// Handles breeding tools W used on this plant by user. Returns TRUE when handled.
/obj/structure/farming/plant/proc/crop_genetics_tool(obj/item/W, mob/user)
	if (istype(W, /obj/item/pollinating_brush))
		var/obj/item/pollinating_brush/B = W
		B.brush(src, user)
		return TRUE
	if (istype(W, /obj/item/breeders_notebook))
		var/obj/item/breeders_notebook/N = W
		N.read_strain(src, user)
		return TRUE
	return FALSE

/// Returns TRUE when the plant is young enough to be in flower.
/obj/structure/farming/plant/proc/crop_flowering()
	return !vstatic && stage >= 3 && stage < readyStageMin

/obj/item/pollinating_brush
	name = "pollinating brush"
	desc = "A small soft brush for carrying pollen by hand. Brush a flowering crop to gather its pollen, then brush a flowering crop of the same kind and another strain: its seed will be a cross of the two."
	icon = 'icons/obj/dentistry.dmi'
	icon_state = "toothbrush"
	w_class = ITEM_SIZE_TINY
	var/list/pollen = null

/obj/item/pollinating_brush/examine(mob/user, distance)
	..()
	if (pollen)
		to_chat(user, SPAN_NOTICE("It is dusted with [pollen[1]] pollen[pollen[2] ? " of [pollen[2]]" : ""]."))

/obj/item/pollinating_brush/attack_self(mob/user)
	if (pollen)
		pollen = null
		to_chat(user, SPAN_NOTICE("You flick the brush clean."))

/// Brushes plant P for user, collecting or depositing pollen. Returns FALSE if it cannot.
/obj/item/pollinating_brush/proc/brush(obj/structure/farming/plant/P, mob/user)
	if (ishuman(user) && !crafting_node_allowed_or_warn(user, "mendelian_genetics"))
		return FALSE
	if (!P.crop_flowering())
		to_chat(user, SPAN_WARNING("\The [P] is not in flower. Crops flower while they are young, before the crop is ready."))
		return FALSE
	if (!pollen)
		pollen = crop_pollen_of(P)
		pollen += P.strain_purity
		pollen += crafting_node_allowed(user, "hybrid_seed") ? TRUE : FALSE
		pollen += P.gene_flags
		to_chat(user, SPAN_NOTICE("You gather pollen from \the [P]."))
		return TRUE
	if (pollen[1] != P.plant)
		to_chat(user, SPAN_WARNING("[capitalize(pollen[1])] pollen will not take on \the [P]. Flick the brush clean first."))
		return FALSE
	if (crop_pollen_same(pollen, P) && (pollen.len < 9 || pollen[9] == P.gene_flags))
		to_chat(user, SPAN_WARNING("That is the same strain. Brush a crop of another strain to make a cross."))
		return FALSE
	var/list/batch = pollen // A refill replaces the batch even if the brush stays in hand.
	if (!do_after(user, 20, P) || QDELETED(src) || QDELETED(P) || pollen != batch || !P.crop_flowering())
		return FALSE
	P.pollen = batch
	pollen = null
	to_chat(user, SPAN_NOTICE("You dust the flowers of \the [P]. Its seed will be a cross."))
	if (ishuman(user))
		var/mob/living/human/H = user
		H.adaptStat("farming", 1)
	return TRUE

/obj/item/breeders_notebook
	name = "breeder's notebook"
	desc = "A stout notebook for a plant breeder. Use it on a crop or on seed to read its strain exactly."
	icon = 'icons/obj/vehicles/train_platforms.dmi'
	icon_state = "guard_journal"
	w_class = ITEM_SIZE_SMALL

/// Notes the strain traits of D into the notebook for user. Returns FALSE if not allowed.
/obj/item/breeders_notebook/proc/read_strain(datum/D, mob/user)
	if (ishuman(user) && !crafting_node_allowed_or_warn(user, "mendelian_genetics"))
		return FALSE
	var/list/lines = crop_strain_lines(D, 3)
	if (!lines.len)
		lines += "There is nothing to note."
	to_chat(user, SPAN_NOTICE("You note down \the [D]:"))
	for (var/line in lines)
		to_chat(user, SPAN_NOTICE(line))
	return TRUE

// ---- hardiness 4+: one more temperate season next to the crop's own ---------------

/// Applies the hardiness trait so the plant survives winter. Returns FALSE if the trait is too weak.
/obj/structure/farming/plant/proc/crop_hardy_seasons()
	if (gene_hardiness < CROP_HARDY_SEASON || !islist(seasons))
		return FALSE
	winter_hardy = TRUE
	var/list/cycle = list("WINTER", "SPRING", "SUMMER", "FALL")
	for (var/i = 1 to cycle.len)
		var/here = cycle[i]
		if (here in seasons)
			continue
		var/before = cycle[i == 1 ? cycle.len : i - 1]
		var/after = cycle[i == cycle.len ? 1 : i + 1]
		if ((before in seasons) || (after in seasons))
			seasons = seasons.Copy() + here
			return TRUE
	return FALSE

// Cold tolerance: the first of the colder biomes the crop lacks.
/// Lets a cold tolerant plant grow in colder biomes. Returns FALSE if it lacks the trait.
/obj/structure/farming/plant/proc/crop_cold_biome()
	if (!(gene_flags & GM_COLD) || !islist(biomes))
		return FALSE
	winter_hardy = TRUE
	for (var/climate in list("temperate", "taiga", "tundra"))
		if (!(climate in biomes))
			biomes = biomes.Copy() + climate
			return climate
	return FALSE

/// Returns the names of the genetic modifications set in flags.
/proc/crop_gm_names(flags)
	. = list()
	if (!isnum(flags) || !flags)
		return
	if (flags & GM_BT)
		. += "pest toxin"
	if (flags & GM_HERBICIDE)
		. += "herbicide tolerance"
	if (flags & GM_DROUGHT)
		. += "drought tolerance"
	if (flags & GM_COLD)
		. += "cold tolerance"
	if (flags & GM_VITAMIN)
		. += "vitamin enrichment"

// ---- blight -------------------------------------------------------------------

// Called on each growth step from water_proc (farming.dm). TRUE while blighted,
// which skips the rest of the step's weather and water.
/// Runs one blight check on the plant, spreading or worsening blight if present.
/obj/structure/farming/plant/proc/crop_blight_step()
	if (vstatic || wild || stage > readyStageMax)
		return FALSE
	if (streamed_ground)
		outbreak_garden_minute() // weeds and slugs (outbreak/garden_pests.dm)
	if (!blighted)
		if (!blight_proof && gene_resistance < 2 && prob(gene_resistance ? CROP_BLIGHT_CHANCE / 2 : CROP_BLIGHT_CHANCE))
			crop_blight_infect()
		return FALSE
	blight_steps++
	if (stage > 1 && stage < readyStageMin)
		stage-- // the blight holds it back
	crop_blight_spread()
	if (blight_steps >= CROP_BLIGHT_STEPS)
		set_dead("blighted")
	return TRUE

/// Infects the plant with blight. Returns FALSE if it is blighted or immune.
/obj/structure/farming/plant/proc/crop_blight_infect()
	if (blighted || blight_proof || (gene_flags & GM_BT))
		return FALSE
	blighted = TRUE
	blight_steps = 0
	color = CROP_BLIGHT_COLOR
	return TRUE

// Only crops of the very same strain catch it from this one.
/// Spreads blight to susceptible neighbouring plants. Returns the number infected.
/obj/structure/farming/plant/proc/crop_blight_spread()
	. = 0
	for (var/obj/structure/farming/plant/P in orange(1, src))
		if (P.blighted || P.blight_proof || P.vstatic || P.wild || P.stage > P.readyStageMax || P.plant != plant || !crop_genes_same(P, src))
			continue
		if (P.crop_gene_resists_pests())
			continue
		if (P.crop_blight_infect())
			.++

/// Treats the plant with Bordeaux mixture, curing blight and protecting it. Returns FALSE if not applicable.
/obj/structure/farming/plant/proc/crop_bordeaux_treat()
	if (vstatic || wild || stage > readyStageMax || (blight_proof && !blighted))
		return FALSE
	blight_proof = TRUE
	if (blighted)
		blighted = FALSE
		blight_steps = 0
		color = initial(color)
	return TRUE

// Bordeaux mixture sprayed on T (green_revolution.dm farm_chemical_treat_turf).
/// Treats the plants on turf T with Bordeaux mixture from R. Returns the amount used.
/proc/crop_bordeaux_treat_turf(turf/T, datum/reagents/R)
	. = 0
	if (!T || !R || !R.has_reagent("bordeaux_mixture", BORDEAUX_DOSE))
		return
	var/hit = FALSE
	for (var/obj/structure/farming/plant/P in storey_contents_at(T, 0))
		if (P.crop_bordeaux_treat())
			hit = TRUE
	if (hit)
		R.remove_reagent("bordeaux_mixture", BORDEAUX_DOSE)
		. = BORDEAUX_DOSE

/// Returns TRUE when R holds enough Bordeaux mixture for a treatment.
/proc/crop_holds_fungicide(datum/reagents/R)
	return R && R.has_reagent("bordeaux_mixture", BORDEAUX_DOSE)

/datum/reagent/toxin/bordeaux_mixture
	name = "Bordeaux Mixture"
	id = "bordeaux_mixture"
	description = "Blue copper sulphate and slaked lime in water: a fungicide sprayed on crops against blight."
	taste_description = "bitter metal"
	color = "#4A90C8"
	strength = 1

/datum/chemical_reaction/bordeaux_mixture
	name = "Bordeaux Mixture"
	id = "bordeaux_mixture"
	result = "bordeaux_mixture"
	required_reagents = list("copper" = 1, "sacid" = 1, "quicklime_powder" = 1, "water" = 2)
	result_amount = 5
	required_node = "mendelian_genetics"

/datum/chemical_reaction/bordeaux_mixture/can_happen(datum/reagents/holder)
	return ..() && controlled_reaction_site(holder)

/obj/item/weapon/reagent_containers/glass/farm_chemical/bordeaux
	name = "Bordeaux mixture jug"
	desc = "A metal can for Bordeaux mixture. Fill it from the chemistry bench and use it on a crop to cure blight and keep it off."
	icon_state = "herbicide_jug"

// ---- hybrid seed ----------------------------------------------------------------

// Seed saved from an F1 crop: every trait falls by 1 or 2.
/// Weakens D's genes when seed is saved from a hybrid and marks it as segregated. Returns segregated.
/proc/crop_segregate(datum/D, mob/user)
	var/list/traits = crop_gene_traits()
	for (var/trait in traits)
		D.vars[traits[trait]] = max(0, D.vars[traits[trait]] - rand(1, 2))
	D.vars["strain_hybrid"] = FALSE
	D.vars["strain_purity"] = 0
	var/name_now = D.vars["strain_name"]
	if (name_now && findtext(name_now, " F1"))
		D.vars["strain_name"] = replacetext(name_now, " F1", " F2")
	if (user)
		to_chat(user, SPAN_WARNING("Seed saved from a hybrid does not breed true. This seed is poorer than its parent."))
	return "segregated"

// A strain sown from its own seed again grows towards a pure line.
/// Raises the purity of D's strain, up to the pure line level.
/proc/crop_keep_pure(datum/D)
	if (D.vars["strain_name"] && D.vars["strain_purity"] < CROP_PURE_LINE)
		D.vars["strain_purity"]++

// ---- hydroponics -------------------------------------------------------------

/// Handles the genetics part of a hydroponics tray harvest by user, returning the seed outcome.
/obj/structure/hydroponics_tray/proc/crop_genetics_harvest(mob/user, harvested)
	if (strain_hybrid)
		return crop_segregate(src, user)
	var/bonus = harvest_skill_user_bonus(user, "farming")
	. = crop_select_seed(src, user, bonus, TRUE, FALSE, harvested)
	crop_keep_pure(src)

#undef CROP_GENE_MAX
#undef CROP_SELECTION_CAP
#undef CROP_SELECTION_CAP_ADVANCED
#undef CROP_SELECTION_BASE_CHANCE
#undef CROP_SELECTION_SKILL_CHANCE
#undef CROP_SELECTION_FED
#undef CROP_DRIFT_STARVED
#undef CROP_DRIFT_CHANCE
#undef CROP_YIELD_EXTRA_CHANCE
#undef CROP_VIGOUR_NUTRITION
#undef CROP_HARDINESS_WATER_SAVING
#undef CROP_RESISTANCE_CHANCE
#undef CROP_STRAIN_NAME_MAX
#undef CROP_CROSS_CAP
#undef CROP_CROSS_BOOST_CHANCE
#undef CROP_HARDY_SEASON
#undef CROP_BLIGHT_CHANCE
#undef CROP_BLIGHT_STEPS
#undef CROP_BLIGHT_COLOR
#undef BORDEAUX_DOSE
#undef CROP_PURE_LINE
#undef CROP_MUTATION_RADIATION
#undef CROP_MUTATION_STERILE
