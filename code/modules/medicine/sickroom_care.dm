// Era medicine phase 3 (docs/era-medicine.md): organised care for the sick.
// A laid-out sickroom: a patient with a severe illness resting in a bed under
// a roof, with another bed within SICKROOM_REACH tiles, gets a slow course of
// care, as long as their society knows Field Surgery. It counts as treatment,
// so the body also fights at the treated pace (handle_immunity()). Medicine
// is still faster: herbs run at 0.3, fluids for cholera at 0.15.

#define SICKROOM_CARE 0.1
#define SICKROOM_REACH 2

/mob/living/human/proc/in_sickroom()
	if (!resting_in_bed() || !isturf(loc))
		return FALSE
	var/area/A = get_area(src)
	if (!A || A.location != AREA_INSIDE)
		return FALSE
	var/obj/structure/own = buckled
	for (var/obj/structure/bed/B in range(SICKROOM_REACH, src))
		if (B != own && !istype(B, /obj/structure/bed/chair))
			return TRUE
	for (var/obj/structure/medicalbed/B in range(SICKROOM_REACH, src))
		if (B != own)
			return TRUE
	return FALSE

// Called each Life tick before immunity reads disease_treatment.
/mob/living/human/proc/sickroom_care()
	if (!is_severe_disease() || !in_sickroom() || !medicine_can_supply(src, "field_surgery"))
		return FALSE
	receive_disease_treatment(SICKROOM_CARE)
	return TRUE

#undef SICKROOM_CARE
#undef SICKROOM_REACH

// Surgical Theory: a surgeon who knows it ties off the vessels after a
// surgical amputation, so the new stump does not bleed. Without it the stump
// bleeds until it is bandaged, as before.
/proc/tie_off_amputation(mob/user, mob/living/human/target, obj/item/organ/external/parent)
	if (!parent || QDELETED(parent) || !medicine_can_supply(user, "surgical_theory"))
		return FALSE
	var/datum/wound/lost_limb/stump_wound = null
	for (var/datum/wound/lost_limb/W in parent.wounds)
		stump_wound = W // the newest one is last
	if (!stump_wound)
		return FALSE
	stump_wound.clamped = TRUE
	to_chat(user, SPAN_NOTICE("You tie off the vessels in the stump, so it will not bleed."))
	return TRUE
