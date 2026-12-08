/*
Add fingerprints to items when we put them in our hands.
This saves us from having to call add_fingerprint() any time something is put in a human's hands programmatically.
*/

/// Hidden verb bound to a key that quick-equips the item in your active hand.
/mob/living/human/verb/quick_equip()
	set name = "quick-equip"
	set hidden = TRUE
	if (usr == src && client)
		client.agent_human_input()
	return equip_active_item()

/mob/living/human/proc/equip_active_item()
	if (!istype(src) || travel_hold_input(src))
		return

	if (src.using_look())
		return

	var/obj/item/I = get_active_hand()
	if (!I)
		to_chat(src, SPAN_NOTICE("You are not holding anything to equip."))
		return
	if (equip_to_appropriate_slot(I))
		if (hand)
			update_inv_l_hand(0)
		else
			update_inv_r_hand(0)
	else
		to_chat(src, SPAN_RED("You are unable to equip that."))

/// Hidden verb bound to a key that stops any turret controls you hold from firing.
/client/verb/disactivation()
	set name = "disactivation"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return

	if (!istype(mob,/mob/living/human))
		return
	for(var/obj/item/turret_controls/C in mob)
		C.stop_firing()
	return

//secondary Activate-Held-Object, when an object has more than a action possible (i.e. vehicle controls)
/// Hidden verb bound to a key that triggers the secondary action of the held item, or passes or pressures in football.
/client/verb/secondary_activation()
	set name = "secondary_activation"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return

	if (!istype(mob,/mob/living/human))
		return

	if (ishuman(mob))
		var/mob/living/human/H = mob
		//ball possession, pass to nearest
		if (H.football && H.shoes && istype(H.shoes, /obj/item/clothing/shoes/football)) //if we have the ball, pass it to nearest friendly player
			H.football_pass()
			return
		//no ball, pressure nearest player with ball
		else if (!H.football && H.shoes && istype(H.shoes, /obj/item/clothing/shoes/football))
			H.football_pressure(null)
			return
	var/obj/item/I = mob.get_active_hand()
	if (!I)
		return
	if (!I.secondary_action)
		return
	I.secondary_attack_self(mob)
	return

//secondary Activate-Held-Object, when an object has more than a action possible (i.e. vehicle controls)
/// Hidden verb bound to a key that buckles you into or out of a bed on your tile.
/client/verb/try_to_buckle()
	set name = "try_to_buckle"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return

	if (!istype(mob,/mob/living/human))
		return
	for(var/obj/structure/bed/O in mob.loc)
		if (!O.buckled_mob && !mob.buckled)
			mob.MouseDrop(O)
			//O.user_buckle_mob(mob, mob)
			return
		else if (O.buckled_mob == mob && mob.buckled == O)
			O.user_unbuckle_mob(mob, mob)
			return

//NUMPAD 8
/// Hidden verb bound to a key that targets the head.
/client/verb/zone_sel_head()
	set name = "zone_sel_head"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return

	if (!istype(mob,/mob/living/human))
		return
	var/mob/living/human/H = mob

	if (H.targeted_organ != "head" && H.targeted_organ != "mouth" && H.targeted_organ != "eyes")
		H.targeted_organ = "head"
	else if (H.targeted_organ == "head")
		H.targeted_organ = "mouth"
	else if (H.targeted_organ == "mouth")
		H.targeted_organ = "eyes"
	else
		H.targeted_organ = "head"

	H.combat_stance_doll_clicked()
	var/obj/screen/dmg_zone = H.HUDneed["damage zone"]
	var/obj/screen/ran_dmg_zone = H.HUDneed["random damage zone"]
	dmg_zone.update_icon()
	ran_dmg_zone.update_icon()
//NUMPAD 4
/// Hidden verb bound to a key that targets the left arm.
/client/verb/zone_sel_left_upper()
	set name = "zone_sel_left_upper"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return

	if (!istype(mob,/mob/living/human))
		return
	var/mob/living/human/H = mob

	if (H.targeted_organ != "l_hand" && H.targeted_organ != "l_arm")
		H.targeted_organ = "l_arm"
	else if (H.targeted_organ == "l_arm")
		H.targeted_organ = "l_hand"
	else if (H.targeted_organ == "l_hand")
		H.targeted_organ = "l_arm"
	else
		H.targeted_organ = "l_arm"
	H.combat_stance_doll_clicked()
	var/obj/screen/dmg_zone = H.HUDneed["damage zone"]
	var/obj/screen/ran_dmg_zone = H.HUDneed["random damage zone"]
	dmg_zone.update_icon()
	ran_dmg_zone.update_icon()
//NUMPAD 5
/// Hidden verb bound to a key that targets the chest.
/client/verb/zone_sel_chest()
	set name = "zone_sel_chest"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return

	if (!istype(mob,/mob/living/human))
		return
	var/mob/living/human/H = mob

	H.targeted_organ = "chest"

	H.combat_stance_doll_clicked()
	var/obj/screen/dmg_zone = H.HUDneed["damage zone"]
	var/obj/screen/ran_dmg_zone = H.HUDneed["random damage zone"]
	dmg_zone.update_icon()
	ran_dmg_zone.update_icon()
//NUMPAD 6
/// Hidden verb bound to a key that targets the right arm.
/client/verb/zone_sel_right_upper()
	set name = "zone_sel_right_upper"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return

	if (!istype(mob,/mob/living/human))
		return
	var/mob/living/human/H = mob

	if (H.targeted_organ != "r_hand" && H.targeted_organ != "r_arm")
		H.targeted_organ = "r_arm"
	else if (H.targeted_organ == "r_arm")
		H.targeted_organ = "r_hand"
	else if (H.targeted_organ == "r_hand")
		H.targeted_organ = "r_arm"
	else
		H.targeted_organ = "r_arm"

	H.combat_stance_doll_clicked()
	var/obj/screen/dmg_zone = H.HUDneed["damage zone"]
	var/obj/screen/ran_dmg_zone = H.HUDneed["random damage zone"]
	dmg_zone.update_icon()
	ran_dmg_zone.update_icon()
//NUMPAD 1
/// Hidden verb bound to a key that targets the left leg.
/client/verb/zone_sel_left_lower()
	set name = "zone_sel_left_lower"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return

	if (!istype(mob,/mob/living/human))
		return
	var/mob/living/human/H = mob

	if (H.targeted_organ != "l_foot" && H.targeted_organ != "l_leg")
		H.targeted_organ = "l_leg"
	else if (H.targeted_organ == "l_leg")
		H.targeted_organ = "l_foot"
	else if (H.targeted_organ == "l_foot")
		H.targeted_organ = "l_leg"
	else
		H.targeted_organ = "l_leg"

	H.combat_stance_doll_clicked()
	var/obj/screen/dmg_zone = H.HUDneed["damage zone"]
	var/obj/screen/ran_dmg_zone = H.HUDneed["random damage zone"]
	dmg_zone.update_icon()
	ran_dmg_zone.update_icon()
//NUMPAD 2
/// Hidden verb bound to a key that targets the groin.
/client/verb/zone_sel_groin()
	set name = "zone_sel_groin"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return

	if (!istype(mob,/mob/living/human))
		return
	var/mob/living/human/H = mob

	H.targeted_organ = "groin"

	H.combat_stance_doll_clicked()
	var/obj/screen/dmg_zone = H.HUDneed["damage zone"]
	var/obj/screen/ran_dmg_zone = H.HUDneed["random damage zone"]
	dmg_zone.update_icon()
	ran_dmg_zone.update_icon()
//NUMPAD 3
/// Hidden verb bound to a key that targets the right leg.
/client/verb/zone_sel_right_lower()
	set name = "zone_sel_right_lower"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return

	if (!istype(mob,/mob/living/human))
		return
	var/mob/living/human/H = mob

	if (H.targeted_organ != "r_foot" && H.targeted_organ != "r_leg")
		H.targeted_organ = "r_leg"
	else if (H.targeted_organ == "r_leg")
		H.targeted_organ = "r_foot"
	else if (H.targeted_organ == "r_foot")
		H.targeted_organ = "r_leg"
	else
		H.targeted_organ = "r_leg"

	H.combat_stance_doll_clicked()
	var/obj/screen/dmg_zone = H.HUDneed["damage zone"]
	var/obj/screen/ran_dmg_zone = H.HUDneed["random damage zone"]
	dmg_zone.update_icon()
	ran_dmg_zone.update_icon()

/// Equips W into the first slot of slots that works. Returns the slot used, or deletes W when del_on_fail is set and none fits.
/mob/living/human/proc/equip_in_one_of_slots(obj/item/W, list/slots, del_on_fail = TRUE)
	for (var/slot in slots)
		if (equip_to_slot_if_possible(W, slots[slot], del_on_fail = FALSE))
			return slot
	if (del_on_fail)
		qdel(W)
	return null


/// Returns TRUE when this human has the named external organ and it is not a stump.
/mob/living/human/proc/has_organ(name)
	var/obj/item/organ/external/O = organs_by_name[name]

	return (O && !O.is_stump())

// Held items that depend on which hands are attached (two-handed wielding) re-read them after a limb changes.
/// Updates the held item icons of both hands.
/mob/living/human/proc/refresh_held_items()
	if (l_hand)
		l_hand.update_held_icon()
	if (r_hand)
		r_hand.update_held_icon()

/// Returns TRUE when this human has the organ needed to wear something in slot.
/mob/living/human/proc/has_organ_for_slot(slot)
	switch(slot)
		if (slot_back)
			return has_organ("chest")
		if (slot_wear_mask)
			return has_organ("head")
		if (slot_handcuffed)
			return has_organ("l_hand") && has_organ("r_hand")
		if (slot_legcuffed)
			return has_organ("l_leg") && has_organ("r_leg")
		if (slot_l_hand)
			return has_organ("l_hand")
		if (slot_r_hand)
			return has_organ("r_hand")
		if (slot_belt)
			return has_organ("chest")
		if (slot_wear_id)
			// the only relevant check for this is the uniform check
			return TRUE
		if (slot_l_ear)
			return has_organ("head")
		if (slot_r_ear)
			return has_organ("head")
		if (slot_gloves)
			return has_organ("l_hand") || has_organ("r_hand")
		if (slot_head)
			return has_organ("head")
		if (slot_shoes)
			return has_organ("r_foot") || has_organ("l_foot")
		if (slot_wear_suit)
			return has_organ("chest")
		if (slot_w_uniform)
			return has_organ("chest")
		if (slot_l_store)
			return has_organ("chest")
		if (slot_r_store)
			return has_organ("chest")
		if (slot_in_backpack)
			return TRUE
		if (slot_shoulder)
			return TRUE
		if (slot_accessory)
			return TRUE
		if (slot_eyes)
			return TRUE

/mob/living/human/u_equip(obj/W as obj)
	if (!W)	return FALSE

	if (W == wear_suit)
		wear_suit = null
		update_inv_wear_suit()
		update_hair()
	else if (W == w_uniform)
		if (r_store)
			drop_from_inventory(r_store)
		if (l_store)
			drop_from_inventory(l_store)
		if (wear_id)
			drop_from_inventory(wear_id)
		// The belt is buckled around the waist, not sewn to the clothes, so it stays on.
		w_uniform = null
		update_inv_w_uniform()
	else if (W == gloves)
		gloves = null
		update_inv_gloves()
	else if (W == head)
		head = null
		if (istype(W, /obj/item))
			var/obj/item/I = W
			if (I.flags_inv & (HIDEMASK|BLOCKHAIR|BLOCKHEADHAIR))
				update_hair(0)	//rebuild hair
				update_inv_ears(0)
				update_inv_wear_mask(0)
		update_inv_head()
	else if (W == l_ear || W == r_ear)
		var/from_left = W == l_ear
		var/obj/item/removed = W
		var/obj/item/other_ear = from_left ? r_ear : l_ear
		if (from_left)
			l_ear = null
		else
			r_ear = null
		if (istype(removed) && (removed.slot_flags & SLOT_TWOEARS) && istype(other_ear, /obj/item/clothing/ears/offear))
			if (from_left)
				r_ear = null
			else
				l_ear = null
			qdel(other_ear)
		update_inv_ears()
	else if (W == shoes)
		shoes = null
		update_inv_shoes()
	else if (W == eyes)
		unequip_eyes()
	else if (W == shoulder)
		shoulder = null
		update_inv_shoulder()
	else if (W == belt)
		belt = null
		update_inv_belt()
	else if (W == wear_mask)
		wear_mask = null
		if (istype(W, /obj/item))
			var/obj/item/I = W
			if (I.flags_inv & (BLOCKHAIR|BLOCKHEADHAIR))
				update_hair(0)	//rebuild hair
				update_inv_ears(0)
		update_inv_wear_mask()
	else if (W == wear_id)
		wear_id = null
		update_inv_wear_id()
	else if (W == r_store)
		r_store = null
		update_inv_pockets()
	else if (W == l_store)
		l_store = null
		update_inv_pockets()
	else if (W == back)
		back = null
		update_inv_back()
	else if (W == handcuffed)
		handcuffed = null
		if (buckled && buckled.buckle_require_restraints)
			buckled.unbuckle_mob()
		update_inv_handcuffed()
	else if (W == legcuffed)
		legcuffed = null
		update_inv_legcuffed()
	else if (W == r_hand)
		r_hand = null
		paper_authoring_notify(W, "custody")
		if (l_hand)
			l_hand.update_held_icon()
			update_inv_l_hand()
		update_inv_r_hand()
	else if (W == l_hand)
		l_hand = null
		paper_authoring_notify(W, "custody")
		if (r_hand)
			r_hand.update_held_icon()
			update_inv_l_hand()
		update_inv_l_hand()
	else
		return FALSE

	update_action_buttons()
	return TRUE



//This is an UNSAFE proc. Use mob_can_equip() before calling this one! Or rather use equip_to_slot_if_possible() or advanced_equip_to_slot_if_possible()
//set redraw_mob to FALSE if you don't wish the hud to be updated - if you're doing it manually in your own proc.
/mob/living/human/equip_to_slot(obj/item/W as obj, slot, redraw_mob = TRUE)
	if (W?.extraction_surface_source) return FALSE

	if (!slot) return
	if (!istype(W)) return
	if (!has_organ_for_slot(slot)) return
	if (!species || !species.hud || !(slot in species.hud.equip_slots)) return
	if (W.loc != src && !W.forceMove(src)) return FALSE
	if (W.loc != src) return FALSE
	switch(slot)
		if (slot_back)
			back = W
			W.equipped(src, slot)
			update_inv_back(redraw_mob)
		if (slot_shoulder)
			shoulder = W
			W.equipped(src, slot)
			update_inv_shoulder(redraw_mob)
		if (slot_wear_mask)
			wear_mask = W
			if (wear_mask.flags_inv & (BLOCKHAIR|BLOCKHEADHAIR))
				update_hair(redraw_mob)	//rebuild hair
				update_inv_ears(0)
			W.equipped(src, slot)
			update_inv_wear_mask(redraw_mob)
		if (slot_handcuffed)
			handcuffed = W
			update_inv_handcuffed(redraw_mob)
		if (slot_legcuffed)
			legcuffed = W
			W.equipped(src, slot)
			update_inv_legcuffed(redraw_mob)
		if (slot_eyes)
			eyes = W
			W.equipped(src, slot)
			update_inv_eyes(redraw_mob)
		if (slot_l_hand)
			l_hand = W
			exercise_hand_equipped()
			W.equipped(src, slot)
			update_inv_l_hand(redraw_mob)
		if (slot_r_hand)
			r_hand = W
			exercise_hand_equipped()
			W.equipped(src, slot)
			update_inv_r_hand(redraw_mob)
		if (slot_belt)
			belt = W
			W.equipped(src, slot)
			update_inv_belt(redraw_mob)
		if (slot_wear_id)
			wear_id = W
			W.equipped(src, slot)
			update_inv_wear_id(redraw_mob)
		if (slot_l_ear)
			l_ear = W
			if (l_ear.slot_flags & SLOT_TWOEARS)
				var/obj/item/clothing/ears/offear/O = new(W)
				O.forceMove(src)
				r_ear = O
				O.layer = 20
			W.equipped(src, slot)
			update_inv_ears(redraw_mob)
		if (slot_r_ear)
			r_ear = W
			if (r_ear.slot_flags & SLOT_TWOEARS)
				var/obj/item/clothing/ears/offear/O = new(W)
				O.forceMove(src)
				l_ear = O
				O.layer = 20
			W.equipped(src, slot)
			update_inv_ears(redraw_mob)
		if (slot_gloves)
			gloves = W
			W.equipped(src, slot)
			update_inv_gloves(redraw_mob)
		if (slot_eyes)
			eyes = W
			W.equipped(src, slot)
			update_inv_eyes(redraw_mob)
		if (slot_head)
			head = W
			if (head.flags_inv & (BLOCKHAIR|BLOCKHEADHAIR|HIDEMASK))
				update_hair(redraw_mob)	//rebuild hair
				update_inv_ears(0)
				update_inv_wear_mask(0)
			W.equipped(src, slot)
			update_inv_head(redraw_mob)
		if (slot_shoes)
			shoes = W
			W.equipped(src, slot)
			update_inv_shoes(redraw_mob)
		if (slot_wear_suit)
			wear_suit = W
			if (wear_suit.flags_inv & HIDESHOES)
				update_inv_shoes(0)
			W.equipped(src, slot)
			update_inv_wear_suit(redraw_mob)
		if (slot_w_uniform)
			w_uniform = W
			W.equipped(src, slot)
			update_inv_w_uniform(redraw_mob)
		if (slot_l_store)
			l_store = W
			W.equipped(src, slot)
			update_inv_pockets(redraw_mob)
		if (slot_r_store)
			r_store = W
			W.equipped(src, slot)
			update_inv_pockets(redraw_mob)
		if (slot_in_backpack)
			if (get_active_hand() == W)
				remove_from_mob(W)
			W.forceMove(back)
		if (slot_accessory)
			var/obj/item/clothing/under/uniform = w_uniform
			uniform.attackby(W,src)
		else
			to_chat(src, "<span class='danger'>You are trying to equip this item to an unsupported inventory slot. If possible, please write a ticket with steps to reproduce. Slot was: [slot]</span>")
			return

	if ((W == l_hand) && (slot != slot_l_hand))
		l_hand = null
		update_inv_l_hand() //So items actually disappear from hands.
	else if ((W == r_hand) && (slot != slot_r_hand))
		r_hand = null
		update_inv_r_hand()

	W.layer = 20

	if (W.action_button_name)
		update_action_buttons()

	return TRUE

//Checks if a given slot can be accessed at this time, either to equip or unequip I
/mob/living/human/slot_is_accessible(var/slot, var/obj/item/I, mob/user=null)
	var/obj/item/covering = null
	var/check_flags = FALSE
	switch(slot)
		if (slot_wear_mask)
			covering = head
			check_flags = FACE
		if (slot_gloves, slot_w_uniform)
			covering = wear_suit
		if (slot_head)
			if(wear_suit && istype(wear_suit, /obj/item/clothing/suit/storage/coat/fur))
				var/obj/item/clothing/suit/storage/coat/fur/COAT = wear_suit
				if (COAT.hood)
					to_chat(user, SPAN_WARNING("\The [COAT]'s hood is in the way."))
					return FALSE
	if (covering && (covering.body_parts_covered & (I.body_parts_covered|check_flags)))
		to_chat(user, SPAN_WARNING("\The [covering] is in the way."))
		return FALSE
	return TRUE

/mob/living/human/get_equipped_item(var/slot)
	switch(slot)
		if (slot_back)	   return back
		if (slot_legcuffed)  return legcuffed
		if (slot_handcuffed) return handcuffed
		if (slot_l_store)	return l_store
		if (slot_r_store)	return r_store
		if (slot_wear_mask)  return wear_mask
		if (slot_l_hand)	 return l_hand
		if (slot_r_hand)	 return r_hand
		if (slot_wear_id)	return wear_id
		if (slot_gloves)	 return gloves
		if (slot_head)	   return head
		if (slot_shoes)	  return shoes
		if (slot_belt)	   return belt
		if (slot_wear_suit)  return wear_suit
		if (slot_w_uniform)  return w_uniform
		if (slot_l_ear)	  return l_ear
		if (slot_r_ear)	  return r_ear
		if (slot_eyes)	   return eyes
		if (slot_shoulder)   return shoulder
	return ..()

/mob/living/human/get_equipped_items(var/include_carried = FALSE)
	var/list/items = new/list()

	if (back) items += back
	if (belt) items += belt
	if (l_ear) items += l_ear
	if (r_ear) items += r_ear
	if (gloves) items += gloves
	if (head) items += head
	if (shoes) items += shoes
	if (wear_id) items += wear_id
	if (wear_mask) items += wear_mask
	if (wear_suit) items += wear_suit
	if (w_uniform) items += w_uniform

	if (include_carried)
		if (l_hand)	 items += l_hand
		if (r_hand)	 items += r_hand
		if (l_store)	items += l_store
		if (r_store)	items += r_store
		if (legcuffed)  items += legcuffed
		if (handcuffed) items += handcuffed

	return items

/// Hidden verb bound to a key that cycles your intent.
/client/verb/m_intent_change()
	set name = "m-intent-change"
	set hidden = TRUE
	agent_human_input()
	return cycle_movement_intent()

/// Cycles locomotion as requested by an input verb or the gameplay bridge.
/client/proc/cycle_movement_intent()
	if (!mob)
		return
	if (ishuman(mob))
		if (mob.stat == DEAD || mob.stat == UNCONSCIOUS)
			return
		else
			var/mob/living/human/cycler = mob
			if (mob.m_intent == "run" && !cycler.sprinting && cycler.start_sprint(FALSE))
				return
			if (mob.m_intent == "run")
				cycler.sprinting = FALSE
				mob.m_intent = "proning"
			else if (mob.m_intent == "proning")
				if (mob.facing_dir)
					mob.set_face_dir()
				mob.m_intent = "stealth"
			else if (mob.m_intent == "stealth")
				mob.m_intent = "walk"
			else if (mob.m_intent == "walk")
				cycler.sprinting = FALSE
				mob.m_intent = "run"
			else
				mob.m_intent = "walk"

			if (mob.m_intent == "proning")
				mob.prone = TRUE
				mob.facing_dir = mob.dir
				mob.dir = prone_facing_dir(mob.dir)
			else
				mob.prone = FALSE
			var/mob/living/human/H = mob
			H.update_posture_transform()

			if (mob.HUDneed.Find("m_intent"))
				var/obj/screen/intent/I = mob.HUDneed["m_intent"]
				I.update_icon()
				return

/// Hidden verb bound to a key that cycles your secondary intent.
/client/verb/secondary_intent_change()
	set name = "secondary-intent-change"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return
	if (ishuman(mob))
		var/mob/living/human/H = mob
		H.attempt_resist()
		switch (mob.middle_click_intent)
			if("kick")
				mob.middle_click_intent = "jump"
				to_chat(mob, SPAN_WARNING("You will now jump."))
				var/obj/screen/intent/I = mob.HUDneed["secondary attack"]
				I.update_icon()
			if("jump")
				mob.middle_click_intent = "bite"
				to_chat(mob, SPAN_WARNING("You will now bite."))
				var/obj/screen/intent/I = mob.HUDneed["secondary attack"]
				I.update_icon()
			if("bite")
				mob.middle_click_intent = "kick"
				to_chat(mob, SPAN_WARNING("You will now kick."))
				var/obj/screen/intent/I = mob.HUDneed["secondary attack"]
				I.update_icon()
		return

/// Hidden verb bound to a key that cycles your defense intent.
/client/verb/defense_intent_change()
	set name = "defense-intent-change"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return
	if (ishuman(mob))
		if (mob.defense_intent == I_DODGE)
			mob.defense_intent = I_PARRY
			to_chat(mob, SPAN_WARNING("You will now parry."))
			var/obj/screen/intent/I = mob.HUDneed["mode"]
			I.update_icon()
		else
			mob.defense_intent = I_DODGE
			to_chat(mob, SPAN_WARNING("You will now dodge."))
			var/obj/screen/intent/I = mob.HUDneed["mode"]
			I.update_icon()

/// Hidden verb bound to a key that switches between running and walking.
/client/verb/m_intent_run()
	set name = "m-intent-run"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return

	if (!istype(mob,/mob/living/human))
		return
	var/mob/living/human/H = mob

	if (H.m_intent == "walk")
		H.sprinting = FALSE
		mob.m_intent = "run"

	else if (H.m_intent == "run")
		H.sprinting = FALSE
		mob.m_intent = "walk"

	else if (mob.m_intent == "proning")
		if (mob.facing_dir)
			mob.set_face_dir()
		H.sprinting = FALSE
		mob.m_intent = "run"
		mob.prone = FALSE
		H.update_posture_transform()
	else
		mob.m_intent = "walk"

	if (mob.HUDneed.Find("m_intent"))
		var/obj/screen/intent/I = mob.HUDneed["m_intent"]
		I.update_icon()
		return

/// Hidden verb bound to a key that switches between going prone and standing.
/client/verb/m_intent_prone()
	set name = "m-intent-prone"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return

	if (!istype(mob,/mob/living/human))
		return
	var/mob/living/human/H = mob
	if (H.stat == DEAD || H.stat == UNCONSCIOUS)
		return

	if (H.m_intent == "walk")
		mob.m_intent = "proning"
	else if (H.m_intent == "run")
		H.sprinting = FALSE
		mob.m_intent = "proning"
	else if (mob.m_intent == "stealth")
		mob.m_intent = "proning"
	else
		if (mob.facing_dir)
			mob.set_face_dir()
		mob.m_intent = "walk"

	if (mob.m_intent == "proning")
		mob.prone = TRUE
		mob.facing_dir = mob.dir
		mob.dir = prone_facing_dir(mob.dir)
	else
		mob.prone = FALSE
	H.update_posture_transform()

	if (mob.HUDneed.Find("m_intent"))
		var/obj/screen/intent/I = mob.HUDneed["m_intent"]
		I.update_icon()
		return

/// Hidden verb bound to a key that cycles your combat tactic.
/client/verb/tactic_intent()
	set name = "tactic-intent"
	set hidden = TRUE
	agent_human_input()
	if (!mob)
		return

	if (!istype(mob,/mob/living/human))
		return
	var/mob/living/human/H = mob

	switch(H.tactic)
		if ("charge")
			H.tactic = "aim"
			to_chat(H, SPAN_WARNING("You will now focus on aiming."))
		if ("aim")
			H.tactic = "rush"
			to_chat(H, SPAN_WARNING("You will now focus on rushing."))
		if ("rush")
			H.tactic = "defend"
			to_chat(H, SPAN_WARNING("You will now focus on defending."))
		if ("defend")
			H.tactic = "charge"
			to_chat(H, SPAN_WARNING("You will now focus on charging."))
		else
			H.tactic = "charge"

	if (mob.HUDneed.Find("tactic"))
		var/obj/screen/tactic/I = mob.HUDneed["tactic"]
		I.update_icon()
