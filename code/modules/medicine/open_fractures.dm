// Era medicine phase 3c (docs/era-medicine.md): open (compound) fractures.
// A break under a deep open cut or puncture on the same part is an open
// fracture. Splinted, it still mends, but at half pace until the bone is
// set. Setting it is surgeon's work: the setter's society must know Surgical
// Theory and the wound must be clean first (washed with soap, or rinsed
// with spirits). Field Surgery alone can set only a closed break.

#define OPEN_FRACTURE_WOUND 20

// TRUE when this part's break lies under a deep open wound.
/// Returns TRUE when the limb has a broken bone with a deep open wound.
/obj/item/organ/external/proc/is_compound_fracture()
	if (!(status & ORGAN_BROKEN))
		return FALSE
	for (var/datum/wound/W in wounds)
		if (!W.internal && W.damage >= OPEN_FRACTURE_WOUND && (W.damage_type == CUT || W.damage_type == PIERCE))
			return TRUE
	return FALSE

// Splinted mending held back this Life tick (handle_fracture_healing()):
// an open fracture not yet set mends at half pace, resting or not.
/// Returns the movement lag from an unset open fracture, or 0 if there is none.
/obj/item/organ/external/proc/open_fracture_lag()
	if (bone_set || !is_compound_fracture())
		return 0
	return (owner && owner.lying ? 2 : 1) / 2

// Called by try_set_bone() before a bone is set. Returns a refusal for an
// open fracture the setter cannot set yet, or null when setting may go on.
/// Returns the reason user cannot set this open fracture yet, or null if they can.
/obj/item/organ/external/proc/open_fracture_refusal(mob/user)
	if (!is_compound_fracture())
		return null
	if (!medicine_can_supply(user, "surgical_theory"))
		return "The bone in the [name] is through the skin. Setting an open fracture takes a surgeon who knows Surgical Theory; keep it splinted and the wound covered."
	if (has_unclean_open_wound())
		return "Clean the wound over the break in the [name] first, with soap or with wine or spirits."
	return null

#undef OPEN_FRACTURE_WOUND
