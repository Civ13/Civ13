///This proc is called whenever someone clicks an inventory ui slot.
/mob/proc/attack_ui(slot)
	if (lying && !list(slot_l_hand, slot_r_hand).Find(slot))
		return
	var/obj/item/W = get_active_hand()
	var/obj/item/E = get_equipped_item(slot)
	if (istype(E))
		if (istype(W))
			E.attackby(W,src)
		else
			E.attack_hand(src)
	else
		equip_to_slot_if_possible(W, slot)
		if (W)
			W.on_changed_slot()

/// Puts W in a free hand, trying the left then right (or the active hand first). Returns TRUE when it was held.
/mob/proc/put_in_any_hand_if_possible(obj/item/W as obj, del_on_fail = FALSE, disable_warning = TRUE, redraw_mob = TRUE, prioritize_active_hand = FALSE)
	if (!prioritize_active_hand)
		if (equip_to_slot_if_possible(W, slot_l_hand, del_on_fail, disable_warning, redraw_mob))
			return TRUE
		else if (equip_to_slot_if_possible(W, slot_r_hand, del_on_fail, disable_warning, redraw_mob))
			return TRUE
	else
		if (hand)
			if (equip_to_slot_if_possible(W, slot_l_hand, del_on_fail, disable_warning, redraw_mob))
				return TRUE
			else if (equip_to_slot_if_possible(W, slot_r_hand, del_on_fail, disable_warning, redraw_mob))
				return TRUE
		else
			if (equip_to_slot_if_possible(W, slot_r_hand, del_on_fail, disable_warning, redraw_mob))
				return TRUE
			else if (equip_to_slot_if_possible(W, slot_l_hand, del_on_fail, disable_warning, redraw_mob))
				return TRUE

	return FALSE


///This is a SAFE proc. Use this instead of equip_to_slot()!
///set del_on_fail to have it delete W if it fails to equip
///set disable_warning to disable the 'you are unable to equip that' warning.
///unset redraw_mob to prevent the mob from being redrawn at the end.
/mob/proc/equip_to_slot_if_possible(obj/item/W as obj, slot, del_on_fail = FALSE, disable_warning = FALSE, redraw_mob = TRUE)
	if (W?.extraction_surface_source) return FALSE
	if (!istype(W)) return FALSE
	if (!persistence_movement_allowed(W, src)) return FALSE

	if (!W.mob_can_equip(src, slot))
		if (del_on_fail)
			qdel(W)
		else
			if (!disable_warning)
				to_chat(src, "<span class = 'red'>You are unable to equip that.</span>") //Only print if del_on_fail is false)
		return FALSE

	return equip_to_slot(W, slot, redraw_mob)

///This is an UNSAFE proc. It merely handles the actual job of equipping. All the checks on whether you can or can't eqip need to be done before! Use mob_can_equip() for that task.
///In most cases you will want to use equip_to_slot_if_possible()
/mob/proc/equip_to_slot(obj/item/W as obj, slot)
	return FALSE

///This is just a commonly used configuration for the equip_to_slot_if_possible() proc, used to equip people when the rounds tarts and when events happen and such.
/mob/proc/equip_to_slot_or_del(obj/item/W as obj, slot)
	return equip_to_slot_if_possible(W, slot, TRUE, TRUE, FALSE)

/// Equips W to slot, or drops it on the mob's tile when it does not fit.
/mob/proc/equip_to_slot_or_drop(obj/item/W as obj, slot)
	if (W?.extraction_surface_source) return FALSE
	if (!equip_to_slot_if_possible(W, slot, TRUE, TRUE, FALSE))
		if (W) W.persistence_set_loc(get_turf(src))

///The list of slots by priority. equip_to_appropriate_slot() uses this list. Doesn't matter if a mob type doesn't have a slot.
var/list/slot_equipment_priority = list( \
		slot_shoulder,\
		slot_back,\
		slot_wear_id,\
		slot_w_uniform,\
		slot_wear_suit,\
		slot_wear_mask,\
		slot_head,\
		slot_shoes,\
		slot_gloves,\
		slot_eyes,\
		slot_l_ear,\
		slot_r_ear,\
		slot_belt,\
		slot_accessory,\
		slot_l_store,\
		slot_r_store\
	)

///Checks if a given slot can be accessed at this time, either to equip or unequip I
/mob/proc/slot_is_accessible(var/slot, var/obj/item/I, mob/user=null)
	return TRUE

///puts the item "W" into an appropriate slot in a human's inventory
///returns FALSE if it cannot, TRUE if successful
/mob/proc/equip_to_appropriate_slot(obj/item/W)
	if (!istype(W)) return FALSE

	for (var/slot in slot_equipment_priority)
		if (equip_to_slot_if_possible(W, slot, del_on_fail=0, disable_warning=1, redraw_mob=1))
			return TRUE

	return FALSE

/// Tries to put newitem in the backpack or another storage item the mob wears.
/mob/proc/equip_to_storage(obj/item/newitem)
	// Try put it in their backpack
	if (istype(back,/obj/item/weapon/storage))
		var/obj/item/weapon/storage/backpack = back
		if (backpack.can_be_inserted(newitem, TRUE))
			return newitem.loc == back || newitem.forceMove(back)

	// Try to place it in any item that can store stuff, on the mob.
	for (var/obj/item/weapon/storage/S in contents)
		if (S.can_be_inserted(newitem, TRUE))
			return newitem.loc == S || newitem.forceMove(S)

	return FALSE

//These procs handle putting stuff in your hand. It's probably best to use these rather than setting l_hand = ...etc
//as they handle all relevant stuff like adding it to the player's screen and updating their overlays.

///Returns the thing in our active hand
/mob/proc/get_active_hand()
	if (hand)
		return l_hand
	return r_hand

///Returns the thing in our inactive hand
/mob/proc/get_inactive_hand()
	if (hand)
		return r_hand
	return l_hand

///Puts the item into your l_hand if possible and calls all necessary triggers/updates. returns TRUE on success.
/mob/proc/put_in_l_hand(var/obj/item/W)
	if (lying || !istype(W) || !persistence_movement_allowed(W, src))
		return FALSE
	W.pixel_x = initial(W.pixel_x)
	W.pixel_y = initial(W.pixel_y)
	W.layer = initial(W.layer)
	W.on_changed_slot()
	return TRUE

///Puts the item into your r_hand if possible and calls all necessary triggers/updates. returns TRUE on success.
/mob/proc/put_in_r_hand(var/obj/item/W)
	if (lying || !istype(W) || !persistence_movement_allowed(W, src))
		return FALSE
	W.pixel_x = initial(W.pixel_x)
	W.pixel_y = initial(W.pixel_y)
	W.layer = initial(W.layer)
	W.on_changed_slot()
	return TRUE

///Puts the item into our active hand if possible. returns TRUE on success.
/mob/proc/put_in_active_hand(var/obj/item/W)
	return FALSE // Moved to human procs because only they need to use hands.

///Puts the item into our inactive hand if possible. returns TRUE on success.
/mob/proc/put_in_inactive_hand(var/obj/item/W)
	return FALSE // As above.

///Puts the item our active hand if possible. Failing that it tries our inactive hand. Returns TRUE on success.
///If both fail it drops it on the floor and returns 0.
///This is probably the main one you need to know :)
/mob/proc/put_in_hands(var/obj/item/W)
	if (!W)
		return FALSE
	if (W.loc != get_turf(src) && !W.forceMove(get_turf(src))) return FALSE
	W.layer = initial(W.layer)
	W.dropped()
	// The fallback dropped the item on the same frame as its recipient.
	if (!QDELETED(W) && W.loc == loc && aloft_aboard(src) && aloft_carrier_holds(aloft_in, W))
		aloft_mark(W, aloft_in)
	return FALSE

///Checks if mob has one or more empty hands, depending on input param:
///	both: if FALSE (false), it returns true if at least one hand is free, otherwise TRUE for checking both
/mob/proc/has_empty_hand(var/both = FALSE)
	if (both)
		return l_hand == null && r_hand == null
	return l_hand == null || r_hand == null

/// Removes an item from inventory and places it in the target atom.
/// If canremove or other conditions need to be checked then use unEquip instead.
/mob/proc/drop_from_inventory(var/obj/item/W, var/atom/Target = null, var/ignore_nodrop = FALSE)
	if (W)
		// Passing out or dying hands vehicle and crew controls back to their vehicle or seat.
		if (stat != CONSCIOUS && ishuman(src))
			var/mob/living/human/control_holder = src
			if (control_holder.return_vehicle_control(W))
				return TRUE
		if (istype(W, /obj/item/vehicleparts/wheel/modular))
			var/obj/item/vehicleparts/wheel/modular/MD = W
			remove_from_mob(W)
			W.forceMove(MD.drivingchair)
			return TRUE
		else if (istype(W, /obj/item/vehicleparts/wheel))
			var/obj/item/vehicleparts/wheel/MD = W
			if (!locate(MD.origin) in range(1,src))
				if (MD && MD.origin && (src in MD.origin.ontop) && src == MD.origin.driver && MD.origin.engine && MD.origin.engine.on)
					MD.origin.engine.on = FALSE
					MD.origin.engine.power_off_connections()
					MD.origin.engine.currentspeed = 0
					MD.origin.engine.currentpower = 0
					to_chat(src, "You turn off the engine.")
					MD.origin.set_light(0)
					playsound(loc, MD.origin.engine.ending_snd, 65, FALSE, 2)
					MD.origin.attackby(MD,src)
					return TRUE
		if ((W.nodrop || W.nodrop_special_check()) && !ignore_nodrop)
			return FALSE

		if (!Target)
			Target = loc

		if (W.scoped_invisible)
			W.invisibility = 0

		// Older inventories can contain goggles that stayed active after a transfer into a hand.
		if (W != eyes && istype(W, /obj/item/clothing/glasses) && ishuman(src))
			var/mob/living/human/H = src
			H.deactivate_removed_goggles(W)
		remove_from_mob(W)
		if (!(W && W.loc)) return TRUE // self destroying objects (tk, grabs)

		if (W.loc != Target)
			W.forceMove(Target, MOVED_DROP)
		deck_swing_join(W, TRUE) // craft/swing_join.dm
		if (istype(W, /obj/item/ammo_casing))
			var/obj/item/ammo_casing/NI = W
			NI.randomrotation()
		update_icons()
		if (W.haul_from)
			faction_haul_set_down(W) // faction_work_orders.dm
		return TRUE
	return FALSE

/// Transfer a held item without staging it on the floor or using MOVED_DROP.
/mob/living/proc/transfer_held_item_to(obj/item/I, atom/target)
	if (QDELETED(src) || QDELETED(I) || QDELETED(target) || I.loc != src || !item_is_in_hands(I) || I.nodrop || I.nodrop_special_check())
		return FALSE
	// Move before clearing ownership: admission failure must leave the hand intact.
	// No intermediate turf: Crossed() can merge unrelated floor stacks into I.
	var/moved = I.forceMove(target) && !QDELETED(I) && I.loc == target
	if (QDELETED(src))
		return FALSE
	if (!moved && !QDELETED(I))
		if (I.loc != src)
			I.forceMove(src)
		if (I.loc == src)
			return FALSE
	// Successful transfer, or an unrecoverable move/deletion: clear stale UI slots.
	u_equip(I)
	if (client)
		client.screen -= I
	if (!QDELETED(I))
		I.layer = initial(I.layer)
		I.plane = GAME_PLANE
		I.screen_loc = null
		hud_unscale_item(I)
		if (I.scoped_invisible)
			I.invisibility = 0
			I.scoped_invisible = FALSE
		I.dropped(src)
	update_icons()
	return moved && !QDELETED(I) && I.loc == target

///removes all in a mob to the Target (or loc if no target). Ignores nodrop flags by default.
/mob/proc/strip(var/atom/Target = null, var/ignore_nodrop = FALSE)
	if (!Target)
		Target = loc
	for (var/obj/item/I in contents)
		if (!istype(I,/obj/item/organ))
			unEquip(I,ignore_nodrop,Target)
	return
///skips basic clothes
/mob/proc/strip_nobasics(var/atom/Target = null, var/ignore_nodrop = FALSE)
	if (!Target)
		Target = loc
	for (var/obj/item/I in contents)
		if (!istype(I,/obj/item/organ) && !istype(I,/obj/item/clothing/under))
			unEquip(I,ignore_nodrop,Target)
	return

///Drops the item in our left hand
/mob/proc/drop_l_hand(var/atom/Target)
	return drop_from_inventory(l_hand, Target)

///Drops the item in our right hand
/mob/proc/drop_r_hand(var/atom/Target)
	return drop_from_inventory(r_hand, Target)

/// Drops the item in the inactive hand, at Target if given.
/mob/proc/drop_inactive_hand(var/atom/Target)
	if (hand)
		return drop_r_hand(Target)
	return drop_l_hand(Target)

/// Drops the item in the active hand, at Target if given.
/mob/proc/drop_active_hand(var/atom/Target)
	return drop_item(Target)

//Drops the item in our active hand. TODO: rename this to drop_active_hand or something
/// Drops the item in the active hand, at Target if given.
/mob/proc/drop_item(var/atom/Target)
	if (hand)	return drop_l_hand(Target)
	else		return drop_r_hand(Target)

/*
	Removes the object from any slots the mob might have, calling the appropriate icon update proc.
	Does nothing else.

	DO NOT CALL THIS PROC DIRECTLY. It is meant to be called only by other inventory procs.
	It's probably okay to use it if you are transferring the item between slots on the same mob,
	but chances are you're safer calling remove_from_mob() or drop_from_inventory() anyways.

	As far as I can tell the proc exists so that mobs with different inventory slots can override
	the search through all the slots, without having to duplicate the rest of the item dropping.
*/
/// Removes W from this mob's hands or equipment slots without moving it.
/mob/proc/u_equip(obj/W as obj)
	if (W == r_hand)
		r_hand = null
		paper_authoring_notify(W, "custody")
		update_inv_r_hand(0)
	else if (W == l_hand)
		l_hand = null
		paper_authoring_notify(W, "custody")
		update_inv_l_hand(0)
	else if (W == back)
		back = null
		update_inv_back(0)
	else if (W == wear_mask)
		wear_mask = null
		update_inv_wear_mask(0)
	else if (W == eyes)
		unequip_eyes(0)
	else if (W == shoulder)
		shoulder = null
		update_inv_shoulder(0)
	return

/// Clear the equipped optics on any eye-slot removal, including transfers without a drop.
/mob/proc/unequip_eyes(redraw = TRUE)
	var/obj/item/clothing/glasses/G = eyes
	eyes = null
	update_inv_eyes(redraw)
	if (ishuman(src))
		var/mob/living/human/H = src
		H.deactivate_removed_goggles(G)

/// Turns off toggleable goggles G that are no longer worn.
/mob/living/human/proc/deactivate_removed_goggles(obj/item/clothing/glasses/G)
	if (!istype(G) || !G.toggleable || !G.active)
		return

	G.active = FALSE
	G.icon_state = G.off_state
	G.flash_protection = FLASH_PROTECTION_NONE
	G.tint = TINT_NONE
	G.restricts_view = 0
	G.blocks_scope = FALSE
	// A pre-split save may still hold the seated optics in the wearable flag.
	var/obj/structure/bed/chair/commander/nvg/chair = buckled
	if (isnull(commander_optics_mode) && istype(chair) && chair.buckled_mob == src && chair.overtype == G.overtype && chair.periscope && (chair.periscope == l_hand || chair.periscope == r_hand))
		commander_optics_mode = chair.overtype
	clear_unworn_goggle_overlay(G.overtype)
	handle_vision()

/// Clears the goggle vision overlay for mode unless goggles of that mode are worn and active.
/mob/proc/clear_unworn_goggle_overlay(mode)
	var/obj/item/clothing/glasses/worn_goggles = eyes
	if (istype(worn_goggles) && worn_goggles.active && worn_goggles.overtype == mode)
		return
	if (mode == "nvg")
		nvg = FALSE
	else if (mode == "thermal")
		thermal = FALSE

/// Returns TRUE when I is in either hand.
/mob/living/proc/item_is_in_hands(var/obj/item/I)
	return (I == r_hand || I == l_hand)

/// Returns TRUE when both hands are holding something.
/mob/living/proc/hands_are_full()
	return (r_hand && l_hand)

/// Returns TRUE when I is in one of the mob's inventory slots.
/mob/proc/isEquipped(obj/item/I)
	if (!I)
		return FALSE
	return get_inventory_slot(I) != FALSE

/// Returns TRUE when I can be taken off or dropped, or when there is no item.
/mob/proc/canUnEquip(obj/item/I)
	if (!I) //If there's nothing to drop, the drop is automatically successful.
		return TRUE
	var/slot = get_inventory_slot(I)
	return slot && I.mob_can_unequip(src, slot)

/// Returns the inventory slot holding I, or FALSE when it is not carried.
/mob/proc/get_inventory_slot(obj/item/I)
	var/slot = FALSE
	for (var/s in slot_back to slot_accessory) //kind of worries me
		if (get_equipped_item(s) == I)
			slot = s
			break
	return slot

///This differs from remove_from_mob() in that it checks if the item can be unequipped first.
/mob/proc/unEquip(obj/item/I, force = FALSE, var/atom/Target = null) //Force overrides NODROP for things like wizarditis and admin undress.
	if (!(force || canUnEquip(I)))
		return
	drop_from_inventory(I,Target)
	return TRUE

///Attempts to remove an object on a mob.
/mob/proc/remove_from_mob(var/obj/O)
	u_equip(O)
	if (client)
		client.screen -= O
	O.layer = initial(O.layer)
	O.plane = GAME_PLANE
	O.screen_loc = null
	if (istype(O, /obj/item))
		var/obj/item/I = O
		hud_unscale_item(I)
		if (I.scoped_invisible)
			I.invisibility = 0
			I.scoped_invisible = FALSE
		I.forceMove(loc, MOVED_DROP)
		I.dropped(src)
	return TRUE


///Returns the item equipped to the specified slot, if any.
/mob/proc/get_equipped_item(var/slot)
	switch(slot)
		if (slot_l_hand) return l_hand
		if (slot_r_hand) return r_hand
		if (slot_back) return back
		if (slot_wear_mask) return wear_mask
	return null

///Outdated but still in use apparently. This should at least be a human proc.
/mob/proc/get_equipped_items()
	return list()
