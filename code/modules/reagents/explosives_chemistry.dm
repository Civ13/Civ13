// Explosives chemistry (chemistry and explosives upgrade, phase 1a).
//
// - Saltpeter is its own reagent. Saltpeter ore, urine and night soil give
//   saltpeter, not potassium, and every powder recipe takes it. Old stock
//   that holds "potassium" still mixes into the same powders.
// - Potassium comes from saltpeter heated at the reaction bench (or from
//   wood ash, wood_ash_compost.dm).
// - Gunpowder mixed near an open flame flashes off.
// - Phase 2: fillers for every era. Each reagent carries a blast strength
//   per unit (P3's charges use it). Recipes are game recipes, not real
//   procedures.
// Reactions themselves are never research-gated: only the crafts that use
// their products are.

/datum/reagent/saltpeter
	name = "Saltpeter"
	id = "saltpeter"
	description = "White crystals of potassium nitrate from cave walls, dung heaps and nitre beds, used to make black powder."
	taste_description = "salty coolness"
	reagent_state = SOLID
	color = "#F2F0E6"

// ---- Powders from saltpeter ----

/datum/chemical_reaction/gunpowder/saltpeter
	required_reagents = list("sulfur" = 1, "carbon" = 1, "saltpeter" = 1)

/datum/chemical_reaction/gunpowder_charcoal/saltpeter
	required_reagents = list("sulfur" = 1, "charcoal" = 1, "saltpeter" = 1)

/datum/chemical_reaction/nitrocellulose/saltpeter
	required_reagents = list("cotton" = 1, "saltpeter" = 1)

/datum/chemical_reaction/guncotton/saltpeter
	required_reagents = list("cotton" = 2, "saltpeter" = 1)

/datum/chemical_reaction/chemsmoke/saltpeter
	required_reagents = list("saltpeter" = 1, "sugar" = 1, "phosphorus" = 1)

// ---- Potassium from saltpeter ----

/datum/chemical_reaction/potassium_from_saltpeter
	name = "Potassium (saltpeter, heated)"
	id = "potassium_from_saltpeter"
	result = "potassium"
	required_reagents = list("saltpeter" = 2)
	result_amount = 1

/datum/chemical_reaction/potassium_from_saltpeter/can_happen(datum/reagents/holder)
	return ..() && controlled_reaction_site(holder, TRUE)

/datum/chemical_reaction/potassium_from_saltpeter/on_reaction(datum/reagents/holder, created_volume)
	holder.add_reagent("nitrogen", created_volume, safety = TRUE)

// ---- Flames near fresh powder ----

/// Returns TRUE when an open flame burns within dist tiles of holder's container, held or worn ones included.
/proc/reaction_flame_nearby(datum/reagents/holder, dist = 2)
	var/turf/T = holder && holder.my_atom ? get_turf(holder.my_atom) : null
	if (!T)
		return FALSE
	for (var/atom/movable/AM in range(dist, T))
		if (isflamesource(AM))
			return TRUE
		if (ishuman(AM))
			var/mob/living/human/H = AM
			for (var/obj/item/I in list(H.l_hand, H.r_hand, H.wear_mask))
				if (isflamesource(I))
					return TRUE
				if (istype(I, /obj/item/clothing/mask/smokable))
					var/obj/item/clothing/mask/smokable/S = I
					if (S.lit)
						return TRUE
	return FALSE

// ---- Filler strength (phase 2) ----

// Blast per unit of filler, against gunpowder at 1. Zero for anything that
// is not an explosive. Incendiaries burn instead of blasting.
/datum/reagent/var/blast_strength = 0
/datum/reagent/var/incendiary = FALSE
// Goes off from a knock, a drop or a bullet (phase 5).
/datum/reagent/var/shock_sensitive = FALSE
/// Only goes off from a blasting cap, never a bare wick or flame.
/datum/reagent/var/needs_cap = FALSE

/datum/reagent/gunpowder
	blast_strength = 1
/datum/reagent/smokeless_powder
	blast_strength = 1
/datum/reagent/guncotton
	blast_strength = 2
/datum/reagent/nitroglycerin
	blast_strength = 4
	shock_sensitive = TRUE
/datum/reagent/greek_fire
	incendiary = TRUE
/datum/reagent/napalm
	incendiary = TRUE

/// Blows holder's container up with blast amount scaled from reagent_id's units, capped at cap.
/proc/filler_flash(datum/reagents/holder, reagent_id, units_per_blast = 3, cap = 12)
	var/turf/T = holder && holder.my_atom ? get_turf(holder.my_atom) : null
	if (!T)
		return
	var/amount = min(cap, round(holder.get_reagent_amount(reagent_id) / units_per_blast))
	holder.clear_reagents()
	var/datum/effect/effect/system/reagents_explosion/e = new()
	e.set_up(max(1, amount), T, FALSE, FALSE)
	e.start()

/datum/chemical_reaction/nitroglycerin/on_overheat(datum/reagents/holder)
	var/atom/container = holder.my_atom
	if (container)
		container.visible_message(SPAN_DANGER("\The [container] fumes red and bursts!"))
	filler_flash(holder, "glycerol", 1)

// ---- Ancient: pitch fire ----

/datum/reagent/pitch_fire
	name = "Pitch Fire"
	id = "pitch_fire"
	description = "Pine pitch thinned with fat oil. It burns hot and sticky, but water puts it out."
	reagent_state = LIQUID
	color = "#2B1A0E"
	incendiary = TRUE

/datum/chemical_reaction/pitch_fire
	name = "Pitch fire (pitch, fat oil)"
	id = "pitch_fire"
	result = "pitch_fire"
	required_reagents = list("pitch" = 2, "fat_oil" = 1)
	min_temp_c = 60
	result_amount = 3

// ---- Medieval: corned powder ----

/datum/reagent/corned_powder
	name = "Corned Powder"
	id = "corned_powder"
	description = "Black powder wetted, pressed into cakes, dried and broken into grains. It burns faster and keeps better than loose powder."
	taste_description = "charcoal"
	reagent_state = SOLID
	color = "#2E2D33"
	blast_strength = 1.5

/datum/chemical_reaction/corned_powder
	name = "Corned powder (gunpowder, water, stirred and warmed)"
	id = "corned_powder"
	result = "corned_powder"
	required_reagents = list("gunpowder" = 3, "water" = 1)
	needs_stirring = TRUE
	min_temp_c = 40
	max_temp_c = 120
	result_amount = 3
	log_is_important = TRUE

/datum/chemical_reaction/corned_powder/on_overheat(datum/reagents/holder)
	var/atom/container = holder.my_atom
	if (container)
		container.visible_message(SPAN_DANGER("The powder in \the [container] flashes off!"))
	filler_flash(holder, "gunpowder", 4)

// ---- 1873: dynamite paste and cap compound ----

/datum/reagent/dynamite_paste
	name = "Dynamite Paste"
	id = "dynamite_paste"
	description = "Nitroglycerin soaked into sawdust or fine earth. Far safer to carry than the oil alone."
	reagent_state = SOLID
	color = "#B59A6A"
	blast_strength = 3

/datum/chemical_reaction/dynamite_paste
	name = "Dynamite paste (nitroglycerin, ash)"
	id = "dynamite_paste"
	result = "dynamite_paste"
	required_reagents = list("nitroglycerin" = 2, "ash" = 1)
	needs_stirring = TRUE
	result_amount = 3
	log_is_important = TRUE

/datum/reagent/fulminate
	name = "Cap Compound"
	id = "fulminate"
	description = "A touchy grey priming compound. A pinch of it in a blasting cap sets off a bigger charge."
	reagent_state = SOLID
	color = "#9A9A9A"
	blast_strength = 3
	shock_sensitive = TRUE

/datum/chemical_reaction/fulminate
	name = "Cap compound (mercury, nitric acid, ethanol)"
	id = "fulminate"
	result = "fulminate"
	required_reagents = list("mercury" = 1, "nitric_acid" = 2, "ethanol" = 2)
	needs_stirring = TRUE
	result_amount = 1
	log_is_important = TRUE

// ---- 1903: picric acid, TNT, ammonium nitrate ----

/datum/reagent/picric_acid
	name = "Picric Acid"
	id = "picric_acid"
	description = "Bright yellow crystals that stain skin and eat into metal shells, but pack a strong blast when filled into one."
	reagent_state = SOLID
	color = "#F2D21A"
	blast_strength = 3.5
	needs_cap = TRUE

/datum/chemical_reaction/picric_acid
	name = "Picric acid (benzene, nitric acid, heated)"
	id = "picric_acid"
	result = "picric_acid"
	required_reagents = list("benzene" = 1, "nitric_acid" = 3)
	catalysts = list("sacid" = 2)
	min_temp_c = 60
	result_amount = 2
	log_is_important = TRUE

/datum/reagent/tnt
	name = "TNT"
	id = "tnt"
	description = "Pale yellow flakes of trinitrotoluene. It melts without going off, so it can be poured into shells and blocks."
	reagent_state = SOLID
	color = "#E8D890"
	blast_strength = 4
	needs_cap = TRUE

/datum/chemical_reaction/tnt
	name = "TNT (toluene, nitric acid, heated)"
	id = "tnt"
	result = "tnt"
	required_reagents = list("toluene" = 1, "nitric_acid" = 3)
	catalysts = list("sacid" = 2)
	min_temp_c = 80
	max_temp_c = 150
	result_amount = 2
	log_is_important = TRUE

/datum/reagent/ammonium_nitrate
	name = "Ammonium Nitrate"
	id = "ammonium_nitrate"
	description = "A white fertiliser salt. On its own it barely burns; mixed with fuel it becomes a cheap blasting agent."
	reagent_state = SOLID
	color = "#F5F5F0"
	blast_strength = 1
	needs_cap = TRUE

/datum/chemical_reaction/ammonium_nitrate
	name = "Ammonium nitrate (ammonia, nitric acid)"
	id = "ammonium_nitrate"
	result = "ammonium_nitrate"
	required_reagents = list("ammonia" = 1, "nitric_acid" = 1)
	result_amount = 2

// ---- 1943: amatol, thermite ----

/datum/reagent/amatol
	name = "Amatol"
	id = "amatol"
	description = "TNT stretched with ammonium nitrate. Cheaper to fill shells and bombs with, and nearly as strong."
	reagent_state = SOLID
	color = "#D8CFA0"
	blast_strength = 3.5
	needs_cap = TRUE

/datum/chemical_reaction/amatol
	name = "Amatol (TNT, ammonium nitrate)"
	id = "amatol"
	result = "amatol"
	required_reagents = list("tnt" = 1, "ammonium_nitrate" = 1)
	min_temp_c = 80
	result_amount = 2
	log_is_important = TRUE

/datum/reagent/thermite
	name = "Thermite"
	id = "thermite"
	description = "Aluminium powder and iron oxide. Once lit it burns white-hot and runs through steel."
	reagent_state = SOLID
	color = "#7A5A4A"
	incendiary = TRUE

/datum/chemical_reaction/thermite
	name = "Thermite (aluminium, iron, oxygen)"
	id = "thermite"
	result = "thermite"
	required_reagents = list("aluminum" = 2, "iron" = 1, "oxygen" = 1)
	result_amount = 3
	log_is_important = TRUE

// ---- 1969: plastic explosive, ANFO ----

/datum/reagent/plastic_explosive
	name = "Plastic Explosive"
	id = "plastic_explosive"
	description = "A putty of high explosive and rubbery binder. It moulds by hand and only a detonator sets it off."
	reagent_state = SOLID
	color = "#E6E2D2"
	blast_strength = 5
	needs_cap = TRUE

/datum/chemical_reaction/plastic_explosive
	name = "Plastic explosive (TNT, butyl rubber, diesel)"
	id = "plastic_explosive"
	result = "plastic_explosive"
	required_reagents = list("tnt" = 3, "butylrubber" = 1, "diesel" = 1)
	needs_stirring = TRUE
	min_temp_c = 60
	result_amount = 4
	log_is_important = TRUE

/datum/reagent/anfo
	name = "ANFO"
	id = "anfo"
	description = "Ammonium nitrate soaked in diesel. A cheap bulk blasting agent for quarries and demolition."
	reagent_state = SOLID
	color = "#E8DCC0"
	blast_strength = 2.5
	needs_cap = TRUE

/datum/chemical_reaction/anfo
	name = "ANFO (ammonium nitrate, diesel)"
	id = "anfo"
	result = "anfo"
	required_reagents = list("ammonium_nitrate" = 6, "diesel" = 1)
	result_amount = 7
	log_is_important = TRUE
