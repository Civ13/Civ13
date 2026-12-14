// Fitted prostheses and artificial organs travel with a character between
// regions and survive an admin revive, so a trip never takes off a hook or a pegleg or swaps an artificial
// heart back for a natural one. Cleaned on both sides: an entry the
// destination does not know is dropped, never the character.
// Payload field "fitted" = list("limbs" = list(limb tag = prosthesis type),
// "organs" = list(device key = damage)).

// Restored in this order, so a leg or arm stump exists before its foot or hand.
/proc/region_travel_prosthesis_limbs()
	return list("l_leg", "r_leg", "l_arm", "r_arm", "l_foot", "r_foot", "l_hand", "r_hand")

/// Returns every prosthesis_type a fitted limb can carry.
/proc/region_travel_prosthesis_types()
	. = list("hand_jointed")
	for (var/path in typesof(/obj/item/weapon/prosthesis))
		var/obj/item/weapon/prosthesis/P = path
		var/state = initial(P.icon_state)
		if (state && !(state in .))
			. += state

/// Returns device key -> artificial organ type for every device that travels.
/proc/region_travel_device_types()
	return list(
		"glass_eyes" = /obj/item/organ/eyes/glass,
		"retinal_implant" = /obj/item/organ/eyes/retinal_implant,
		"pacemaker" = /obj/item/organ/pacemaker,
		"cochlear_implant" = /obj/item/organ/cochlear_implant,
		"artificial_heart" = /obj/item/organ/heart/artificial,
		"artificial_kidneys" = /obj/item/organ/kidneys/artificial)

/// Returns this character's fitted prostheses and devices for a trip, or null when there are none.
/mob/living/human/proc/region_travel_fitted()
	var/list/limbs = list()
	for (var/tag in region_travel_prosthesis_limbs())
		var/obj/item/organ/external/E = organs_by_name[tag]
		if (E && E.prosthesis && istext(E.prosthesis_type) && E.prosthesis_type != "none")
			limbs[tag] = E.prosthesis_type
	var/list/organs = list()
	var/list/devices = region_travel_device_types()
	for (var/key in devices)
		for (var/obj/item/organ/O in internal_organs)
			if (O.type == devices[key] && !(O.status & ORGAN_DEAD))
				organs[key] = clamp(round(O.damage), 0, 200)
				break
	if (!limbs.len && !organs.len)
		return null
	. = list()
	if (limbs.len)
		.["limbs"] = limbs
	if (organs.len)
		.["organs"] = organs

/// Returns F with every entry this world does not know dropped.
/proc/region_travel_fitted_clean(list/F)
	. = list()
	if (!islist(F))
		return
	var/list/limbs = list()
	if (islist(F["limbs"]))
		var/list/types = region_travel_prosthesis_types()
		for (var/tag in region_travel_prosthesis_limbs())
			var/kind = F["limbs"][tag]
			if (istext(kind) && (kind in types))
				limbs[tag] = kind
	var/list/organs = list()
	if (islist(F["organs"]))
		var/list/devices = region_travel_device_types()
		for (var/key in devices)
			var/damage = F["organs"][key]
			if (isnum(damage))
				organs[key] = clamp(round(damage), 0, 200)
	if (limbs.len)
		.["limbs"] = limbs
	if (organs.len)
		.["organs"] = organs

// Called after region_travel_restore_limbs(), once lost limbs are off again,
// and from revive() after the body is rebuilt (rebuilt = TRUE): a regrown limb
// comes off again so the prosthesis stays, and devices come back undamaged.
/// Fits the prostheses and devices in F to this fresh body.
/mob/living/human/proc/region_travel_restore_fitted(list/F, rebuilt = FALSE)
	F = region_travel_fitted_clean(F)
	var/list/limbs = F["limbs"]
	for (var/tag in limbs)
		var/obj/item/organ/external/E = organs_by_name[tag]
		if (E && !E.is_stump())
			if (!rebuilt)
				continue // the limb is whole here; nothing to fit
			E.removed(null)
			qdel(E)
			E = organs_by_name[tag]
			if (E && !E.is_stump())
				continue
		if (!E)
			E = new /obj/item/organ/external/stump/prosthetic(src, FALSE, tag)
			if (organs_by_name[tag] != E)
				continue
		E.prosthesis = TRUE
		E.prosthesis_type = limbs[tag]
	var/list/organs = F["organs"]
	var/list/devices = region_travel_device_types()
	for (var/key in organs)
		region_travel_fit_device(devices[key], rebuilt ? 0 : organs[key])
	if (limbs && limbs.len)
		update_mutations(1)

/// Places a new device of path in this body, in place of the organ it replaces, with the given damage.
/mob/living/human/proc/region_travel_fit_device(path, damage)
	var/obj/item/organ/O = new path(null)
	var/obj/item/organ/external/affected = get_organ(O.parent_organ)
	if (!affected || affected.is_stump())
		qdel(O)
		return
	// Taken out quietly: removed() would kill the body for a vital organ.
	var/obj/item/organ/old = internal_organs_by_name[O.organ_tag]
	if (old)
		internal_organs -= old
		affected.internal_organs -= old
		internal_organs_by_name -= O.organ_tag
		old.owner = null
		qdel(old)
	O.replaced(src, affected)
	O.damage = clamp(damage, 0, O.max_damage - 1)
