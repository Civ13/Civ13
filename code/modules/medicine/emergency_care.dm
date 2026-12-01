// Era medicine phase 5 (docs/era-medicine.md): triage, blood banks and
// resuscitation.
// - Triage advice: a reader who can triage (a medic, or medical skill 50)
//   gets the tag the doctor's handbook would give the patient.
// - Labelled blood packs: a filled blood pack is named for the blood type it
//   holds, so a blood bank can sort and match packs.
// - Trained resuscitation (Modern Medicine): a rescuer whose society knows it
//   has a better chance of restarting a heart with CPR.

#define CPR_TRAINED_BONUS 15

// The tag the handbook suggests, or null when the patient is unhurt.
/// Returns the suggested triage colour for H.
/proc/triage_suggestion(mob/living/human/H)
	if (H.stat == DEAD)
		return "black"
	var/blood_fraction = 1
	if (H.vessel && H.species && H.species.blood_volume)
		blood_fraction = H.vessel.get_reagent_amount("blood") / H.species.blood_volume
	if (H.stat != CONSCIOUS || blood_fraction < 0.7 || H.health < H.maxHealth * 0.4 || H.shock_stage >= 40)
		return "red"
	var/broken = FALSE
	for (var/obj/item/organ/external/E in H.organs)
		if (E.status & ORGAN_BROKEN)
			broken = TRUE
			break
	if (broken || H.health < H.maxHealth * 0.8)
		return "yellow"
	if (H.health < H.maxHealth)
		return "green"
	return null

/// Returns the handbook triage line for H if user can triage, else null.
/proc/handbook_triage_line(mob/user, mob/living/human/H)
	if (!can_triage(user))
		return null
	var/colour = triage_suggestion(H)
	if (!colour)
		return null
	var/list/meanings = triage_tag_meanings()
	var/line = "Triage: tag [colour] ([meanings[colour]])."
	if (H.triage_tag && H.triage_tag != colour)
		line += " It is tagged [H.triage_tag]."
	return line

/// Renames the bag after the blood type or saline it holds.
/obj/item/weapon/reagent_containers/blood/proc/update_blood_label()
	var/datum/reagent/blood/B = reagents ? locate() in reagents.reagent_list : null
	if (B && islist(B.data) && B.data["blood_type"])
		name = "blood pack ([B.data["blood_type"]])"
	else if (reagents && reagents.has_reagent("saline_glucose"))
		name = "blood pack (saline glucose)"
	else if (!reagents || !reagents.total_volume)
		name = initial(name)

/// Returns the CPR bonus for rescuer when they have modern medicine.
/proc/cpr_trained_bonus(mob/living/human/rescuer)
	return medicine_can_supply(rescuer, "modern_medicine") ? CPR_TRAINED_BONUS : 0

#undef CPR_TRAINED_BONUS
