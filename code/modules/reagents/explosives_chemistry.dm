// Explosives chemistry (chemistry and explosives upgrade, phase 1a).
//
// - Saltpeter is its own reagent. Saltpeter ore, urine and night soil give
//   saltpeter, not potassium, and every powder recipe takes it. Old stock
//   that holds "potassium" still mixes into the same powders.
// - Potassium comes from saltpeter heated at the reaction bench (or from
//   wood ash, wood_ash_compost.dm).
// - Gunpowder mixed near an open flame flashes off.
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

/datum/chemical_reaction/nitroglycerin/saltpeter
	required_reagents = list("glycerol" = 1, "saltpeter" = 1)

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
