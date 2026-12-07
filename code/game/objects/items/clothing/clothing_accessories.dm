/// Returns TRUE when accessory A fits an available slot on this clothing.
/obj/item/clothing/proc/can_attach_accessory(obj/item/clothing/accessory/A)
	if (valid_accessory_slots && istype(A) && (A.slot in valid_accessory_slots))
		.=1
	else
		return FALSE
	if (accessories.len && restricted_accessory_slots && (A.slot in restricted_accessory_slots))
		for (var/obj/item/clothing/accessory/AC in accessories)
			if (AC.slot == A.slot)
				return FALSE

/obj/item/clothing/attackby(var/obj/item/I, var/mob/user)
	// Capes and grease rubbing are in rain_gear.dm.
	if (try_fasten_cape(I, user))
		return
	if (try_waterproof(I, user))
		return
	// Re-lacing worn lamellar is in armour_parts.dm.
	if (try_relace(I, user))
		return
	// New lames or rings by hand, also in armour_parts.dm.
	if (try_refit_parts(I, user))
		return
	if (istype(I, /obj/item/clothing/accessory))

		if (!valid_accessory_slots || !valid_accessory_slots.len)
			to_chat(usr, "<span class='warning'>You cannot attach accessories of any kind to \the [src].</span>")
			return

		var/obj/item/clothing/accessory/A = I
		if (can_attach_accessory(A))
			user.drop_item()
			accessories += A
			A.on_attached(src, user)
			verbs |= /obj/item/clothing/proc/removetie_verb
			// Redraw whatever slot this garment is worn in (uniform, belt, coat, shoes).
			update_clothing_icon()
			if (istype(loc, /mob/living/human))
				var/mob/living/human/H = loc
				H.refresh_attachment_strip(src)
			return
		else
			to_chat(user, SPAN_DANGER("You cannot attach more accessories of this type to [src]."))
		return

	if (accessories.len)
		// Offer the item to each attachment in turn, until one takes it.
		for (var/obj/item/clothing/accessory/A in accessories)
			A.attackby(I, user)
			if (QDELETED(I) || I.loc != user)
				break
		return

	if (istype(I, /obj/item/stack/material/rags))
		var/obj/item/stack/material/rags/R = I
		if (secondary_action && ripable && R.amount >= 1 && health < initial(health)*4)

			to_chat(user, "You start patching \the [src]...")
			if (do_after(user, 100, user.loc))
				playsound(user.loc, 'sound/items/poster_ripped.ogg', 100, TRUE)
				to_chat(user, "You finish patching \the [src].")
				health += 5
				if (R.amount > 1)
					R.amount--
				else
					qdel(R)
				return
	else if (istype(I, /obj/item/stack/material/cloth))
		var/obj/item/stack/material/cloth/R = I
		if (secondary_action && ripable && R.amount >= 1 && health < initial(health)*4)

			to_chat(user, "You start patching \the [src]...")
			if (do_after(user, 100, user.loc))
				playsound(user.loc, 'sound/items/poster_ripped.ogg', 100, TRUE)
				to_chat(user, "You finish patching \the [src].")
				health += 10
				if (R.amount > 1)
					R.amount--
				else
					qdel(R)
				return
	else if (istype(I, /obj/item/stack/material/woolcloth))
		var/obj/item/stack/material/woolcloth/R = I
		if (secondary_action && ripable && R.amount >= 1 && health < initial(health)*4)

			to_chat(user, "You start patching \the [src]...")
			if (do_after(user, 100, user.loc))
				playsound(user.loc, 'sound/items/poster_ripped.ogg', 100, TRUE)
				to_chat(user, "You finish patching \the [src].")
				health += 12
				if (R.amount > 1)
					R.amount--
				else
					qdel(R)
				return
	else
		return
	..()

/obj/item/clothing/attack_hand(var/mob/user)
	//only forward to the attached accessory if the clothing is equipped (not in a storage)
	if (accessories.len && loc == user)
		// Several attachments: show them as tiles, so each opens by itself.
		if (accessories.len > 1 && ishuman(user) && user.client)
			var/mob/living/human/H = user
			H.toggle_attachment_strip(src)
			return
		for (var/obj/item/clothing/accessory/A in accessories)
			A.attack_hand(user)
		return
	return ..()

/obj/item/clothing/MouseDrop(var/obj/over_object)
	if (ishuman(usr) || issmall(usr))
		// Drops onto storage, hands or equipment slots move the clothing between inventories.
		if (inventory_drag_transfer(over_object, usr))
			return

		//makes sure that the clothing is equipped so that we can't drag it into our hand from miles away.
		if (!(loc == usr))
			return

		if (( usr.restrained() ) || ( usr.stat ))
			return

		if (!usr.unEquip(src))
			return
		if (istype(over_object, /obj/screen/inventory/hand))
			var/obj/screen/inventory/hand/H = over_object
			switch(H.slot_id)
				if (slot_r_hand)
					usr.put_in_r_hand(src)
				if (slot_l_hand)
					usr.put_in_l_hand(src)
		add_fingerprint(usr)

/obj/item/clothing/examine(var/mob/user)
	..(user)
	examine_rain_gear(user)
	if (accessories.len)
		for (var/obj/item/clothing/accessory/A in accessories)
			to_chat(user, "\A [A] is attached to it.")

/// Removes accessory A from this clothing and gives it to user.
/obj/item/clothing/proc/remove_accessory(mob/user, obj/item/clothing/accessory/A)
	if (!(A in accessories))
		return

	A.on_removed(user)
	accessories -= A
	update_clothing_icon()
	if (ishuman(loc))
		var/mob/living/human/H = loc
		H.refresh_attachment_strip(src)

/// Verb that lets the user pick an attached accessory to remove.
/obj/item/clothing/proc/removetie_verb()
	set name = "Remove Accessory"
	set category = null
	set src in usr
	var/mob/living/user = usr
	if (!istype(user) || user.stat || loc != user || !accessories.len)
		return
	var/obj/item/clothing/accessory/A = accessories[1]
	if (accessories.len > 1)
		var/client/connection = user.client
		var/datum/admission = persistence_admission_identity
		var/list/rows = list()
		for (var/obj/item/clothing/accessory/attached in accessories)
			if (!QDELETED(attached) && attached.loc == src)
				rows += list(picker_option("[rows.len + 1]. [attached.name]", null, attached, value = attached))
		A = pick_option(user, "Select an accessory to remove from [src].", "Remove Accessory", rows, A)
		if (QDELETED(src) || QDELETED(user) || user.stat || loc != user || user.client != connection || (connection && connection.mob != user) || persistence_admission_changed(admission))
			return
	if (QDELETED(A) || A.loc != src || !(A in accessories))
		return
	remove_accessory(user, A)
	if (!accessories.len)
		verbs -= /obj/item/clothing/proc/removetie_verb

/obj/item/clothing/emp_act(severity)
	if (accessories.len)
		for (var/obj/item/clothing/accessory/A in accessories)
			A.emp_act(severity)
	..()
// Verbs are not saved, so a restored garment lost "Remove Accessory" (and the
// holster/sheath verbs an attached accessory adds) and its accessories could
// never be taken off again. Rebuild them from the saved accessories list.
/obj/item/clothing/after_load()
	..()
	repair_restored_dye()
	if (!accessories.len)
		return
	verbs |= /obj/item/clothing/proc/removetie_verb
	for (var/obj/item/clothing/accessory/A in accessories)
		var/list/suit_verbs = A.attached_suit_verbs()
		if (suit_verbs)
			verbs |= suit_verbs

// Verbs an attached accessory adds to the garment it is attached to.
/// Returns the verbs this accessory gives its suit. None by default.
/obj/item/clothing/accessory/proc/attached_suit_verbs()
	return null

/obj/item/clothing/accessory/holster/attached_suit_verbs()
	return list(/obj/item/clothing/accessory/holster/verb/holster_verb)

/obj/item/clothing/accessory/storage/sheath/attached_suit_verbs()
	return list(/obj/item/clothing/accessory/storage/sheath/verb/sheathe_verb)
