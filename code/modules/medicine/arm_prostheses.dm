// Era medicine phase 6c (docs/era-medicine.md): hooks and arms for lost hands.
// A surgeon (medical 1.5+) fits them on help intent, like a peg leg.
// - Wooden hook (Herbalism) and iron hook (Field Surgery) replace a lost hand.
// - Wooden arm (Field Surgery) replaces a lost arm and ends in a wooden hook.
// - Jointed arm (Modern Medicine) replaces a lost arm, or just a lost hand,
//   with an articulated hand.
// A hook holds tools and weapons but cannot fire a gun or do fine work
// (surgery, writing, injections). A jointed hand holds anything.

/obj/item/weapon/prosthesis/hook_wood
	name = "wooden hook"
	desc = "A carved wooden cuff and hook, used to replace a missing hand. It holds tools, but nothing that needs fingers."
	icon_state = "hook_wood"
	limb_type = "hand"
	flammable = TRUE

/obj/item/weapon/prosthesis/hook
	name = "iron hook"
	desc = "A wooden cuff with an iron hook, used to replace a missing hand. It holds tools, but nothing that needs fingers."
	icon_state = "hook"
	limb_type = "hand"

/obj/item/weapon/prosthesis/arm_wood
	name = "wooden arm"
	desc = "A strapped wooden arm ending in a hook, used to replace a missing arm."
	icon_state = "arm_wood"
	limb_type = "arm"
	flammable = TRUE

/obj/item/weapon/prosthesis/arm_jointed
	name = "jointed arm"
	desc = "A modern artificial arm with an elbow joint and an articulated hand. It replaces a missing arm or just a missing hand."
	icon_state = "arm_jointed"
	limb_type = "arm"

// A stump made for a limb that came off cleanly and left no stump to fit.
/obj/item/organ/external/stump/prosthetic/New(var/mob/living/human/holder, var/internal, var/obj/item/organ/external/limb)
	if (istext(limb))
		var/list/info = prosthetic_stump_info(limb)
		if (info)
			limb_name = limb
			name = "stump of \a [info[1]]"
			body_part = info[2]
			parent_organ = info[3]
			joint = info[4]
			amputation_point = info[5]
			max_damage = info[6]
		limb = null
	..(holder, internal, limb)

/// Returns the stump details (names, hand and limb data) for limb_name.
/proc/prosthetic_stump_info(limb_name)
	switch (limb_name)
		if ("l_hand")
			return list("left hand", HAND_LEFT, "l_arm", "left wrist", "left wrist", 60)
		if ("r_hand")
			return list("right hand", HAND_RIGHT, "r_arm", "right wrist", "right wrist", 60)
		if ("l_arm")
			return list("left arm", ARM_LEFT, "chest", "left elbow", "left shoulder", 60)
		if ("r_arm")
			return list("right arm", ARM_RIGHT, "chest", "right elbow", "right shoulder", 60)
		// Leg and foot stumps are made only when a fitted leg comes back from a trip.
		if ("l_leg")
			return list("left leg", LEG_LEFT, "groin", "left knee", "left hip", 60)
		if ("r_leg")
			return list("right leg", LEG_RIGHT, "groin", "right knee", "right hip", 60)
		if ("l_foot")
			return list("left foot", FOOT_LEFT, "l_leg", "left ankle", "left ankle", 60)
		if ("r_foot")
			return list("right foot", FOOT_RIGHT, "r_leg", "right ankle", "right ankle", 60)
	return null

// The stump of a lost hand, or of a lost arm, with nothing fitted yet; makes
// one when the limb came off cleanly. Null if the limb is still there.
/// Returns the stump of limb_name that has no prosthesis fitted, or null.
/mob/living/human/proc/prosthesis_free_stump(limb_name)
	var/obj/item/organ/external/E = organs_by_name[limb_name]
	if (E)
		return (E.is_stump() && !E.prosthesis) ? E : null
	E = new /obj/item/organ/external/stump/prosthetic(src, FALSE, limb_name)
	return organs_by_name[limb_name] == E ? E : null

// The fitted prosthesis on a hand stump, as "hook" or "hand", or null.
/// Returns whether the prosthesis on hand_name grips as a hand or a hook, or null if none.
/mob/living/human/proc/prosthetic_grip(hand_name)
	var/obj/item/organ/external/E = organs_by_name[hand_name]
	if (!E || !E.is_stump() || !E.prosthesis)
		return null
	return E.prosthesis_type == "hand_jointed" || E.prosthesis_type == "arm_jointed" ? "hand" : "hook"

/// Returns TRUE when a hook cannot hold item W.
/proc/prosthetic_hook_refuses(obj/item/W)
	return istype(W, /obj/item/weapon/gun) || istype(W, /obj/item/weapon/surgery) || istype(W, /obj/item/weapon/pen) || istype(W, /obj/item/weapon/reagent_containers/syringe)

// Called from put_in_l_hand() and put_in_r_hand().
/// Returns TRUE when the prosthesis on hand_name can hold W, else tells the wearer why not.
/mob/living/human/proc/prosthetic_hand_can_hold(obj/item/W, hand_name)
	if (prosthetic_grip(hand_name) != "hook" || !prosthetic_hook_refuses(W))
		return TRUE
	to_chat(src, SPAN_WARNING("Your hook cannot grip \the [W] well enough."))
	return FALSE

/// Returns left or right for the side code l or r.
/mob/living/human/proc/prosthesis_side_name(side)
	return side == "l" ? "left" : "right"

// Called from /obj/item/weapon/prosthesis/attack() for hands and arms.
/// Starts fitting this prosthesis to the missing arm or hand of C, done by user. mod scales the medical experience gained.
/obj/item/weapon/prosthesis/proc/attach_upper_limb(mob/living/human/C, mob/living/human/user, mod)
	for (var/side in list("l", "r"))
		var/obj/item/organ/external/arm = C.organs_by_name["[side]_arm"]
		var/arm_missing = !arm || (arm.is_stump() && !arm.prosthesis)
		var/obj/item/organ/external/hand = C.organs_by_name["[side]_hand"]
		var/hand_missing = !hand || (hand.is_stump() && !hand.prosthesis)
		if (limb_type == "arm" && arm_missing)
			var/where = "[C.prosthesis_side_name(side)] shoulder"
			user.visible_message("[user] starts to fit \the [src] to [C]'s [where]...", "You start fitting \the [src] to [C]'s [where]...")
			if (do_after(user, 150 * user.getStatCoeff("medical"), C))
				finish_upper_limb(C, user, side, TRUE, 5 * mod)
			return
		if (hand_missing && !arm_missing && (limb_type == "hand" || icon_state == "arm_jointed"))
			var/where = "[C.prosthesis_side_name(side)] wrist"
			user.visible_message("[user] starts to fit \the [src] to [C]'s [where]...", "You start fitting \the [src] to [C]'s [where]...")
			if (do_after(user, 130 * user.getStatCoeff("medical"), C))
				finish_upper_limb(C, user, side, FALSE, 3 * mod)
			return
	if (limb_type == "hand")
		to_chat(user, "[C] has no wrist stump to fit \the [src] to. A lost arm needs a whole arm.")
	else
		to_chat(user, "[C] has no arm or hand missing.")

/// Finishes fitting the prosthesis to patient on the given side, granting user medical experience.
/obj/item/weapon/prosthesis/proc/finish_upper_limb(mob/living/human/patient, mob/living/human/user, side, whole_arm, medical_experience)
	if (QDELETED(src) || QDELETED(patient) || (patient != user && (!patient.Adjacent(user) || tree_melee_blocked(user, patient))))
		return
	var/hand_type = icon_state
	if (whole_arm)
		var/obj/item/organ/external/arm = patient.prosthesis_free_stump("[side]_arm")
		if (!arm)
			return
		arm.prosthesis = TRUE
		arm.prosthesis_type = icon_state
	else
		var/obj/item/organ/external/support = patient.get_organ("[side]_arm")
		if (!support || (support.is_stump() && !support.prosthesis))
			return
		if (icon_state == "arm_jointed")
			hand_type = "hand_jointed"
	var/obj/item/organ/external/hand = patient.prosthesis_free_stump("[side]_hand")
	if (hand)
		hand.prosthesis = TRUE
		hand.prosthesis_type = hand_type
	else if (!whole_arm)
		return
	user.visible_message("[user] finishes fitting \the [src] to [patient].", "You finish fitting \the [src] to [patient].")
	patient.update_mutations(1)
	user.adaptStat("medical", medical_experience)
	qdel(src)

// Overlay states for every fitted prosthesis, for update_mutations().
// A hand fitted as part of a whole arm is drawn by the arm.
/// Returns the overlay states for all prostheses this mob wears.
/mob/living/human/proc/prosthesis_overlay_states()
	. = list()
	for (var/limb in list("l_leg", "r_leg", "l_foot", "r_foot", "l_arm", "r_arm", "l_hand", "r_hand"))
		var/obj/item/organ/external/E = organs_by_name[limb]
		if (!E || !E.prosthesis || !E.prosthesis_type || E.prosthesis_type == "none")
			continue
		var/side = copytext(limb, 1, 2)
		if (findtext(limb, "_hand"))
			var/obj/item/organ/external/arm = organs_by_name["[side]_arm"]
			if (arm && arm.prosthesis)
				continue
		. += "[E.prosthesis_type]_[side]"
