// Era medicine phase 3 (docs/era-medicine.md): organised care for the sick.
// A laid-out sickroom: a patient with a severe illness resting in a bed under
// a roof, with another bed within SICKROOM_REACH tiles, gets a slow course of
// care, as long as their society knows Field Surgery. It counts as treatment,
// so the body also fights at the treated pace (handle_immunity()). Medicine
// is still faster: herbs run at 0.3, fluids for cholera at 0.15. A clean
// sickroom (Sanitation, below) runs at 0.15.

#define SICKROOM_CARE 0.1
#define SICKROOM_REACH 2
#define CLEAN_SICKROOM_CARE 0.15

/// Returns TRUE when this mob rests in a bed inside a room.
/mob/living/human/proc/in_sickroom()
	if (!resting_in_bed() || !isturf(loc))
		return FALSE
	var/area/A = get_area(src)
	if (!A || A.location != AREA_INSIDE)
		return FALSE
	var/obj/structure/own = buckled
	for (var/obj/structure/bed/B in range(SICKROOM_REACH, src))
		if (B != own && !istype(B, /obj/structure/bed/chair) && !storey_out_of_reach(src, B))
			return TRUE
	for (var/obj/structure/medicalbed/B in range(SICKROOM_REACH, src))
		if (B != own && !storey_out_of_reach(src, B))
			return TRUE
	return FALSE

// Called each Life tick before immunity reads disease_treatment.
/// Applies sickroom care effects for a severely ill mob resting in a sickroom. Returns TRUE when care applied.
/mob/living/human/proc/sickroom_care()
	if (resting_in_bed())
		soil_bedding()
	if (!is_severe_disease() || !in_sickroom() || !medicine_can_supply(src, "field_surgery"))
		return FALSE
	var/care = SICKROOM_CARE
	if (medicine_can_supply(src, "sanitation") && !sickroom_unclean_reason())
		care = CLEAN_SICKROOM_CARE
	receive_disease_treatment(care)
	return TRUE

// ---- Sanitation (phase 3d) --------------------------------------------------
// With Sanitation known, a clean sickroom cares faster: a washed sheet on the
// patient's bed and no blood, vomit, mucus, urine, dirt or dung within
// SICKROOM_REACH tiles. A patient bleeding from an open wound soils the sheet.

// The bedsheet on the patient's bed, if any.
/// Returns the bedsheet on this mob's tile, or null.
/mob/living/human/proc/sickroom_bedding()
	if (!isturf(loc))
		return null
	for (var/obj/item/weapon/bedsheet/sheet in loc) // any storey: the storey is checked below
		if (!QDELETED(sheet) && storey_same_actual_floor(src, sheet))
			return sheet
	return null

/// Returns TRUE when the bedsheet is stained with blood or waste.
/obj/item/weapon/bedsheet/proc/is_soiled()
	return istype(blood_DNA, /list) || shit_overlay || piss_overlay

// The first filth within reach of T, or null.
/// Returns filth within reach of turf T, or null if it is clean.
/proc/sickroom_filth_near(turf/T, reach = SICKROOM_REACH, storey = 0)
	for (var/turf/near in range(reach, T))
		for (var/obj/effect/decal/cleanable/C in near) // any storey: the storey is checked below
			if (length(loft_pieces) && decal_storey(C) != storey)
				continue // filth on another storey (loft_storeys.dm)
			if (istype(C, /obj/effect/decal/cleanable/blood) || istype(C, /obj/effect/decal/cleanable/vomit) || istype(C, /obj/effect/decal/cleanable/mucus) || istype(C, /obj/effect/decal/cleanable/urine) || istype(C, /obj/effect/decal/cleanable/dirt))
				return C
		for (var/obj/item/weapon/reagent_containers/food/snacks/poo/dung in near) // any storey: the storey is checked below
			if (!length(loft_pieces) || storey_of(dung) == storey)
				return dung
	return null

// Why this sickroom is not clean, or null when it is.
/// Returns the reason this mob's sickroom is unclean, or null if it is clean.
/mob/living/human/proc/sickroom_unclean_reason()
	var/obj/item/weapon/bedsheet/sheet = sickroom_bedding()
	if (!sheet)
		return "the bed has no sheet"
	if (sheet.is_soiled())
		return "the bedsheet needs washing"
	var/atom/filth = sickroom_filth_near(loc, SICKROOM_REACH, storey_of(src))
	if (filth)
		return "there is [filth.name] on the floor"
	return null

// A patient bleeding from an open, unbandaged wound bloodies the sheet.
/// Soils the bedsheet under this mob if they are bleeding. Returns TRUE when soiled.
/mob/living/human/proc/soil_bedding()
	var/obj/item/weapon/bedsheet/sheet = sickroom_bedding()
	if (!sheet || sheet.is_soiled())
		return FALSE
	for (var/obj/item/organ/external/E in organs)
		for (var/datum/wound/W in E.wounds)
			if (!W.internal && !W.bandaged && W.bleeding())
				sheet.add_blood(src)
				return TRUE
	return FALSE

// The doctor's handbook line for a patient in a sickroom that is not clean.
/// Returns the handbook line on sickroom cleanliness for H, or null.
/proc/handbook_sanitation_line(mob/user, mob/living/human/H)
	if (!istype(H) || !H.is_severe_disease() || !H.in_sickroom() || !medicine_can_supply(user, "sanitation"))
		return null
	var/reason = H.sickroom_unclean_reason()
	if (!reason)
		return "The sickroom is clean, so care here works faster."
	return "Clean the sickroom and care here works faster: [reason]."

#undef SICKROOM_CARE
#undef SICKROOM_REACH
#undef CLEAN_SICKROOM_CARE

// Surgical Theory: a surgeon who knows it ties off the vessels after a
// surgical amputation, so the new stump does not bleed. Without it the stump
// bleeds until it is bandaged, as before.
/// Ties off the stump wound at parent after an amputation by user. Returns TRUE on success.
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
