// Era medicine phase 6b (docs/era-medicine.md): targeted antidotes.
// A blood or stomach test names the poison; these treat the named poison
// instead of the general care that charcoal, tea and rest give.
// - Dimercaprol (mercury_crafts.dm) also binds arsenic in the blood.
// - Sodium thiosulfate binds cyanide (Modern Medicine age).
// - Naloxone pushes opioids out of the blood and reverses an overdose
//   (Emergency Medicine age).

#define ANTIDOTE_ARSENIC_PER_UNIT 2
#define ANTIDOTE_CYANIDE_PER_UNIT 3
#define ANTIDOTE_OPIOID_PER_UNIT 3

// Removes up to budget units of the listed reagents from the blood and stomach.
// Returns the units removed.
/// Binds up to budget units of the reagents in ids inside M's blood and stomach. Returns the amount bound.
/proc/antidote_bind(mob/living/human/M, list/ids, budget)
	. = 0
	if (!istype(M) || budget <= 0 || !islist(ids))
		return
	for (var/datum/reagents/R in list(M.bloodstr, M.ingested))
		for (var/datum/reagent/each in R.reagent_list.Copy())
			if (budget <= 0)
				return
			if (!(each.id in ids) || each.volume <= 0)
				continue
			var/bound = min(budget, each.volume)
			R.remove_reagent(each.id, bound, safety = TRUE)
			budget -= bound
			. += bound

// Called from dimercaprol's affect_blood().
/// Binds arsenic in M in proportion to the amount removed.
/proc/dimercaprol_bind_arsenic(mob/living/human/M, removed)
	return antidote_bind(M, list("arsenic"), ANTIDOTE_ARSENIC_PER_UNIT * removed)

/datum/reagent/sodium_thiosulfate
	name = "Sodium thiosulfate"
	id = "sodium_thiosulfate"
	description = "A salt that binds cyanide in the blood so the body can pass it."
	taste_description = "salt"
	reagent_state = LIQUID
	color = "#E8F0F0"
	metabolism = REM * 0.5
	overdose = REAGENTS_OVERDOSE
	scannable = TRUE

/datum/reagent/sodium_thiosulfate/affect_blood(mob/living/human/M, alien, removed)
	if (antidote_bind(M, list("cyanide"), ANTIDOTE_CYANIDE_PER_UNIT * removed) > 0)
		M.adjustOxyLoss(-2 * removed)

/datum/chemical_reaction/sodium_thiosulfate
	name = "Sodium thiosulfate"
	id = "sodium_thiosulfate"
	result = "sodium_thiosulfate"
	required_reagents = list("sodium_sulfide" = 1, "sulfur" = 1, "water" = 1)
	result_amount = 2

// Modern Medicine age, like dimercaprol.
/datum/chemical_reaction/sodium_thiosulfate/can_happen(datum/reagents/holder)
	if (!map || map.ordinal_age < 7)
		return FALSE
	return ..()

/datum/reagent/naloxone
	name = "Naloxone"
	id = "naloxone"
	description = "Pushes opioids out of the body and brings back the breathing of someone who has taken too much. Anyone dependent on opioids goes straight into withdrawal."
	taste_description = "bitterness"
	reagent_state = LIQUID
	color = "#F0F0FF"
	metabolism = REM * 0.5
	overdose = REAGENTS_OVERDOSE
	scannable = TRUE

/datum/reagent/naloxone/affect_blood(mob/living/human/M, alien, removed)
	if (!istype(M))
		return
	var/list/table = drug_class_reagents()
	if (antidote_bind(M, table["opioid"], ANTIDOTE_OPIOID_PER_UNIT * removed) > 0)
		M.adjustOxyLoss(-2 * removed)
		M.losebreath = max(0, M.losebreath - 1)
		if ((M.addictions["opioid"] || 0) >= 30 && prob(10))
			to_chat(M, SPAN_DANGER("Your skin crawls and your stomach knots as the opioids leave you."))

/datum/chemical_reaction/naloxone
	name = "Naloxone"
	id = "naloxone"
	result = "naloxone"
	required_reagents = list("morphine" = 1, "acetone" = 1, "sacid" = 1)
	result_amount = 1

// Emergency Medicine age.
/datum/chemical_reaction/naloxone/can_happen(datum/reagents/holder)
	if (!map || map.ordinal_age < 8)
		return FALSE
	return ..()

#undef ANTIDOTE_ARSENIC_PER_UNIT
#undef ANTIDOTE_CYANIDE_PER_UNIT
#undef ANTIDOTE_OPIOID_PER_UNIT
