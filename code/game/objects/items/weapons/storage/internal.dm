//A storage item intended to be used by other items to provide storage functionality.
//Types that use this should consider overriding emp_act() and hear_talk(), unless they shield their contents somehow.
/obj/item/weapon/storage/internal
	var/obj/item/master_item // holder

/obj/item/weapon/storage/internal/New(obj/item/MI)
	master_item = MI
	if (master_item)
		loc = master_item
		name = master_item.name
	verbs -= /obj/item/verb/verb_pickup	//make sure this is never picked up.
	..()

/obj/item/weapon/storage/internal/Destroy()
	master_item = null
	..()

/obj/item/weapon/storage/internal/attack_hand()
	return		//make sure this is never picked up

// The item or structure that owns an internal storage may refuse things by its
// own rules, beyond the type and size limits (see belt_pouches.dm). Declared on
// /obj because structures (torch mounts, shell racks, cargo holds, katana
// stands, shopping carts, dehydrators) own internal storages too.
/// Returns TRUE when internal storage accepts W. Always TRUE by default.
/obj/proc/internal_storage_accepts(obj/item/W, stop_messages = FALSE)
	return TRUE

/obj/item/weapon/storage/internal/can_be_inserted(obj/item/W as obj, stop_messages = FALSE)
	if (master_item && istype(W) && !master_item.internal_storage_accepts(W, stop_messages))
		return FALSE
	return ..()

/obj/item/weapon/storage/internal/mob_can_equip()
	return FALSE	//make sure this is never picked up

//Helper procs to cleanly implement internal storages - storage items that provide inventory slots for other items.
//These procs are completely optional, it is up to the master item to decide when it's storage get's opened by calling open()
//However they are helpful for allowing the master item to pretend it is a storage item itself.
//If you are using these you will probably want to override attackby() as well.
//See /obj/item/clothing/suit/storage for an example.

//items that use internal storage have the option of calling this to emulate default storage MouseDrop behaviour.
//returns TRUE if the master item's parent's MouseDrop() should be called, FALSE otherwise. It's strange, but no other way of
//doing it without the ability to call another proc's parent, really.
/// Opens the storage when user drags it onto themselves.
/obj/item/weapon/storage/internal/proc/handle_mousedrop(mob/user as mob, obj/over_object as obj)
	if (ishuman(user) || issmall(user)) //so monkeys can take off their backpacks -- Urist

		if (over_object == user && Adjacent(user)) // this must come before the screen objects only block
			open(user)
			return FALSE

		if (!( istype(over_object, /obj/screen) ))
			return TRUE

		// Anything other than taking the worn master item into a hand goes to the master
		// item's parent MouseDrop(), which moves it between inventories by drag and drop.
		if (!istype(over_object, /obj/screen/inventory/hand) || master_item.loc != user)
			return TRUE

		//makes sure master_item is equipped before putting it in hand, so that we can't drag it into our hand from miles away.
		//there's got to be a better way of doing this...
		if (!(master_item.loc == user) || (master_item.loc && master_item.loc.loc == user))
			return FALSE

		if (!( user.restrained() ) && !( user.stat ) && (istype(over_object, /obj/screen/inventory/hand)))
			var/obj/screen/inventory/hand/H = over_object
			switch(H.slot_id)
				if (slot_r_hand)
					user.u_equip(master_item)
					user.put_in_r_hand(master_item)
				if (slot_l_hand)
					user.u_equip(master_item)
					user.put_in_l_hand(master_item)
			/*switch(over_object.name)
				if ("r_hand")
					user.u_equip(master_item)
					user.put_in_r_hand(master_item)
				if ("l_hand")
					user.u_equip(master_item)
					user.put_in_l_hand(master_item)*/
			master_item.add_fingerprint(user)

			return FALSE
	return FALSE

//items that use internal storage have the option of calling this to emulate default storage attack_hand behaviour.
//returns TRUE if the master item's parent's attack_hand() should be called, FALSE otherwise.
//It's strange, but no other way of doing it without the ability to call another proc's parent, really.
/// Handles user clicking the storage with an empty hand, opening it or taking it into hand.
/obj/item/weapon/storage/internal/proc/handle_attack_hand(mob/user as mob)

	if (ishuman(user))
		var/mob/living/human/H = user
		if (H.l_store == master_item && !H.get_active_hand())	//Prevents opening if it's in a pocket.
			H.put_in_hands(master_item)
			H.l_store = null
			return FALSE
		if (H.r_store == master_item && !H.get_active_hand())
			H.put_in_hands(master_item)
			H.r_store = null
			return FALSE

	add_fingerprint(user)
	if (master_item.loc == user)
		open(user)
		return FALSE

	for (var/mob/M in range(1, master_item.loc))
		if (M.s_active == src)
			close(M)
	return TRUE

/obj/item/weapon/storage/internal/Adjacent(var/atom/neighbor)
	return master_item.Adjacent(neighbor)
