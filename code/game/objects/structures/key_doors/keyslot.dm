/datum/keyslot
	var/code = -1
	var/locked = TRUE

/datum/keyslot/New()
	..()

/// Returns TRUE when weapon or key item W fits this keyslot, optionally telling H when not.
/datum/keyslot/proc/check_weapon(var/obj/item/weapon/W, var/mob/living/human/H, var/msg = FALSE)
	. = FALSE

	if (istype(W, /obj/item/weapon/key))
		if (check_individual_key(W))
			. = TRUE
	else if (istype(W, /obj/item/weapon/storage/belt/keychain))
		if (check_individual_keychain(W))
			. = TRUE
	else
		. = FALSE

	if (msg && . == FALSE)
		if (istype(H.get_active_hand(), /obj/item/weapon/key))
			to_chat(H, "<span class = 'danger'>Your key doesn't match this lock.</span>")
		else
			to_chat(H, "<span class = 'danger'>You don't have a key which matches this lock.</span>")

	return .

/// Returns TRUE when H carries a key that fits this keyslot, optionally telling them when not.
/datum/keyslot/proc/check_user(var/mob/living/human/H, var/msg = FALSE)
	if (code == -1)
		return TRUE

	else if (istype(H))

		var/obj/item/weapon/storage/belt/belt = H.belt
		var/list/keys = list()

		if (belt && istype(belt) && belt.keychain && istype(belt.keychain))
			keys |= belt.keychain.key_items()
		for (var/obj/item/weapon/storage/belt/keychain/ring in list(H.l_hand, H.r_hand, H.wear_id))
			keys |= ring.key_items()
		if (istype(H.l_hand, /obj/item/weapon/key))
			keys |= H.l_hand
		if (istype(H.r_hand, /obj/item/weapon/key))
			keys |= H.r_hand

		for (var/obj/item/weapon/key/key in keys)
			if (check_individual_key(key))
				return TRUE

	if (msg)
		if (istype(H.get_active_hand(), /obj/item/weapon/key))
			to_chat(H, "<span class = 'danger'>Your key doesn't match this lock.</span>")
		else
			to_chat(H, "<span class = 'danger'>You don't have a key which matches this lock.</span>")

	return FALSE

/// Returns TRUE when key matches this keyslot's code.
/datum/keyslot/proc/check_individual_key(var/obj/item/weapon/key/key)
	if (key.code == code)
		return TRUE
	return FALSE

/// Returns TRUE when any key on keychain matches this keyslot.
/datum/keyslot/proc/check_individual_keychain(var/obj/item/weapon/storage/belt/keychain/keychain)
	for (var/obj/item/weapon/key/K in keychain.key_items())
		if (check_individual_key(K))
			return TRUE
	return FALSE