// Era medicine phase 6d (docs/era-medicine.md): paper medical records.
// A doctor who consults the handbook on a patient while holding a blank
// sheet of paper in the other hand writes down what the handbook found. The
// patient carries the sheet like any paper, so it travels between regions
// with them; nothing is stored anywhere else (Val chose this on 2026-11-29).

/// Returns record lines describing H's missing and fitted limbs.
/proc/medical_record_limb_lines(mob/living/human/H)
	. = list()
	var/list/names = list("l_arm" = "left arm", "r_arm" = "right arm", "l_hand" = "left hand", "r_hand" = "right hand", "l_leg" = "left leg", "r_leg" = "right leg", "l_foot" = "left foot", "r_foot" = "right foot")
	var/list/fitted = list("pegleg" = "a wooden pegleg", "woodleg" = "a wooden leg", "woodfoot" = "a wooden foot", "hook_wood" = "a wooden hook", "hook" = "an iron hook", "arm_wood" = "a wooden arm", "arm_jointed" = "a jointed arm", "hand_jointed" = "a jointed hand")
	for (var/limb in names)
		var/obj/item/organ/external/E = H.organs_by_name[limb]
		if (E && !E.is_stump())
			continue
		// A hand or foot lost with its arm or leg is part of that loss.
		var/parent = (limb == "l_hand") ? "l_arm" : (limb == "r_hand") ? "r_arm" : (limb == "l_foot") ? "l_leg" : (limb == "r_foot") ? "r_leg" : null
		if (parent)
			var/obj/item/organ/external/P = H.organs_by_name[parent]
			if (!P || P.is_stump())
				continue
		var/line = "Lost the [names[limb]]"
		if (E && E.prosthesis && fitted[E.prosthesis_type])
			line += ", fitted with [fitted[E.prosthesis_type]]"
		. += "[line]."

/// Returns the text of H's medical record as examined by user: blood type, illness, immunity and limbs.
/obj/item/weapon/doctor_handbook/proc/medical_record_text(mob/living/human/user, mob/living/human/H)
	var/list/lines = list()
	lines += "Blood type: [H.b_type]"
	var/illness = diagnose_disease(H)
	lines += illness ? illness : "No illness found."
	for (var/line in diagnose_immunity(H))
		lines += line
	var/list/limbs = medical_record_limb_lines(H)
	lines += limbs.len ? jointext(limbs, "<br>") : "All limbs present."
	var/doctor = istype(user) ? (user.real_name || user.name) : "unknown"
	return "<b>Medical record</b>: [H.real_name || H.name]<br>[jointext(lines, "<br>")]<br><i>Examined by [doctor].</i>"

// Called at the end of the handbook's examination of a living patient.
/// Writes H's medical record onto a blank paper in user's other hand. Returns the paper, or null.
/obj/item/weapon/doctor_handbook/proc/write_medical_record(mob/living/human/user, mob/living/human/H)
	if (!istype(user) || !istype(H) || H.stat == DEAD)
		return null
	var/obj/item/weapon/paper/P = user.get_inactive_hand()
	if (!istype(P) || P.type != /obj/item/weapon/paper || length(P.info))
		return null
	P.info = medical_record_text(user, H)
	P.name = "medical record ([H.real_name || H.name])"
	P.updateinfolinks()
	P.update_icon()
	to_chat(user, SPAN_NOTICE("You write [H == user ? "your" : "[H]'s"] medical record on \the [P]."))
	return P
