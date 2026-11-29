// Era medicine phase 5 (docs/era-medicine.md): antibiotics at volume.
// - Penicillin is also a laboratory recipe, so a powered reaction vessel on a
//   pipe network brews it in whole batches (laboratory.dm's recipe list).
// - Prontosil (sulfa): a heated laboratory recipe from benzene, sulphuric
//   acid and ammonia, for a reaction bench or a reaction vessel. In the blood
//   it fights infection at three quarters of penicillin's strength
//   (antibiotic_strengths, organ.dm); on skin it is an antiseptic.

/datum/chemical_reaction/prontosil
	name = "Prontosil (sulfa)"
	id = "prontosil"
	result = "prontosil"
	required_reagents = list("benzene" = 1, "sacid" = 1, "ammonia" = 1)
	result_amount = 2

/datum/chemical_reaction/prontosil/can_happen(datum/reagents/holder)
	if (!..())
		return FALSE
	return controlled_reaction_site(holder, TRUE)
