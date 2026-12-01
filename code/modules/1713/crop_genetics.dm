// Crop genetics (docs/genetics-plan.md): seed selection (phase 1) and the
// landraces of the lands (phase 2).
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

/obj/item/stack/farming/seeds
	var/strain_name = null
	var/strain_named = FALSE // renamed with a pen; a strain is renamed once
	var/gene_yield = 0
	var/gene_vigour = 0
	var/gene_hardiness = 0
	var/gene_resistance = 0

/obj/structure/farming/plant
	var/strain_name = null
	var/strain_named = FALSE
	var/gene_yield = 0
	var/gene_vigour = 0
	var/gene_hardiness = 0
	var/gene_resistance = 0

/obj/structure/hydroponics_tray
	var/strain_name = null
	var/strain_named = FALSE
	var/gene_yield = 0
	var/gene_vigour = 0
	var/gene_hardiness = 0
	var/gene_resistance = 0

// ---- shared helpers ----------------------------------------------------------

// Trait name -> var. A proc, not a global, so nothing is added to the world's
// global initialiser.
/proc/crop_gene_traits()
	return list("yield" = "gene_yield", "vigour" = "gene_vigour", "hardiness" = "gene_hardiness", "resistance" = "gene_resistance")

/proc/crop_gene_fields()
	return list("strain_name", "strain_named", "gene_yield", "gene_vigour", "gene_hardiness", "gene_resistance")

/proc/crop_genes_copy(datum/from, datum/to_thing)
	if (!from || !to_thing)
		return
	for (var/field in crop_gene_fields())
		to_thing.vars[field] = from.vars[field]

/proc/crop_genes_clear(datum/D)
	if (!D)
		return
	D.vars["strain_name"] = null
	D.vars["strain_named"] = FALSE
	for (var/trait in crop_gene_traits())
		D.vars[crop_gene_traits()[trait]] = 0

/proc/crop_genes_same(datum/A, datum/B)
	if (!A || !B)
		return FALSE
	for (var/field in crop_gene_fields())
		if (A.vars[field] != B.vars[field])
			return FALSE
	return TRUE

/proc/crop_gene_total(datum/D)
	. = 0
	var/list/traits = crop_gene_traits()
	for (var/trait in traits)
		. += D.vars[traits[trait]]

// Raises one random trait that is below cap. Returns the trait's name or null.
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
/proc/crop_selection_cap(mob/user)
	if (user && crafting_node_allowed(user, "advanced_agriculture"))
		return CROP_SELECTION_CAP_ADVANCED
	return CROP_SELECTION_CAP

/proc/crop_default_strain_name(mob/user, cropname)
	var/who = "Common"
	if (user && user.real_name)
		var/list/parts = splittext(user.real_name, " ")
		if (parts.len && parts[1])
			who = "[parts[1]]'s"
	return "[who] [cropname]"

// Seed selection at harvest. well_grown: fed and watered; starved: poor soil.
// Changes D's own genes, which the harvest's seed then copies.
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
/proc/crop_spawn_seeds(seedpath, atom/target, amount, datum/source = null)
	if (!seedpath || !target || amount <= 0)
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
/proc/crop_strain_lines(datum/D, skill)
	. = list()
	if (!D)
		return
	var/strain = D.vars["strain_name"]
	var/total = crop_gene_total(D)
	if (!strain && !total)
		if (skill >= 1.6)
			. += "It is a common, unimproved strain."
		return
	. += "Strain: <b>[strain ? strain : "unnamed"]</b>."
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
	return istype(S, /obj/item/stack/farming/seeds) && crop_genes_same(src, S) && ..()

/obj/item/stack/farming/seeds/split(var/_amount)
	var/obj/item/stack/farming/seeds/S = ..()
	if (istype(S))
		crop_genes_copy(src, S)
		S.update_strain_name()
	return S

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
	return ..()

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
/obj/item/stack/farming/seeds/proc/sow_genes(obj/structure/farming/plant/P)
	if (istype(P))
		crop_genes_copy(src, P)

// ---- crops -------------------------------------------------------------------

// Seed selection, called by the harvest in farming.dm before the seed is made.
/obj/structure/farming/plant/proc/crop_genetics_harvest(mob/user, bonus)
	var/well_grown = plant_nutrition >= CROP_SELECTION_FED && (!max_water || water >= max_water / 3)
	return crop_select_seed(src, user, bonus, well_grown, plant_nutrition < CROP_DRIFT_STARVED, plant)

// Bred yield: 1 when a crop with this yield trait gives one more unit.
/proc/crop_gene_bonus_unit(yield_points)
	return (yield_points > 0 && prob(yield_points * CROP_YIELD_EXTRA_CHANCE)) ? 1 : 0

// Bred yield: one more unit of crop, after the normal produce.
/obj/structure/farming/plant/proc/crop_gene_extra_yield()
	if (!crop_gene_bonus_unit(gene_yield))
		return null
	return spawn_pollinated_extra(get_turf(src))

/obj/structure/farming/plant/proc/crop_gene_nutrition(soil)
	return min(max_plant_nutrition, soil + gene_vigour * CROP_VIGOUR_NUTRITION)

/obj/structure/farming/plant/proc/crop_gene_water_saved(lost)
	if (lost <= 0 || gene_hardiness <= 0)
		return 0
	return round(lost * gene_hardiness * CROP_HARDINESS_WATER_SAVING)

/obj/structure/farming/plant/proc/crop_gene_resists_pests()
	return gene_resistance > 0 && prob(gene_resistance * CROP_RESISTANCE_CHANCE)

// ---- hydroponics -------------------------------------------------------------

/obj/structure/hydroponics_tray/proc/crop_genetics_harvest(mob/user, harvested)
	var/bonus = harvest_skill_user_bonus(user, "farming")
	return crop_select_seed(src, user, bonus, TRUE, FALSE, harvested)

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
