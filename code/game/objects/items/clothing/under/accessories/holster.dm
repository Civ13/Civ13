/obj/item/clothing/accessory/holster
	strip_click_removes = FALSE
	name = "shoulder holster"
	desc = "A handgun holster."
	icon_state = "holster"
	slot = "utility"
	var/obj/item/holstered = null // carried
	var/obj/item/holstered2 = null // carried: for double holsters
	var/capacity = 1
	ripable = FALSE
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;holstered;holstered2"
/// Places item I into the holster for user, refusing if it is full.
/obj/item/clothing/accessory/holster/proc/holster(var/obj/item/I, var/mob/living/user)
	if (holstered && istype(user) && capacity == 1)
		to_chat(user, "<span class='warning'>There is already \a [holstered] holstered here!</span>")
		return

	if (holstered && holstered2 && istype(user) && capacity == 2)
		to_chat(user, "<span class='warning'>There are already \a [holstered] and \a [holstered2] holstered here!</span>")
		return

	if (!(I.slot_flags & SLOT_HOLSTER))
		to_chat(user, "<span class='warning'>[I] won't fit in [src]!</span>")
		return
	/*if (istype(I, /obj/item/weapon/gun))
		var/obj/item/weapon/gun/G = I
		if (G.silencer)
			to_chat(user, "<span class='warning'>[I] won't fit in [src]!</span>")
			return*/ //Comments it out until special holsters for silenced pistols can be made
	if (istype(user))
		user.stop_aiming(no_message=1)
	if (capacity == 1)
		holstered = I
		user.drop_from_inventory(holstered)
		holstered.loc = src
		holstered.add_fingerprint(user)
		w_class = max(w_class, holstered.w_class)
		user.visible_message("<span class='notice'>[user] holsters \the [holstered].</span>", "<span class='notice'>You holster \the [holstered].</span>")
		name = "occupied [initial(name)]"
	else if (capacity == 2)
		if (holstered && !holstered2)
			holstered2 = I
			user.drop_from_inventory(holstered2)
			holstered2.loc = src
			holstered2.add_fingerprint(user)
			w_class = max(w_class, holstered2.w_class)
			user.visible_message("<span class='notice'>[user] holsters \the [holstered2].</span>", "<span class='notice'>You holster \the [holstered2].</span>")
			name = "occupied [initial(name)]"
		else if (!holstered)
			holstered = I
			user.drop_from_inventory(holstered)
			holstered.loc = src
			holstered.add_fingerprint(user)
			w_class = max(w_class, holstered.w_class)
			user.visible_message("<span class='notice'>[user] holsters \the [holstered].</span>", "<span class='notice'>You holster \the [holstered].</span>")
			name = "occupied [initial(name)]"
		else //this really shouldn't happen
			return

/// Clears the holster's record of its holstered item and restores its name.
/obj/item/clothing/accessory/holster/proc/clear_holster()
	if (capacity == 1)
		holstered = null
		name = initial(name)

// Puts a drawn gun into one of the user's hands. On failure (lying down,
// for one) the gun stays in the holster rather than dropping (#6961).
/// Puts item G into a hand of user. Returns TRUE on success.
/obj/item/clothing/accessory/holster/proc/holster_draw_into_hand(mob/user, obj/item/G)
	if (user.put_in_active_hand(G) || user.put_in_inactive_hand(G))
		user.update_inv_l_hand()
		user.update_inv_r_hand()
		return TRUE
	to_chat(user, SPAN_WARNING("You can't get \the [G] into your hand right now."))
	return FALSE

/// Draws holstered item I into user's hand. Returns FALSE if their hands are full.
/obj/item/clothing/accessory/holster/proc/draw_holstered_item(mob/user, obj/item/I)
	if (istype(user.get_active_hand(),/obj) && istype(user.get_inactive_hand(),/obj))
		to_chat(user, "<span class='warning'>You need an empty hand to draw \the [I]!</span>")
		return FALSE
	if (!holster_draw_into_hand(user, I))
		return FALSE
	if (user.a_intent == I_HARM)
		usr.visible_message(
			"<span class='danger'>[user] draws \the [I], ready to shoot!</span>",
			"<span class='warning'>You draw \the [I], ready to shoot!</span>"
			)
	else
		user.visible_message(
			"<span class='notice'>[user] draws \the [I], pointing it at the ground.</span>",
			"<span class='notice'>You draw \the [I], pointing it at the ground.</span>"
			)
	I.add_fingerprint(user)
	return TRUE

/// Draws a holstered item for user.
/obj/item/clothing/accessory/holster/proc/unholster(mob/user as mob)
	if (holstered && capacity == 1)
		if (!draw_holstered_item(user, holstered))
			return
		w_class = initial(w_class)
		clear_holster()
	else if (holstered2 && capacity == 2)
		if (!draw_holstered_item(user, holstered2))
			return
		w_class = initial(w_class)
		if (holstered)
			w_class = max(w_class, holstered.w_class)
		holstered2 = null
	else if (holstered && capacity == 2)
		if (!draw_holstered_item(user, holstered))
			return
		w_class = initial(w_class)
		holstered = null
		name = initial(name)

/obj/item/clothing/accessory/holster/attack_hand(mob/user as mob)
	if (has_suit)	//if we are part of a suit
		if (holstered || holstered2)
			unholster(user)
		return

	..(user)

/obj/item/clothing/accessory/holster/attackby(obj/item/W as obj, mob/user as mob)
	holster(W, user)

/obj/item/clothing/accessory/holster/emp_act(severity)
	if (holstered)
		holstered.emp_act(severity)
	if (holstered2)
		holstered2.emp_act(severity)
	..()

/obj/item/clothing/accessory/holster/examine(mob/user)
	..(user)
	if (capacity == 1)
		if (holstered)
			to_chat(user, "A [holstered] is holstered here.")
		else
			to_chat(user, "It is empty.")
	else if (capacity == 2)
		if (holstered && !holstered2)
			to_chat(user, "A [holstered] is holstered here.")
		else if (holstered && holstered2)
			to_chat(user, "A [holstered] and a [holstered2] are holstered here.")
		else if (!holstered && holstered2)
			to_chat(user, "A [holstered2] is holstered here.")
		else
			to_chat(user, "It is empty.")
/obj/item/clothing/accessory/holster/on_attached(obj/item/clothing/under/S, mob/user as mob)
	..()
	has_suit.verbs += /obj/item/clothing/accessory/holster/verb/holster_verb

/obj/item/clothing/accessory/holster/on_removed(mob/user as mob)
	has_suit.verbs -= /obj/item/clothing/accessory/holster/verb/holster_verb
	..()

//For the holster hotkey
/obj/item/clothing/accessory/holster/verb/holster_verb()
	set name = "Holster"
	set category = null
	set src in usr
	if (!istype(usr, /mob/living)) return
	if (usr.stat) return

	//can't we just use src here?
	var/obj/item/clothing/accessory/holster/H = null
	if (istype(src, /obj/item/clothing/accessory/holster))
		H = src
	else if (istype(src, /obj/item/clothing/under))
		var/obj/item/clothing/under/S = src
		if (S.accessories.len)
			H = locate() in S.accessories

	if (!H)
		to_chat(usr, "<span class='warning'>Something is very wrong.</span>")

	if (!H.holstered)
		var/obj/item/W = usr.get_active_hand()
		if (!istype(W, /obj/item))
			to_chat(usr, "<span class='warning'>You need your gun equipped to holster it.</span>")
			return
		H.holster(W, usr)
	else
		H.unholster(usr)

/obj/item/clothing/accessory/holster/armpit
	name = "armpit holster"
	desc = "A worn-out handgun holster. Perfect for concealed carry"
	icon_state = "holster"

/obj/item/clothing/accessory/holster/waist
	name = "waist holster"
	desc = "A handgun holster. Made of expensive leather."
	icon_state = "holster"
	overlay_state = "holster_low"

/obj/item/clothing/accessory/holster/chest
	name = "chest holster"
	desc = "A handgun holster with slung around the chest."
	icon_state = "waist_holster"
	overlay_state = "waist_holster"

/obj/item/clothing/accessory/holster/hip
	name = "hip holster"
	desc = "A handgun holster slung low on the hip."
	icon_state = "holster_hip"

/obj/item/clothing/accessory/holster/hip/double
	name = "double hip holster"
	desc = "A double handgun holster slung low on the hip."
	icon_state = "holster_hip2"
	capacity = 2

/obj/item/clothing/accessory/holster/tactical
	name = "hip holster"
	desc = "A handgun holster slung low on the hip."
	icon_state = "tacholster"

/obj/item/clothing/accessory/holster/replicantkama
	name = "replicant kama"
	desc = "A kama skirt with a built in holster slung low on the hip."
	icon_state = "replicant_kama"

// The keyboard action addresses the wearer, not an ambiguous item verb.
// Only worn garments are scanned; a loose or stored carrier never qualifies.
// The shoulder inventory slot is also a fallback after worn holsters and sheaths.
/// Verb bound to a key that draws from or returns an item to a holster worn on the body.
/mob/living/human/verb/toggle_worn_holster()
	set name = "toggle-worn-holster"
	set hidden = TRUE
	if (usr == src && client)
		client.agent_human_input()
	try_worn_holster()

/// Tries to holster or draw using a holster worn on belt, uniform, suit or shoes. Returns FALSE if the user cannot act.
/mob/living/human/proc/try_worn_holster()
	if (incapacitated() || using_look())
		return FALSE
	var/obj/item/W = get_active_hand()
	for (var/obj/item/clothing/C in list(belt, w_uniform, wear_suit, shoes, shoulder))
		if (C.loc != src)
			continue
		for (var/obj/item/clothing/accessory/A in C.accessories)
			if (A.has_suit != C || A.loc != C)
				continue
			if (istype(A, /obj/item/clothing/accessory/holster))
				var/obj/item/clothing/accessory/holster/H = A
				if (W)
					if (!(W.slot_flags & SLOT_HOLSTER) || (H.holstered && (H.capacity == 1 || H.holstered2)))
						continue
					if (W.nodrop || W.nodrop_special_check() || !canUnEquip(W) || !persistence_movement_allowed(W, H))
						return FALSE
					H.holster(W, src)
					return W.loc == H
				if (H.holstered || H.holstered2)
					var/obj/item/drawn = H.holstered2 ? H.holstered2 : H.holstered
					H.unholster(src)
					return drawn == get_active_hand() || drawn == get_inactive_hand()
			else if (istype(A, /obj/item/clothing/accessory/storage/sheath))
				var/obj/item/clothing/accessory/storage/sheath/S = A
				if (!S.hold || (W && (!S.hold.can_be_inserted(W, TRUE) || W.nodrop || W.nodrop_special_check() || !canUnEquip(W))))
					continue
				if (!W && !S.hold.contents.len)
					continue
				return S.quick_sheath(src, W)
	// The sling is an inventory slot, not an accessory with its own storage.
	if (W && !shoulder && (W.slot_flags & SLOT_SHOULDER))
		if (lying || restrained() || W.nodrop || W.nodrop_special_check() || !canUnEquip(W))
			return FALSE
		if (equip_to_slot_if_possible(W, slot_shoulder))
			W.on_changed_slot()
			return TRUE
	else if (!W && shoulder?.loc == src)
		var/obj/item/slung = shoulder
		var/active_slot = hand ? slot_l_hand : slot_r_hand
		if (lying || restrained() || slung.nodrop || slung.nodrop_special_check() || !canUnEquip(slung) || !persistence_movement_allowed(slung, src))
			return FALSE
		if (!slung.inventory_drag_hand_usable(active_slot, src))
			return FALSE
		u_equip(slung)
		if (put_in_active_hand(slung))
			return TRUE
		// A failed hand placement must not drop or untrack the item.
		shoulder = slung
		update_inv_shoulder()
		return FALSE
	to_chat(src, SPAN_NOTICE(W ? "No worn holster, sheath, or shoulder slot can take that item. Use an empty active hand to draw." : "There is nothing to draw from your worn holsters, sheaths, or shoulder slot."))
	return FALSE
